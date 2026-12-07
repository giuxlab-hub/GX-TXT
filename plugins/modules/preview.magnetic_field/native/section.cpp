// SPDX-License-Identifier: GPL-3.0-only
#include <tcl.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <fstream>
#include <iomanip>
#include <limits>
#include <locale>
#include <numeric>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>

namespace {
using Vec = std::array<double, 3>;
Vec operator+(Vec a, Vec b) { return {a[0]+b[0], a[1]+b[1], a[2]+b[2]}; }
Vec operator-(Vec a, Vec b) { return {a[0]-b[0], a[1]-b[1], a[2]-b[2]}; }
Vec operator*(Vec a, double s) { return {a[0]*s, a[1]*s, a[2]*s}; }
double dot(Vec a, Vec b) { return std::inner_product(a.begin(), a.end(), b.begin(), 0.0); }
Vec cross(Vec a, Vec b) { return {a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]}; }
double norm(Vec a) { return std::hypot(a[0], a[1], a[2]); }

struct List {
    int size = 0;
    Tcl_Obj** elements = nullptr;
    List(Tcl_Interp* ip, Tcl_Obj* value) {
        if (Tcl_ListObjGetElements(ip, value, &size, &elements) != TCL_OK)
            throw std::runtime_error("Expected a list in the magnetic field data.");
    }
    Tcl_Obj* operator[](int i) const { return elements[i]; }
};

double number(Tcl_Interp* ip, Tcl_Obj* value) {
    double n;
    if (Tcl_GetDoubleFromObj(ip, value, &n) != TCL_OK || !std::isfinite(n))
        throw std::runtime_error("The plane and magnetic field require finite real values.");
    return n;
}

Vec vector(Tcl_Interp* ip, Tcl_Obj* value) {
    List a(ip, value);
    if (a.size != 3) throw std::runtime_error("Enter three rotation axis components.");
    return {number(ip,a[0]), number(ip,a[1]), number(ip,a[2])};
}

long long integer(Tcl_Interp* ip, Tcl_Obj* value) {
    Tcl_WideInt n;
    if (Tcl_GetWideIntFromObj(ip, value, &n) != TCL_OK || n < 0)
        throw std::runtime_error("Expected a nonnegative mesh identifier.");
    return n;
}

struct Plane {
    Vec origin, u, v, normal;
};

Plane plane(Tcl_Interp* ip, Tcl_Obj* axisInput, Tcl_Obj* angleInput, Tcl_Obj* offsetInput, Vec reference) {
    Vec axis = vector(ip, axisInput);
    double scale = std::max({std::abs(axis[0]), std::abs(axis[1]), std::abs(axis[2])});
    if (scale == 0) throw std::runtime_error("The rotation axis must have a nonzero component.");
    for (double& component : axis) component /= scale;
    axis = axis * (1/norm(axis));
    const double radians = std::remainder(number(ip,angleInput),360.0)*std::acos(-1.0)/180.0;
    // Rotate the reference XY basis as a pair so U and V also rotate about Z.
    auto rotate = [&](Vec v) {
        return v*std::cos(radians) + cross(axis,v)*std::sin(radians) + axis*(dot(axis,v)*(1-std::cos(radians)));
    };
    Vec u=rotate({1,0,0}), v=rotate({0,1,0}), normal=cross(u,v);
    return {reference + normal*number(ip,offsetInput),u,v,normal};
}

Tcl_Obj* real(double n) { return Tcl_NewDoubleObj(n); }
Tcl_Obj* idx(long long n) { return Tcl_NewWideIntObj(n); }
Tcl_Obj* row(std::initializer_list<Tcl_Obj*> o) { return Tcl_NewListObj(o.size(), o.begin()); }
void append(Tcl_Obj* rows, Tcl_Obj* tuple) { Tcl_ListObjAppendElement(nullptr, rows, tuple); }
void put(Tcl_Obj* dict, const char* key, Tcl_Obj* value) {
    Tcl_DictObjPut(nullptr,dict,Tcl_NewStringObj(key,-1),value);
}
void kind(Tcl_Obj* dict, const char* value) { put(dict,"kind",Tcl_NewStringObj(value,-1)); }

