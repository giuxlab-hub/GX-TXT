// SPDX-License-Identifier: GPL-3.0-or-later
#include "scientific_backend.hpp"

#include <vtkCell.h>
#include <vtkCellArray.h>
#include <vtkCellData.h>
#include <vtkContourFilter.h>
#include <vtkDataArray.h>
#include <vtkDataObject.h>
#include <vtkDataSet.h>
#include <vtkDoubleArray.h>
#include <vtkFloatArray.h>
#include <vtkSMPTools.h>
#include <vtkFieldData.h>
#include <vtkImageData.h>
#include <vtkInformation.h>
#include <vtkMatrix3x3.h>
#include <vtkNew.h>
#include <vtkPointData.h>
#include <vtkPoints.h>
#include <vtkStreamingDemandDrivenPipeline.h>
#include <vtkPolyData.h>
#include <vtkTriangleFilter.h>
#include <vtkUnstructuredGrid.h>
#include <vtkVersion.h>
#include <vtkXMLImageDataReader.h>
#include <vtkXMLPolyDataReader.h>
#include <vtkXMLPolyDataWriter.h>
#include <vtkXMLUnstructuredDataReader.h>
#include <vtkXMLUnstructuredGridReader.h>
#include <vtkCellType.h>
#include <openssl/evp.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <climits>
#include <cmath>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <limits>
#include <memory>
#include <stdexcept>
#include <type_traits>
#include <string>
#include <unordered_set>
#include <vector>