Tcl_Obj* meshSection(Tcl_Interp* ip, const Plane& p, Tcl_Obj* nodesInput, Tcl_Obj* cellsInput) {
    List nodes(ip,nodesInput), cells(ip,cellsInput);
    std::unordered_map<long long,Vec> positions;
    double scale=std::max(norm(p.origin),std::numeric_limits<double>::min());
    for (int i=0;i<nodes.size;++i) {
        List n(ip,nodes[i]);
        if (n.size!=3) throw std::runtime_error("Expected an XY node with its identifier.");
        Vec point={number(ip,n[1]),number(ip,n[2]),0};
        if (!positions.emplace(integer(ip,n[0]),point).second) throw std::runtime_error("Duplicate FEM node.");
        scale=std::max(scale,norm(point));
    }
    const double tolerance=128*std::numeric_limits<double>::epsilon()*scale;
    const bool parallel=std::hypot(p.normal[0],p.normal[1])<=128*std::numeric_limits<double>::epsilon();
    auto result=Tcl_NewDictObj();
    if (parallel) {
        if (std::abs(p.origin[2])>tolerance) { kind(result,"empty"); return result; }
        auto projected=Tcl_NewListObj(0,nullptr);
        for (int i=0;i<nodes.size;++i) {
            List n(ip,nodes[i]);
            Vec v=positions.at(integer(ip,n[0]))-p.origin;
            append(projected,row({n[0],real(dot(v,p.u)),real(dot(v,p.v))}));
        }
        kind(result,"surface"); put(result,"nodes",projected); put(result,"cells",cellsInput);
        return result;
    }
    // Each intersected triangle contributes one exact interval. Adjacent
    // cells on the cut retain their own values, including along shared edges.
    Vec direction=cross({0,0,1},p.normal);
    direction=direction*(1/norm(direction));
    if (dot(direction,p.u)<-1e-14 || (std::abs(dot(direction,p.u))<=1e-14 && dot(direction,p.v)<0))
        direction=direction*(-1);
    auto segments=Tcl_NewListObj(0,nullptr);
    for (int i=0;i<cells.size;++i) {
        List cell(ip,cells[i]);
        if (cell.size!=6) throw std::runtime_error("Expected triangular FEM connectivity and a cell value.");
        std::array<Vec,3> points;
        std::array<double,3> distances;
        for (int j=0;j<3;++j) {
            points[j]=positions.at(integer(ip,cell[j+1]));
            distances[j]=dot(points[j]-p.origin,p.normal);
            if (std::abs(distances[j])<=tolerance) distances[j]=0;
        }
        double lo=INFINITY,hi=-INFINITY;
        auto collect=[&](Vec x) { double t=dot(x-p.origin,direction); lo=std::min(lo,t);hi=std::max(hi,t); };
        for (int j=0;j<3;++j) {
            int k=(j+1)%3;
            if (distances[j]==0) collect(points[j]);
            if ((distances[j]<0 && distances[k]>0) || (distances[j]>0 && distances[k]<0))
                collect(points[j]+(points[k]-points[j])*(distances[j]/(distances[j]-distances[k])));
        }
        if (hi>lo+tolerance) append(segments,row({real(lo),real(hi),real(number(ip,cell[4])),cell[5]}));
    }
    List actual(ip,segments);
    kind(result,actual.size?"profile":"empty");put(result,"segments",segments);
    return result;
}

struct Grid {
    std::array<std::vector<double>,3> axis;
    std::array<size_t,3> stride;
    std::vector<std::vector<double>> values;
    Grid(Tcl_Interp* ip, Tcl_Obj* axes, Tcl_Obj* components, Tcl_Obj* storageOrder) {
        List coords(ip,axes), fields(ip,components), names(ip,storageOrder);
        if (coords.size!=3 || names.size!=3 || (fields.size!=1 && fields.size!=3))
            throw std::runtime_error("Expected Cartesian X, Y, Z axes and one scalar or three vector components.");
        int count=1;
        const std::string xyz="xyz";
        for (int i=2;i>=0;--i) {
            const auto d=xyz.find(Tcl_GetString(names[i]));
            if (d>=3 || std::string(Tcl_GetString(names[i])).size()!=1 || !axis[d].empty())
                throw std::runtime_error("The grid storage order must contain X, Y and Z once each.");
            List a(ip,coords[i]);
            if (a.size<2 || a.size>262144/count) throw std::runtime_error("Preview supports up to 262144 grid nodes.");
            stride[d]=count;
            count*=a.size;
            for (int k=0;k<a.size;++k) {
                double x=number(ip,a[k]);
                if (k && x<=axis[d].back()) throw std::runtime_error("Grid axes must be strictly increasing.");
                axis[d].push_back(x);
            }
        }
        for (int i=0;i<fields.size;++i) {
            List data(ip,fields[i]);
            if (data.size!=count) throw std::runtime_error("Field component size does not match the grid axes.");
            values.emplace_back(); values.back().reserve(count);
            for (int j=0;j<count;++j) values.back().push_back(number(ip,data[j]));
        }
    }
    Vec bound(bool upper) const {
        auto end=[&](int i) { return upper?axis[i].back():axis[i].front(); };
        return {end(0),end(1),end(2)};
    }
    size_t index(size_t x,size_t y,size_t z) const { return x*stride[0]+y*stride[1]+z*stride[2]; }
    double at(size_t i) const {
        return values.size()==1?values[0][i]:norm({values[0][i],values[1][i],values[2][i]});
    }
    double sample(Vec p) const {
        std::array<size_t,3> index0;
        Vec fraction;
        for(int d=0;d<3;++d) {
            const auto& a=axis[d];
            p[d]=std::clamp(p[d],a.front(),a.back());
            const auto upper=std::upper_bound(a.begin(),a.end(),p[d]);
            index0[d]=std::clamp<size_t>(upper-a.begin(),1,a.size()-1)-1;
            fraction[d]=(p[d]-a[index0[d]])/(a[index0[d]+1]-a[index0[d]]);
        }
        // Interpolate each Cartesian component first, then take the magnitude.
        Vec value{};
        for(int mask=0;mask<8;++mask) {
            auto ijk=index0; double weight=1;
            for(int d=0;d<3;++d) {
                if(mask&(1<<d)) { ++ijk[d];weight*=fraction[d]; }
                else weight*=1-fraction[d];
            }
            for(size_t c=0;c<values.size();++c) value[c]+=weight*values[c][index(ijk[0],ijk[1],ijk[2])];
        }
        return values.size()==1?value[0]:norm(value);
    }
};

Vec world(const Plane& p, Vec uv) { return p.origin+p.u*uv[0]+p.v*uv[1]; }

std::vector<Vec> clip(std::vector<Vec> polygon, const Plane& p, Vec low, Vec high) {
    // Intersect in plane coordinates with the six Cartesian box half-spaces.
    // Near-zero distances are snapped only within floating-point roundoff.
    for (int d=0; d<3 && !polygon.empty(); ++d) {
        const double tolerance=64*std::numeric_limits<double>::epsilon()*
            std::max({std::abs(low[d]),std::abs(high[d]),high[d]-low[d]});
        for (int side : {-1,1}) {
            if (polygon.empty()) break;
            const double bound=side<0?low[d]:high[d];
            auto distance=[&](Vec uv) {
                double gap=side*(bound-world(p,uv)[d]);
                return std::abs(gap)<=tolerance ? 0.0 : gap;
            };
            std::vector<Vec> kept;
            auto a=polygon.back(); double da=distance(a);
            for (auto b : polygon) {
                const double db=distance(b);
                if ((da<0 && db>0) || (da>0 && db<0)) kept.push_back(a+(b-a)*(da/(da-db)));
                if (db>=0) kept.push_back(b);
                a=b; da=db;
            }
            polygon=std::move(kept);
        }
    }
    return polygon;
}

std::vector<Vec> rectangle(double xmin,double xmax,double ymin,double ymax) {
    return {{xmin,ymin,0},{xmax,ymin,0},{xmax,ymax,0},{xmin,ymax,0}};
}

Tcl_Obj* gridSection(const Grid& grid,const Plane& p) {
    const Vec low=grid.bound(false),high=grid.bound(true);
    double umin=INFINITY,umax=-INFINITY,vmin=INFINITY,vmax=-INFINITY;
    for(int mask=0;mask<8;++mask) {
        Vec q{};for(int d=0;d<3;++d) q[d]=(mask&(1<<d))?high[d]:low[d];
        q=q-p.origin;
        const double u=dot(q,p.u),v=dot(q,p.v);
        umin=std::min(umin,u);umax=std::max(umax,u);
        vmin=std::min(vmin,v);vmax=std::max(vmax,v);
    }
    auto result=Tcl_NewDictObj();
    const auto footprint=clip(rectangle(umin,umax,vmin,vmax),p,low,high);
    if (footprint.size()<3) { kind(result,"empty"); return result; }
    umin=vmin=INFINITY; umax=vmax=-INFINITY;
    for (const auto& q : footprint) {
        umin=std::min(umin,q[0]);umax=std::max(umax,q[0]);
        vmin=std::min(vmin,q[1]);vmax=std::max(vmax,q[1]);
    }
    constexpr int resolution=64;
    const double du=(umax-umin)/resolution,dv=(vmax-vmin)/resolution;
    if (!(du>0 && dv>0)) { kind(result,"empty"); return result; }
    auto nodes=Tcl_NewListObj(0,nullptr),cells=Tcl_NewListObj(0,nullptr);
    int count=0,nextNode=1;
    // Clip even partial squares, so a narrow oblique section remains visible.
    // A convex tile's vertex mean remains inside and supplies its display color.
    for(int j=0;j<resolution;++j) for(int i=0;i<resolution;++i) {
        const double u=umin+i*du,v=vmin+j*dv;
        const auto polygon=clip(rectangle(u,u+du,v,v+dv),p,low,high);
        if (polygon.size()<3) continue;
        std::vector<size_t> triangles;
        for (size_t k=1; k+1<polygon.size(); ++k) {
            const double area=cross(polygon[k]-polygon[0],polygon[k+1]-polygon[0])[2];
            if (area>64*std::numeric_limits<double>::epsilon()*du*dv) triangles.push_back(k);
        }
        if (triangles.empty()) continue;
        const int node=nextNode;
        Vec mean{};
        for (const auto& q : polygon) { mean=mean+q;append(nodes,row({idx(nextNode++),real(q[0]),real(q[1])})); }
        const double scalar=grid.sample(world(p,mean*(1.0/polygon.size())));
        for (auto k : triangles) {
            append(cells,row({idx(count+1),idx(node),idx(node+k),idx(node+k+1),real(scalar),idx(count)}));
            ++count;
        }
    }
    kind(result,count?"surface":"empty");
    put(result,"nodes",nodes);put(result,"cells",cells);return result;
}