namespace gx3de_backend {
namespace {
namespace fs=std::filesystem;
struct ScientificResourceExceeded:std::runtime_error {using std::runtime_error::runtime_error;};

using DigestContext=std::unique_ptr<EVP_MD_CTX,decltype(&EVP_MD_CTX_free)>;

DigestContext new_digest() {
    DigestContext ctx(EVP_MD_CTX_new(),EVP_MD_CTX_free);
    if (!ctx || EVP_DigestInit_ex(ctx.get(),EVP_sha256(),nullptr)!=1)
        throw std::runtime_error("cannot initialize scientific SHA-256");
    return ctx;
}
void digest_add(EVP_MD_CTX* ctx,const void* bytes,size_t count) {
    if (count && EVP_DigestUpdate(ctx,bytes,count)!=1)
        throw std::runtime_error("cannot update scientific SHA-256");
}
void digest_u64(EVP_MD_CTX* ctx,uint64_t value) {
    unsigned char bytes[8]{};
    for (int i=0;i<8;++i) bytes[i]=static_cast<unsigned char>(value>>(i*8));
    digest_add(ctx,bytes,8);
}
void digest_double(EVP_MD_CTX* ctx,double value) {
    static_assert(sizeof(double)==sizeof(uint64_t),"binary64 required");
    uint64_t bits=0;
    std::memcpy(&bits,&value,sizeof(bits));
    digest_u64(ctx,bits);
}
void digest_doubles(EVP_MD_CTX* ctx,const double* values,size_t count) {
    // Preserve the original little-endian binary64 fingerprint encoding.
    const uint16_t endian=1;
    if(*reinterpret_cast<const unsigned char*>(&endian)==1){
        digest_add(ctx,values,count*sizeof(double));
        return;
    }
    for(size_t i=0;i<count;++i)digest_double(ctx,values[i]);
}
void digest_string(EVP_MD_CTX* ctx,const std::string& value) {
    digest_u64(ctx,value.size());
    digest_add(ctx,value.data(),value.size());
}
std::string digest_finish(EVP_MD_CTX* ctx) {
    unsigned char digest[EVP_MAX_MD_SIZE]{};
    unsigned int count=0;
    if (EVP_DigestFinal_ex(ctx,digest,&count)!=1 || count!=32)
        throw std::runtime_error("scientific SHA-256 failed");
    constexpr char hex[]="0123456789abcdef";
    std::string result(64,'0');
    for (size_t i=0;i<32;++i) {
        result[i*2]=hex[digest[i]>>4];
        result[i*2+1]=hex[digest[i]&15];
    }
    return result;
}
bool valid_utf8(const char* text,size_t size) {
    for(size_t i=0;i<size;){
        const auto first=static_cast<unsigned char>(text[i]);
        size_t count=0;
        if(first<0x80){if(first<0x20)return false;++i;continue;}
        if(first>=0xc2&&first<=0xdf)count=2;
        else if(first>=0xe0&&first<=0xef)count=3;
        else if(first>=0xf0&&first<=0xf4)count=4;
        else return false;
        if(i+count>size)return false;
        for(size_t j=1;j<count;++j)
            if((static_cast<unsigned char>(text[i+j])&0xc0)!=0x80)return false;
        const auto second=static_cast<unsigned char>(text[i+1]);
        if((first==0xe0&&second<0xa0)||(first==0xed&&second>=0xa0)||
           (first==0xf0&&second<0x90)||(first==0xf4&&second>=0x90))return false;
        i+=count;
    }
    return true;
}

std::string checked_name(const char* name) {
    if (!name) throw std::runtime_error("scientific array name is null");
    size_t count=0;
    while (count<=255 && name[count]) ++count;
    if (!count || count>255 || !valid_utf8(name,count))
        throw std::runtime_error("scientific array name is not valid UTF-8 or its length is invalid");
    return std::string(name,count);
}

template<class Value>
bool finite_values(const Value* values,vtkIdType count) {
    if(!count)return true;
    const auto finite=[](Value x){return std::isfinite(x);};
    if(count<1048576)return std::all_of(values,values+count,finite);
    // Independent blocks scan owned contiguous arrays without VTK virtual
    // dispatch per value. Use the same thread policy as the VTK filters.
    std::atomic<bool> valid{true};
    vtkSMPTools::For(0,count,262144,[&](vtkIdType begin,vtkIdType end){
        if(valid.load(std::memory_order_relaxed)&&!std::all_of(values+begin,values+end,finite))
            valid.store(false,std::memory_order_relaxed);
    });
    return valid.load(std::memory_order_relaxed);
}
vtkSmartPointer<vtkPoints> copy_points(const gx3de_vec3* source,uint64_t count,EVP_MD_CTX* digest) {
    if(count>uint64_t(std::numeric_limits<vtkIdType>::max()/3))
        throw std::runtime_error("scientific point storage cannot be represented");
    vtkNew<vtkDoubleArray> coordinates;
    coordinates->SetNumberOfComponents(3);
    coordinates->SetNumberOfTuples(static_cast<vtkIdType>(count));
    auto* data=coordinates->GetPointer(0);
    static_assert(sizeof(gx3de_vec3)==3*sizeof(double),"scientific points must be contiguous XYZ");
    std::memcpy(data,source,count*sizeof(gx3de_vec3));
    if(!finite_values(data,static_cast<vtkIdType>(3*count)))
        throw std::runtime_error("scientific coordinates contain a non-finite value");
    digest_doubles(digest,data,static_cast<size_t>(3*count));
    vtkNew<vtkPoints> points;
    points->SetData(coordinates);
    return points.GetPointer();
}

class CellPointIndices {
public:
    const vtkIdType* read(const gx3de_scientific_cell_input& cell,uint64_t point_count) {
        const auto count=static_cast<size_t>(cell.point_count);
        if(count>local.size()){
            large.resize(count);
            seen.clear();
            seen.reserve(count);
            for(size_t i=0;i<count;++i){
                const auto point=cell.point_ids[i];
                if(point>=point_count||!seen.emplace(point).second)invalid();
                large[i]=static_cast<vtkIdType>(point);
            }
            return large.data();
        }
        for(size_t i=0;i<count;++i){
            const auto point=cell.point_ids[i];
            if(point>=point_count)invalid();
            const auto id=static_cast<vtkIdType>(point);
            if(std::find(local.begin(),local.begin()+i,id)!=local.begin()+i)invalid();
            local[i]=id;
        }
        return local.data();
    }
private:
    [[noreturn]] static void invalid() {
        throw std::runtime_error("scientific cell has an invalid or repeated point index");
    }
    std::array<vtkIdType,8> local;
    std::vector<vtkIdType> large;
    std::unordered_set<uint64_t> seen;
};

void digest_cell(EVP_MD_CTX* ctx,const gx3de_scientific_cell_input& cell) {
    digest_u64(ctx,cell.type);
    digest_u64(ctx,cell.point_count);
    const uint16_t endian=1;
    if(*reinterpret_cast<const unsigned char*>(&endian)==1){
        digest_add(ctx,cell.point_ids,static_cast<size_t>(cell.point_count)*sizeof(uint64_t));
        return;
    }
    for(uint64_t i=0;i<cell.point_count;++i)digest_u64(ctx,cell.point_ids[i]);
}

bool finite_array(vtkDataArray* array,vtkIdType tuples,int components) {
    if(tuples>std::numeric_limits<vtkIdType>::max()/components)return false;
    const auto count=tuples*components;
    if(!count)return true;
    if(auto* values=vtkDoubleArray::FastDownCast(array))
        return finite_values(values->GetPointer(0),count);
    if(auto* values=vtkFloatArray::FastDownCast(array))
        return finite_values(values->GetPointer(0),count);
    for(vtkIdType t=0;t<tuples;++t)for(int c=0;c<components;++c)
        if(!std::isfinite(array->GetComponent(t,c)))return false;
    return true;
}
void validate_arrays(vtkFieldData* fields,vtkIdType expected,const char* association,
                     const ScientificSourceBudgets& limits) {
    if (!fields) return;
    if (fields->GetNumberOfArrays()<0 || fields->GetNumberOfArrays()>limits.arrays)
        throw ScientificResourceExceeded("scientific array count exceeds limit");
    std::unordered_set<std::string> names;
    for (int i=0;i<fields->GetNumberOfArrays();++i) {
        vtkDataArray* array=fields->GetArray(i);
        if (!array) continue; // Non-numeric VTK metadata is not a numeric field.
        const char* name=array->GetName();
        if (!name || !*name || std::strlen(name)>255 ||
            !valid_utf8(name,std::strlen(name)) || !names.emplace(name).second)
            throw std::runtime_error(std::string(association)+" numeric array has missing or duplicate name");
        const int components=array->GetNumberOfComponents();
        if (components<1 || components>limits.components || array->GetNumberOfTuples()!=expected)
            throw std::runtime_error(std::string(association)+" numeric array has invalid component or tuple count");
        if(!finite_array(array,expected,components))
            throw std::runtime_error(std::string(association)+" numeric array contains a non-finite value");
    }
}

void validate_dataset(vtkDataSet* data,const ScientificSourceBudgets& limits,bool allow_empty,
                      bool arrays_validated=false) {
    if (!data) throw std::runtime_error("scientific reader produced no dataset");
    const vtkIdType point_count=data->GetNumberOfPoints();
    const vtkIdType cell_count=data->GetNumberOfCells();
    if (point_count<0 || cell_count<0 || uint64_t(point_count)>limits.points || uint64_t(cell_count)>limits.cells)
        throw ScientificResourceExceeded("scientific dataset exceeds point/cell limit");
    if (!allow_empty && !point_count)
        throw std::runtime_error("scientific source has no points");
    if (allow_empty && !point_count && cell_count)
        throw std::runtime_error("scientific empty result contains cells");
    if(auto* image=vtkImageData::SafeDownCast(data)){
        // Image cells are implicit and their connectivity is determined by
        // the extent. Corner checks cover the affine coordinate bounds
        // without materializing and revisiting every image cell.
        const auto* extent=image->GetExtent();
        for(unsigned corner=0;point_count>0&&corner<8;++corner){
            const int index[3]={extent[(corner&1)!=0],extent[2+((corner&2)!=0)],extent[4+((corner&4)!=0)]};
            double point[3]{};
            image->TransformIndexToPhysicalPoint(index,point);
            if(!std::isfinite(point[0])||!std::isfinite(point[1])||!std::isfinite(point[2]))
                throw std::runtime_error("scientific image contains non-finite coordinates");
        }
    }else{
        for (vtkIdType i=0;i<point_count;++i) {
            double point[3]{};
            data->GetPoint(i,point);
            if (!std::isfinite(point[0]) || !std::isfinite(point[1]) || !std::isfinite(point[2]))
                throw std::runtime_error("scientific dataset contains non-finite coordinates");
        }
        uint64_t references=0;
        for (vtkIdType i=0;i<cell_count;++i) {
            vtkCell* cell=data->GetCell(i);
            if (!cell || cell->GetNumberOfPoints()<1)
                throw std::runtime_error("scientific dataset contains an invalid cell");
            const auto used=static_cast<uint64_t>(cell->GetNumberOfPoints());
            if(used>limits.cell_references-references)
                throw ScientificResourceExceeded("scientific dataset exceeds cell-reference limit");
            references+=used;
            for (vtkIdType j=0;j<cell->GetNumberOfPoints();++j) {
                const vtkIdType id=cell->GetPointId(j);
                if (id<0 || id>=point_count)
                    throw std::runtime_error("scientific cell references an invalid point");
            }
        }
    }
    if(arrays_validated)return;
    validate_arrays(data->GetPointData(),point_count,"point",limits);
    validate_arrays(data->GetCellData(),cell_count,"cell",limits);
}

template<class Reader>
vtkSmartPointer<vtkDataSet> read_xml(std::string&& encoded,bool implicit_points,
                                     const ScientificSourceBudgets& limits) {
    vtkNew<Reader> reader;
    // The bytes passed to VTK are the same snapshot used for provenance.
    reader->SetReadFromInputString(true);
    reader->SetInputString(encoded);
    std::string{}.swap(encoded);
    reader->UpdateInformation();
    if constexpr(std::is_base_of_v<vtkXMLUnstructuredDataReader,Reader>)
        reader->SetupUpdateExtent(0,1,0);
    vtkIdType before_points=reader->GetNumberOfPoints();
    vtkIdType before_cells=reader->GetNumberOfCells();
    if(implicit_points){
        auto* info=reader->GetOutputInformation(0);
        if(!info||!info->Has(vtkStreamingDemandDrivenPipeline::WHOLE_EXTENT()))
            throw std::runtime_error("scientific image XML has no whole extent");
        int extent[6]{};
        vtkStreamingDemandDrivenPipeline::GetWholeExtent(info,extent);
        uint64_t point_product=1,cell_product=1;
        for(int axis=0;axis<3;++axis){
            const int64_t dimension=int64_t(extent[2*axis+1])-extent[2*axis]+1;
            if(dimension<1||dimension>INT_MAX||uint64_t(dimension)>limits.points/point_product)
                throw ScientificResourceExceeded("scientific XML metadata exceeds point/cell limits");
            point_product*=uint64_t(dimension);
            cell_product*=uint64_t(std::max<int64_t>(dimension-1,1));
        }
        before_points=vtkIdType(point_product);
        before_cells=vtkIdType(cell_product);
    }
    if(before_points<1 || before_cells<0 || uint64_t(before_points)>limits.points ||
       uint64_t(before_cells)>limits.cells)
        throw ScientificResourceExceeded("scientific XML metadata exceeds point/cell limits");
    const int point_arrays=reader->GetNumberOfPointArrays();
    const int cell_arrays=reader->GetNumberOfCellArrays();
    if(point_arrays<0||cell_arrays<0||point_arrays>limits.arrays||cell_arrays>limits.arrays)
        throw ScientificResourceExceeded("scientific XML metadata exceeds array limits");
    /* VTI coordinates/cells are implicit. Polydata/VTU have at least three
     * coordinate values per point and one connectivity ID per cell. Each field
     * needs at least one byte per tuple. This conservative lower bound can
     * reject a compressed oversized source before VTK decompresses arrays. */
    uint64_t minimum_bytes=0;
    auto add_minimum=[&](uint64_t count,uint64_t bytes_per_tuple){
        if(bytes_per_tuple && count>(limits.decoded_bytes-minimum_bytes)/bytes_per_tuple)
            throw ScientificResourceExceeded("scientific XML exceeds its decoded-data budget");
        minimum_bytes+=count*bytes_per_tuple;
    };
    if(!implicit_points){
        add_minimum(uint64_t(before_points),3);
        add_minimum(uint64_t(before_cells),1);
    }
    add_minimum(uint64_t(before_points),uint64_t(point_arrays));
    add_minimum(uint64_t(before_cells),uint64_t(cell_arrays));
    reader->Update();
    auto* raw=reader->GetOutput();
    if (!raw) throw std::runtime_error("scientific VTK XML reader returned no data");
    if(uint64_t(raw->GetActualMemorySize())>
       limits.decoded_bytes/1024+(limits.decoded_bytes%1024!=0))
        throw ScientificResourceExceeded("scientific XML exceeds its decoded-data budget");
    validate_dataset(raw,limits,false);
    // The reader is never reused. Retain its validated output by reference;
    // VTK array and dataset lifetimes do not depend on the reader's lifetime.
    return vtkSmartPointer<vtkDataSet>(raw);
}

std::string contour_fingerprint(const ScientificData& source,
                                const std::string& scalar,double isovalue) {
    auto ctx=new_digest();
    digest_string(ctx.get(),"GX3DE_VTK_CONTOUR_TRIANGLES_v1");
    digest_string(ctx.get(),vtkVersion::GetVTKVersion());
    digest_string(ctx.get(),source.fingerprint_sha256_hex);
    digest_string(ctx.get(),scalar);
    digest_double(ctx.get(),isovalue);
    return digest_finish(ctx.get());
}

void require_input_size(uint32_t given,size_t expected,const char* kind) {
    if (given<expected) throw std::runtime_error(std::string(kind)+" descriptor is too small");
}

} // namespace

gx3de_result import_scientific_file(const char* path_utf8,ScientificFormat format,
                            uint64_t max_source_bytes,const ScientificSourceBudgets& limits,ScientificData& output) {
    try {
        if (!path_utf8 || !*path_utf8 ||
            (format!=ScientificFormat::Vtp && format!=ScientificFormat::Vtu && format!=ScientificFormat::Vti))
            throw std::runtime_error("invalid scientific import path or format");
        const fs::path path=fs::u8path(path_utf8);
        const char* expected=format==ScientificFormat::Vtp?".vtp":format==ScientificFormat::Vtu?".vtu":".vti";
        if (path.extension()!=expected)
            throw std::runtime_error("scientific source extension does not match requested format");
        std::error_code ec;
        if(!fs::is_regular_file(path,ec)||ec)return GX3DE_NOT_FOUND;
        const uint64_t bytes=fs::file_size(path,ec);
        const auto limit=max_source_bytes?std::min(max_source_bytes,limits.encoded_bytes):limits.encoded_bytes;
        if(ec||!bytes||bytes>limit)return GX3DE_RANGE;
        if(bytes>std::string{}.max_size()||bytes>uint64_t(std::numeric_limits<std::streamsize>::max()))
            return GX3DE_RANGE;
        const auto modified=fs::last_write_time(path);
        auto source_changed=[&]{return fs::file_size(path)!=bytes||fs::last_write_time(path)!=modified;};
        std::string encoded(static_cast<size_t>(bytes),'\0');
        {
            std::ifstream input(path,std::ios::binary);
            if(!input.read(encoded.data(),static_cast<std::streamsize>(bytes))||
               input.peek()!=std::char_traits<char>::eof()||input.bad()||source_changed())
                throw std::runtime_error("scientific source changed during acquisition or could not be read");
        }
        auto hash=new_digest();
        digest_add(hash.get(),encoded.data(),encoded.size());
        const auto fingerprint=digest_finish(hash.get());
        vtkSmartPointer<vtkDataSet> data;
        if(format==ScientificFormat::Vtp)data=read_xml<vtkXMLPolyDataReader>(std::move(encoded),false,limits);
        else if(format==ScientificFormat::Vtu)data=read_xml<vtkXMLUnstructuredGridReader>(std::move(encoded),false,limits);
        else data=read_xml<vtkXMLImageDataReader>(std::move(encoded),true,limits);
        if(source_changed())throw std::runtime_error("scientific source changed during import");
        ScientificData result;
        result.dataset=std::move(data);
        result.format=format;
        result.source_sha256_hex=fingerprint;
        result.fingerprint_sha256_hex=fingerprint;
        output=std::move(result);
        return GX3DE_OK;
    } catch (const std::bad_alloc&) {
        return GX3DE_OUT_OF_MEMORY;
    } catch (const ScientificResourceExceeded&) {
        return GX3DE_RANGE;
    } catch (const std::exception&) {
        return GX3DE_DEGENERATE;
    }
}

bool create_scientific_polydata(const gx3de_scientific_polydata_spec& spec,
    const ScientificSourceBudgets& limits,
                               ScientificData& output,std::string& error) {
    try {
        require_input_size(spec.struct_size,sizeof(spec),"scientific polydata");
        if (!spec.point_count || spec.point_count>limits.points || spec.cell_count>limits.cells ||
            spec.array_count>limits.arrays || !spec.points ||
            (spec.cell_count && !spec.cells) || (spec.array_count && !spec.arrays))
            throw std::runtime_error("scientific polydata count or pointer is invalid");
        if(spec.point_count>limits.decoded_bytes/(3*sizeof(double)))
            throw std::runtime_error("scientific polydata exceeds its input-data budget");
        uint64_t planned_bytes=spec.point_count*3*sizeof(double);
        const auto classify=[](const gx3de_scientific_cell_input& cell) {
            switch(cell.type){
            case GX3DE_SCI_CELL_VERTEX: if(cell.point_count==1)return 0; break;
            case GX3DE_SCI_CELL_LINE: if(cell.point_count==2)return 1; break;
            case GX3DE_SCI_CELL_POLYLINE: if(cell.point_count>=2)return 1; break;
            case GX3DE_SCI_CELL_TRIANGLE: if(cell.point_count==3)return 2; break;
            case GX3DE_SCI_CELL_POLYGON: if(cell.point_count>=3)return 2; break;
            }
            throw std::runtime_error("scientific cell type or point count is invalid");
        };
        std::array<uint64_t,3> counts{},connectivity{};
        uint64_t references=0;
        for(uint64_t i=0;i<spec.cell_count;++i){
            const auto& cell=spec.cells[i];
            require_input_size(cell.struct_size,sizeof(cell),"scientific cell");
            const auto group=classify(cell);
            const auto count=cell.point_count;
            if(!cell.point_ids||count>limits.cell_references-references)
                throw std::runtime_error("scientific cell has invalid connectivity");
            if(count>(limits.decoded_bytes-planned_bytes)/sizeof(uint64_t))
                throw std::runtime_error("scientific polydata exceeds its input-data budget");
            ++counts[group];connectivity[group]+=count;references+=count;
            planned_bytes+=count*sizeof(uint64_t);
        }
        bool cell_fields=false;
        for(uint64_t i=0;i<spec.array_count;++i){
            const auto& array=spec.arrays[i];
            require_input_size(array.struct_size,sizeof(array),"scientific array");
            if(array.components<1||array.components>static_cast<uint32_t>(limits.components)||
               array.tuple_count>(limits.decoded_bytes-planned_bytes)/(sizeof(double)*array.components)||
               array.tuple_count>uint64_t(std::numeric_limits<vtkIdType>::max())/array.components)
                throw std::runtime_error("scientific polydata exceeds its input-data budget");
            planned_bytes+=array.tuple_count*array.components*sizeof(double);
            cell_fields=cell_fields||array.association==GX3DE_SCI_ASSOC_CELL;
        }
        auto digest=new_digest();
        digest_string(digest.get(),"GX3DE_SCIPOLY_v1");
        digest_u64(digest.get(),spec.point_count);
        auto points=copy_points(spec.points,spec.point_count,digest.get());
        vtkNew<vtkCellArray> verts,lines,polys;
        vtkCellArray* groups[]={verts,lines,polys};
        for(size_t i=0;i<counts.size();++i)
            if(counts[i]&&!groups[i]->AllocateExact(static_cast<vtkIdType>(counts[i]),
                static_cast<vtkIdType>(connectivity[i])))
                throw std::bad_alloc();
        const bool reorder=cell_fields&&((counts[0]!=0)+(counts[1]!=0)+(counts[2]!=0)>1);
        std::vector<uint64_t> vtk_cell_order;
        if(reorder)vtk_cell_order.resize(static_cast<size_t>(spec.cell_count));
        std::array<uint64_t,3> next{0,counts[0],counts[0]+counts[1]};
        digest_u64(digest.get(),spec.cell_count);
        CellPointIndices indices;
        for(uint64_t i=0;i<spec.cell_count;++i){
            const auto& cell=spec.cells[i];
            const auto group=classify(cell);
            groups[group]->InsertNextCell(static_cast<vtkIdType>(cell.point_count),indices.read(cell,spec.point_count));
            if(reorder)vtk_cell_order[next[group]++]=i;
            digest_cell(digest.get(),cell);
        }
        vtkNew<vtkPolyData> poly;
        poly->SetPoints(points);
        poly->SetVerts(verts);
        poly->SetLines(lines);
        poly->SetPolys(polys);
        std::unordered_set<std::string> point_names,cell_names;
        digest_u64(digest.get(),spec.array_count);
        for (uint64_t a=0;a<spec.array_count;++a) {
            const auto& source=spec.arrays[a];
            require_input_size(source.struct_size,sizeof(source),"scientific array");
            const std::string name=checked_name(source.name_utf8);
            const bool point=source.association==GX3DE_SCI_ASSOC_POINT;
            if ((!point && source.association!=GX3DE_SCI_ASSOC_CELL) ||
                source.components<1 || source.components>static_cast<uint32_t>(limits.components) ||
                source.tuple_count!=(point?spec.point_count:spec.cell_count) ||
                (source.tuple_count && !source.values) ||
                !(point?point_names:cell_names).emplace(name).second)
                throw std::runtime_error("scientific array association, component or tuple definition is invalid");
            const uint64_t input_values=source.tuple_count*source.components;
            digest_string(digest.get(),name);
            digest_u64(digest.get(),source.association);
            digest_u64(digest.get(),source.components);
            digest_u64(digest.get(),source.tuple_count);
            vtkNew<vtkDoubleArray> values;
            values->SetName(name.c_str());
            values->SetNumberOfComponents(int(source.components));
            values->SetNumberOfTuples(vtkIdType(source.tuple_count));
            if(!finite_values(source.values,static_cast<vtkIdType>(input_values)))
                throw std::runtime_error("scientific array contains a non-finite value");
            if(input_values){
                auto* destination=values->GetPointer(0);
                if(point||!reorder)std::copy_n(source.values,input_values,destination);
                else for(uint64_t tuple=0;tuple<source.tuple_count;++tuple)
                    std::copy_n(source.values+vtk_cell_order[tuple]*source.components,
                                source.components,destination+tuple*source.components);
                values->Modified();
            }
            digest_doubles(digest.get(),source.values,static_cast<size_t>(input_values));
            if (point) poly->GetPointData()->AddArray(values);
            else poly->GetCellData()->AddArray(values);
        }
        if(uint64_t(poly->GetNumberOfPoints())!=spec.point_count||
           uint64_t(poly->GetNumberOfCells())!=spec.cell_count)
            throw std::runtime_error("scientific polydata storage is incomplete");
        ScientificData result;
        result.dataset=poly;
        result.format=ScientificFormat::InMemoryPolydata;
        result.fingerprint_sha256_hex=digest_finish(digest.get());
        output=std::move(result);
        error.clear();
        return true;
    } catch (const std::bad_alloc&) {
        error="out of memory while creating scientific polydata";
    } catch (const std::exception& e) {
        error=e.what();
    }
    return false;
}

bool create_scientific_image(const gx3de_scientific_image_spec& spec,
    const ScientificSourceBudgets& limits,
                             ScientificData& output,std::string& error) {
    try {
        require_input_size(spec.struct_size,sizeof(spec),"scientific image");
        if (spec.array_count>limits.arrays || (spec.array_count && !spec.arrays))
            throw std::runtime_error("scientific image array count or pointer is invalid");
        uint64_t point_count=1;
        for (int axis=0;axis<3;++axis) {
            const int64_t dimension=int64_t(spec.extent[axis*2+1])-spec.extent[axis*2]+1;
            if (dimension<1 || dimension>INT_MAX || uint64_t(dimension)>limits.points/point_count)
                throw std::runtime_error("scientific image extent exceeds point budget");
            point_count*=uint64_t(dimension);
        }
        for (double value:{spec.origin.x,spec.origin.y,spec.origin.z,
                           spec.spacing.x,spec.spacing.y,spec.spacing.z})
            if (!std::isfinite(value))
                throw std::runtime_error("scientific image origin or spacing is non-finite");
        if (!spec.spacing.x || !spec.spacing.y || !spec.spacing.z)
            throw std::runtime_error("scientific image spacing must be nonzero");
        for (double value:spec.direction) if (!std::isfinite(value))
            throw std::runtime_error("scientific image direction is non-finite");
        const double* d=spec.direction;
        const double determinant=d[0]*(d[4]*d[8]-d[5]*d[7])-
                                 d[1]*(d[3]*d[8]-d[5]*d[6])+
                                 d[2]*(d[3]*d[7]-d[4]*d[6]);
        if (!std::isfinite(determinant) || std::abs(determinant)<=1e-12)
            throw std::runtime_error("scientific image direction is singular");
        vtkNew<vtkImageData> grid;
        grid->SetExtent(spec.extent[0],spec.extent[1],spec.extent[2],
                        spec.extent[3],spec.extent[4],spec.extent[5]);
        grid->SetOrigin(spec.origin.x,spec.origin.y,spec.origin.z);
        grid->SetSpacing(spec.spacing.x,spec.spacing.y,spec.spacing.z);
        vtkNew<vtkMatrix3x3> direction;
        for (int row=0;row<3;++row) for (int col=0;col<3;++col)
            direction->SetElement(row,col,d[row*3+col]);
        grid->SetDirectionMatrix(direction);
        const uint64_t cell_count=uint64_t(grid->GetNumberOfCells());
        if (cell_count>limits.cells || uint64_t(grid->GetNumberOfPoints())!=point_count)
            throw std::runtime_error("scientific image geometry exceeds limits");
        const auto byte_limit=spec.max_data_bytes?std::min(spec.max_data_bytes,limits.decoded_bytes):limits.decoded_bytes;
        // Image cells and coordinates are implicit; only decoded fields
        // consume this input-byte budget.
        uint64_t bytes=0;
        std::unordered_set<std::string> point_names,cell_names;
        auto ctx=new_digest();
        digest_string(ctx.get(),"GX3DE_SCIIMAGE_v1");
        for (int value:spec.extent) digest_u64(ctx.get(),uint32_t(value));
        for (double value:{spec.origin.x,spec.origin.y,spec.origin.z,
                           spec.spacing.x,spec.spacing.y,spec.spacing.z})digest_double(ctx.get(),value);
        for (double value:spec.direction)digest_double(ctx.get(),value);
        digest_u64(ctx.get(),spec.array_count);
        for (uint64_t a=0;a<spec.array_count;++a) {
            const auto& source=spec.arrays[a];
            require_input_size(source.struct_size,sizeof(source),"scientific array");
            const bool point=source.association==GX3DE_SCI_ASSOC_POINT;
            if (!point && source.association!=GX3DE_SCI_ASSOC_CELL)
                throw std::runtime_error("scientific image array association is invalid");
            const std::string name=checked_name(source.name_utf8);
            const uint64_t tuples=point?point_count:cell_count;
            if (source.components<1 || source.components>static_cast<uint32_t>(limits.components) ||
                source.tuple_count!=tuples || (tuples && !source.values) ||
                !(point?point_names:cell_names).emplace(name).second)
                throw std::runtime_error("scientific image array definition is invalid");
            if(tuples>(byte_limit-bytes)/(sizeof(double)*source.components))
                throw std::runtime_error("scientific image exceeds data-byte budget");
            const uint64_t values=tuples*source.components;
            if(values>uint64_t(std::numeric_limits<vtkIdType>::max()))
                throw std::runtime_error("scientific VTK array size cannot be represented");
            bytes+=values*sizeof(double);
            digest_string(ctx.get(),name);
            digest_u64(ctx.get(),source.association);
            digest_u64(ctx.get(),source.components);
            digest_u64(ctx.get(),tuples);
            vtkNew<vtkDoubleArray> array;
            array->SetName(name.c_str());
            array->SetNumberOfComponents(int(source.components));
            array->SetNumberOfTuples(vtkIdType(tuples));
            if(!finite_values(source.values,static_cast<vtkIdType>(values)))
                throw std::runtime_error("scientific image array contains a non-finite value");
            if(values){
                auto* destination=array->GetPointer(0);
                std::copy_n(source.values,values,destination);
                digest_doubles(ctx.get(),destination,static_cast<size_t>(values));
                array->Modified();
            }
            if (point)grid->GetPointData()->AddArray(array);
            else grid->GetCellData()->AddArray(array);
        }
        validate_dataset(grid,limits,false,true);
        ScientificData result;
        result.dataset=grid;
        result.format=ScientificFormat::InMemoryImage;
        result.fingerprint_sha256_hex=digest_finish(ctx.get());
        output=std::move(result);
        error.clear();
        return true;
    } catch (const std::bad_alloc&) {
        error="out of memory while creating scientific image";
    } catch (const std::exception& e) {
        error=e.what();
    }
    return false;
}

bool create_scientific_unstructured(const gx3de_scientific_unstructured_spec& spec,
    const ScientificSourceBudgets& limits,
                                    ScientificData& output,std::string& error) {
    try {
        require_input_size(spec.struct_size,sizeof(spec),"scientific unstructured grid");
        if (!spec.point_count || spec.point_count>limits.points ||
            spec.cell_count>limits.cells || spec.array_count>limits.arrays || !spec.points ||
            (spec.cell_count && !spec.cells) || (spec.array_count && !spec.arrays))
            throw std::runtime_error("scientific unstructured count or pointer is invalid");
        const auto byte_limit=spec.max_data_bytes?std::min(spec.max_data_bytes,limits.decoded_bytes):limits.decoded_bytes;
        if(spec.point_count>byte_limit/(3*sizeof(double)))
            throw std::runtime_error("scientific unstructured grid exceeds data-byte budget");
        uint64_t bytes=spec.point_count*3*sizeof(double);
        auto ctx=new_digest();
        digest_string(ctx.get(),"GX3DE_SCIUNSTRUCT_v1");
        digest_u64(ctx.get(),spec.point_count);
        auto points=copy_points(spec.points,spec.point_count,ctx.get());
        vtkNew<vtkUnstructuredGrid> grid;
        grid->SetPoints(points);
        digest_u64(ctx.get(),spec.cell_count);
        uint64_t references=0;
        CellPointIndices indices;
        for(uint64_t i=0;i<spec.cell_count;++i){
            const auto& cell=spec.cells[i];
            require_input_size(cell.struct_size,sizeof(cell),"scientific cell");
            const uint64_t n=cell.point_count;
            int vtk_type=0;
            switch (cell.type) {
            case GX3DE_SCI_CELL_VERTEX:if(n==1)vtk_type=VTK_VERTEX;break;
            case GX3DE_SCI_CELL_LINE:if(n==2)vtk_type=VTK_LINE;break;
            case GX3DE_SCI_CELL_POLYLINE:if(n>=2)vtk_type=VTK_POLY_LINE;break;
            case GX3DE_SCI_CELL_TRIANGLE:if(n==3)vtk_type=VTK_TRIANGLE;break;
            case GX3DE_SCI_CELL_POLYGON:if(n>=3)vtk_type=VTK_POLYGON;break;
            case GX3DE_SCI_CELL_TETRA:if(n==4)vtk_type=VTK_TETRA;break;
            case GX3DE_SCI_CELL_HEXAHEDRON:if(n==8)vtk_type=VTK_HEXAHEDRON;break;
            default:break;
            }
            if (!vtk_type || !cell.point_ids || n>limits.cell_references-references ||
                n>(byte_limit-bytes)/sizeof(uint64_t))
                throw std::runtime_error("scientific unstructured cell is invalid or over budget");
            references+=n;bytes+=n*sizeof(uint64_t);
            const auto* ids=indices.read(cell,spec.point_count);
            grid->InsertNextCell(vtk_type,static_cast<vtkIdType>(n),ids);
            digest_cell(ctx.get(),cell);
        }
        std::unordered_set<std::string> point_names,cell_names;
        digest_u64(ctx.get(),spec.array_count);
        for (uint64_t a=0;a<spec.array_count;++a) {
            const auto& source=spec.arrays[a];
            require_input_size(source.struct_size,sizeof(source),"scientific array");
            const bool point=source.association==GX3DE_SCI_ASSOC_POINT;
            if (!point && source.association!=GX3DE_SCI_ASSOC_CELL)
                throw std::runtime_error("scientific unstructured array association is invalid");
            const std::string name=checked_name(source.name_utf8);
            const uint64_t tuples=point?spec.point_count:spec.cell_count;
            if (source.components<1 || source.components>static_cast<uint32_t>(limits.components) ||
                source.tuple_count!=tuples || (tuples && !source.values) ||
                !(point?point_names:cell_names).emplace(name).second)
                throw std::runtime_error("scientific unstructured array definition is invalid");
            if(tuples>(byte_limit-bytes)/(sizeof(double)*source.components))
                throw std::runtime_error("scientific unstructured grid exceeds data-byte budget");
            const uint64_t values=tuples*source.components;
            if(values>uint64_t(std::numeric_limits<vtkIdType>::max()))
                throw std::runtime_error("scientific VTK array size cannot be represented");
            bytes+=values*sizeof(double);
            digest_string(ctx.get(),name);
            digest_u64(ctx.get(),source.association);
            digest_u64(ctx.get(),source.components);
            digest_u64(ctx.get(),tuples);
            vtkNew<vtkDoubleArray> array;
            array->SetName(name.c_str());
            array->SetNumberOfComponents(int(source.components));
            array->SetNumberOfTuples(vtkIdType(tuples));
            if(!finite_values(source.values,static_cast<vtkIdType>(values)))
                throw std::runtime_error("scientific unstructured array contains non-finite value");
            if(values){
                auto* destination=array->GetPointer(0);
                std::copy_n(source.values,values,destination);
                digest_doubles(ctx.get(),destination,static_cast<size_t>(values));
                array->Modified();
            }
            if (point)grid->GetPointData()->AddArray(array);
            else grid->GetCellData()->AddArray(array);
        }
        if(uint64_t(grid->GetNumberOfPoints())!=spec.point_count||
           uint64_t(grid->GetNumberOfCells())!=spec.cell_count)
            throw std::runtime_error("scientific unstructured storage is incomplete");
        ScientificData result;
        result.dataset=grid;
        result.format=ScientificFormat::InMemoryUnstructured;
        result.fingerprint_sha256_hex=digest_finish(ctx.get());
        output=std::move(result);
        error.clear();
        return true;
    } catch (const std::bad_alloc&) {
        error="out of memory while creating scientific unstructured grid";
    } catch (const std::exception& e) {
        error=e.what();
    }
    return false;
}

bool contour_isovalues(const ScientificData& source,const ScientificSourceBudgets& limits,
                       const std::string& scalar_name,
                       const std::vector<double>& isovalues,
                       std::vector<ScientificData>& outputs,std::string& error) {
    try {
        auto* grid=(source.format==ScientificFormat::Vti || source.format==ScientificFormat::InMemoryImage)?
            vtkImageData::SafeDownCast(source.dataset.GetPointer()):nullptr;
        if (!grid) throw std::runtime_error("isosurface source must be a VTI scalar grid");
        int dims[3]{};
        grid->GetDimensions(dims);
        if (dims[0]<2 || dims[1]<2 || dims[2]<2)
            throw std::runtime_error("isosurface source must be a 3D structured grid");
        if (scalar_name.empty() || scalar_name.size()>255)
            throw std::runtime_error("isosurface scalar array name is invalid");
        auto* scalars=scientific_array(source,GX3DE_SCI_ASSOC_POINT,scalar_name);
        if (!scalars || scalars->GetNumberOfComponents()!=1 ||
            scalars->GetNumberOfTuples()!=grid->GetNumberOfPoints())
            throw std::runtime_error("requested point scalar array is missing or not scalar");
        if (isovalues.empty() || isovalues.size()>32)
            throw std::runtime_error("isosurface requires 1..32 explicit values");
        std::vector<ScientificData> result;
        result.reserve(isovalues.size());
        for (double value:isovalues) {
            if (!std::isfinite(value))
                throw std::runtime_error("isosurface values must be finite");
            vtkNew<vtkContourFilter> contour;
            contour->SetInputData(grid);
            contour->SetInputArrayToProcess(0,0,0,
                vtkDataObject::FIELD_ASSOCIATION_POINTS,scalar_name.c_str());
            contour->SetValue(0,value);
            contour->ComputeNormalsOff();
            contour->Update();
            vtkNew<vtkTriangleFilter> triangulate;
            triangulate->SetInputConnection(contour->GetOutputPort());
            triangulate->PassVertsOff();
            triangulate->PassLinesOff();
            triangulate->Update();
            vtkNew<vtkPolyData> surface;
            surface->DeepCopy(triangulate->GetOutput());
            // A level touching only a point or line has no surface cells.
            // Return a canonical empty triangle surface in that case.
            if (!surface->GetNumberOfCells()) surface->Initialize();
            validate_dataset(surface,limits,true);
            for (vtkIdType c=0;c<surface->GetNumberOfCells();++c) {
                auto* cell=surface->GetCell(c);
                if (!cell || cell->GetCellType()!=VTK_TRIANGLE || cell->GetNumberOfPoints()!=3)
                    throw std::runtime_error("isosurface output contains a non-triangle cell");
                double a[3]{},b[3]{},d[3]{};
                surface->GetPoint(cell->GetPointId(0),a);
                surface->GetPoint(cell->GetPointId(1),b);
                surface->GetPoint(cell->GetPointId(2),d);
                const double ux=b[0]-a[0],uy=b[1]-a[1],uz=b[2]-a[2];
                const double vx=d[0]-a[0],vy=d[1]-a[1],vz=d[2]-a[2];
                const double cx=uy*vz-uz*vy,cy=uz*vx-ux*vz,cz=ux*vy-uy*vx;
                if (!(std::hypot(std::hypot(cx,cy),cz)>0))
                    throw std::runtime_error("isosurface output contains a degenerate triangle");
            }
            ScientificData derived;
            derived.dataset=surface;
            derived.format=ScientificFormat::DerivedIsosurface;
            derived.source_sha256_hex=source.source_sha256_hex;
            derived.fingerprint_sha256_hex=contour_fingerprint(source,scalar_name,value);
            derived.selected_scalar=scalar_name;
            derived.isovalue=value;
            derived.derived=true;
            result.push_back(std::move(derived));
        }
        outputs=std::move(result);
        error.clear();
        return true;
    } catch (const std::bad_alloc&) {
        error="out of memory during isosurface extraction";
    } catch (const std::exception& e) {
        error=e.what();
    }
    return false;
}

std::string scientific_contour_fingerprint(const ScientificData& source,
                                            const std::string& scalar,double value) {
    return contour_fingerprint(source,scalar,value);
}

bool scientific_surface_to_xml(const ScientificData& surface,std::string& xml,std::string& error,uint64_t max_bytes) {
    try {
        auto* poly=vtkPolyData::SafeDownCast(surface.dataset.GetPointer());
        if(!poly || surface.format!=ScientificFormat::DerivedIsosurface ||
           !poly->GetNumberOfCells())
            throw std::runtime_error("scientific cache requires a nonempty derived polydata surface");
        vtkNew<vtkXMLPolyDataWriter> writer;
        writer->SetInputData(poly);
        writer->SetDataModeToBinary();
        writer->WriteToOutputStringOn();
        if(!writer->Write())throw std::runtime_error("scientific surface XML write failed");
        std::string serialized=writer->GetOutputString();
        if(serialized.empty()||(max_bytes&&serialized.size()>max_bytes))
            throw std::runtime_error("scientific surface XML is empty or exceeds the selected cache limit");
        xml=std::move(serialized);
        error.clear();return true;
    }catch(const std::bad_alloc&){error="out of memory serializing scientific surface";}
     catch(const std::exception& e){error=e.what();}
    return false;
}

bool scientific_surface_from_xml(const std::string& xml,const ScientificData& source,
    const std::string& scalar,double value,const ScientificSourceBudgets& limits,
    ScientificData& surface,std::string& error) {
    try {
        if(xml.empty()||!std::isfinite(value))
            throw std::runtime_error("scientific cached surface XML is invalid");
        vtkNew<vtkXMLPolyDataReader> reader;
        reader->ReadFromInputStringOn();
        reader->SetInputString(xml);
        reader->Update();
        auto* raw=reader->GetOutput();
        if(!raw||!raw->GetNumberOfCells())
            throw std::runtime_error("scientific cached surface is empty");
        vtkNew<vtkPolyData> poly;
        poly->DeepCopy(raw);
        validate_dataset(poly,limits,false);
        for(vtkIdType i=0;i<poly->GetNumberOfCells();++i){
            auto* cell=poly->GetCell(i);
            if(!cell||cell->GetCellType()!=VTK_TRIANGLE||cell->GetNumberOfPoints()!=3)
                throw std::runtime_error("scientific cached surface contains a non-triangle cell");
        }
        ScientificData result;
        result.dataset=poly;
        result.format=ScientificFormat::DerivedIsosurface;
        result.source_sha256_hex=source.source_sha256_hex;
        result.fingerprint_sha256_hex=contour_fingerprint(source,scalar,value);
        result.selected_scalar=scalar;
        result.isovalue=value;
        result.derived=true;
        surface=std::move(result);
        error.clear();return true;
    }catch(const std::bad_alloc&){error="out of memory reading scientific cached surface";}
     catch(const std::exception& e){error=e.what();}
    return false;
}

vtkDataArray* scientific_array(const ScientificData& data,uint32_t association,
                               const std::string& name) {
    if (!data.dataset || name.empty()) return nullptr;
    vtkFieldData* fields=nullptr;
    if (association==GX3DE_SCI_ASSOC_POINT) fields=data.dataset->GetPointData();
    else if (association==GX3DE_SCI_ASSOC_CELL) fields=data.dataset->GetCellData();
    return fields?fields->GetArray(name.c_str()):nullptr;
}

vtkDataArray* scientific_array_at(const ScientificData& data,uint32_t association,
                                  uint64_t index) {
    if (!data.dataset) return nullptr;
    vtkFieldData* fields=nullptr;
    if (association==GX3DE_SCI_ASSOC_POINT) fields=data.dataset->GetPointData();
    else if (association==GX3DE_SCI_ASSOC_CELL) fields=data.dataset->GetCellData();
    if (!fields) return nullptr;
    uint64_t ordinal=0;
    for (int i=0;i<fields->GetNumberOfArrays();++i) {
        vtkDataArray* array=fields->GetArray(i);
        if (!array) continue;
        if (ordinal++==index) return array;
    }
    return nullptr;
}

} // namespace gx3de_backend