Tcl_Obj* volumePoints(const Grid& grid,const char* path) {
    std::array<std::vector<size_t>,3> indices;
    size_t count=1;
    for(int d=0;d<3;++d) {
        const size_t last=grid.axis[d].size()-1;
        const size_t intervals=std::min<size_t>(last,31);
        for(size_t i=0;i<=intervals;++i) indices[d].push_back(i*last/intervals);
        count*=indices[d].size();
    }
    std::ofstream out(path);out.imbue(std::locale::classic());out<<std::setprecision(17);
    if(!out) throw std::runtime_error("Cannot create the temporary magnetic field view.");
    out<<"<VTKFile type=\"PolyData\" version=\"0.1\" byte_order=\"LittleEndian\"><PolyData><Piece NumberOfPoints=\""
       <<count<<"\" NumberOfVerts=\""<<count<<"\" NumberOfLines=\"0\" NumberOfStrips=\"0\" NumberOfPolys=\"0\">\n";
    auto each=[&](auto visit) {
        for(auto i : indices[0]) for(auto j : indices[1]) for(auto k : indices[2]) visit(i,j,k);
    };
    double lo=INFINITY,hi=-INFINITY;
    out<<"<PointData Scalars=\"magnetic_field\"><DataArray type=\"Float64\" Name=\"magnetic_field\" format=\"ascii\">\n";
    each([&](size_t i,size_t j,size_t k) {double s=grid.at(grid.index(i,j,k));lo=std::min(lo,s);hi=std::max(hi,s);out<<s<<' ';});
    out<<"\n</DataArray></PointData><Points><DataArray type=\"Float64\" NumberOfComponents=\"3\" format=\"ascii\">\n";
    each([&](size_t i,size_t j,size_t k) {out<<grid.axis[0][i]<<' '<<grid.axis[1][j]<<' '<<grid.axis[2][k]<<' ';});
    out<<"\n</DataArray></Points><Verts><DataArray type=\"Int32\" Name=\"connectivity\" format=\"ascii\">\n";
    for(size_t i=0;i<count;++i) out<<i<<' ';
    out<<"\n</DataArray><DataArray type=\"Int32\" Name=\"offsets\" format=\"ascii\">\n";
    for(size_t i=1;i<=count;++i) out<<i<<' ';
    out<<"\n</DataArray></Verts></Piece></PolyData></VTKFile>\n";
    out.close();if(!out) throw std::runtime_error("Cannot finish the temporary magnetic field view.");
    auto result=Tcl_NewDictObj();put(result,"range",row({real(lo),real(hi)}));put(result,"count",idx(count));return result;
}

int command(ClientData,Tcl_Interp* ip,int objc,Tcl_Obj* const argv[]) {
    try {
        const std::string mode=objc>1?Tcl_GetString(argv[1]):"";
        Tcl_Obj* result=nullptr;
        if(mode=="mesh" && objc==7) result=meshSection(ip,plane(ip,argv[2],argv[3],argv[4],{}),argv[5],argv[6]);
        else if(mode=="grid" && objc==8) {
            const Grid grid(ip,argv[5],argv[6],argv[7]);
            const Vec center=grid.bound(false)*.5+grid.bound(true)*.5;
            result=gridSection(grid,plane(ip,argv[2],argv[3],argv[4],center));
        } else if(mode=="points" && objc==6) result=volumePoints(Grid(ip,argv[2],argv[3],argv[4]),Tcl_GetString(argv[5]));
        else throw std::runtime_error("Invalid magnetic field preview operation.");
        Tcl_SetObjResult(ip,result);return TCL_OK;
    } catch (const std::exception& e) { Tcl_SetObjResult(ip,Tcl_NewStringObj(e.what(),-1));return TCL_ERROR; }
}
}

extern "C" int Gxmagneticpreview_Init(Tcl_Interp* ip) {
    if(!Tcl_InitStubs(ip,"8.6",0)) return TCL_ERROR;
    Tcl_CreateObjCommand(ip,"::gxtxt_magnetic_section",command,nullptr,nullptr);
    return Tcl_PkgProvide(ip,"gxmagneticpreview","1.0.0");
}
