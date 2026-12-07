// SPDX-License-Identifier: GPL-3.0-or-later
// Application bridge: Viewer Provider dictionaries -> public GX3DE C ABI.
#include <tcl.h>
#include "native_3d_engine_api_v1.h"
#include "native_3d_scientific_figure_api_v1.h"
#include "native_3d_field_api_v1.h"
#include "native_3d_animation_api_v1.h"
#include <algorithm>
#include <climits>
#include <array>
#include <cctype>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <charconv>
#include <clocale>
#include <chrono>
#include <cstdlib>
#include <cstdio>
#include <iostream>
#ifdef _WIN32
#include <io.h>
#include <process.h>
#else
#include <unistd.h>
#endif
#include <fstream>
#include <numeric>
#include <string_view>
#include <filesystem>
#include <limits>
#include <memory>
#include <map>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

namespace {
void check(gx3de_result r, const char *operation) {
    if (r != GX3DE_OK) throw std::runtime_error(std::string(operation)+": "+gx3de_result_name(r));
}
void checkRender(gx3de_target *target,gx3de_result result,const char *operation) {
    if(result==GX3DE_OK)return;
    char detail[1024]{};uint64_t needed=0;
    if(target)gx3de_target_render_diagnostics(target,detail,sizeof detail,&needed);
    throw std::runtime_error(std::string(operation)+": "+gx3de_result_name(result)+
        (detail[0]?std::string("; ")+detail:std::string()));
}
Tcl_Obj *get(Tcl_Interp *ip, Tcl_Obj *dict, const char *key) {
    Tcl_Obj *value=nullptr;
    Tcl_Obj *keyObject=Tcl_NewStringObj(key,-1);
    Tcl_IncrRefCount(keyObject);
    int result=Tcl_DictObjGet(ip,dict,keyObject,&value);
    Tcl_DecrRefCount(keyObject);
    if (result!=TCL_OK)
        throw std::runtime_error(Tcl_GetStringResult(ip));
    return value;
}
std::string str(Tcl_Obj *object) { return object ? Tcl_GetString(object) : ""; }
std::string field(Tcl_Interp *ip,Tcl_Obj *dict,const char *key) { return str(get(ip,dict,key)); }
double number(const std::string &s,const char *name) {
    if (s.empty()) throw std::runtime_error(std::string("Missing ")+name);
    size_t used=0; double n=std::stod(s,&used);
    if (used!=s.size() || !std::isfinite(n)) throw std::runtime_error(std::string("Invalid ")+name);
    return n;
}
uint64_t integer(const std::string &s,const char *name) {
    if (s.empty()) throw std::runtime_error(std::string("Missing ")+name);
    size_t used=0; auto n=std::stoull(s,&used);
    if (used!=s.size()) throw std::runtime_error(std::string("Invalid ")+name);
    return n;
}
bool yes(const std::string &s) { return s=="1" || s=="true"; }
std::vector<std::string> split(const std::string &s,char delimiter) {
    std::vector<std::string> out; size_t start=0;
    while (true) {
        size_t stop=s.find(delimiter,start);
        out.push_back(s.substr(start,stop-start));
        if (stop==std::string::npos) return out;
        start=stop+1;
    }
}
gx3de_vec3 vec(const std::string &s,const char *name) {
    auto parts=split(s,';');if (parts.size()!=3) throw std::runtime_error(std::string(name)+" must have three components");
    return {number(parts[0],name),number(parts[1],name),number(parts[2],name)};
}
gx3de_rgb rgb(const std::string &s,const char *name) {
    gx3de_vec3 v=vec(s,name);return {v.x,v.y,v.z};
}
void put(Tcl_Interp *ip,Tcl_Obj *dict,const char *key,Tcl_Obj *value) {
    if (Tcl_DictObjPut(ip,dict,Tcl_NewStringObj(key,-1),value)!=TCL_OK)
        throw std::runtime_error(Tcl_GetStringResult(ip));
}
Tcl_Obj *vecObj(gx3de_vec3 v) {
    Tcl_Obj *list=Tcl_NewListObj(0,nullptr);
    Tcl_ListObjAppendElement(nullptr,list,Tcl_NewDoubleObj(v.x));
    Tcl_ListObjAppendElement(nullptr,list,Tcl_NewDoubleObj(v.y));
    Tcl_ListObjAppendElement(nullptr,list,Tcl_NewDoubleObj(v.z));
    return list;
}
Tcl_Obj *matrixObj(const gx3de_mat4 &matrix) {
    Tcl_Obj *list=Tcl_NewListObj(0,nullptr);
    for(double value:matrix.m)Tcl_ListObjAppendElement(nullptr,list,Tcl_NewDoubleObj(value));
    return list;
}
struct State;
struct SketchResource {
    Tcl_Obj* layers=nullptr;
    std::string revision;
    bool visible=true;
    uint64_t points=0,bytes=0;
    std::vector<gx3de_object*> objects;
    ~SketchResource(){if(layers)Tcl_DecrRefCount(layers);}
};
void restoreSketchResources(Tcl_Interp*,State&);
struct FrameSource {State* state=nullptr;Tcl_Interp* interp=nullptr;Tcl_Obj* layer=nullptr;
                    std::string layerId;};
struct DisplayMesh {
    struct Cell {uint32_t type;size_t first,count;};
    std::vector<gx3de_vec3> points;
    std::vector<Cell> cells;
    std::vector<uint64_t> indices;
    std::vector<double> logicalIds, colors, mask;
};
struct DisplayObject {
    gx3de_object* original=nullptr;
    gx3de_object_style style{};
    uint32_t visible=0;
    double opacity=1;
    int64_t colorArray=-1;
    std::string applied;
    std::unique_ptr<DisplayMesh> mesh;
};
struct ScientificInputLimits {
    uint64_t encoded_bytes=1024ull<<20,decoded_bytes=2048ull<<20;
    uint64_t points=32000000,cells=32000000,references=128000000,arrays=512,components=64;
};

ScientificInputLimits scientificInputLimits(Tcl_Interp* ip,Tcl_Obj* settings) {
    ScientificInputLimits limits;
    if(!settings)return limits;
    auto read=[&](const char* key,uint64_t fallback){
        const auto value=field(ip,settings,key);
        return value.empty()?fallback:integer(value,key);
    };
    constexpr uint64_t mib=1ull<<20;
    const auto encoded=read("scientific_source_mib",limits.encoded_bytes/mib);
    const auto decoded=read("scientific_decode_mib",limits.decoded_bytes/mib);
    if(std::max(encoded,decoded)>UINT64_MAX/mib)
        throw std::runtime_error("Scientific source budget cannot be represented");
    return {encoded*mib,decoded*mib,read("scientific_source_points",limits.points),
        read("scientific_source_cells",limits.cells),read("scientific_source_references",limits.references),
        read("scientific_source_arrays",limits.arrays),read("scientific_source_components",limits.components)};
}

void applyInputLimits(gx3de_engine* engine,const ScientificInputLimits& limits) {
    check(gx3de_engine_scientific_source_budgets_set(engine,limits.encoded_bytes,limits.decoded_bytes,
        limits.points,limits.cells,limits.references,limits.arrays,limits.components),
        "apply scientific input budgets");
}

struct ModelResourceLimits {
    uint64_t source_bytes=1024ull<<20,mesh_memory_bytes=4096ull<<20,step_nodes=250000;
    uint64_t tessellation_triangles=16000000,tessellation_bytes=2048ull<<20;
};

ModelResourceLimits modelResourceLimits(Tcl_Interp* ip,Tcl_Obj* settings) {
    ModelResourceLimits limits;
    if(!settings)return limits;
    auto read=[&](const char* key,uint64_t fallback,uint64_t multiplier=1){
        const auto value=field(ip,settings,key);
        if(value.empty())return fallback;
        const auto requested=integer(value,key);
        if(requested>UINT64_MAX/multiplier)
            throw std::runtime_error(std::string(key)+" cannot be represented");
        // The native model request uses zero for its legacy default. An
        // unlimited policy takes the maximum size_t representable size.
        return requested?requested*multiplier:uint64_t(std::numeric_limits<size_t>::max());
    };
    constexpr uint64_t mib=1ull<<20;
    return {read("model_source_mib",limits.source_bytes,mib),
        read("mesh_import_mib",limits.mesh_memory_bytes,mib),
        read("step_assembly_nodes",limits.step_nodes),
        read("model_tessellation_triangles",limits.tessellation_triangles),
        read("model_tessellation_mib",limits.tessellation_bytes,mib)};
}

struct State {
    ScientificInputLimits scientificInput;
    ModelResourceLimits modelResources;
    bool fastPresentationPng=false;
    uint64_t nativePresentationWindow=0;
    bool opticalZoom=false;
    double initialFov=45;
    bool projectionEnabled=false;
    uint64_t projectionRevision=0;
    std::map<std::string,std::unique_ptr<State>> cadScopes;
    gx3de_engine *cadEngine=nullptr;
    gx3de_scene *cadScene=nullptr;
    std::string cadScope;
    uint64_t cadSerial=0;
    std::string cadPrefix="native3d#"+std::to_string(std::chrono::system_clock::now().time_since_epoch().count())+"-";
    std::map<std::string,gx3de_object*> cadObjects;
    std::map<std::string,std::string> cadKinds;
    std::map<std::string,gx3de_profile*> cadProfiles;
    std::map<std::string,gx3de_group*> cadGroups;
    std::map<std::string,std::vector<std::string>> cadGroupMembers;
    gx3de_engine *engine=nullptr;
    gx3de_scene *scene=nullptr;
    gx3de_view *view=nullptr;
    gx3de_target *target=nullptr;
    gx3de_viewport *viewport=nullptr;
    gx3de_gizmo *gizmo=nullptr;
    gx3de_view_manipulation *planeManip=nullptr;
    uint32_t planeManipTarget=0,planeManipSlot=0;
    gx3de_animation *timeline=nullptr;
    bool captureFigureSaved=false;
    gx3de_scientific_figure captureOriginalFigure{};
    gx3de_object *gizmoObject=nullptr;
    std::string gizmoLayer;
    gx3de_object* selectionObject=nullptr;
    std::vector<std::pair<gx3de_object*,std::string>> objects;
    std::map<gx3de_object*,gx3de_bounds> navigationBounds;
    std::map<size_t,DisplayObject> displayedObjects;
    std::map<std::string,gx3de_texture*> planarTextures;
    // Derived display resources only. Exact Native2D / Document / History data
    // never enter this table. Camera changes leave these actors untouched.
    std::map<std::string,std::unique_ptr<SketchResource>> sketchResources;
    uint64_t sketchUpdates=0,sketchReuses=0,sketchReplays=0;
    std::vector<std::unique_ptr<FrameSource>> frameSources;
    std::vector<std::pair<std::string,gx3de_animation_layer*>> timelineLayers;
    std::vector<std::pair<std::string,gx3de_anchor*>> annotationAnchors;
    bool autoFitted=false;
    void clearRender() {
        if(planeManip) {gx3de_view_manipulation_end(planeManip,0);planeManip=nullptr;}
        if(gizmo) {gx3de_gizmo_destroy(gizmo);gizmo=nullptr;gizmoObject=nullptr;gizmoLayer.clear();}
        if(timeline) {gx3de_animation_destroy(timeline);timeline=nullptr;}
        for(auto& source:frameSources)if(source->layer)Tcl_DecrRefCount(source->layer);
        frameSources.clear();timelineLayers.clear();
        captureFigureSaved=false;captureOriginalFigure={};
        objects.clear();navigationBounds.clear();displayedObjects.clear();planarTextures.clear();
        selectionObject=nullptr;
        for(auto& item:sketchResources)item.second->objects.clear();
        annotationAnchors.clear();
        autoFitted=false;
        if (target) {gx3de_target_destroy(target);target=nullptr;viewport=nullptr;}
        if (scene) {gx3de_scene_destroy(scene);scene=nullptr;view=nullptr;}
        if (engine) {gx3de_engine_destroy(engine);engine=nullptr;}
    }
    void clearCad() {
        cadScopes.clear();
        for(auto& entry:cadProfiles)gx3de_profile_destroy(entry.second);
        cadProfiles.clear();cadGroups.clear();cadGroupMembers.clear();cadObjects.clear();cadKinds.clear();cadScope.clear();
        if(cadScene){gx3de_scene_destroy(cadScene);cadScene=nullptr;}
        if(cadEngine){gx3de_engine_destroy(cadEngine);cadEngine=nullptr;}
    }
    void clear(){clearRender();sketchResources.clear();clearCad();}
    ~State(){clear();}
    void add(Tcl_Interp *ip,gx3de_object *object,const std::string &id,Tcl_Obj *layer,bool visible,double opacity,
             bool preserveOccurrencePlacement=false) {
        check(gx3de_object_set_visible(object,visible?1u:0u),"set visibility");
        check(gx3de_object_set_opacity(object,opacity),"set opacity");
        gx3de_object_style style{};style.struct_size=sizeof style;
        std::string mode=field(ip,layer,"representation");
        if(mode=="surface")style.mode=GX3DE_DISPLAY_SURFACE;
        else if(mode=="wireframe")style.mode=GX3DE_DISPLAY_WIREFRAME;
        else if(mode=="surface_edges")style.mode=GX3DE_DISPLAY_SURFACE_EDGES;
        else if(mode=="points")style.mode=GX3DE_DISPLAY_POINTS;
        else throw std::runtime_error("Unsupported object representation: "+mode);
        style.color=rgb(field(ip,layer,"base_color"),"base color");
        style.line_width=number(field(ip,layer,"line_width"),"line width");
        style.point_size=number(field(ip,layer,"point_size"),"point size");
        style.backface_culling=yes(field(ip,layer,"backface_culling"));
        style.scalar_coloring=yes(field(ip,layer,"scalar_coloring"))||!field(ip,layer,"scalar_array").empty();
        check(gx3de_object_style_set(object,&style),"set object style");
        std::string transform=field(ip,layer,"local_transform");
        if(!transform.empty()) {
            auto values=split(transform,';');if(values.size()!=16)throw std::runtime_error("Local transform needs 16 values");
            gx3de_mat4 matrix{};
            for(size_t i=0;i<16;++i)matrix.m[i]=number(values[i],"local transform");
            if(preserveOccurrencePlacement) {
                // A STEP assembly layer moves every occurrence in the same frame.
                gx3de_mat4 occurrence{},composed{};
                check(gx3de_object_get_transform(object,&occurrence),"read STEP occurrence transform");
                for(size_t column=0;column<4;++column)
                    for(size_t row=0;row<4;++row)
                        for(size_t k=0;k<4;++k)
                            composed.m[column*4+row]+=matrix.m[k*4+row]*occurrence.m[column*4+k];
                matrix=composed;
            }
            check(gx3de_object_set_transform(object,&matrix),"set persisted object transform");
        }
        if(auto descriptor=get(ip,layer,"texture")) {
            if(!str(descriptor).empty() && uint64_t(std::count_if(objects.begin(),objects.end(),[&](const auto& entry){return entry.second==id;}))==integer(field(ip,descriptor,"occurrence_index"),"texture source occurrence")) {
                const auto path=field(ip,descriptor,"source_path");
                auto found=planarTextures.find(path);
                if(found==planarTextures.end()){
                    gx3de_texture *loaded=nullptr;
                    check(gx3de_texture_load_file(engine,path.c_str(),&loaded),"load owned RGBA texture");
                    try{
                        gx3de_texture_info info{};
                        info.struct_size=sizeof(info);
                        check(gx3de_texture_info_get(loaded,&info),"inspect RGBA texture");
                        if(info.channels!=4)throw std::runtime_error("Managed texture must retain actual RGBA channels");
                        found=planarTextures.emplace(path,loaded).first;
                    }catch(...){gx3de_texture_destroy(loaded);throw;}
                }
                auto* texture=found->second;
                gx3de_planar_texture_spec spec{};spec.struct_size=sizeof spec;
                spec.source_triangle=integer(field(ip,descriptor,"source_triangle"),"source triangle");
                spec.local_anchor=vec(field(ip,descriptor,"local_anchor"),"object-local texture anchor");
                spec.anchor_u=number(field(ip,descriptor,"anchor_u"),"texture U anchor");spec.anchor_v=number(field(ip,descriptor,"anchor_v"),"texture V anchor");
                spec.width=number(field(ip,descriptor,"width"),"physical texture width");spec.height=number(field(ip,descriptor,"height"),"physical texture height");
                spec.rotation_radians=number(field(ip,descriptor,"rotation_radians"),"texture rotation");
                spec.flip_u=yes(field(ip,descriptor,"flip_u"));spec.flip_v=yes(field(ip,descriptor,"flip_v"));
                gx3de_planar_texture *assignment=nullptr;
                check(gx3de_object_planar_texture_add(object,texture,&spec,&assignment),"assign existing native planar texture");
            }
        }
        objects.emplace_back(object,id);
    }
};
gx3de_result presentationPng(State& state,const char* filename) {
    if(state.nativePresentationWindow)return GX3DE_OK;
    return state.fastPresentationPng?
        gx3de_target_write_presentation_png(state.target,filename):
        gx3de_target_write_png(state.target,filename);
}
int frameTransport(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]) {
    if(argc<2||argc>3){Tcl_WrongNumArgs(ip,1,args,"png|fast_png ?write_current_frame_path? | native_x11 window_id");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    const std::string mode=str(args[1]);
    try {
        uint64_t window=0;
        if(mode=="native_x11") {
#if defined(__linux__)
            Tcl_WideInt xid=0;
            if(argc!=3||Tcl_GetWideIntFromObj(ip,args[2],&xid)!=TCL_OK||xid<=0||xid>UINT32_MAX)
                throw std::runtime_error("Native presentation requires a valid X11 window ID");
            window=static_cast<uint64_t>(xid);
#else
            throw std::runtime_error("Direct X11 presentation is only available on Linux");
#endif
        } else if(mode!="png"&&mode!="fast_png") {
            throw std::runtime_error("Unsupported frame transport");
        }
        if(state.target&&state.nativePresentationWindow!=window)
            throw std::runtime_error("Choose direct presentation before creating the render target");
        state.nativePresentationWindow=window;
        state.fastPresentationPng=mode=="fast_png";
        if(argc==3&&!window)check(presentationPng(state,str(args[2]).c_str()),"write current presentation frame");
        Tcl_Obj* result=Tcl_NewDictObj();put(ip,result,"frame_transport",Tcl_NewStringObj(mode.c_str(),-1));put(ip,result,"lossless",Tcl_NewBooleanObj(1));
        Tcl_SetObjResult(ip,result);return TCL_OK;
    }catch(const std::exception& e){Tcl_SetObjResult(ip,Tcl_NewStringObj(e.what(),-1));return TCL_ERROR;}
}
void applyPresentation(Tcl_Interp *ip,gx3de_object *object,Tcl_Obj *layer,bool hasVectors) {
    gx3de_scientific_presentation presentation{};presentation.struct_size=sizeof presentation;
    std::string map=field(ip,layer,"colormap");
    if(map==""||map=="viridis")presentation.colormap=GX3DE_COLORMAP_VIRIDIS;
    else if(map=="cool_warm")presentation.colormap=GX3DE_COLORMAP_COOL_WARM;
    else if(map=="grayscale")presentation.colormap=GX3DE_COLORMAP_GRAYSCALE;
    else throw std::runtime_error("Unsupported colormap: "+map);
    std::string range=field(ip,layer,"scalar_range");
    if(!range.empty()) {
        auto parts=split(range,';');if(parts.size()!=2)throw std::runtime_error("Invalid scalar range");
        presentation.scalar_min=number(parts[0],"scalar minimum");presentation.scalar_max=number(parts[1],"scalar maximum");presentation.use_scalar_range=1;
    }
    presentation.sphere_glyphs=field(ip,layer,"kind")=="points"||field(ip,layer,"representation")=="points";
    // Ordinary scientific scatter can request native point rendering, avoiding
    // sphere tessellation. Existing structural/mesh defaults remain unchanged.
    if(field(ip,layer,"sphere_glyphs")=="0")presentation.sphere_glyphs=0;
    presentation.show_vectors=hasVectors?1u:0u;
    presentation.max_vector_glyphs=2000;
    check(gx3de_scientific_presentation_set(object,&presentation),"set scientific presentation");
}
std::vector<std::string> csvRecord(const std::string &line,char delimiter) {
    std::vector<std::string> out; std::string item;bool quoted=false;
    for(size_t i=0;i<line.size();++i) {
        char ch=line[i];
        if (quoted) {if(ch=='"') {if(i+1<line.size()&&line[i+1]=='"'){item+='"';++i;}else quoted=false;}else item+=ch;}
        else if(ch==delimiter){out.push_back(item);item.clear();}
        else if(ch=='"'&&item.empty()) quoted=true;
        else item+=ch;
    }
    if(quoted) throw std::runtime_error("Unterminated CSV quotation");
    out.push_back(item);return out;
}
char csvDelimiter(const std::string &line) {
    char best=',';size_t count=0;
    for(char c:{',',';','\t'}) {auto fields=csvRecord(line,c);if(fields.size()>count){best=c;count=fields.size();}}
    return best;
}
size_t column(Tcl_Interp *ip,Tcl_Obj *layer,const char *key,const std::vector<std::string> &header,bool required) {
    std::string value=field(ip,layer,key);
    if(value.empty()) {if(required) throw std::runtime_error(std::string("Missing Dataset ")+key);return SIZE_MAX;}
    if(std::all_of(value.begin(),value.end(),[](unsigned char c){return std::isdigit(c)!=0;})) {
        uint64_t index=integer(value,key);if(index>=header.size()) throw std::runtime_error("Dataset column outside CSV header");return static_cast<size_t>(index);
    }
    auto it=std::find(header.begin(),header.end(),value);
    if(it==header.end()) throw std::runtime_error(std::string("Dataset column missing: ")+value);
    return static_cast<size_t>(it-header.begin());
}
double csvNumber(std::string_view text,const char* name,bool decimalPoint) {
    if(decimalPoint&&!text.empty()){
        double value=0;
        const auto end=text.data()+text.size();
        const auto parsed=std::from_chars(text.data(),end,value,std::chars_format::general);
        if(parsed.ec==std::errc{}&&parsed.ptr==end&&std::isfinite(value)&&
           (value==0||std::abs(value)>=std::numeric_limits<double>::min()))return value;
    }
    return number(std::string(text),name);
}

gx3de_object *datasetObject(Tcl_Interp *ip,gx3de_scene *scene,Tcl_Obj *layer,
                            const ScientificInputLimits& limits,gx3de_animation *timeline=nullptr) {
    std::string path=field(ip,layer,"dataset_path");
    if(limits.encoded_bytes){
        std::error_code error;
        const auto bytes=std::filesystem::file_size(path,error);
        if(!error&&bytes>limits.encoded_bytes)
            throw std::runtime_error("Dataset CSV exceeds the configured source-byte budget");
    }
    std::ifstream in(path);if(!in) throw std::runtime_error("Cannot open Dataset CSV: "+path);
    std::string line;if(!std::getline(in,line)) throw std::runtime_error("Dataset CSV is empty");
    char delimiter=csvDelimiter(line);auto header=csvRecord(line,delimiter);
    size_t ix=column(ip,layer,"x_column",header,true),iy=column(ip,layer,"y_column",header,true),iz=column(ip,layer,"z_column",header,true);
    size_t is=column(ip,layer,"scalar_column",header,false);
    size_t ir=column(ip,layer,"radius_column",header,false);
    size_t io=column(ip,layer,"opacity_column",header,false);
    std::vector<size_t> vectors;
    std::string vectorColumns=field(ip,layer,"vector_columns");
    if(!vectorColumns.empty()) {
        auto parts=split(vectorColumns,';');if(parts.size()!=3) throw std::runtime_error("Vector attribute needs three columns");
        for(auto &part:parts){auto idx=integer(part,"vector column");if(idx>=header.size())throw std::runtime_error("Vector column outside CSV header");vectors.push_back(static_cast<size_t>(idx));}
    }
    std::vector<gx3de_vec3> points;std::vector<double> scalar,vector,radius,opacityValues;
    const bool trajectory=field(ip,layer,"kind")=="trajectory";
    const auto summarize=[](uint64_t current,uint64_t limit){return limit?std::min(current,limit):current;};
    auto rows=summarize(std::numeric_limits<uint64_t>::max(),limits.points);
    if(!trajectory)rows=summarize(rows,limits.cells);
    rows=summarize(rows,limits.references);
    const size_t fieldComponents=(is!=SIZE_MAX)+(ir!=SIZE_MAX)+(io!=SIZE_MAX)+vectors.size();
    constexpr size_t baseBytes=sizeof(gx3de_vec3)+sizeof(uint64_t);
    if(limits.decoded_bytes)rows=std::min(rows,limits.decoded_bytes/(baseBytes+sizeof(double)*fieldComponents));
    const bool decimalPoint=std::string_view(std::localeconv()->decimal_point)==".";
    uint64_t bytes=0;
    auto account=[&]{
        if(!limits.encoded_bytes)return;
        const uint64_t remaining=limits.encoded_bytes-bytes;
        const bool newline=!in.eof();
        if(line.size()>remaining||uint64_t(line.size())+newline>remaining)
            throw std::runtime_error("Dataset CSV exceeds the configured source-byte budget");
        bytes+=uint64_t(line.size())+newline;
    };
    account();
    size_t row=1;
    std::vector<std::string_view> values;
    values.reserve(header.size());
    std::vector<std::string> quoted;
    while(std::getline(in,line)) {
        ++row;
        account();
        if(timeline&&(row%1024)==0){uint32_t cancelled=0;
            check(gx3de_animation_cancel_requested(timeline,&cancelled),"check timeline cancellation");
            if(cancelled)throw std::runtime_error("Timeline frame loading cancelled");}
        if(line.empty())continue;
        if(points.size()>=rows)
            throw std::runtime_error("Dataset CSV exceeds the configured point, cell, connectivity or decoded-data budget");
        values.clear();
        if(line.find('"')!=std::string::npos){
            quoted=csvRecord(line,delimiter);
            for(const auto& item:quoted)values.push_back(item);
        }else{
            const std::string_view record(line);
            size_t start=0,end=0;
            while((end=record.find(delimiter,start))!=std::string_view::npos){
                values.push_back(record.substr(start,end-start));
                start=end+1;
            }
            values.push_back(record.substr(start));
        }
        if(values.size()!=header.size()) throw std::runtime_error("Dataset CSV column count differs on row "+std::to_string(row));
        points.push_back({csvNumber(values[ix],"X",decimalPoint),csvNumber(values[iy],"Y",decimalPoint),
                          csvNumber(values[iz],"Z",decimalPoint)});
        if(is!=SIZE_MAX)scalar.push_back(csvNumber(values[is],"scalar",decimalPoint));
        if(ir!=SIZE_MAX)radius.push_back(csvNumber(values[ir],"radius",decimalPoint));
        if(io!=SIZE_MAX)opacityValues.push_back(csvNumber(values[io],"point opacity",decimalPoint));
        for(size_t columnId:vectors)vector.push_back(csvNumber(values[columnId],"vector",decimalPoint));
    }
    if(in.bad())throw std::runtime_error("Dataset CSV could not be read completely");
    if(points.empty()) throw std::runtime_error("Dataset has no 3D points");
    std::vector<gx3de_scientific_cell_input> cells;
    std::vector<uint64_t> ids(points.size());
    std::iota(ids.begin(),ids.end(),uint64_t{0});
    if(trajectory) {
        gx3de_scientific_cell_input cell{};cell.struct_size=sizeof cell;cell.type=GX3DE_SCI_CELL_POLYLINE;cell.point_ids=ids.data();cell.point_count=ids.size();cells.push_back(cell);
    } else {
        cells.reserve(points.size());
        for(size_t i=0;i<points.size();++i){gx3de_scientific_cell_input cell{};cell.struct_size=sizeof cell;cell.type=GX3DE_SCI_CELL_VERTEX;cell.point_ids=&ids[i];cell.point_count=1;cells.push_back(cell);}
    }
    std::vector<gx3de_scientific_array_input> arrays;
    if(!scalar.empty()) {gx3de_scientific_array_input a{};a.struct_size=sizeof a;a.association=GX3DE_SCI_ASSOC_POINT;a.components=1;a.name_utf8="Selected scalar";a.values=scalar.data();a.tuple_count=points.size();arrays.push_back(a);}
    if(!vector.empty()) {gx3de_scientific_array_input a{};a.struct_size=sizeof a;a.association=GX3DE_SCI_ASSOC_POINT;a.components=3;a.name_utf8="Selected vector";a.values=vector.data();a.tuple_count=points.size();arrays.push_back(a);}
    int64_t radiusIndex=-1;
    if(!radius.empty()) {radiusIndex=static_cast<int64_t>(arrays.size());gx3de_scientific_array_input a{};a.struct_size=sizeof a;a.association=GX3DE_SCI_ASSOC_POINT;a.components=1;a.name_utf8="Selected radius";a.values=radius.data();a.tuple_count=points.size();arrays.push_back(a);}
    int64_t opacityIndex=-1;
    if(!opacityValues.empty()) {opacityIndex=static_cast<int64_t>(arrays.size());gx3de_scientific_array_input a{};a.struct_size=sizeof a;a.association=GX3DE_SCI_ASSOC_POINT;a.components=1;a.name_utf8="Selected opacity";a.values=opacityValues.data();a.tuple_count=points.size();arrays.push_back(a);}
    gx3de_scientific_polydata_spec spec{};spec.struct_size=sizeof spec;spec.points=points.data();spec.point_count=points.size();spec.cells=cells.data();spec.cell_count=cells.size();spec.arrays=arrays.data();spec.array_count=arrays.size();
    gx3de_object *object=nullptr;check(gx3de_scientific_create_polydata(scene,&spec,&object),"create Dataset 3D layer");
    gx3de_scientific_field_roles roles{};roles.struct_size=sizeof roles;roles.scalar_array=scalar.empty()?-1:0;roles.vector_array=vector.empty()?-1:(scalar.empty()?0:1);roles.radius_array=radiusIndex;roles.tube_radius=number(field(ip,layer,"tube_radius"),"tube radius");
    check(gx3de_scientific_field_roles_set(object,&roles),"set Dataset field roles");
    if(opacityIndex>=0)check(gx3de_scientific_opacity_array_set(object,opacityIndex),"set Dataset point opacity (every value must be finite and in [0,1])");
    applyPresentation(ip,object,layer,!vector.empty());
    return object;
}
void applyScientificRoles(Tcl_Interp *ip,gx3de_object *object,Tcl_Obj *layer) {
    gx3de_scientific_field_roles roles{};roles.struct_size=sizeof roles;
    roles.scalar_array=roles.vector_array=roles.radius_array=-1;
    for(auto entry:std::array<std::pair<const char*,int64_t*>,3>{{{"scalar_array",&roles.scalar_array},{"vector_array",&roles.vector_array},{"radius_array",&roles.radius_array}}}) {
        std::string name=field(ip,layer,entry.first);
        if(name.empty()) continue;
        uint64_t index=0;
        gx3de_result result=gx3de_scientific_array_find(object,GX3DE_SCI_ASSOC_POINT,name.c_str(),&index);
        if(result==GX3DE_NOT_FOUND) result=gx3de_scientific_array_find(object,GX3DE_SCI_ASSOC_CELL,name.c_str(),&index);
        check(result,"find scientific array");
        *entry.second=static_cast<int64_t>(index);
    }
    roles.tube_radius=number(field(ip,layer,"tube_radius"),"tube radius");
    check(gx3de_scientific_field_roles_set(object,&roles),"set scientific field roles");
    std::string opacityName=field(ip,layer,"opacity_array");
    if(!opacityName.empty()) {
        uint64_t index=0;
        check(gx3de_scientific_array_find(object,GX3DE_SCI_ASSOC_POINT,opacityName.c_str(),&index),"find point opacity array");
        check(gx3de_scientific_opacity_array_set(object,static_cast<int64_t>(index)),"set point opacity array");
    }
    std::string colorName=field(ip,layer,"color_array");
    if(!colorName.empty()) {
        uint64_t index=0;auto found=gx3de_scientific_array_find(object,GX3DE_SCI_ASSOC_POINT,colorName.c_str(),&index);
        if(found==GX3DE_NOT_FOUND)found=gx3de_scientific_array_find(object,GX3DE_SCI_ASSOC_CELL,colorName.c_str(),&index);
        check(found,"find direct RGB array");
        check(gx3de_scientific_color_array_set(object,static_cast<int64_t>(index)),"set direct RGB array");
    }
    applyPresentation(ip,object,layer,roles.vector_array>=0);
}
void importArtifact(Tcl_Interp *ip,State &state,const std::string &id,Tcl_Obj *layer,bool visible,double opacity,bool preview) {
    std::string path=field(ip,layer,"absolute_path"),format=field(ip,layer,"format");
    if(format=="obj"||format=="stl") {
        gx3de_mesh_import_spec spec{};spec.struct_size=sizeof spec;spec.format=format=="obj"?GX3DE_IMPORT_OBJ:GX3DE_IMPORT_STL;spec.path_utf8=path.c_str();
        spec.max_source_bytes=state.modelResources.source_bytes;
        spec.max_memory_bytes=state.modelResources.mesh_memory_bytes;
        gx3de_object *object=nullptr;
        gx3de_result imported=preview?gx3de_object_import_mesh_preview(state.scene,&spec,&object):
            gx3de_object_import_mesh(state.scene,&spec,&object);
        if(preview&&imported==GX3DE_UNSUPPORTED) {
            imported=gx3de_object_import_mesh(state.scene,&spec,&object);
        }
        check(imported,preview?"import mesh preview":"import mesh");
        state.add(ip,object,id,layer,visible,opacity);return;
    }
    if(format=="vtp"||format=="vtu"||format=="vti") {
        gx3de_scientific_import_spec spec{};spec.struct_size=sizeof spec;spec.format=format=="vtp"?GX3DE_SCIENTIFIC_VTP:(format=="vtu"?GX3DE_SCIENTIFIC_VTU:GX3DE_SCIENTIFIC_VTI);spec.path_utf8=path.c_str();
        gx3de_object *object=nullptr;check(gx3de_scientific_import(state.scene,&spec,&object),"import scientific artifact");
        if(field(ip,layer,"kind")=="isosurface") {
            auto parts=split(field(ip,layer,"isovalues"),';');std::vector<double> levels;for(auto &part:parts)levels.push_back(number(part,"isovalue"));
            std::vector<gx3de_object*> surfaces(levels.size(),nullptr);
            auto scalar=field(ip,layer,"scalar_array");
            check(gx3de_scientific_isosurfaces(object,scalar.c_str(),levels.data(),static_cast<uint32_t>(levels.size()),surfaces.data()),"derive isosurfaces");
            check(gx3de_object_destroy(object),"release source grid");
            for(auto *surface:surfaces) if(surface)state.add(ip,surface,id,layer,visible,opacity);
        } else {
            applyScientificRoles(ip,object,layer);
            if(field(ip,layer,"kind")=="volume") {
                uint64_t scalar=0;
                const auto name=field(ip,layer,"scalar_array");
                check(gx3de_scientific_array_find(object,GX3DE_SCI_ASSOC_POINT,
                    name.c_str(),&scalar),"find volume scalar");
                gx3de_field_volume_style volume{};volume.struct_size=sizeof volume;
                volume.enabled=1;volume.scalar_array=scalar;
                volume.sample_distance=number(field(ip,layer,"volume_sample_distance"),
                    "volume sample distance");
                auto points=split(field(ip,layer,"volume_transfer"),';');
                if(points.size()<2||points.size()>GX3DE_MAX_FIELD_TRANSFER_POINTS)
                    throw std::runtime_error("Volume transfer requires 2..16 points");
                volume.transfer_count=static_cast<uint32_t>(points.size());
                for(size_t i=0;i<points.size();++i){auto values=split(points[i],',');
                    if(values.size()!=5)throw std::runtime_error("Volume transfer point needs scalar,R,G,B,opacity");
                    volume.transfer[i]={number(values[0],"transfer scalar"),
                        number(values[1],"transfer red"),number(values[2],"transfer green"),
                        number(values[3],"transfer blue"),number(values[4],"transfer opacity")};
                }
                check(gx3de_field_volume_style_set(object,&volume),"set volume transfer");
            }
            state.add(ip,object,id,layer,visible,opacity);
        }
        return;
    }
    if(format=="step"||format=="stp") {
        gx3de_step_import_spec spec{};spec.struct_size=sizeof spec;spec.path_utf8=path.c_str();gx3de_step_document *document=nullptr;
        spec.max_source_bytes=state.modelResources.source_bytes;
        spec.max_nodes=state.modelResources.step_nodes;
        check(gx3de_step_open(state.engine,&spec,&document),"open STEP/XDE");
        try {
            gx3de_step_summary summary{};summary.struct_size=sizeof summary;check(gx3de_step_summary_get(document,&summary),"STEP summary");
            std::vector<uint64_t> occurrences;
            for(uint64_t i=0;i<summary.nodes;++i) {
                gx3de_step_node node{};node.struct_size=sizeof node;
                check(gx3de_step_node_get(document,i,&node),"STEP node");
                if(node.kind==GX3DE_STEP_PART_OCCURRENCE)occurrences.push_back(i);
            }
            gx3de_step_mesh_spec mesh{};mesh.struct_size=sizeof mesh;
            mesh.linear_deflection=preview?0.7:0.15;mesh.angular_deflection=preview?1.2:0.5;
            mesh.weld_tolerance=1e-8;
            mesh.max_triangles=state.modelResources.tessellation_triangles;
            mesh.max_output_bytes=state.modelResources.tessellation_bytes;
            for(uint64_t i:occurrences) {
                gx3de_object *object=nullptr;
                check(gx3de_step_instance_mesh_create(state.scene,document,i,&mesh,&object),"STEP occurrence mesh");
                state.add(ip,object,id,layer,visible,opacity,occurrences.size()>1);
            }
            check(gx3de_step_close(document),"close STEP/XDE");
        } catch(...) {gx3de_step_close(document);throw;}
        return;
    }
    throw std::runtime_error("Unsupported artifact format: "+format);
}
std::vector<Tcl_Obj*> listItems(Tcl_Interp* ip,Tcl_Obj* list){
    int count=0;Tcl_Obj** items=nullptr;
    if(!list||Tcl_ListObjGetElements(ip,list,&count,&items)!=TCL_OK)
        throw std::runtime_error("Invalid native animation list");
    return {items,items+count};
}
std::vector<std::string> timelineFrameIds(Tcl_Interp* ip,Tcl_Obj* view){
    std::vector<std::string> ids;
    for(auto* timeline:listItems(ip,get(ip,view,"timeline_definitions")))
        for(auto* track:listItems(ip,get(ip,timeline,"tracks")))
            for(auto* frame:listItems(ip,get(ip,track,"frames")))if(!str(frame).empty())ids.push_back(str(frame));
    return ids;
}
gx3de_object* objectByLayer(State& state,const std::string& id){
    gx3de_object* object=nullptr;
    for(const auto& entry:state.objects)if(entry.second==id){
        if(object)throw std::runtime_error("Field source must identify one object: "+id);
        object=entry.first;}
    if(!object)throw std::runtime_error("Field source layer is missing: "+id);
    return object;
}
gx3de_result loadTimelineFrame(gx3de_scene* scene,uint64_t frame,double time,void* user,gx3de_object** out){
    (void)scene;(void)frame;(void)time;
    auto* source=static_cast<FrameSource*>(user);auto& state=*source->state;
    *out=nullptr;size_t previous=state.objects.size();
    try{
        uint32_t cancelled=0;
        check(gx3de_animation_cancel_requested(state.timeline,&cancelled),"check timeline cancellation");
        if(cancelled)return GX3DE_UNSUPPORTED;
        Tcl_Obj* layer=source->layer;
        if(field(source->interp,layer,"source_mode")=="dataset"){
            gx3de_object* object=datasetObject(source->interp,state.scene,layer,state.scientificInput,state.timeline);
            state.add(source->interp,object,source->layerId,layer,true,
                      number(field(source->interp,layer,"opacity"),"timeline opacity"));
        }else importArtifact(source->interp,state,source->layerId,layer,true,
                            number(field(source->interp,layer,"opacity"),"timeline opacity"),false);
        check(gx3de_animation_cancel_requested(state.timeline,&cancelled),"check timeline cancellation");
        if(cancelled)throw std::runtime_error("Timeline frame loading cancelled");
        if(state.objects.size()!=previous+1)throw std::runtime_error("Timeline frame must create one object");
        *out=state.objects.back().first;state.objects.pop_back();return GX3DE_OK;
    }catch(const std::exception&){
        while(state.objects.size()>previous){auto* object=state.objects.back().first;
            state.objects.pop_back();gx3de_object_destroy(object);}
        return GX3DE_DEGENERATE;
    }
}
void refreshTimelineObjects(State& state){
    state.navigationBounds.clear();
    for(const auto& named:state.timelineLayers)
        state.objects.erase(std::remove_if(state.objects.begin(),state.objects.end(),
            [&](const auto& item){return item.second==named.first;}),state.objects.end());
    for(const auto& named:state.timelineLayers){gx3de_object* object=nullptr;
        if(gx3de_animation_layer_active_object_get(named.second,&object)==GX3DE_OK)
            state.objects.emplace_back(object,named.first);}
}
gx3de_animation_layer* timelineLayer(State& state,const std::string& id){
    for(const auto& entry:state.timelineLayers)if(entry.first==id)return entry.second;
    throw std::runtime_error("Timeline track is missing: "+id);
}
std::vector<gx3de_vec3> fieldSeeds(Tcl_Interp* ip,Tcl_Obj* definition){
    std::vector<gx3de_vec3> seeds;
    for(auto* item:listItems(ip,get(ip,definition,"seed_points")))
        seeds.push_back(vec(str(item),"field seed"));
    return seeds;
}
gx3de_field_line_spec lineSpec(Tcl_Interp* ip,Tcl_Obj* d,const std::vector<gx3de_vec3>& seeds){
    gx3de_field_line_spec spec{};spec.struct_size=sizeof(spec);
    std::string kind=field(ip,d,"seed_kind"),direction=field(ip,d,"direction");
    spec.seed_kind=kind=="line"?GX3DE_FIELD_SEED_LINE:(kind=="plane"?GX3DE_FIELD_SEED_PLANE:GX3DE_FIELD_SEED_POINTS);
    spec.seed_points=seeds.data();spec.seed_count=seeds.size();
    if(spec.seed_kind!=GX3DE_FIELD_SEED_POINTS){
        spec.seed_origin=vec(field(ip,d,"seed_origin"),"seed origin");
        spec.seed_u=vec(field(ip,d,"seed_u"),"seed U");
        spec.seed_u_count=static_cast<uint32_t>(integer(field(ip,d,"seed_u_count"),"seed U count"));
        if(spec.seed_kind==GX3DE_FIELD_SEED_PLANE){spec.seed_v=vec(field(ip,d,"seed_v"),"seed V");
            spec.seed_v_count=static_cast<uint32_t>(integer(field(ip,d,"seed_v_count"),"seed V count"));}
    }
    spec.direction=direction=="backward"?GX3DE_FIELD_BACKWARD:
        (direction=="both"?GX3DE_FIELD_BOTH:GX3DE_FIELD_FORWARD);
    spec.vector_array=integer(field(ip,d,"vector_array_index"),"vector array index");
    std::string scalar=field(ip,d,"scalar_array_index");
    spec.scalar_array=scalar.empty()?-1:static_cast<int64_t>(integer(scalar,"scalar array index"));
    spec.step_size=number(field(ip,d,"step_size"),"field step size");
    spec.min_vector_magnitude=number(field(ip,d,"min_magnitude"),"field minimum magnitude");
    spec.tube_radius=number(field(ip,d,"tube_radius"),"field tube radius");
    spec.max_steps_per_direction=integer(field(ip,d,"max_steps"),"field max steps");
    spec.max_output_points=integer(field(ip,d,"max_points"),"field max points");
    spec.max_memory_bytes=integer(field(ip,d,"max_memory_bytes"),"field max memory");
    return spec;
}
void sceneTimeline(Tcl_Interp* ip,State& state,Tcl_Obj* scene,Tcl_Obj* view){
    auto* layers=get(ip,scene,"layers");
    std::string active=field(ip,view,"active_timeline_id");
    Tcl_Obj* selected=nullptr;
    for(auto* t:listItems(ip,get(ip,view,"timeline_definitions")))
        if(field(ip,t,"id")==active)selected=t;
    if(!active.empty()&&!selected)throw std::runtime_error("Active timeline is missing: "+active);
    if(selected){
        check(gx3de_animation_create(state.scene,field(ip,selected,"unit").c_str(),&state.timeline),"create timeline");
        auto times=listItems(ip,get(ip,selected,"times"));
        for(auto* t:times)check(gx3de_animation_time_add(state.timeline,number(str(t),"frame time"),nullptr),"add time frame");
        for(auto* track:listItems(ip,get(ip,selected,"tracks"))){
            std::string id=field(ip,track,"id");gx3de_animation_layer* animationLayer=nullptr;
            check(gx3de_animation_layer_create(state.timeline,id.c_str(),&animationLayer),"create timeline track");
            state.timelineLayers.emplace_back(id,animationLayer);
            auto frames=listItems(ip,get(ip,track,"frames"));
            if(frames.size()!=times.size())throw std::runtime_error("Timeline track/time mismatch");
            for(size_t index=0;index<frames.size();++index){std::string layerId=str(frames[index]);
                if(layerId.empty())continue;
                Tcl_Obj* layer=get(ip,layers,layerId.c_str());
                if(!layer)throw std::runtime_error("Timeline frame layer is missing: "+layerId);
                auto source=std::make_unique<FrameSource>();source->state=&state;source->interp=ip;
                source->layer=layer;source->layerId=layerId;Tcl_IncrRefCount(layer);
                check(gx3de_animation_layer_frame_set(animationLayer,index,nullptr,loadTimelineFrame,source.get()),
                      "bind timeline frame");
                state.frameSources.push_back(std::move(source));
            }
        }
        auto* policy=get(ip,scene,"graphics_policy");
        const auto frame_text=policy?field(ip,policy,"timeline_cache_entries"):std::string{};
        const auto memory_text=policy?field(ip,policy,"timeline_cache_mib"):std::string{};
        const uint64_t frames=frame_text.empty()?512:integer(frame_text,"timeline cache frames");
        const uint64_t memory_mib=memory_text.empty()?2048:integer(memory_text,"timeline cache MiB");
        if(memory_mib>UINT64_MAX/1048576)throw std::runtime_error("Timeline cache memory cannot be represented");
        check(gx3de_animation_set_resident_limit(state.timeline,frames),"set timeline resident budget");
        check(gx3de_animation_set_memory_limit(state.timeline,memory_mib*1048576),"set timeline memory budget");
        std::string loop=field(ip,selected,"loop");
        check(gx3de_animation_mode_set(state.timeline,GX3DE_ANIM_NEAREST,
            loop=="loop"?GX3DE_ANIM_LOOP:(loop=="ping_pong"?GX3DE_ANIM_PING_PONG:GX3DE_ANIM_ONCE),
            number(field(ip,selected,"rate"),"playback rate")),"set timeline mode");
        check(gx3de_animation_playback_range_set(state.timeline,
            integer(field(ip,selected,"range_first"),"range first"),
            integer(field(ip,selected,"range_last"),"range last")),"set timeline range");
    }
    for(auto* definition:listItems(ip,get(ip,view,"field_definitions"))){
        std::string id=field(ip,definition,"id"),kind=field(ip,definition,"kind");
        std::string timelineId=field(ip,definition,"timeline_id");
        if(!timelineId.empty()&&timelineId!=active)continue;
        if(kind=="lines"){
            auto seeds=fieldSeeds(ip,definition);auto spec=lineSpec(ip,definition,seeds);
            if(!timelineId.empty()){
                auto* source=timelineLayer(state,field(ip,definition,"source_track"));
                gx3de_animation_layer* derived=nullptr;
                check(gx3de_animation_layer_create(state.timeline,id.c_str(),&derived),"create animated field lines");
                check(gx3de_animation_layer_bind_lines(derived,source,&spec),"bind animated field lines");
                state.timelineLayers.emplace_back(id,derived);
            }else{spec.field=objectByLayer(state,field(ip,definition,"source_layer"));
                gx3de_object* object=nullptr;gx3de_field_line_info info{};info.struct_size=sizeof(info);
                check(gx3de_field_lines_create(state.scene,&spec,&object,&info),"create field lines");
                state.objects.emplace_back(object,id);}
        }else if(kind=="slice"){
            gx3de_field_slice_spec spec{};spec.struct_size=sizeof(spec);
            spec.scalar_array=integer(field(ip,definition,"scalar_array_index"),"slice scalar index");
            spec.origin=vec(field(ip,definition,"origin"),"slice origin");
            spec.u_step=vec(field(ip,definition,"u_step"),"slice U step");
            spec.v_step=vec(field(ip,definition,"v_step"),"slice V step");
            const auto u_count=integer(field(ip,definition,"u_count"),"slice U count");
            const auto v_count=integer(field(ip,definition,"v_count"),"slice V count");
            if(u_count>UINT32_MAX||v_count>UINT32_MAX)
                throw std::runtime_error("Slice sample counts cannot be represented");
            spec.u_count=static_cast<uint32_t>(u_count);
            spec.v_count=static_cast<uint32_t>(v_count);
            const auto memory=field(ip,definition,"max_memory_bytes");
            const auto first=memory.find_first_not_of(" \t\n\r");
            if(first!=std::string::npos&&memory[first]=='-')
                throw std::runtime_error("Slice memory budget must be positive");
            spec.max_memory_bytes=integer(memory,"slice memory");
            if(!timelineId.empty()){
                auto* source=timelineLayer(state,field(ip,definition,"source_track"));
                gx3de_animation_layer* derived=nullptr;
                check(gx3de_animation_layer_create(state.timeline,id.c_str(),&derived),"create animated slice");
                check(gx3de_animation_layer_bind_slice(derived,source,&spec),"bind animated slice");
                state.timelineLayers.emplace_back(id,derived);
            }else{spec.field=objectByLayer(state,field(ip,definition,"source_layer"));
                gx3de_object* object=nullptr;check(gx3de_field_slice_create(state.scene,&spec,&object),"create slice");
                state.objects.emplace_back(object,id);}
        }else if(kind=="isosurface"){
            std::string name=field(ip,definition,"scalar_name");
            double value=number(field(ip,definition,"value"),"isovalue");
            if(!timelineId.empty()){
                auto* source=timelineLayer(state,field(ip,definition,"source_track"));
                gx3de_animation_layer* derived=nullptr;
                check(gx3de_animation_layer_create(state.timeline,id.c_str(),&derived),"create animated isosurface");
                check(gx3de_animation_layer_bind_isosurface(derived,source,name.c_str(),value),"bind animated isosurface");
                state.timelineLayers.emplace_back(id,derived);
            }else{auto* source=objectByLayer(state,field(ip,definition,"source_layer"));
                gx3de_object* object=nullptr;check(gx3de_scientific_isosurfaces(source,name.c_str(),&value,1,&object),"create isosurface");
                if(object)state.objects.emplace_back(object,id);}
        }else if(kind=="pathlines"){
            if(!selected||timelineId.empty())throw std::runtime_error("Pathlines require an active timeline");
            auto* source=timelineLayer(state,field(ip,definition,"source_track"));
            auto seeds=fieldSeeds(ip,definition);
            gx3de_field_pathline_spec spec{};spec.struct_size=sizeof(spec);
            spec.seed_points=seeds.data();spec.seed_count=seeds.size();
            spec.vector_array=integer(field(ip,definition,"vector_array_index"),"pathline vector index");
            std::string scalar=field(ip,definition,"scalar_array_index");
            spec.scalar_array=scalar.empty()?-1:static_cast<int64_t>(integer(scalar,"pathline scalar index"));
            spec.time_step=number(field(ip,definition,"time_step"),"pathline time step");
            spec.min_vector_magnitude=number(field(ip,definition,"min_magnitude"),"pathline min magnitude");
            spec.tube_radius=number(field(ip,definition,"tube_radius"),"pathline tube radius");
            spec.max_steps_per_seed=integer(field(ip,definition,"max_steps"),"pathline max steps");
            spec.max_output_points=integer(field(ip,definition,"max_points"),"pathline max points");
            spec.max_memory_bytes=integer(field(ip,definition,"max_memory_bytes"),"pathline memory");
            gx3de_animation_layer* derived=nullptr;
            check(gx3de_animation_layer_create(state.timeline,id.c_str(),&derived),"create animated pathlines");
            check(gx3de_animation_layer_bind_pathlines(derived,source,&spec),"bind animated pathlines");
            state.timelineLayers.emplace_back(id,derived);
        }
    }
    if(selected){
        check(gx3de_animation_seek_time(state.timeline,number(field(ip,selected,"current_time"),"current time")),"seek timeline");
        const std::string savedState=field(ip,selected,"state");
        if(savedState=="paused")check(gx3de_animation_pause(state.timeline),"restore paused timeline");
        else if(savedState=="playing")check(gx3de_animation_play(state.timeline),"restore playing timeline");
        else if(savedState!="stopped")throw std::runtime_error("Invalid stored timeline state");
        refreshTimelineObjects(state);
    }
}
struct Layer {std::string id;Tcl_Obj *value;int64_t order;};
void sceneAnnotations(Tcl_Interp *ip,State &state,Tcl_Obj *view) {
    Tcl_Obj *definitions=get(ip,view,"marker_definitions");
    int count=0;Tcl_Obj **items=nullptr;
    if(Tcl_ListObjGetElements(ip,definitions,&count,&items)!=TCL_OK)throw std::runtime_error("Invalid scene marker list");
    state.annotationAnchors.reserve(static_cast<size_t>(count));
    std::unordered_map<std::string_view,std::vector<gx3de_object*>> occurrences;
    if(count)for(const auto& [object,layer]:state.objects)occurrences[layer].push_back(object);
    for(int i=0;i<count;++i) {
        auto *entry=items[i];std::string id=field(ip,entry,"id"),layer=field(ip,entry,"layer_id");
        const auto occurrence=integer(field(ip,entry,"occurrence_index"),"marker occurrence");
        const auto found=occurrences.find(layer);
        if(found==occurrences.end()||occurrence>=found->second.size()||!found->second[occurrence])
            throw std::runtime_error("Marker source occurrence is missing: "+id);
        auto* object=found->second[occurrence];
        gx3de_anchor *anchor=nullptr;
        check(gx3de_anchor_object_point(object,vec(field(ip,entry,"local_point"),"marker local point"),&anchor),"create marker anchor");
        gx3de_marker_style style{};style.struct_size=sizeof style;
        style.visible=yes(field(ip,entry,"visible"));
        std::string kind=field(ip,entry,"kind");
        style.kind=kind=="cross"?GX3DE_MARKER_CROSS:kind=="normal"?GX3DE_MARKER_NORMAL:
            kind=="tangent"?GX3DE_MARKER_TANGENT:GX3DE_MARKER_POINT;
        style.color=rgb(field(ip,entry,"color"),"marker color");
        style.size_pixels=number(field(ip,entry,"size_pixels"),"marker size");style.line_width=2;
        gx3de_marker *marker=nullptr;check(gx3de_marker_create_scene(state.scene,anchor,&style,&marker),"create scene marker");
        state.annotationAnchors.emplace_back(id,anchor);
    }
    definitions=get(ip,view,"measurement_definitions");
    if(Tcl_ListObjGetElements(ip,definitions,&count,&items)!=TCL_OK)throw std::runtime_error("Invalid scene measurement list");
    std::unordered_map<std::string_view,gx3de_anchor*> anchors;
    if(count){
        anchors.reserve(state.annotationAnchors.size());
        for(const auto& [id,anchor]:state.annotationAnchors)anchors.try_emplace(id,anchor);
    }
    auto lookup=[&](const std::string &id)->gx3de_anchor* {
        auto found=anchors.find(id);
        if(found==anchors.end())throw std::runtime_error("Measurement marker missing: "+id);
        return found->second;
    };
    for(int i=0;i<count;++i) {
        auto *entry=items[i];std::string kind=field(ip,entry,"kind");
        gx3de_measure_kind measureKind=kind=="distance"?GX3DE_DISTANCE:kind=="delta_x"?GX3DE_DELTA_X:
            kind=="delta_y"?GX3DE_DELTA_Y:kind=="delta_z"?GX3DE_DELTA_Z:GX3DE_ANGLE_THREE_POINTS;
        gx3de_anchor *a=lookup(field(ip,entry,"marker_a")),*b=lookup(field(ip,entry,"marker_b"));
        gx3de_anchor *c=kind=="angle"?lookup(field(ip,entry,"marker_c")):nullptr;
        gx3de_measurement *measurement=nullptr;
        check(gx3de_measure_create(state.scene,measureKind,a,b,c,nullptr,&measurement),"create scene measurement");
        gx3de_measurement_style style{};style.struct_size=sizeof style;
        style.visible=yes(field(ip,entry,"visible"));style.show_value=yes(field(ip,entry,"show_value"));
        style.color=rgb(field(ip,entry,"color"),"measurement color");
        style.marker_size_pixels=number(field(ip,entry,"size_pixels"),"measurement marker size");
        style.line_width=number(field(ip,entry,"line_width"),"measurement line width");
        check(gx3de_measurement_style_set(measurement,&style),"set scene measurement style");
    }
}
void sceneCurves(Tcl_Interp *ip,State &state,Tcl_Obj *view) {
    Tcl_Obj *definitions=get(ip,view,"curve_definitions");int count=0;Tcl_Obj **items=nullptr;
    if(Tcl_ListObjGetElements(ip,definitions,&count,&items)!=TCL_OK)throw std::runtime_error("Invalid scene curve list");
    for(int i=0;i<count;++i) {
        Tcl_Obj *entry=items[i];std::string id=field(ip,entry,"id"),layer=field(ip,entry,"source_layer");
        uint64_t occurrence=integer(field(ip,entry,"occurrence_index"),"curve occurrence");
        gx3de_object *source=nullptr;
        for(const auto &candidate:state.objects)if(candidate.second==layer){if(occurrence==0){source=candidate.first;break;}--occurrence;}
        if(!source)throw std::runtime_error("Curve source occurrence is missing: "+id);
        gx3de_plane *plane=nullptr;
        check(gx3de_plane_create(state.scene,vec(field(ip,entry,"origin"),"curve plane origin"),
            vec(field(ip,entry,"normal"),"curve plane normal"),vec(field(ip,entry,"u_axis"),"curve plane U"),&plane),"create curve plane");
        gx3de_curve_style style{};style.struct_size=sizeof style;style.visible=yes(field(ip,entry,"visible"));
        style.color=rgb(field(ip,entry,"color"),"curve color");
        style.line_width=number(field(ip,entry,"line_width"),"curve line width");
        style.opacity=number(field(ip,entry,"opacity"),"curve opacity");
        std::string kind=field(ip,entry,"kind");
        if(kind=="section"||kind=="profile") {
            gx3de_section *section=nullptr;check(gx3de_section_create(source,plane,&section),"create section");
            gx3de_curve_style sectionStyle=style;
            if(kind=="profile")sectionStyle.visible=0;
            check(gx3de_section_style_set(section,&sectionStyle),"set section style");
            if(kind=="profile") {
                gx3de_profile *profile=nullptr;
                check(gx3de_profile_create(section,number(field(ip,entry,"join_tolerance"),"profile tolerance"),&profile),"create profile");
                check(gx3de_profile_style_set(profile,&style),"set profile style");
            }
        } else if(kind=="projection") {
            gx3de_brep_mesh_spec tessellation{};tessellation.struct_size=sizeof tessellation;
            tessellation.linear_deflection=0.15;tessellation.angular_deflection=0.5;
            tessellation.weld_tolerance=1e-8;
            tessellation.max_triangles=state.modelResources.tessellation_triangles;
            tessellation.max_output_bytes=state.modelResources.tessellation_bytes;
            uint64_t vertices=0,triangles=0;
            gx3de_scientific_info scientific{};scientific.struct_size=sizeof scientific;
            const bool mesh=gx3de_object_counts(source,&vertices,&triangles)==GX3DE_OK;
            const bool data=gx3de_scientific_info_get(source,&scientific)==GX3DE_OK;
            gx3de_object *projection=nullptr;
            check(gx3de_object_project(source,plane,mesh||data?nullptr:&tessellation,&projection),"create projection");
            check(gx3de_object_set_visible(projection,style.visible),"set projection visibility");
            check(gx3de_object_set_opacity(projection,style.opacity),"set projection opacity");
            gx3de_object_style objectStyle{};objectStyle.struct_size=sizeof objectStyle;
            objectStyle.mode=GX3DE_DISPLAY_WIREFRAME;objectStyle.color=style.color;
            objectStyle.line_width=style.line_width;objectStyle.point_size=4;
            check(gx3de_object_style_set(projection,&objectStyle),"set projection style");
            state.objects.emplace_back(projection,id);
        } else throw std::runtime_error("Unknown derived curve kind: "+kind);
    }
}
// Explicit durable identity focus. Cell-center marker is presentation only;
// the source scientific object, connectivity and arrays remain untouched.
void logicalFocus(Tcl_Interp* ip,State& state,Tcl_Obj* reference) {
    auto layer=field(ip,reference,"layer_id"),association=field(ip,reference,"association");
    if(association!="cell"&&association!="point")throw std::runtime_error("Logical focus requires point or cell association");
    uint64_t wanted=integer(field(ip,reference,"logical_id"),"logical identity");
    for(auto& entry:state.objects)if(entry.second==layer){
        gx3de_scientific_info info{};info.struct_size=sizeof info;
        if(gx3de_scientific_info_get(entry.first,&info)!=GX3DE_OK)continue;
        uint64_t count=association=="cell"?info.cell_count:info.point_count;
        for(uint64_t i=0;i<count;++i){uint64_t logical=0;
            if(gx3de_scientific_logical_id(entry.first,association=="cell"?GX3DE_SCI_ASSOC_CELL:GX3DE_SCI_ASSOC_POINT,i,&logical)!=GX3DE_OK||logical!=wanted)continue;
            gx3de_vec3 center{0,0,0};
            if(association=="point")check(gx3de_scientific_point(entry.first,i,0,&center),"logical point focus");
            else {gx3de_scientific_cell_info cell{};cell.struct_size=sizeof cell;check(gx3de_scientific_cell_info_get(entry.first,i,&cell),"logical cell focus");
                for(uint64_t j=0;j<cell.point_count;++j){uint64_t id;gx3de_vec3 p;check(gx3de_scientific_cell_point_id(entry.first,i,j,&id),"cell vertex identity");check(gx3de_scientific_point(entry.first,id,0,&p),"cell vertex");center.x+=p.x/cell.point_count;center.y+=p.y/cell.point_count;center.z+=p.z/cell.point_count;}}
            gx3de_anchor* anchor=nullptr;check(gx3de_anchor_object_point(entry.first,center,&anchor),"logical feature anchor");check(gx3de_view_set_selection(state.view,anchor),"logical feature focus");return;
        }
    }
    throw std::runtime_error("Logical focus refers to an absent scientific identity");
}
gx3de_object *cellFieldObject(Tcl_Interp *ip,gx3de_scene *scene,Tcl_Obj *layer) {
    // Exact canonical triangle topology and cell values, supplied by the public
    // Plot v4 cell-field owner. This is a planar embedding, not a CAD solid or
    // an interpolation of cell centroids into invented nodal values.
    Tcl_Obj *nodes=get(ip,layer,"mesh_nodes"),*elements=get(ip,layer,"mesh_cells");
    int nn=0,nc=0;Tcl_Obj **nodeRows=nullptr,**cellRows=nullptr;
    if(!nodes||!elements||Tcl_ListObjGetElements(ip,nodes,&nn,&nodeRows)!=TCL_OK||
       Tcl_ListObjGetElements(ip,elements,&nc,&cellRows)!=TCL_OK||nn<3||nn>60000||nc<1||nc>30000)
        throw std::runtime_error("Cell field requires 3..60000 nodes and 1..30000 actual triangles");
    std::vector<gx3de_vec3> points;points.reserve(nn);
    std::map<std::string,uint64_t> nodeIndex;
    auto identity=[](Tcl_Obj *value) {
        const std::string text=str(value);
        size_t start=(!text.empty()&&(text[0]=='-'||text[0]=='+'))?1:0;
        if(start==text.size()||!std::all_of(text.begin()+start,text.end(),[](unsigned char c){return std::isdigit(c)!=0;}))
            throw std::runtime_error("Source mesh identities require exact canonical integers");
        return text;
    };
    for(int i=0;i<nn;++i) {
        int count=0;Tcl_Obj **row=nullptr;
        if(Tcl_ListObjGetElements(ip,nodeRows[i],&count,&row)!=TCL_OK||count!=3)
            throw std::runtime_error("Cell-field node requires exact identity and XY coordinates");
        std::string id=identity(row[0]);
        if(!nodeIndex.emplace(id,points.size()).second)throw std::runtime_error("Duplicate source node identity");
        points.push_back({number(str(row[1]),"node X"),number(str(row[2]),"node Y"),0});
    }
    std::vector<std::array<uint64_t,3>> connectivity;connectivity.reserve(nc);
    std::vector<double> values;values.reserve(nc);std::map<std::string,bool> cellIds;
    for(int i=0;i<nc;++i) {
        int count=0;Tcl_Obj **row=nullptr;
        if(Tcl_ListObjGetElements(ip,cellRows[i],&count,&row)!=TCL_OK||count!=6)
            throw std::runtime_error("Cell-field element requires identity, three source nodes, scalar and row ordinal");
        std::string id=identity(row[0]);
        if(!cellIds.emplace(id,true).second)throw std::runtime_error("Duplicate source cell identity");
        if(integer(str(row[5]),"source cell row")!=static_cast<uint64_t>(i))
            throw std::runtime_error("Cell-field source rows must retain canonical order");
        std::array<uint64_t,3> triangle{};
        for(int j=0;j<3;++j) {
            auto found=nodeIndex.find(identity(row[j+1]));
            if(found==nodeIndex.end())throw std::runtime_error("Cell references an absent canonical node");
            triangle[j]=found->second;
        }
        if(triangle[0]==triangle[1]||triangle[1]==triangle[2]||triangle[2]==triangle[0])
            throw std::runtime_error("Cell-field triangle repeats a node");
        connectivity.push_back(triangle);values.push_back(number(str(row[4]),"cell scalar"));
    }
    std::vector<gx3de_scientific_cell_input> cells;cells.reserve(nc);
    for(const auto &triangle:connectivity) {
        gx3de_scientific_cell_input cell{};cell.struct_size=sizeof cell;
        cell.type=GX3DE_SCI_CELL_TRIANGLE;cell.point_ids=triangle.data();cell.point_count=3;cells.push_back(cell);
    }
    gx3de_scientific_array_input array{};array.struct_size=sizeof array;array.association=GX3DE_SCI_ASSOC_CELL;
    array.components=1;array.name_utf8="cell_value";array.values=values.data();array.tuple_count=values.size();
    gx3de_scientific_polydata_spec spec{};spec.struct_size=sizeof spec;spec.points=points.data();spec.point_count=points.size();
    spec.cells=cells.data();spec.cell_count=cells.size();spec.arrays=&array;spec.array_count=1;
    gx3de_object *object=nullptr;check(gx3de_scientific_create_polydata(scene,&spec,&object),"create exact planar cell field");
    applyScientificRoles(ip,object,layer);return object;
}
uint64_t memoryGeometryWorkspace(const ModelResourceLimits& limits) {
    const auto addressable=uint64_t(std::numeric_limits<std::ptrdiff_t>::max());
    return limits.mesh_memory_bytes?std::min(addressable,limits.mesh_memory_bytes):addressable;
}
void chargeGeometryWorkspace(uint64_t& remaining,uint64_t count,size_t itemSize) {
    if(count>remaining/itemSize)throw std::runtime_error("Display geometry exceeds the configured model memory budget");
    remaining-=count*itemSize;
}
gx3de_vec3 readDisplayXYZ(Tcl_Interp* ip,Tcl_Obj* vertex) {
    int count=0;
    Tcl_Obj** xyz=nullptr;
    if(Tcl_ListObjGetElements(ip,vertex,&count,&xyz)!=TCL_OK||count!=3)
        throw std::runtime_error("Display vertex requires XYZ");
    const auto* typedDouble=Tcl_GetObjType("double");
    auto read=[&](Tcl_Obj* value,const char* axis){
        if(value->typePtr!=typedDouble)return number(str(value),axis);
        double component=0;
        if(Tcl_GetDoubleFromObj(ip,value,&component)!=TCL_OK||!std::isfinite(component))
            throw std::runtime_error(std::string("Invalid ")+axis);
        return component;
    };
    return {read(xyz[0],"X"),read(xyz[1],"Y"),read(xyz[2],"Z")};
}

gx3de_object* memoryLines(Tcl_Interp* ip,gx3de_scene* scene,Tcl_Obj* layer,uint64_t remaining,
                          uint64_t* used=nullptr,uint64_t* vertices=nullptr) {
    const auto budget=remaining;
    auto* vertexList=get(ip,layer,"vertices");
    int count=0,pathCount=0,pointCount=0;
    Tcl_Obj **rows=nullptr,**paths=nullptr,**pointIds=nullptr;
    if(!vertexList||Tcl_ListObjGetElements(ip,vertexList,&count,&rows)!=TCL_OK||count<1)
        throw std::runtime_error("Sketch display requires native-projected XYZ vertices");
    if(auto* source=get(ip,layer,"polylines")){
        if(Tcl_ListObjGetElements(ip,source,&pathCount,&paths)!=TCL_OK)
            throw std::runtime_error("Invalid Sketch display paths");
    }
    if(auto* source=get(ip,layer,"points")){
        if(Tcl_ListObjGetElements(ip,source,&pointCount,&pointIds)!=TCL_OK)
            throw std::runtime_error("Invalid Sketch display point cells");
    }
    const bool implicitPoints=pathCount==0&&pointCount==0;
    const uint64_t pointCells=implicitPoints?count:pointCount;
    const uint64_t cellCount=uint64_t(pathCount)+pointCells;
    chargeGeometryWorkspace(remaining,count,2*sizeof(gx3de_vec3));
    chargeGeometryWorkspace(remaining,cellCount,sizeof(gx3de_scientific_cell_input)+sizeof(uint64_t));
    chargeGeometryWorkspace(remaining,pointCells,2*sizeof(uint64_t));
    uint64_t references=pointCells;
    for(int i=0;i<pathCount;++i){
        int length=0;
        if(Tcl_ListObjLength(ip,paths[i],&length)!=TCL_OK||length<2)
            throw std::runtime_error("Sketch display path requires at least two indices");
        chargeGeometryWorkspace(remaining,length,2*sizeof(uint64_t));
        references+=length;
    }
    std::vector<gx3de_vec3> points;
    std::vector<uint64_t> indices;
    std::vector<gx3de_scientific_cell_input> cells;
    points.reserve(count);
    indices.reserve(references);
    cells.reserve(cellCount);
    for(int i=0;i<count;++i)points.push_back(readDisplayXYZ(ip,rows[i]));
    auto appendCell=[&](uint32_t type,size_t offset){
        gx3de_scientific_cell_input cell{};
        cell.struct_size=sizeof cell;
        cell.type=type;
        cell.point_ids=indices.data()+offset;
        cell.point_count=indices.size()-offset;
        cells.push_back(cell);
    };
    auto appendIndex=[&](Tcl_Obj* value){
        const auto index=integer(str(value),"Sketch display index");
        if(index>=points.size())throw std::runtime_error("Sketch display index outside vertices");
        indices.push_back(index);
    };
    for(int i=0;i<pathCount;++i){
        int length=0;
        Tcl_Obj** ids=nullptr;
        if(Tcl_ListObjGetElements(ip,paths[i],&length,&ids)!=TCL_OK)
            throw std::runtime_error("Invalid Sketch display path");
        const size_t offset=indices.size();
        for(int j=0;j<length;++j)appendIndex(ids[j]);
        appendCell(GX3DE_SCI_CELL_POLYLINE,offset);
    }
    for(size_t i=0;i<pointCells;++i){
        const size_t offset=indices.size();
        if(implicitPoints)indices.push_back(i);
        else appendIndex(pointIds[i]);
        appendCell(GX3DE_SCI_CELL_VERTEX,offset);
    }
    gx3de_scientific_polydata_spec spec{};
    spec.struct_size=sizeof spec;
    spec.points=points.data();spec.point_count=points.size();
    spec.cells=cells.data();spec.cell_count=cells.size();
    gx3de_object* object=nullptr;
    check(gx3de_scientific_create_polydata(scene,&spec,&object),"create native Sketch display");
    if(used)*used=budget-remaining;
    if(vertices)*vertices=count;
    return object;
}
#include "gx3de_sketch_resources_exp01.inc"
void fillScene(Tcl_Interp *ip,State &state,Tcl_Obj *scene,bool preview) {
    Tcl_Obj *layers=get(ip,scene,"layers"),*view=get(ip,scene,"view");
    if(!layers||!view) throw std::runtime_error("Viewer scene is incomplete");
    std::vector<Layer> ordered;Tcl_DictSearch search;Tcl_Obj *key=nullptr,*value=nullptr;int done=0;
    if(Tcl_DictObjFirst(ip,layers,&search,&key,&value,&done)!=TCL_OK)throw std::runtime_error("Invalid Viewer layers");
    while(!done) {ordered.push_back({str(key),value,std::stoll(field(ip,value,"layer_order"))});Tcl_DictObjNext(&search,&key,&value,&done);}Tcl_DictObjDone(&search);
    std::sort(ordered.begin(),ordered.end(),[](const Layer &a,const Layer &b){return a.order<b.order||(a.order==b.order&&a.id<b.id);});
    const auto animatedFrames=timelineFrameIds(ip,view);
    for(const auto &layer:ordered) {
        if(std::find(animatedFrames.begin(),animatedFrames.end(),layer.id)!=animatedFrames.end())continue;
        bool visible=yes(field(ip,layer.value,"visible"));double opacity=number(field(ip,layer.value,"opacity"),"opacity");
        try {
            if(field(ip,layer.value,"source_mode")=="dataset") {gx3de_object *object=datasetObject(ip,state.scene,layer.value,state.scientificInput);state.add(ip,object,layer.id,layer.value,visible,opacity);}
            else if(field(ip,layer.value,"source_mode")=="cell_field") {
                gx3de_object *object=cellFieldObject(ip,state.scene,layer.value);
                state.add(ip,object,layer.id,layer.value,visible,opacity);
            } else if(field(ip,layer.value,"source_mode")=="memory_geometry") {
                auto remaining=memoryGeometryWorkspace(state.modelResources);
                if(get(ip,layer.value,"polylines")||get(ip,layer.value,"points")) {
                    // Authoritative definitions stay in Native2D. This bounded
                    // native projection is presentation, never replacement CAD.
                    auto* object=memoryLines(ip,state.scene,layer.value,remaining);
                    state.add(ip,object,layer.id,layer.value,visible,opacity);continue;
                }
                // Display-only geometry enters the same public native mesh ABI.
                // It has no Dataset identity, path, publication or CAD authority.
                Tcl_Obj *vertices=get(ip,layer.value,"vertices"),*triangles=get(ip,layer.value,"triangles");
                int nv=0,nt=0;Tcl_Obj **vv=nullptr,**tt=nullptr;
                if(!vertices||!triangles||Tcl_ListObjGetElements(ip,vertices,&nv,&vv)!=TCL_OK||
                   Tcl_ListObjGetElements(ip,triangles,&nt,&tt)!=TCL_OK||nv<3||nt<1)
                    throw std::runtime_error("RAM geometry requires at least three vertices and one triangle");
                chargeGeometryWorkspace(remaining,nv,2*sizeof(gx3de_vec3));
                chargeGeometryWorkspace(remaining,nt,6*sizeof(uint32_t));
                std::vector<gx3de_vec3> points;
                std::vector<uint32_t> indices;
                points.reserve(nv);
                indices.reserve(size_t(nt)*3);
                for(int i=0;i<nv;++i)points.push_back(readDisplayXYZ(ip,vv[i]));
                for(int i=0;i<nt;++i) {
                    int n=0;Tcl_Obj **ids=nullptr;
                    if(Tcl_ListObjGetElements(ip,tt[i],&n,&ids)!=TCL_OK||n!=3)throw std::runtime_error("RAM triangle requires three indices");
                    for(int j=0;j<3;++j) {auto id=integer(str(ids[j]),"RAM triangle index");
                        if(id>=static_cast<uint64_t>(nv))throw std::runtime_error("RAM triangle index outside vertices");
                        indices.push_back(static_cast<uint32_t>(id));}
                }
                gx3de_object *object=nullptr;
                check(gx3de_object_create_mesh(state.scene,points.data(),points.size(),indices.data(),nt,&object),"create RAM display mesh");
                state.add(ip,object,layer.id,layer.value,visible,opacity);
            } else importArtifact(ip,state,layer.id,layer.value,visible,opacity,preview&&field(ip,layer.value,"texture").empty());
        } catch(const std::exception &e) {
            std::string source=field(ip,layer.value,"source_mode")=="artifact"?field(ip,layer.value,"resource_path"):field(ip,layer.value,"dataset_id");
            throw std::runtime_error("3D layer "+layer.id+" ("+source+"): "+e.what());
        }
    }
    gx3de_camera camera{};camera.struct_size=sizeof camera;check(gx3de_view_get_camera(state.view,&camera),"read camera");
    camera.position=vec(field(ip,view,"camera_position"),"camera position");camera.target=vec(field(ip,view,"camera_target"),"camera target");camera.up=vec(field(ip,view,"camera_up"),"camera up");camera.orthographic=field(ip,view,"projection")=="orthographic";
    if(camera.position.x==0&&camera.position.y==0&&camera.position.z==1&&
       camera.target.x==0&&camera.target.y==0&&camera.target.z==0&&!state.objects.empty()) {
        gx3de_bounds all{};bool have=false;
        for(const auto &entry:state.objects) {
            uint32_t visible=0;if(gx3de_object_get_visible(entry.first,&visible)!=GX3DE_OK||!visible)continue;
            gx3de_bounds one{};if(gx3de_object_bounds(entry.first,1,&one)!=GX3DE_OK)continue;
            if(!have){all=one;have=true;}
            else {all.min.x=std::min(all.min.x,one.min.x);all.min.y=std::min(all.min.y,one.min.y);all.min.z=std::min(all.min.z,one.min.z);
                  all.max.x=std::max(all.max.x,one.max.x);all.max.y=std::max(all.max.y,one.max.y);all.max.z=std::max(all.max.z,one.max.z);}
        }
        if(have) {
            camera.target={(all.min.x+all.max.x)/2,(all.min.y+all.max.y)/2,(all.min.z+all.max.z)/2};
            double dx=all.max.x-all.min.x,dy=all.max.y-all.min.y,dz=all.max.z-all.min.z;
            double radius=std::max(1.0,std::sqrt(dx*dx+dy*dy+dz*dz));
            camera.position={camera.target.x+radius*1.5,camera.target.y+radius*1.5,camera.target.z+radius*1.5};
            camera.up={0,0,1};camera.near_clip=std::max(0.001,radius*0.01);camera.far_clip=std::max(1000.0,radius*10);
            state.autoFitted=true;
        }
    }
    if(!field(ip,view,"vertical_fov_degrees").empty())camera.vertical_fov_degrees=number(field(ip,view,"vertical_fov_degrees"),"camera FOV");
    if(!field(ip,view,"near_clip").empty()&&number(field(ip,view,"near_clip"),"near clip")>0)camera.near_clip=number(field(ip,view,"near_clip"),"near clip");
    if(!field(ip,view,"far_clip").empty()&&number(field(ip,view,"far_clip"),"far clip")>0)camera.far_clip=number(field(ip,view,"far_clip"),"far clip");
    check(gx3de_view_set_camera(state.view,&camera),"set camera");
    state.opticalZoom=yes(field(ip,view,"optical_zoom"));
    state.initialFov=camera.vertical_fov_degrees;
    if(yes(field(ip,view,"initial_fit_scene")))
        check(gx3de_view_camera_preset(state.view,GX3DE_CAMERA_FIT_SCENE,nullptr),"fit prepared scientific scene");
    if(!field(ip,view,"orthographic_height").empty()&&number(field(ip,view,"orthographic_height"),"orthographic height")>0)check(gx3de_view_orthographic_height_set(state.view,number(field(ip,view,"orthographic_height"),"orthographic height")),"physical orthographic height");
    gx3de_view_axes axes{};axes.struct_size=sizeof axes;
    axes.show_world=yes(field(ip,view,"axes_world"));
    axes.size_pixels=number(field(ip,view,"axes_size_pixels"),"axes size");
    std::string localAxes=field(ip,view,"axes_local_layer");
    if(!localAxes.empty()) {
        auto found=std::find_if(state.objects.begin(),state.objects.end(),[&](const auto &item){return item.second==localAxes;});
        if(found==state.objects.end())throw std::runtime_error("Local axes layer is missing: "+localAxes);
        axes.show_local=1;axes.local_object=found->first;
    }
    check(gx3de_view_axes_set(state.view,&axes),"set coordinate axes");
    gx3de_orientation_indicator indicator{};indicator.struct_size=sizeof indicator;
    check(gx3de_view_orientation_indicator_get(state.view,&indicator),"get orientation indicator");
    indicator.visible=yes(field(ip,view,"orientation_indicator_visible"));
    check(gx3de_view_orientation_indicator_set(state.view,&indicator),"set orientation indicator");
    gx3de_view_background background{};background.struct_size=sizeof background;
    background.gradient=yes(field(ip,view,"background_gradient"));
    background.top=rgb(field(ip,view,"background_rgb"),"background RGB");
    background.bottom=rgb(field(ip,view,"background_bottom_rgb"),"background bottom RGB");
    // The GUI primary colour owns a flat backdrop. Keep its stored secondary
    // colour for later gradients; native flat rendering uses the bottom slot.
    if(!background.gradient)background.bottom=background.top;
    check(gx3de_view_background_set(state.view,&background),"set view background");
    gx3de_view_lighting lighting{};lighting.struct_size=sizeof lighting;
    lighting.enabled=yes(field(ip,view,"lighting"));
    lighting.ambient=number(field(ip,view,"lighting_ambient"),"lighting ambient");
    lighting.diffuse=number(field(ip,view,"lighting_diffuse"),"lighting diffuse");
    lighting.specular=number(field(ip,view,"lighting_specular"),"lighting specular");
    lighting.light_count=1;
    lighting.lights[0].direction=vec(field(ip,view,"lighting_direction"),"light direction");
    lighting.lights[0].color=rgb(field(ip,view,"lighting_color"),"light color");
    lighting.lights[0].intensity=number(field(ip,view,"lighting_intensity"),"light intensity");
    std::string lightsText=field(ip,view,"lighting_lights");
    if(!lightsText.empty()) {
        auto lights=split(lightsText,';');if(lights.size()>4)throw std::runtime_error("At most four lights are supported");
        lighting.light_count=static_cast<uint32_t>(lights.size());
        for(size_t i=0;i<lights.size();++i) {
            auto value=split(lights[i],',');if(value.size()!=7)throw std::runtime_error("Directional light needs seven values");
            lighting.lights[i].direction={number(value[0],"light dx"),number(value[1],"light dy"),number(value[2],"light dz")};
            lighting.lights[i].color={number(value[3],"light red"),number(value[4],"light green"),number(value[5],"light blue")};
            lighting.lights[i].intensity=number(value[6],"light intensity");
        }
    }
    check(gx3de_view_lighting_set(state.view,&lighting),"set view lighting");
    std::string boxText=field(ip,view,"clip_box");
    if(!boxText.empty()) {
        auto parts=split(boxText,';');if(parts.size()!=6)throw std::runtime_error("Clip box requires six values");
        gx3de_view_clip_box box{};box.struct_size=sizeof box;box.enabled=1;
        box.world_bounds.min={number(parts[0],"clip min X"),number(parts[1],"clip min Y"),number(parts[2],"clip min Z")};
        box.world_bounds.max={number(parts[3],"clip max X"),number(parts[4],"clip max Y"),number(parts[5],"clip max Z")};
        check(gx3de_view_clip_box_set(state.view,&box),"set clipping box");
    }
    std::string clips=field(ip,view,"clipping_planes");uint32_t slot=0;
    if(!clips.empty()) for(const auto &clipText:split(clips,';')) {
        if(slot>=GX3DE_MAX_VIEW_CLIP_PLANES)throw std::runtime_error("Too many clipping planes");
        auto p=split(clipText,',');if(p.size()!=4)throw std::runtime_error("Invalid clipping plane");
        double nx=number(p[0],"clip nx"),ny=number(p[1],"clip ny"),nz=number(p[2],"clip nz"),d=number(p[3],"clip d");
        double n2=nx*nx+ny*ny+nz*nz;if(n2<=0)throw std::runtime_error("Zero clipping normal");
        gx3de_view_clip_plane clip{};clip.struct_size=sizeof clip;clip.enabled=1;clip.keep_positive=1;clip.normal={nx,ny,nz};clip.origin={-d*nx/n2,-d*ny/n2,-d*nz/n2};
        check(gx3de_view_clip_plane_set(state.view,slot++,&clip),"set clipping plane");
    }
    if(yes(field(ip,view,"working_plane_visible"))) {
        auto origin=vec(field(ip,view,"working_plane_origin"),"working plane origin");
        auto normal=vec(field(ip,view,"working_plane_normal"),"working plane normal");
        auto u=vec(field(ip,view,"working_plane_u_axis"),"working plane U");
        gx3de_plane *plane=nullptr;check(gx3de_plane_create(state.scene,origin,normal,u,&plane),"create working plane");
        check(gx3de_view_set_working_plane(state.view,plane),"set working plane");
    }
    sceneTimeline(ip,state,scene,view);
    sceneAnnotations(ip,state,view);
    std::string referenceMarker=field(ip,view,"axes_reference_marker");
    if(!referenceMarker.empty()) {
        auto found=std::find_if(state.annotationAnchors.begin(),state.annotationAnchors.end(),
            [&](const auto &item){return item.first==referenceMarker;});
        if(found==state.annotationAnchors.end())throw std::runtime_error("Reference axes marker is missing: "+referenceMarker);
        axes.show_reference=1;axes.reference_axis=found->second;
        check(gx3de_view_axes_set(state.view,&axes),"set reference axes");
    }
    sceneCurves(ip,state,view);
    restoreSketchResources(ip,state);
}
void error(Tcl_Interp *ip,const std::exception &e) {Tcl_SetObjResult(ip,Tcl_NewStringObj(e.what(),-1));}
uint32_t graphicsLod(const std::string& value) {
    if(value=="Preview")return GX3DE_LOD_PREVIEW;
    if(value=="Low")return GX3DE_LOD_LOW;
    if(value=="Medium")return GX3DE_LOD_MEDIUM;
    if(value=="High")return GX3DE_LOD_HIGH;
    if(value=="Full")return GX3DE_LOD_FULL;
    throw std::runtime_error("Invalid graphics LOD: "+value);
}
void applyGraphicsPolicy(Tcl_Interp* ip,gx3de_engine* engine,Tcl_Obj* settings,
                         State* active=nullptr) {
    const auto input_limits=scientificInputLimits(ip,settings);
    const auto model_limits=modelResourceLimits(ip,settings);
    if(active){
        active->scientificInput=input_limits;
        active->modelResources=model_limits;
    }
    if(!settings)return;
    applyInputLimits(engine,input_limits);
    const auto resource_limit=[&](const char* key,uint64_t fallback){
        const auto value=field(ip,settings,key);
        return value.empty()?fallback:integer(value,key);
    };
    check(gx3de_engine_pass_resources_set(engine,resource_limit("shadow_map_side",0),
        resource_limit("maximum_peels",64)),"apply shadow and translucency resources");
    check(gx3de_engine_glyph_batch_instances_set(engine,resource_limit("glyph_batch_instances",0)),
        "apply glyph instance group capacity");
    check(gx3de_engine_overlay_resources_set(engine,resource_limit("overlay_markers",32768),
        resource_limit("overlay_measurements",32768),resource_limit("overlay_gizmos",1024),
        resource_limit("overlay_segments",4000000)),"apply overlay resource budgets");
    check(gx3de_engine_brep_display_budgets_set(engine,model_limits.tessellation_triangles,
        model_limits.tessellation_bytes),"apply B-Rep display mesh budgets");
    gx3de_graphics_policy policy{};policy.struct_size=sizeof policy;
    check(gx3de_engine_graphics_policy_get(engine,&policy),"read graphics policy");
    const auto execution=field(ip,settings,"execution");
    if(execution=="Auto")policy.execution=GX3DE_GRAPHICS_AUTO;
    else if(execution=="Hardware")policy.execution=GX3DE_GRAPHICS_HARDWARE;
    else if(execution=="Software")policy.execution=GX3DE_GRAPHICS_SOFTWARE;
    else throw std::runtime_error("Invalid graphics execution mode");
    policy.normal_lod=graphicsLod(field(ip,settings,"normal_quality"));
    policy.interaction_lod_enabled=field(ip,settings,"interaction_lod")=="On";
    policy.interaction_lod=graphicsLod(field(ip,settings,"interaction_quality"));
    const auto msaa=field(ip,settings,"msaa");
    if(msaa=="Off")policy.quality.msaa_samples=0;
    else if(msaa=="2x")policy.quality.msaa_samples=2;
    else if(msaa=="4x")policy.quality.msaa_samples=4;
    else if(msaa=="8x")policy.quality.msaa_samples=8;
    else throw std::runtime_error("Invalid MSAA setting");
    const auto transparency=field(ip,settings,"transparency");
    if(transparency=="Standard")policy.quality.transparency_mode=GX3DE_TRANSPARENCY_ALPHA_FALLBACK;
    else if(transparency=="Depth peeling")policy.quality.transparency_mode=GX3DE_TRANSPARENCY_DEPTH_PEEL;
    else throw std::runtime_error("Invalid transparency setting");
    const auto shadows=field(ip,settings,"shadow_rendering");
    if(shadows=="Off")policy.shadow_policy=GX3DE_SHADOW_OFF;
    else if(shadows=="Opaque objects only")policy.shadow_policy=GX3DE_SHADOW_OPAQUE_ONLY;
    else if(shadows=="Opaque and translucent objects")policy.shadow_policy=GX3DE_SHADOW_FULL;
    else throw std::runtime_error("Invalid shadow rendering setting");
    policy.export_supersampling=static_cast<uint32_t>(integer(field(ip,settings,"export_supersampling"),"export supersampling"));
    policy.display_triangle_budget=integer(field(ip,settings,"display_triangle_budget"),"display triangle budget");
    policy.gpu_budget_bytes=integer(field(ip,settings,"gpu_budget_bytes"),"GPU resource budget");
    policy.worker_rss_budget_bytes=integer(field(ip,settings,"worker_rss_budget_mib"),"worker RSS budget")*1048576;
    policy.worker_address_space_budget_bytes=integer(field(ip,settings,"worker_address_space_budget_mib"),"worker address-space budget")*1048576;
    const auto lod_entries=field(ip,settings,"lod_cache_entries");
    const auto lod_mib=field(ip,settings,"lod_cache_mib");
    const auto cache_entries=lod_entries.empty()?4096:integer(lod_entries,"LOD cache entries");
    const auto cache_mib=lod_mib.empty()?4096:integer(lod_mib,"LOD cache budget");
    const auto mesh_payload=field(ip,settings,"mesh_cache_payload_mib");
    const auto scientific_payload=field(ip,settings,"scientific_cache_payload_mib");
    const auto mesh_mib=mesh_payload.empty()?0:integer(mesh_payload,"mesh disk cache payload limit");
    const auto scientific_mib=scientific_payload.empty()?0:integer(scientific_payload,"scientific disk cache payload limit");
    if(std::max({cache_mib,mesh_mib,scientific_mib})>UINT64_MAX/1048576)
        throw std::runtime_error("Invalid cache budget");
    check(gx3de_engine_graphics_policy_set(engine,&policy),"apply graphics policy");
    check(gx3de_engine_display_lod_cache_set(engine,cache_entries,cache_mib*1048576),"apply display LOD cache limits");
    const auto frame_text=field(ip,settings,"framebuffer_mib");
    if(!frame_text.empty()){
        const auto frame_mib=integer(frame_text,"RGBA frame budget");
        if(frame_mib>UINT64_MAX/1048576)throw std::runtime_error("RGBA frame budget cannot be represented");
        check(gx3de_engine_framebuffer_budget_set(engine,frame_mib*1048576),"apply RGBA frame budget");
    }
    const auto texture_source_text=field(ip,settings,"texture_source_mib");
    const auto texture_decode_text=field(ip,settings,"texture_decode_mib");
    if(!texture_source_text.empty()||!texture_decode_text.empty()){
        const auto encoded=texture_source_text.empty()?512:integer(texture_source_text,"encoded texture budget");
        const auto decoded=texture_decode_text.empty()?1024:integer(texture_decode_text,"decoded texture budget");
        if(encoded>UINT64_MAX/1048576||decoded>UINT64_MAX/1048576)throw std::runtime_error("Texture budget cannot be represented");
        check(gx3de_engine_texture_budgets_set(engine,encoded*1048576,decoded*1048576),"apply texture budgets");
    }
    struct ScientificLimit {const char* key;uint64_t fallback;};
    constexpr ScientificLimit scientific_limits[]{
        {"scientific_input_elements",8000000},
        {"scientific_surface_elements",16000000},
        {"scientific_volume_points",10000000},
        {"scientific_tube_lines",300000},
        {"scientific_tube_points",600000},
        {"scientific_sphere_glyphs",500000},
        {"scientific_vector_glyphs",200000},
    };
    uint64_t limits[7]{};
    bool has_scientific_limits=false;
    for(size_t i=0;i<7;++i){
        const auto& field_spec=scientific_limits[i];
        const auto value=field(ip,settings,field_spec.key);
        if(!value.empty())has_scientific_limits=true;
        limits[i]=value.empty()?field_spec.fallback:integer(value,field_spec.key);
    }
    if(has_scientific_limits)
        check(gx3de_engine_scientific_display_budgets_set(engine,limits[0],limits[1],limits[2],
            limits[3],limits[4],limits[5],limits[6]),"apply scientific display budgets");
    const auto workers_text=field(ip,settings,"lod_preparation_workers");
    if(!workers_text.empty())check(gx3de_engine_lod_preparation_workers_set(
        engine,integer(workers_text,"geometry preparation workers")),"apply geometry preparation workers");
    check(gx3de_engine_disk_cache_payload_limits_set(engine,mesh_mib*1048576,scientific_mib*1048576),"apply disk cache payload limits");
}
void putRendererInfo(Tcl_Interp* ip,Tcl_Obj* result,gx3de_target* target) {
    gx3de_renderer_device_info device{};device.struct_size=sizeof device;
    check(gx3de_target_renderer_info(target,&device),"query renderer device");
    put(ip,result,"backend",Tcl_NewStringObj(device.backend==GX3DE_RENDER_BACKEND_D3D11?"D3D11":"OpenGL",-1));
    put(ip,result,"execution",Tcl_NewStringObj(device.execution==GX3DE_RENDER_EXECUTION_HARDWARE?"Hardware":
        (device.execution==GX3DE_RENDER_EXECUTION_SOFTWARE?"Software":"Unknown"),-1));
    put(ip,result,"device",Tcl_NewStringObj(device.adapter,-1));
    put(ip,result,"driver",Tcl_NewStringObj(device.driver,-1));
    put(ip,result,"fallback_reason",Tcl_NewStringObj(device.fallback_reason,-1));
}
// Bounded frame receipts only: no trace stream, polling or renderer changes.
// Native render is a wall-clock API span; PNG includes readback and encoding.
struct FrameTiming {
    using Clock=std::chrono::steady_clock;
    Clock::time_point previous=Clock::now();
    double stages[3]{};
    void split(unsigned stage) {
        const auto now=Clock::now();
        stages[stage]=std::chrono::duration<double,std::milli>(now-previous).count();
        previous=now;
    }
    void append(Tcl_Interp* ip,Tcl_Obj* result) const {
        auto* timings=Tcl_NewDictObj();
        const char* keys[]={"prepare","native_render","png_write"};
        for(unsigned i=0;i<3;++i)put(ip,timings,keys[i],Tcl_NewDoubleObj(stages[i]));
        put(ip,result,"timings_ms",timings);
    }
};
#include "native3d_scientific_figure_tcl_v1.inc"
int render(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=6){Tcl_WrongNumArgs(ip,1,args,"scene png width height preview|full");return TCL_ERROR;}
    FrameTiming timing;
    auto &state=*static_cast<State*>(data);state.clearRender();
    try {
        std::string path=str(args[2]);uint64_t width=integer(str(args[3]),"width"),height=integer(str(args[4]),"height");
        if(width<16||height<16||width>INT_MAX||height>INT_MAX)throw std::runtime_error("Viewport dimensions cannot be represented");
        check(gx3de_engine_create(&state.engine),"create engine");
        applyGraphicsPolicy(ip,state.engine,get(ip,args[1],"graphics_policy"),&state);
        check(gx3de_scene_create(state.engine,&state.scene),"create scene");
        std::string cacheNamespace=field(ip,args[1],"session_namespace");
        if(!cacheNamespace.empty())check(gx3de_engine_set_cache_namespace(state.engine,cacheNamespace.c_str()),"set Session cache namespace");
        std::string cacheRoot=field(ip,args[1],"cache_root");
        if(!cacheRoot.empty()) {
            check(gx3de_engine_set_mesh_cache_root(state.engine,cacheRoot.c_str()),"set mesh cache root");
            check(gx3de_engine_set_scientific_cache_root(state.engine,cacheRoot.c_str()),"set scientific cache root");
        }
        check(gx3de_view_create(state.scene,&state.view),"create view");
        gx3de_navcube_state cube{};cube.struct_size=sizeof cube;
        check(gx3de_view_navcube_get(state.view,&cube),"query Navigation Cube");
        cube.visible=str(args[5])=="compact"||field(ip,get(ip,args[1],"view"),"navigation_cube_visible")=="0"?0:1;cube.corner=GX3DE_NAVCUBE_TOP_RIGHT;
        // Preview presentation only; use the proven Native cube and hit regions.
        if(str(args[5])=="preview") {cube.size_pixels=80;cube.margin_pixels=40;}
        check(gx3de_view_navcube_set(state.view,&cube),"show Navigation Cube");
        if(state.nativePresentationWindow)
            check(gx3de_target_create_native(state.engine,GX3DE_NATIVE_WINDOW_X11,state.nativePresentationWindow,
                static_cast<uint32_t>(width),static_cast<uint32_t>(height),&state.target),"create embedded X11 target");
        else
            check(gx3de_target_create_headless(state.engine,static_cast<uint32_t>(width),static_cast<uint32_t>(height),&state.target),"create pixel target");
        check(gx3de_viewport_create(state.target,state.view,0,0,static_cast<uint32_t>(width),static_cast<uint32_t>(height),&state.viewport),"create viewport");
        std::string stage=str(args[5]);if(stage!="preview"&&stage!="full"&&stage!="compact")throw std::runtime_error("Invalid render stage");
        fillScene(ip,state,args[1],stage=="preview");
        if(get(ip,args[1],"logical_focus"))logicalFocus(ip,state,get(ip,args[1],"logical_focus"));
        scientificFigure(ip,state,get(ip,args[1],"scientific_figure"));
        timing.split(0);
        checkRender(state.target,gx3de_target_render(state.target),"render scene");timing.split(1);
        check(presentationPng(state,path.c_str()),"write PNG");timing.split(2);
        Tcl_Obj *result=Tcl_NewDictObj();put(ip,result,"object_count",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(state.objects.size())));put(ip,result,"path",Tcl_NewStringObj(path.c_str(),-1));
        timing.append(ip,result);
        put(ip,result,"auto_fitted",Tcl_NewIntObj(state.autoFitted?1:0));
        put(ip,result,"stage",Tcl_NewStringObj(stage.c_str(),-1));
        put(ip,result,"navcube_size_pixels",Tcl_NewIntObj(cube.size_pixels));
        put(ip,result,"navcube_margin_pixels",Tcl_NewIntObj(cube.margin_pixels));
        gx3de_render_resource_info resource{};resource.struct_size=sizeof resource;
        check(gx3de_target_render_resource_info_get(state.target,&resource),"query renderer resources");
        put(ip,result,"gpu_estimated_bytes",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(resource.gpu_estimated_bytes)));
        put(ip,result,"gpu_budget_bytes",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(resource.gpu_budget_bytes)));
        put(ip,result,"gpu_accounting",Tcl_NewStringObj(resource.gpu_accounting==GX3DE_RESOURCE_ESTIMATED?"estimated":"unavailable",-1));
        put(ip,result,"gpu_measured_accounting",Tcl_NewStringObj(resource.measured_accounting==GX3DE_RESOURCE_MEASURED?"measured":"unavailable",-1));
        put(ip,result,"gpu_measured_bytes",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(resource.gpu_measured_bytes)));
        putRendererInfo(ip,result,state.target);
        {
            gx3de_camera camera{};camera.struct_size=sizeof camera;check(gx3de_view_get_camera(state.view,&camera),"query fitted camera");
            put(ip,result,"camera_position",vecObj(camera.position));put(ip,result,"camera_target",vecObj(camera.target));put(ip,result,"camera_up",vecObj(camera.up));
            put(ip,result,"projection",Tcl_NewStringObj(camera.orthographic?"orthographic":"perspective",-1));
            put(ip,result,"vertical_fov_degrees",Tcl_NewDoubleObj(camera.vertical_fov_degrees));
            put(ip,result,"near_clip",Tcl_NewDoubleObj(camera.near_clip));put(ip,result,"far_clip",Tcl_NewDoubleObj(camera.far_clip));
        }
        Tcl_Obj *summaries=Tcl_NewListObj(0,nullptr);
        for(const auto &entry:state.objects) {
            Tcl_Obj *item=Tcl_NewDictObj();
            put(ip,item,"layer",Tcl_NewStringObj(entry.second.c_str(),-1));
            gx3de_bounds bounds{};
            if(gx3de_object_bounds(entry.first,1,&bounds)==GX3DE_OK) {
                put(ip,item,"bounds_min",vecObj(bounds.min));put(ip,item,"bounds_max",vecObj(bounds.max));
            }
            uint64_t vertices=0,triangles=0;
            if(gx3de_object_counts(entry.first,&vertices,&triangles)==GX3DE_OK) {
                put(ip,item,"vertices",Tcl_NewWideIntObj(vertices));put(ip,item,"triangles",Tcl_NewWideIntObj(triangles));
            }
            gx3de_scientific_info sci{};sci.struct_size=sizeof sci;
            if(gx3de_scientific_info_get(entry.first,&sci)==GX3DE_OK) {
                put(ip,item,"points",Tcl_NewWideIntObj(sci.point_count));put(ip,item,"cells",Tcl_NewWideIntObj(sci.cell_count));
                Tcl_Obj *arrays=Tcl_NewListObj(0,nullptr);
                for(uint64_t i=0;i<sci.array_count;++i) {
                    gx3de_scientific_array_info a{};a.struct_size=sizeof a;
                    check(gx3de_scientific_array_info_get(entry.first,i,&a),"inspect field array");
                    Tcl_Obj *array=Tcl_NewDictObj();
                    put(ip,array,"name",Tcl_NewStringObj(a.name_utf8,-1));
                    put(ip,array,"components",Tcl_NewIntObj(a.components));
                    put(ip,array,"association",Tcl_NewIntObj(a.association));
                    put(ip,array,"tuples",Tcl_NewWideIntObj(a.tuple_count));
                    Tcl_ListObjAppendElement(ip,arrays,array);
                }
                put(ip,item,"arrays",arrays);
            }
            Tcl_ListObjAppendElement(ip,summaries,item);
        }
        put(ip,result,"geometry",summaries);
        Tcl_SetObjResult(ip,result);return TCL_OK;
    } catch(const std::exception &e) {state.clearRender();error(ip,e);return TCL_ERROR;}
}
int capabilities(ClientData,Tcl_Interp*ip,int argc,Tcl_Obj*const args[]){
    if(argc!=1){Tcl_WrongNumArgs(ip,1,args,"");return TCL_ERROR;}
    Tcl_SetObjResult(ip,Tcl_NewStringObj("managed_planar_texture exact_planar_cell_field pick_frame cad_sketch_memory_polylines cad_projection_snapshot_v1 batched_camera_navigation fast_png_frames",-1));return TCL_OK;
}
// Use the same scientific object constructor as rendering without changing the
// visible scene. The temporary engine owns the scene and any partially built object.
int validateDatasetLayer(ClientData,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=2){Tcl_WrongNumArgs(ip,1,args,"prepared Dataset layer");return TCL_ERROR;}
    gx3de_engine *engine=nullptr;
    try {
        check(gx3de_engine_create(&engine),"create Dataset validation engine");
        gx3de_scene *scene=nullptr;
        check(gx3de_scene_create(engine,&scene),"create Dataset validation scene");
        const auto limits=scientificInputLimits(ip,get(ip,args[1],"graphics_policy"));
        applyInputLimits(engine,limits);
        datasetObject(ip,scene,args[1],limits);
        gx3de_engine_destroy(engine);
        return TCL_OK;
    } catch(const std::exception &problem) {
        if(engine)gx3de_engine_destroy(engine);
        error(ip,problem);
        return TCL_ERROR;
    }
}
int graphicsProbe(ClientData,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]) {
    if(argc!=2){Tcl_WrongNumArgs(ip,1,args,"graphics policy");return TCL_ERROR;}
    gx3de_engine* engine=nullptr;gx3de_scene* scene=nullptr;gx3de_view* view=nullptr;
    gx3de_target* target=nullptr;gx3de_viewport* viewport=nullptr;
    try {
        check(gx3de_engine_create(&engine),"create graphics probe engine");
        applyGraphicsPolicy(ip,engine,args[1]);
        check(gx3de_scene_create(engine,&scene),"create graphics probe scene");
        check(gx3de_view_create(scene,&view),"create graphics probe view");
        check(gx3de_target_create_headless(engine,64,64,&target),"create graphics probe target");
        check(gx3de_viewport_create(target,view,0,0,64,64,&viewport),"create graphics probe viewport");
        checkRender(target,gx3de_target_render(target),"check Native 3D renderer");
        Tcl_Obj* result=Tcl_NewDictObj();putRendererInfo(ip,result,target);
        gx3de_render_resource_info resource{};resource.struct_size=sizeof resource;
        check(gx3de_target_render_resource_info_get(target,&resource),"query graphics probe resources");
        put(ip,result,"gpu_accounting",Tcl_NewStringObj(resource.gpu_accounting==GX3DE_RESOURCE_ESTIMATED?"estimated":"unavailable",-1));
        put(ip,result,"gpu_measured_accounting",Tcl_NewStringObj(resource.measured_accounting==GX3DE_RESOURCE_MEASURED?"measured":"unavailable",-1));
        put(ip,result,"gpu_estimated_bytes",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(resource.gpu_estimated_bytes)));
        put(ip,result,"gpu_measured_bytes",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(resource.gpu_measured_bytes)));
        put(ip,result,"gpu_budget_bytes",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(resource.gpu_budget_bytes)));
        gx3de_engine_destroy(engine);Tcl_SetObjResult(ip,result);return TCL_OK;
    }catch(const std::exception& e){if(engine)gx3de_engine_destroy(engine);error(ip,e);return TCL_ERROR;}
}
int presentationUpdate(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]){
 if(argc!=4){Tcl_WrongNumArgs(ip,1,args,"layer fields png");return TCL_ERROR;}
 auto& state=*static_cast<State*>(data);
 struct Saved {gx3de_object* object;gx3de_object_style style;uint32_t visible;double opacity;};std::vector<Saved> saved;
 try {
  if(!state.view||!state.target)throw std::runtime_error("Render before updating presentation");
  auto id=str(args[1]);auto* fields=args[2];
  for(auto& item:state.objects)if(item.second==id){Saved previous{};previous.object=item.first;previous.style.struct_size=sizeof previous.style;check(gx3de_object_style_get(item.first,&previous.style),"capture style");check(gx3de_object_get_visible(item.first,&previous.visible),"capture visibility");check(gx3de_object_get_opacity(item.first,&previous.opacity),"capture opacity");saved.push_back(previous);}
  if(saved.empty())throw std::runtime_error("Layer is stale or unavailable");
  for(auto& previous:saved){auto style=previous.style;
   if(get(ip,fields,"base_color"))style.color=rgb(field(ip,fields,"base_color"),"base color");
   if(get(ip,fields,"line_width"))style.line_width=number(field(ip,fields,"line_width"),"line width");
   if(get(ip,fields,"point_size"))style.point_size=number(field(ip,fields,"point_size"),"point size");
   auto visible=get(ip,fields,"visible")?uint32_t(yes(field(ip,fields,"visible"))):previous.visible;
   auto opacity=get(ip,fields,"opacity")?number(field(ip,fields,"opacity"),"opacity"):previous.opacity;
   check(gx3de_target_object_presentation_set(state.target,previous.object,&style,visible,opacity),"selective object presentation");
  }
  checkRender(state.target,gx3de_target_render(state.target),"render selective presentation");check(presentationPng(state,str(args[3]).c_str()),"write selective presentation");
  auto* result=Tcl_NewDictObj();put(ip,result,"updated_objects",Tcl_NewWideIntObj(saved.size()));put(ip,result,"geometry_rebuilt",Tcl_NewIntObj(0));Tcl_SetObjResult(ip,result);return TCL_OK;
 }catch(const std::exception& e){for(auto& previous:saved){gx3de_object_style_set(previous.object,&previous.style);gx3de_object_set_visible(previous.object,previous.visible);gx3de_object_set_opacity(previous.object,previous.opacity);}error(ip,e);return TCL_ERROR;}
}

#include "gx3de_display_objects.inc"

int focusLogical(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]) {
 if(argc!=3){Tcl_WrongNumArgs(ip,1,args,"reference PNG");return TCL_ERROR;}
 auto& state=*static_cast<State*>(data);
 try {if(!state.view||!state.target)throw std::runtime_error("Render before logical focus");logicalFocus(ip,state,args[1]);checkRender(state.target,gx3de_target_render(state.target),"render logical focus");check(presentationPng(state,str(args[2]).c_str()),"write logical focus");Tcl_SetObjResult(ip,args[1]);return TCL_OK;}catch(const std::exception& e){error(ip,e);return TCL_ERROR;}
}
int textureAnchor(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=6){Tcl_WrongNumArgs(ip,1,args,"x y verified_managed_png width height");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);gx3de_texture *texture=nullptr;gx3de_planar_texture *assignment=nullptr;
    try {
        if(!state.viewport)throw std::runtime_error("Render the actual source geometry before choosing a texture anchor");
        gx3de_pick_hit hit{};hit.struct_size=sizeof hit;
        check(gx3de_viewport_pick(state.viewport,static_cast<uint32_t>(integer(str(args[1]),"x")),static_cast<uint32_t>(integer(str(args[2]),"y")),&hit),"pick texture source face");
        auto found=std::find_if(state.objects.begin(),state.objects.end(),[&](const auto &item){return item.first==hit.object;});
        if(found==state.objects.end())throw std::runtime_error("Picked geometry has no retained layer identity");
        check(gx3de_texture_load_file(state.engine,str(args[3]).c_str(),&texture),"inspect managed anchor image");
        gx3de_planar_texture_spec spec{};spec.struct_size=sizeof spec;spec.width=number(str(args[4]),"texture width");spec.height=number(str(args[5]),"texture height");spec.anchor_u=spec.anchor_v=.5;
        check(gx3de_object_planar_texture_add_from_pick(texture,&hit,&spec,&assignment),"resolve actual source triangle from picked surface");
        check(gx3de_planar_texture_get(assignment,&spec),"read stable source texture anchor");
        Tcl_Obj *reply=Tcl_NewDictObj();put(ip,reply,"layer_id",Tcl_NewStringObj(found->second.c_str(),-1));
        uint64_t occurrence=0;for(auto it=state.objects.begin();it!=found;++it)if(it->second==found->second)++occurrence;
        put(ip,reply,"occurrence_index",Tcl_NewWideIntObj(occurrence));put(ip,reply,"source_triangle",Tcl_NewWideIntObj(spec.source_triangle));put(ip,reply,"local_anchor",vecObj(spec.local_anchor));
        check(gx3de_planar_texture_destroy(assignment),"release temporary anchor resolver");assignment=nullptr;
        check(gx3de_texture_destroy(texture),"release temporary anchor image");texture=nullptr;Tcl_SetObjResult(ip,reply);return TCL_OK;
    }catch(const std::exception &e){if(assignment)gx3de_planar_texture_destroy(assignment);if(texture)gx3de_texture_destroy(texture);error(ip,e);return TCL_ERROR;}
}
int pick(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc<3||argc>5){Tcl_WrongNumArgs(ip,1,args,"x y ?png ?marker??");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        const bool marker=argc<5||yes(str(args[4]));
        if(!state.viewport)throw std::runtime_error("Render a scene before picking");
        uint64_t x=integer(str(args[1]),"x"),y=integer(str(args[2]),"y");
        gx3de_pick_hit hit{};hit.struct_size=sizeof hit;
        gx3de_result result=gx3de_viewport_pick(state.viewport,static_cast<uint32_t>(x),static_cast<uint32_t>(y),&hit);
        Tcl_Obj *reply=Tcl_NewDictObj();
        auto present=[&]() {
            if(argc>=4&&!str(args[3]).empty()) {
                if(marker)checkRender(state.target,gx3de_target_render(state.target),"render picked selection");
                check(presentationPng(state,str(args[3]).c_str()),"write picked selection PNG");
            }
        };
        if(result==GX3DE_NOT_FOUND) {
            if(argc>=4){check(gx3de_view_set_selection(state.view,nullptr),"clear missed selection");state.selectionObject=nullptr;}
            present();put(ip,reply,"hit",Tcl_NewIntObj(0));Tcl_SetObjResult(ip,reply);return TCL_OK;
        }
        check(result,"pick viewport");
        put(ip,reply,"hit",Tcl_NewIntObj(1));
        auto found=std::find_if(state.objects.begin(),state.objects.end(),[&](const auto &item){return item.first==hit.object;});
        put(ip,reply,"layer_id",Tcl_NewStringObj(found==state.objects.end()?"":found->second.c_str(),-1));
        uint64_t occurrence=0;
        if(found!=state.objects.end())for(auto it=state.objects.begin();it!=found;++it)if(it->second==found->second)++occurrence;
        put(ip,reply,"occurrence_index",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(occurrence)));
        put(ip,reply,"world_point",vecObj(hit.world_point));put(ip,reply,"local_point",vecObj(hit.local_point));
        put(ip,reply,"world_normal",vecObj(hit.world_normal));
        put(ip,reply,"cell_index",Tcl_NewWideIntObj(hit.cell_index==UINT64_MAX?-1:static_cast<Tcl_WideInt>(hit.cell_index)));
        put(ip,reply,"point_index",Tcl_NewWideIntObj(hit.point_index==UINT64_MAX?-1:static_cast<Tcl_WideInt>(hit.point_index)));
        uint64_t logical=0;
        if(hit.cell_index!=UINT64_MAX&&gx3de_scientific_logical_id(hit.object,GX3DE_SCI_ASSOC_CELL,hit.cell_index,&logical)==GX3DE_OK)put(ip,reply,"logical_cell_id",Tcl_NewWideIntObj(logical));
        if(hit.point_index!=UINT64_MAX&&gx3de_scientific_logical_id(hit.object,GX3DE_SCI_ASSOC_POINT,hit.point_index,&logical)==GX3DE_OK)put(ip,reply,"logical_point_id",Tcl_NewWideIntObj(logical));
        if(marker) {
            gx3de_anchor *anchor=nullptr;
            check(gx3de_pick_make_anchor(state.viewport,&hit,&anchor),"create selection anchor");
            check(gx3de_view_set_selection(state.view,anchor),"set view selection");
            state.selectionObject=hit.object;
        }
        present();
        Tcl_SetObjResult(ip,reply);return TCL_OK;
    } catch(const std::exception &e) {error(ip,e);return TCL_ERROR;}
}
void adaptNavigationDepthRange(State& state) {
    gx3de_camera camera{};camera.struct_size=sizeof camera;
    check(gx3de_view_get_camera(state.view,&camera),"query camera for clipping");
    const gx3de_vec3 direction{camera.target.x-camera.position.x,
                               camera.target.y-camera.position.y,
                               camera.target.z-camera.position.z};
    const double length=std::hypot(direction.x,direction.y,direction.z);
    if(!std::isfinite(length)||length<=0)return;
    const gx3de_vec3 forward{direction.x/length,direction.y/length,direction.z/length};
    double first=std::numeric_limits<double>::infinity(),last=-first,span=0;
    for(const auto& entry:state.objects) {
        uint32_t visible=0;
        if(gx3de_object_get_visible(entry.first,&visible)!=GX3DE_OK||!visible)continue;
        gx3de_bounds bounds{};
        // World bounds can scan every vertex. Retain them across camera
        // frames and discard them after changes to scene geometry or transforms.
        const auto cached=state.navigationBounds.find(entry.first);
        if(cached!=state.navigationBounds.end())bounds=cached->second;
        else {
            if(gx3de_object_bounds(entry.first,1,&bounds)!=GX3DE_OK)continue;
            if(state.sketchResources.empty())state.navigationBounds.emplace(entry.first,bounds);
        }
        const gx3de_vec3 size{bounds.max.x-bounds.min.x,bounds.max.y-bounds.min.y,bounds.max.z-bounds.min.z};
        const double center=(bounds.min.x-camera.position.x+size.x/2)*forward.x+
                            (bounds.min.y-camera.position.y+size.y/2)*forward.y+
                            (bounds.min.z-camera.position.z+size.z/2)*forward.z;
        const double extent=(size.x*std::abs(forward.x)+size.y*std::abs(forward.y)+size.z*std::abs(forward.z))/2;
        if(center+extent<=0)continue;
        first=std::min(first,center-extent);
        last=std::max(last,center+extent);
        span=std::max(span,std::hypot(size.x,size.y,size.z));
    }
    if(!std::isfinite(first)||!std::isfinite(last))return;
    const double padding=std::max({span*0.05,last*1e-6,1e-12});
    const double nearClip=std::max({first-padding,last*1e-7,1e-12});
    const double farClip=last+padding;
    if(!std::isfinite(farClip)||farClip<=nearClip)return;
    camera.near_clip=nearClip;
    camera.far_clip=farClip;
    // Applying a camera resets the cube's active face. Keep the current
    // interaction state when changing only depth.
    gx3de_navcube_state cube{};cube.struct_size=sizeof cube;
    check(gx3de_view_navcube_get(state.view,&cube),"query cube before clipping adjustment");
    check(gx3de_view_set_camera(state.view,&camera),"adjust interactive camera clipping");
    check(gx3de_view_navcube_set(state.view,&cube),"retain cube state after clipping adjustment");
}
void cameraDepthFields(Tcl_Interp* ip,Tcl_Obj* result,const gx3de_camera& camera) {
    put(ip,result,"projection",Tcl_NewStringObj(camera.orthographic?"orthographic":"perspective",-1));
    put(ip,result,"vertical_fov_degrees",Tcl_NewDoubleObj(camera.vertical_fov_degrees));
    put(ip,result,"near_clip",Tcl_NewDoubleObj(camera.near_clip));
    put(ip,result,"far_clip",Tcl_NewDoubleObj(camera.far_clip));
}
int preset(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=6){Tcl_WrongNumArgs(ip,1,args,"preset layer_id png width height");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.view||!state.target)throw std::runtime_error("Render a scene before changing camera preset");
        std::string name=str(args[1]);
        const std::pair<const char*,uint32_t> presets[]={
            {"front",GX3DE_CAMERA_FRONT},{"back",GX3DE_CAMERA_BACK},{"left",GX3DE_CAMERA_LEFT},
            {"right",GX3DE_CAMERA_RIGHT},{"top",GX3DE_CAMERA_TOP},{"bottom",GX3DE_CAMERA_BOTTOM},
            {"isometric",GX3DE_CAMERA_ISOMETRIC},{"fit_scene",GX3DE_CAMERA_FIT_SCENE},
            {"fit_object",GX3DE_CAMERA_FIT_OBJECT},{"fit_selection",GX3DE_CAMERA_FIT_SELECTION}};
        const bool home=name=="home";
        uint32_t selected=home?GX3DE_CAMERA_FIT_SCENE:0;
        for(auto &p:presets)if(name==p.first)selected=p.second;
        if(!selected)throw std::runtime_error("Unknown camera preset: "+name);
        gx3de_object *object=nullptr;
        if(selected==GX3DE_CAMERA_FIT_OBJECT) {
            std::string layerId=str(args[2]);
            auto it=std::find_if(state.objects.begin(),state.objects.end(),[&](const auto &item){return item.second==layerId;});
            if(it==state.objects.end())throw std::runtime_error("Fit object layer is missing: "+layerId);
            object=it->first;
        }
        if(state.opticalZoom&&selected==GX3DE_CAMERA_FIT_SCENE) {
            gx3de_camera camera{};camera.struct_size=sizeof camera;
            check(gx3de_view_get_camera(state.view,&camera),"read camera before resetting field of view");
            camera.vertical_fov_degrees=state.initialFov;
            check(gx3de_view_set_camera(state.view,&camera),"reset fitted field of view");
        }
        if(home)check(gx3de_view_camera_preset(state.view,GX3DE_CAMERA_ISOMETRIC,nullptr),"reset camera orientation");
        const auto fitted=gx3de_view_camera_preset(state.view,selected,object);
        const bool allHidden=fitted==GX3DE_NOT_FOUND&&selected==GX3DE_CAMERA_FIT_SCENE&&!state.displayedObjects.empty();
        if(!allHidden)check(fitted,"camera preset");
        if(home||selected<=GX3DE_CAMERA_ISOMETRIC)adaptNavigationDepthRange(state);
        checkRender(state.target,gx3de_target_render(state.target),"render camera preset");
        std::string path=str(args[3]);check(presentationPng(state,path.c_str()),"write preset PNG");
        gx3de_camera camera{};camera.struct_size=sizeof camera;check(gx3de_view_get_camera(state.view,&camera),"query preset camera");
        Tcl_Obj *result=Tcl_NewDictObj();
        put(ip,result,"camera_position",vecObj(camera.position));put(ip,result,"camera_target",vecObj(camera.target));put(ip,result,"camera_up",vecObj(camera.up));
        cameraDepthFields(ip,result,camera);
        if(camera.orthographic){double height=0;check(gx3de_view_orthographic_height_get(state.view,&height),"query preset orthographic height");put(ip,result,"orthographic_height",Tcl_NewDoubleObj(height));}
        Tcl_SetObjResult(ip,result);return TCL_OK;
    } catch(const std::exception &e) {error(ip,e);return TCL_ERROR;}
}
int cameraRestore(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=3){Tcl_WrongNumArgs(ip,1,args,"camera png");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.view||!state.target)throw std::runtime_error("Render before restoring camera");
        gx3de_camera camera{};camera.struct_size=sizeof camera;
        camera.position=vec(field(ip,args[1],"camera_position"),"camera position");
        camera.target=vec(field(ip,args[1],"camera_target"),"camera target");
        camera.up=vec(field(ip,args[1],"camera_up"),"camera up");
        camera.orthographic=field(ip,args[1],"projection")=="orthographic";
        camera.vertical_fov_degrees=number(field(ip,args[1],"vertical_fov_degrees"),"camera FOV");
        camera.near_clip=number(field(ip,args[1],"near_clip"),"near clip");
        camera.far_clip=number(field(ip,args[1],"far_clip"),"far clip");
        const auto heightText=field(ip,args[1],"orthographic_height");
        const double height=heightText.empty()?0:number(heightText,"orthographic height");
        if(!heightText.empty()&&height<=0)throw std::runtime_error("Orthographic height must be positive");
        check(gx3de_view_set_camera(state.view,&camera),"restore camera");
        if(!heightText.empty())check(gx3de_view_orthographic_height_set(state.view,height),"restore orthographic height");
        checkRender(state.target,gx3de_target_render(state.target),"render restored camera");
        check(presentationPng(state,str(args[2]).c_str()),"write restored camera PNG");
        Tcl_SetObjResult(ip,args[1]);return TCL_OK;
    } catch(const std::exception &e){Tcl_SetObjResult(ip,Tcl_NewStringObj(e.what(),-1));return TCL_ERROR;}
}
int navcubePick(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=3){Tcl_WrongNumArgs(ip,1,args,"x y");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.viewport)throw std::runtime_error("Render a scene before using the Navigation Cube");
        uint32_t region=0;
        check(gx3de_viewport_navcube_pick(state.viewport,
            static_cast<uint32_t>(integer(str(args[1]),"x")),
            static_cast<uint32_t>(integer(str(args[2]),"y")),&region),"pick Navigation Cube");
        Tcl_SetObjResult(ip,Tcl_NewIntObj(static_cast<int>(region)));return TCL_OK;
    }catch(const std::exception &e){error(ip,e);return TCL_ERROR;}
}
int navcubeClick(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=4){Tcl_WrongNumArgs(ip,1,args,"x y png");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.viewport||!state.view||!state.target)
            throw std::runtime_error("Render a scene before using the Navigation Cube");
        uint32_t region=0;
        check(gx3de_viewport_navcube_click(state.viewport,
            static_cast<uint32_t>(integer(str(args[1]),"x")),
            static_cast<uint32_t>(integer(str(args[2]),"y")),&region),"select Navigation Cube region");
        if(!region)throw std::runtime_error("Navigation Cube click missed");
        adaptNavigationDepthRange(state);
        checkRender(state.target,gx3de_target_render(state.target),"render Navigation Cube orientation");
        check(presentationPng(state,str(args[3]).c_str()),"write Navigation Cube PNG");
        gx3de_camera camera{};camera.struct_size=sizeof camera;
        check(gx3de_view_get_camera(state.view,&camera),"query Navigation Cube camera");
        Tcl_Obj *result=Tcl_NewDictObj();
        put(ip,result,"region",Tcl_NewIntObj(static_cast<int>(region)));
        put(ip,result,"camera_position",vecObj(camera.position));
        put(ip,result,"camera_target",vecObj(camera.target));
        put(ip,result,"camera_up",vecObj(camera.up));
        cameraDepthFields(ip,result,camera);
        Tcl_SetObjResult(ip,result);return TCL_OK;
    }catch(const std::exception &e){error(ip,e);return TCL_ERROR;}
}
struct NavigationStep {std::string mode;double x,y;};
void applyNavigation(State& state,const NavigationStep& step) {
    if(step.mode=="orbit")check(gx3de_view_camera_orbit(state.view,step.x*0.005,step.y*0.005,nullptr),"orbit camera");
    else if(step.mode=="roll")check(gx3de_view_camera_roll(state.view,step.x*0.005),"roll camera");
    else if(step.mode=="pan")check(gx3de_view_camera_pan(state.viewport,step.x,step.y),"pan camera");
    else {
        gx3de_camera current{};current.struct_size=sizeof current;
        check(gx3de_view_get_camera(state.view,&current),"query camera zoom mode");
        const double factor=std::exp(0.12*step.x);
        if(current.orthographic)check(gx3de_view_camera_zoom(state.view,factor),"zoom orthographic camera");
        else if(state.opticalZoom) {
            // Magnify around the view center without moving the eye through
            // circuit boards, enclosures or components along the view ray.
            constexpr double halfAngle=3.14159265358979323846/360;
            current.vertical_fov_degrees=std::clamp(
                std::atan(std::tan(current.vertical_fov_degrees*halfAngle)/factor)/halfAngle,0.5,85.);
            check(gx3de_view_set_camera(state.view,&current),"zoom perspective lens");
        } else check(gx3de_view_camera_dolly(state.view,factor),"dolly camera");
    }
}
NavigationStep navigationStep(Tcl_Interp* ip,Tcl_Obj* mode,Tcl_Obj* x,Tcl_Obj* y) {
    NavigationStep step{str(mode),number(str(x),"camera navigation delta x"),number(str(y),"camera navigation delta y")};
    if(step.mode!="orbit"&&step.mode!="roll"&&step.mode!="pan"&&step.mode!="zoom")throw std::runtime_error("Unknown camera navigation mode: "+step.mode);
    return step;
}
int navigationDispatch(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[],bool batch) {
    if(argc!=(batch?3:5)){Tcl_WrongNumArgs(ip,1,args,batch?"ordered_navigation_rows png":"orbit|pan|zoom delta_x delta_y png");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);FrameTiming timing;
    try {
        if(!state.view||!state.viewport||!state.target)throw std::runtime_error("Render a scene before camera navigation");
        std::vector<NavigationStep> steps;
        if(batch) {
            int count=0;Tcl_Obj** rows=nullptr;
            if(Tcl_ListObjGetElements(ip,args[1],&count,&rows)!=TCL_OK||count<1||count>4096)throw std::runtime_error("Camera batch requires1..4096 ordered steps");
            steps.reserve(count);
            for(int i=0;i<count;++i){
                int columns=0;Tcl_Obj** values=nullptr;
                if(Tcl_ListObjGetElements(ip,rows[i],&columns,&values)!=TCL_OK||columns!=3)throw std::runtime_error("Camera step requires mode, delta x and delta y");
                steps.push_back(navigationStep(ip,values[0],values[1],values[2]));
            }
        } else steps.push_back(navigationStep(ip,args[1],args[2],args[3]));
        // Validate every row before mutation. Preserve ordered native camera
        // semantics: orbit/pan/roll are not commutatively added or approximated.
        gx3de_camera original{};original.struct_size=sizeof original;
        check(gx3de_view_get_camera(state.view,&original),"capture camera before navigation");
        double originalHeight=0;check(gx3de_view_orthographic_height_get(state.view,&originalHeight),"capture orthographic height before navigation");
        try {
            for(const auto& step:steps)applyNavigation(state,step);
            adaptNavigationDepthRange(state);
        }
        catch(...) {gx3de_view_set_camera(state.view,&original);gx3de_view_orthographic_height_set(state.view,originalHeight);throw;}
        timing.split(0);
        checkRender(state.target,gx3de_target_render(state.target),"render navigated camera");timing.split(1);
        check(presentationPng(state,str(args[batch?2:4]).c_str()),"write navigated camera PNG");timing.split(2);
        gx3de_camera camera{};camera.struct_size=sizeof camera;
        check(gx3de_view_get_camera(state.view,&camera),"query navigated camera");
        Tcl_Obj *result=Tcl_NewDictObj();timing.append(ip,result);
        put(ip,result,"navigation_operations",Tcl_NewWideIntObj(steps.size()));
        put(ip,result,"camera_position",vecObj(camera.position));put(ip,result,"camera_target",vecObj(camera.target));put(ip,result,"camera_up",vecObj(camera.up));
        cameraDepthFields(ip,result,camera);
        if(camera.orthographic){double height=0;check(gx3de_view_orthographic_height_get(state.view,&height),"query navigated orthographic height");put(ip,result,"orthographic_height",Tcl_NewDoubleObj(height));}
        Tcl_SetObjResult(ip,result);return TCL_OK;
    } catch(const std::exception &e) {error(ip,e);return TCL_ERROR;}
}
int navigate(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]) {return navigationDispatch(data,ip,argc,args,false);}
int navigateBatch(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]) {return navigationDispatch(data,ip,argc,args,true);}
int gizmoSelect(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=8){Tcl_WrongNumArgs(ip,1,args,"layer_id world|local families pivot_xyz pivot_marker size_pixels png");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.view||!state.target)throw std::runtime_error("Render a scene before selecting a manipulator");
        std::string layer=str(args[1]),space=str(args[2]);
        gx3de_object *object=nullptr;uint32_t matches=0;
        for(const auto &item:state.objects)if(item.second==layer){object=item.first;++matches;}
        if(matches!=1)throw std::runtime_error(matches?"Manipulator requires a single object occurrence in its layer":"Manipulator layer is missing");
        if(space!="world"&&space!="local")throw std::runtime_error("Manipulator space must be world or local");
        if(state.gizmo){check(gx3de_gizmo_destroy(state.gizmo),"destroy previous manipulator");state.gizmo=nullptr;}
        gx3de_gizmo_spec spec{};spec.struct_size=sizeof spec;spec.object=object;spec.visible=1;
        spec.space=space=="local"?GX3DE_GIZMO_SPACE_LOCAL:GX3DE_GIZMO_SPACE_WORLD;
        spec.families=0;
        for(const auto &family:split(str(args[3]),',')) {
            if(family=="axis")spec.families|=GX3DE_GIZMO_FAMILY_AXIS;
            else if(family=="plane")spec.families|=GX3DE_GIZMO_FAMILY_PLANE;
            else if(family=="free")spec.families|=GX3DE_GIZMO_FAMILY_FREE;
            else if(family=="rotate")spec.families|=GX3DE_GIZMO_FAMILY_ROTATE;
            else throw std::runtime_error("Unknown manipulator family: "+family);
        }
        if(!spec.families)throw std::runtime_error("Select at least one manipulator family");
        spec.pivot_mode=GX3DE_GIZMO_PIVOT_OBJECT;
        std::string pivot=str(args[4]),marker=str(args[5]);
        if(!pivot.empty()&&!marker.empty())throw std::runtime_error("Choose either an explicit pivot or a marker pivot");
        if(!pivot.empty()) {spec.pivot_mode=GX3DE_GIZMO_PIVOT_EXPLICIT;spec.world_pivot=vec(pivot,"manipulator pivot");}
        if(!marker.empty()) {
            auto found=std::find_if(state.annotationAnchors.begin(),state.annotationAnchors.end(),
                [&](const auto &item){return item.first==marker;});
            if(found==state.annotationAnchors.end())throw std::runtime_error("Manipulator pivot marker is missing: "+marker);
            spec.pivot_mode=GX3DE_GIZMO_PIVOT_ANCHOR;spec.anchor=found->second;
        }
        spec.size_pixels=number(str(args[6]),"manipulator size");spec.preview_only=0;
        check(gx3de_gizmo_create(state.view,&spec,&state.gizmo),"create object manipulator");
        state.gizmoObject=object;state.gizmoLayer=layer;
        checkRender(state.target,gx3de_target_render(state.target),"render manipulator");
        check(presentationPng(state,str(args[7]).c_str()),"write manipulator PNG");
        Tcl_Obj *reply=Tcl_NewDictObj();put(ip,reply,"layer_id",Tcl_NewStringObj(layer.c_str(),-1));
        Tcl_SetObjResult(ip,reply);return TCL_OK;
    } catch(const std::exception &e) {error(ip,e);return TCL_ERROR;}
}
int gizmoPick(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=3){Tcl_WrongNumArgs(ip,1,args,"x y");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.gizmo||!state.viewport)throw std::runtime_error("Select a manipulator first");
        uint32_t x=static_cast<uint32_t>(integer(str(args[1]),"x"));
        uint32_t y=static_cast<uint32_t>(integer(str(args[2]),"y"));
        gx3de_gizmo *hit=nullptr;uint32_t handle=0;
        gx3de_result result=gx3de_gizmo_pick(state.viewport,x,y,&hit,&handle);
        if(result!=GX3DE_NOT_FOUND)check(result,"inspect manipulator handle");
        Tcl_SetObjResult(ip,Tcl_NewIntObj(result==GX3DE_NOT_FOUND||hit!=state.gizmo?0:static_cast<int>(handle)));
        return TCL_OK;
    } catch(const std::exception &e) {error(ip,e);return TCL_ERROR;}
}
int gizmoBegin(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=3){Tcl_WrongNumArgs(ip,1,args,"x y");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.gizmo||!state.viewport)throw std::runtime_error("Select a manipulator first");
        uint32_t x=static_cast<uint32_t>(integer(str(args[1]),"x"));
        uint32_t y=static_cast<uint32_t>(integer(str(args[2]),"y"));
        gx3de_gizmo *hit=nullptr;uint32_t handle=0;
        gx3de_result result=gx3de_gizmo_pick(state.viewport,x,y,&hit,&handle);
        if(result==GX3DE_NOT_FOUND){Tcl_SetObjResult(ip,Tcl_NewIntObj(0));return TCL_OK;}
        check(result,"pick manipulator handle");
        if(hit!=state.gizmo){Tcl_SetObjResult(ip,Tcl_NewIntObj(0));return TCL_OK;}
        check(gx3de_gizmo_begin_screen(state.gizmo,state.viewport,handle,x,y),"begin manipulator drag");
        check(gx3de_target_interaction_set(state.target,1),"activate interaction LOD");
        Tcl_SetObjResult(ip,Tcl_NewIntObj(static_cast<int>(handle)));return TCL_OK;
    } catch(const std::exception &e) {error(ip,e);return TCL_ERROR;}
}
int gizmoUpdate(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=4){Tcl_WrongNumArgs(ip,1,args,"x y png");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.gizmo||!state.viewport)throw std::runtime_error("Select a manipulator first");
        uint32_t x=static_cast<uint32_t>(integer(str(args[1]),"x"));
        uint32_t y=static_cast<uint32_t>(integer(str(args[2]),"y"));
        gx3de_gizmo_result moved{};moved.struct_size=sizeof moved;
        check(gx3de_gizmo_update_screen(state.gizmo,state.viewport,x,y,&moved),"update manipulator drag");
        state.navigationBounds.clear();
        checkRender(state.target,gx3de_target_render(state.target),"render manipulator drag");
        check(presentationPng(state,str(args[3]).c_str()),"write manipulator drag PNG");
        Tcl_Obj *reply=Tcl_NewDictObj();put(ip,reply,"handle",Tcl_NewIntObj(static_cast<int>(moved.active_handle)));
        put(ip,reply,"matrix",matrixObj(moved.proposed_local_transform));
        put(ip,reply,"translation_world",vecObj(moved.translation_world));
        put(ip,reply,"angle_radians",Tcl_NewDoubleObj(moved.angle_radians));
        put(ip,reply,"constraint_status",Tcl_NewIntObj(static_cast<int>(moved.constraint_status)));
        Tcl_SetObjResult(ip,reply);return TCL_OK;
    } catch(const std::exception &e) {error(ip,e);return TCL_ERROR;}
}
int gizmoEnd(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=2){Tcl_WrongNumArgs(ip,1,args,"accept");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.gizmo||!state.gizmoObject)throw std::runtime_error("Select a manipulator first");
        bool accept=yes(str(args[1]));
        check(gx3de_gizmo_end(state.gizmo,accept?1u:0u),"finish manipulator drag");
        state.navigationBounds.clear();
        check(gx3de_target_interaction_set(state.target,0),"restore normal LOD");
        gx3de_mat4 matrix{};check(gx3de_object_get_transform(state.gizmoObject,&matrix),"read manipulated transform");
        Tcl_Obj *reply=Tcl_NewDictObj();put(ip,reply,"layer_id",Tcl_NewStringObj(state.gizmoLayer.c_str(),-1));
        put(ip,reply,"matrix",matrixObj(matrix));
        Tcl_SetObjResult(ip,reply);return TCL_OK;
    } catch(const std::exception &e) {error(ip,e);return TCL_ERROR;}
}
int exportPng(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=4&&argc!=5){Tcl_WrongNumArgs(ip,1,args,"path width height ?graphics_policy?");return TCL_ERROR;}
    auto &state=*static_cast<State*>(data);
    try {
        if(!state.view)throw std::runtime_error("Render a scene before exporting an image");
        uint64_t width=integer(str(args[2]),"export width"),height=integer(str(args[3]),"export height");
        if(width<16||height<16||width>INT_MAX||height>INT_MAX)throw std::runtime_error("Export dimensions cannot be represented");
        if(argc==5)applyGraphicsPolicy(ip,state.engine,args[4],&state);
        gx3de_graphics_policy policy{};policy.struct_size=sizeof policy;
        check(gx3de_engine_graphics_policy_get(state.engine,&policy),"read export graphics policy");
        check(gx3de_view_write_png_supersampled(state.view,static_cast<uint32_t>(width),static_cast<uint32_t>(height),policy.export_supersampling,str(args[1]).c_str()),"export explicit-resolution PNG");
        Tcl_SetObjResult(ip,Tcl_NewStringObj(str(args[1]).c_str(),-1));return TCL_OK;
    } catch(const std::exception &e) {error(ip,e);return TCL_ERROR;}
}
int planeBegin(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]){
    if(argc!=7){Tcl_WrongNumArgs(ip,1,args,"target action handle slot x y");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    try{
        if(!state.viewport)throw std::runtime_error("Render a scene before plane manipulation");
        if(state.planeManip)throw std::runtime_error("A plane drag is already active");
        const std::string target=str(args[1]),action=str(args[2]),handle=str(args[3]);
        const std::pair<const char*,uint32_t> targets[]={{"working",GX3DE_MANIP_WORKING_PLANE},
            {"clip",GX3DE_MANIP_CLIP_PLANE},{"box",GX3DE_MANIP_CLIP_BOX}};
        const std::pair<const char*,uint32_t> handles[]={{"free",GX3DE_MANIP_FREE},
            {"x",GX3DE_MANIP_X},{"y",GX3DE_MANIP_Y},{"z",GX3DE_MANIP_Z},
            {"min_x",GX3DE_MANIP_BOX_MIN_X},{"min_y",GX3DE_MANIP_BOX_MIN_Y},
            {"min_z",GX3DE_MANIP_BOX_MIN_Z},{"max_x",GX3DE_MANIP_BOX_MAX_X},
            {"max_y",GX3DE_MANIP_BOX_MAX_Y},{"max_z",GX3DE_MANIP_BOX_MAX_Z}};
        uint32_t t=0,h=UINT32_MAX;
        for(const auto& p:targets)if(target==p.first)t=p.second;
        for(const auto& p:handles)if(handle==p.first)h=p.second;
        if(!t||h==UINT32_MAX||!(action=="translate"||action=="rotate"))
            throw std::runtime_error("Invalid plane manipulation selection");
        uint32_t slot=static_cast<uint32_t>(integer(str(args[4]),"clip plane slot"));
        check(gx3de_view_manipulation_begin(state.viewport,t,slot,
            action=="translate"?GX3DE_MANIP_TRANSLATE:GX3DE_MANIP_ROTATE,h,
            static_cast<uint32_t>(integer(str(args[5]),"x")),
            static_cast<uint32_t>(integer(str(args[6]),"y")),&state.planeManip),"begin plane manipulation");
        state.planeManipTarget=t;state.planeManipSlot=slot;
        Tcl_SetObjResult(ip,Tcl_NewIntObj(1));return TCL_OK;
    }catch(const std::exception& e){error(ip,e);return TCL_ERROR;}
}
int planeUpdate(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]){
    if(argc!=4){Tcl_WrongNumArgs(ip,1,args,"x y PNG");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    try{
        if(!state.planeManip||!state.target)throw std::runtime_error("Begin a plane drag first");
        gx3de_view_manipulation_result result{};result.struct_size=sizeof(result);
        check(gx3de_view_manipulation_update(state.planeManip,
            static_cast<uint32_t>(integer(str(args[1]),"x")),
            static_cast<uint32_t>(integer(str(args[2]),"y")),&result),"update plane drag");
        checkRender(state.target,gx3de_target_render(state.target),"render plane drag");
        check(presentationPng(state,str(args[3]).c_str()),"write plane drag PNG");
        Tcl_Obj* reply=Tcl_NewDictObj();put(ip,reply,"origin",vecObj(result.origin));
        put(ip,reply,"normal",vecObj(result.normal));
        Tcl_SetObjResult(ip,reply);return TCL_OK;
    }catch(const std::exception& e){error(ip,e);return TCL_ERROR;}
}
int planeEnd(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]){
    if(argc!=2){Tcl_WrongNumArgs(ip,1,args,"accept");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    try{
        if(!state.planeManip)throw std::runtime_error("Begin a plane drag first");
        const uint32_t target=state.planeManipTarget,slot=state.planeManipSlot;
        const uint32_t accept=yes(str(args[1]))?1u:0u;
        auto* manipulation=state.planeManip;state.planeManip=nullptr;
        check(gx3de_view_manipulation_end(manipulation,accept),"finish plane drag");
        Tcl_Obj* reply=Tcl_NewDictObj();
        if(target==GX3DE_MANIP_WORKING_PLANE){
            gx3de_plane* plane=nullptr;check(gx3de_view_get_working_plane(state.view,&plane),"get working plane");
            gx3de_vec3 origin{},normal{},u{};check(gx3de_plane_get(plane,&origin,&normal,&u),"get plane frame");
            put(ip,reply,"origin",vecObj(origin));put(ip,reply,"normal",vecObj(normal));
            put(ip,reply,"u_axis",vecObj(u));
        }else if(target==GX3DE_MANIP_CLIP_PLANE){
            gx3de_view_clip_plane clip{};clip.struct_size=sizeof(clip);
            check(gx3de_view_clip_plane_get(state.view,slot,&clip),"get clip plane");
            put(ip,reply,"slot",Tcl_NewWideIntObj(slot));
            Tcl_Obj* equation=Tcl_NewListObj(0,nullptr);
            for(double value:{clip.normal.x,clip.normal.y,clip.normal.z,
                    -(clip.normal.x*clip.origin.x+clip.normal.y*clip.origin.y+clip.normal.z*clip.origin.z)})
                Tcl_ListObjAppendElement(ip,equation,Tcl_NewDoubleObj(value));
            put(ip,reply,"equation",equation);
        }else{
            gx3de_view_clip_box box{};box.struct_size=sizeof(box);
            check(gx3de_view_clip_box_get(state.view,&box),"get clip box");
            Tcl_Obj* bounds=Tcl_NewListObj(0,nullptr);
            for(double value:{box.world_bounds.min.x,box.world_bounds.min.y,box.world_bounds.min.z,
                    box.world_bounds.max.x,box.world_bounds.max.y,box.world_bounds.max.z})
                Tcl_ListObjAppendElement(ip,bounds,Tcl_NewDoubleObj(value));
            put(ip,reply,"bounds",bounds);
        }
        Tcl_SetObjResult(ip,reply);return TCL_OK;
    }catch(const std::exception& e){error(ip,e);return TCL_ERROR;}
}
int timelineControl(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]){
    if(argc!=4){Tcl_WrongNumArgs(ip,1,args,"action value png");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    try{
        if(!state.timeline||!state.target)throw std::runtime_error("Create a timeline first");
        if(state.gizmo){check(gx3de_gizmo_destroy(state.gizmo),"clear timeline manipulator");
            state.gizmo=nullptr;state.gizmoObject=nullptr;state.gizmoLayer.clear();}
        std::string action=str(args[1]),value=str(args[2]),path=str(args[3]);
        gx3de_result rc=GX3DE_INVALID_ARGUMENT;
        if(action=="seek_frame")rc=gx3de_animation_seek_frame(state.timeline,integer(value,"frame"));
        else if(action=="seek_time")rc=gx3de_animation_seek_time(state.timeline,number(value,"time"));
        else if(action=="play")rc=gx3de_animation_play(state.timeline);
        else if(action=="pause")rc=gx3de_animation_pause(state.timeline);
        else if(action=="stop")rc=gx3de_animation_stop(state.timeline);
        else if(action=="step")rc=gx3de_animation_step(state.timeline,value=="-1"?-1:1);
        else if(action=="advance")rc=gx3de_animation_advance(state.timeline,number(value,"elapsed seconds"));
        else throw std::runtime_error("Unknown timeline action");
        check(rc,"control timeline");refreshTimelineObjects(state);
        checkRender(state.target,gx3de_target_render(state.target),"render timeline");
        check(presentationPng(state,path.c_str()),"write timeline PNG");
        gx3de_animation_info info{};info.struct_size=sizeof(info);
        check(gx3de_animation_info_get(state.timeline,&info),"query timeline");
        Tcl_Obj* reply=Tcl_NewDictObj();
        put(ip,reply,"current_frame",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(info.current_frame)));
        put(ip,reply,"current_time",Tcl_NewDoubleObj(info.current_time));
        put(ip,reply,"state",Tcl_NewStringObj(info.state==GX3DE_ANIM_PLAYING?"playing":
            (info.state==GX3DE_ANIM_PAUSED?"paused":"stopped"),-1));
        put(ip,reply,"resident_frames",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(info.resident_frames)));
        Tcl_SetObjResult(ip,reply);return TCL_OK;
    }catch(const std::exception& e){error(ip,e);return TCL_ERROR;}
}
// Internal export-worker operation. This is deliberately absent from the
// readonly viewport worker allowlist and adds no native ABI or script grant.
// Tcl 8.6 may supply modified UTF-8. This new caption boundary intentionally
// accepts strict BMP UTF-8 only; it never normalizes units or repairs surrogates.
void requireCaptureText(const char* text,size_t size){
    for(size_t i=0;i<size;){
        const auto c=static_cast<unsigned char>(text[i++]);uint32_t code=0;
        if(c<0x80)code=c;
        else if(c>=0xc2&&c<=0xdf){
            if(i>=size)throw std::runtime_error("Capture text requires strict BMP UTF-8");
            const auto b=static_cast<unsigned char>(text[i++]);
            if((b&0xc0)!=0x80)throw std::runtime_error("Capture text requires strict BMP UTF-8");
            code=((c&0x1f)<<6)|(b&0x3f);
        }else if(c>=0xe0&&c<=0xef){
            if(size-i<2)throw std::runtime_error("Capture text requires strict BMP UTF-8");
            const auto b=static_cast<unsigned char>(text[i++]),d=static_cast<unsigned char>(text[i++]);
            if((b&0xc0)!=0x80||(d&0xc0)!=0x80||(c==0xe0&&b<0xa0)||(c==0xed&&b>=0xa0))
                throw std::runtime_error("Capture text requires strict BMP UTF-8 without surrogates");
            code=((c&0xf)<<12)|((b&0x3f)<<6)|(d&0x3f);
        }else throw std::runtime_error("Capture captions do not support modified UTF-8 or non-BMP text");
        if(code<32||(code>=0x7f&&code<=0x9f))
            throw std::runtime_error("Capture text contains unsupported control characters");
    }
}
int timelineCapture(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]){
    if(argc!=4){Tcl_WrongNumArgs(ip,1,args,"frame_index source_label png");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    try{
        if(!state.timeline||!state.target||!state.view)throw std::runtime_error("Render a captured scientific timeline before capture");
        Tcl_WideInt requested=0;
        if(Tcl_GetWideIntFromObj(ip,args[1],&requested)!=TCL_OK||requested<0)
            throw std::runtime_error("Capture frame index must be a nonnegative integer");
        int labelBytes=0;const char* label=Tcl_GetStringFromObj(args[2],&labelBytes);
        if(labelBytes<1||labelBytes>320)throw std::runtime_error("Capture source label must contain 1..320 UTF-8 bytes");
        requireCaptureText(label,static_cast<size_t>(labelBytes));
        std::string sourceLabel(label,static_cast<size_t>(labelBytes));
        auto original=state.captureOriginalFigure;
        if(!state.captureFigureSaved){
            original.struct_size=sizeof(original);
            check(gx3de_view_scientific_figure_get(state.view,&original),"read original capture figure");
        }
        // Refuse transport-unsafe original captions before seeking, changing a
        // figure or writing PNG. Generated legend separators remain PNG-only.
        requireCaptureText(original.title_utf8,std::strlen(original.title_utf8));
        requireCaptureText(original.legend_utf8,std::strlen(original.legend_utf8));
        requireCaptureText(original.scalar_label_utf8,std::strlen(original.scalar_label_utf8));
        for(const auto& axis:original.axis_labels_utf8)requireCaptureText(axis,std::strlen(axis));
        char unit[1024]{};uint64_t required=0;
        check(gx3de_animation_time_unit(state.timeline,unit,sizeof(unit),&required),"query captured time unit");
        requireCaptureText(unit,std::strlen(unit));
        if(!state.captureFigureSaved){state.captureOriginalFigure=original;state.captureFigureSaved=true;}
        check(gx3de_animation_seek_frame(state.timeline,static_cast<uint64_t>(requested)),"seek exact capture sample");
        refreshTimelineObjects(state);
        gx3de_animation_info info{};info.struct_size=sizeof(info);
        check(gx3de_animation_info_get(state.timeline,&info),"query captured sample");
        double sampleTime=0;
        check(gx3de_animation_frame_time(state.timeline,info.current_frame,&sampleTime),"query captured sample time");
        if(info.current_frame!=static_cast<uint64_t>(requested)||sampleTime!=info.current_time)
            throw std::runtime_error("Capture did not select the exact declared sample");
        gx3de_bounds bounds{};bool haveBounds=false;
        for(const auto& entry:state.objects){
            uint32_t visible=0;check(gx3de_object_get_visible(entry.first,&visible),"query capture visibility");
            if(!visible)continue;
            gx3de_bounds one{};check(gx3de_object_bounds(entry.first,1,&one),"query capture world bounds");
            const double values[]={one.min.x,one.min.y,one.min.z,one.max.x,one.max.y,one.max.z};
            for(double x:values)if(!std::isfinite(x))throw std::runtime_error("Capture source bounds are not finite");
            if(!haveBounds){bounds=one;haveBounds=true;}
            else{bounds.min.x=std::min(bounds.min.x,one.min.x);bounds.min.y=std::min(bounds.min.y,one.min.y);bounds.min.z=std::min(bounds.min.z,one.min.z);
                bounds.max.x=std::max(bounds.max.x,one.max.x);bounds.max.y=std::max(bounds.max.y,one.max.y);bounds.max.z=std::max(bounds.max.z,one.max.z);}
        }
        if(!haveBounds)throw std::runtime_error("Capture has no visible source bounds");
        auto figure=state.captureOriginalFigure;
        if(!figure.enabled){
            if(!(bounds.min.x<bounds.max.x&&bounds.min.y<bounds.max.y&&bounds.min.z<bounds.max.z))
                throw std::runtime_error("Caption-only capture requires nondegenerate actual 3D bounds");
            figure.enabled=1;figure.axes_grid_visible=0;figure.colorbar_visible=0;
            figure.world_bounds=bounds;
            // Hidden identity render coordinates are not physical calibration.
            figure.axis_min[0]=bounds.min.x;figure.axis_min[1]=bounds.min.y;figure.axis_min[2]=bounds.min.z;
            figure.axis_max[0]=bounds.max.x;figure.axis_max[1]=bounds.max.y;figure.axis_max[2]=bounds.max.z;
        }
        char timeText[64]{};std::snprintf(timeText,sizeof(timeText),"%.17g",sampleTime);
        const std::string caption=sourceLabel+" | frame "+std::to_string(info.current_frame)+" | sample "+timeText+(unit[0]?std::string(" ")+unit:std::string(" (unit unspecified)"));
        std::string legend=state.captureOriginalFigure.legend_utf8;
        if(!legend.empty())legend+='\n';
        legend+=caption;
        if(legend.size()>=sizeof(figure.legend_utf8))throw std::runtime_error("Capture caption exceeds native legend capacity");
        std::memcpy(figure.legend_utf8,legend.c_str(),legend.size()+1);
        check(gx3de_view_scientific_figure_set(state.view,&figure),"set source/time capture caption");
        checkRender(state.target,gx3de_target_render(state.target),"render exact scientific capture");
        check(gx3de_target_write_png(state.target,str(args[3]).c_str()),"write scientific capture PNG");
        gx3de_target_geometry geometry{};geometry.struct_size=sizeof(geometry);
        check(gx3de_target_geometry_get(state.target,&geometry),"query capture resolution");
        gx3de_camera camera{};camera.struct_size=sizeof(camera);
        check(gx3de_view_get_camera(state.view,&camera),"query capture camera");
        Tcl_Obj* reply=Tcl_NewDictObj();
        put(ip,reply,"current_frame",Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(info.current_frame)));
        put(ip,reply,"current_time",Tcl_NewDoubleObj(sampleTime));
        put(ip,reply,"time_unit",Tcl_NewStringObj(unit,-1));
        put(ip,reply,"width",Tcl_NewWideIntObj(geometry.physical_width));put(ip,reply,"height",Tcl_NewWideIntObj(geometry.physical_height));
        put(ip,reply,"source_label",Tcl_NewStringObj(sourceLabel.c_str(),-1));put(ip,reply,"caption",Tcl_NewStringObj(caption.c_str(),-1));
        put(ip,reply,"original_title",Tcl_NewStringObj(state.captureOriginalFigure.title_utf8,-1));put(ip,reply,"original_legend",Tcl_NewStringObj(state.captureOriginalFigure.legend_utf8,-1));
        put(ip,reply,"figure_was_enabled",Tcl_NewIntObj(state.captureOriginalFigure.enabled));
        put(ip,reply,"caption_policy",Tcl_NewStringObj(state.captureOriginalFigure.enabled?"preserve_existing_figure":"caption_only_render_coordinates",-1));
        put(ip,reply,"bounds_min",vecObj(bounds.min));put(ip,reply,"bounds_max",vecObj(bounds.max));
        put(ip,reply,"camera_position",vecObj(camera.position));put(ip,reply,"camera_target",vecObj(camera.target));put(ip,reply,"camera_up",vecObj(camera.up));
        put(ip,reply,"projection",Tcl_NewStringObj(camera.orthographic?"orthographic":"perspective",-1));
        putRendererInfo(ip,reply,state.target);Tcl_SetObjResult(ip,reply);return TCL_OK;
    }catch(const std::exception& e){error(ip,e);return TCL_ERROR;}
}
#include "native3d_workbench_tcl_v1.inc"
int exportVector(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj*const args[]) {
    if(argc!=3){Tcl_WrongNumArgs(ip,1,args,"path svg|pdf");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    try {if(!state.target)throw std::runtime_error("Render a scene before vector export");
        check(gx3de_target_write_vector(state.target,str(args[1]).c_str(),str(args[2]).c_str()),"export native vector figure");
        Tcl_SetObjResult(ip,args[1]);return TCL_OK;
    }catch(const std::exception&e){error(ip,e);return TCL_ERROR;}
}
int exportReceipt(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj*const args[]) {
    if(argc!=1){Tcl_WrongNumArgs(ip,1,args,"");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    try {
        if(!state.target)throw std::runtime_error("Render and export a native target before reading its receipt");
        uint64_t required=0;
        check(gx3de_target_export_receipt(state.target,nullptr,0,&required),"read native export receipt size");
        if(required<2||required>65536)throw std::runtime_error("Native export receipt exceeds its bounded control profile");
        std::vector<char> bytes(static_cast<size_t>(required));
        check(gx3de_target_export_receipt(state.target,bytes.data(),bytes.size(),&required),"read native export receipt");
        if(required!=bytes.size()||bytes.back()!=0)throw std::runtime_error("Native export receipt changed during read");
        Tcl_SetObjResult(ip,Tcl_NewStringObj(bytes.data(),static_cast<int>(required-1)));return TCL_OK;
    }catch(const std::exception& e){error(ip,e);return TCL_ERROR;}
}
int close(ClientData data,Tcl_Interp *ip,int argc,Tcl_Obj *const args[]) {
    if(argc!=1){Tcl_WrongNumArgs(ip,1,args,"");return TCL_ERROR;}
    static_cast<State*>(data)->clear();return TCL_OK;
}
void release(ClientData data,Tcl_Interp*) {delete static_cast<State*>(data);}

// Opt-in bounded adapter metadata. All projection numbers come from the mature
// public C ABI in this renderer's actual current viewport. Unrelated consumers
// retain their original replies and perform no projection sampling work.
Tcl_Obj* projectionSnapshot(Tcl_Interp* ip,State& state,bool advance) {
    if(!state.view||!state.viewport||!state.target)throw std::runtime_error("Render before requesting a projection snapshot");
    if(advance||!state.projectionRevision)++state.projectionRevision;
    gx3de_target_geometry geometry{};geometry.struct_size=sizeof geometry;
    check(gx3de_target_geometry_get(state.target,&geometry),"query projection target geometry");
    gx3de_camera camera{};camera.struct_size=sizeof camera;check(gx3de_view_get_camera(state.view,&camera),"query projection camera");
    auto sample=[&](double x,double y,double depth){gx3de_vec3 p{};check(gx3de_viewport_screen_to_world(state.viewport,x,y,depth,&p),"sample public native unprojection");if(!std::isfinite(p.x)||!std::isfinite(p.y)||!std::isfinite(p.z))throw std::runtime_error("Native projection sample is not finite");return p;};
    auto difference=[](gx3de_vec3 a,gx3de_vec3 b,double scale){return gx3de_vec3{(a.x-b.x)/scale,(a.y-b.y)/scale,(a.z-b.z)/scale};};
    const double sx=std::max(1u,geometry.physical_width-1),sy=std::max(1u,geometry.physical_height-1);
    const auto a=sample(0,0,1),b=sample(0,0,2);
    Tcl_Obj* result=Tcl_NewDictObj();
    put(ip,result,"schema",Tcl_NewStringObj("gxtxt.native3d.projection.v1",-1));
#ifdef _WIN32
    const auto process=static_cast<unsigned long>(_getpid());
#else
    const auto process=static_cast<unsigned long>(getpid());
#endif
    const auto id="native3d-frame:"+std::to_string(process)+":"+state.cadPrefix+std::to_string(state.projectionRevision);
    put(ip,result,"frame_id",Tcl_NewStringObj(id.c_str(),-1));put(ip,result,"revision",Tcl_NewWideIntObj(state.projectionRevision));
    put(ip,result,"width",Tcl_NewWideIntObj(geometry.physical_width));put(ip,result,"height",Tcl_NewWideIntObj(geometry.physical_height));
    put(ip,result,"logical_width",Tcl_NewWideIntObj(geometry.logical_width));put(ip,result,"logical_height",Tcl_NewWideIntObj(geometry.logical_height));
    put(ip,result,"device_pixel_ratio_x",Tcl_NewDoubleObj(geometry.device_pixel_ratio_x));put(ip,result,"device_pixel_ratio_y",Tcl_NewDoubleObj(geometry.device_pixel_ratio_y));
    put(ip,result,"orthographic",Tcl_NewBooleanObj(camera.orthographic));put(ip,result,"camera_origin",vecObj(camera.position));
    double orthoHeight=0;check(gx3de_view_orthographic_height_get(state.view,&orthoHeight),"query actual orthographic height");
    put(ip,result,"orthographic_height",Tcl_NewDoubleObj(orthoHeight));put(ip,result,"near_clip",Tcl_NewDoubleObj(camera.near_clip));put(ip,result,"far_clip",Tcl_NewDoubleObj(camera.far_clip));
    put(ip,result,"depth1_origin",vecObj(a));put(ip,result,"depth2_origin",vecObj(b));
    put(ip,result,"depth1_dx",vecObj(difference(sample(sx,0,1),a,sx)));put(ip,result,"depth1_dy",vecObj(difference(sample(0,sy,1),a,sy)));
    put(ip,result,"depth2_dx",vecObj(difference(sample(sx,0,2),b,sx)));put(ip,result,"depth2_dy",vecObj(difference(sample(0,sy,2),b,sy)));
    gx3de_plane* plane=nullptr;
    if(gx3de_view_get_working_plane(state.view,&plane)==GX3DE_OK&&plane){
        gx3de_vec3 origin{},normal{},u{},v{};check(gx3de_plane_get(plane,&origin,&normal,&u),"query normalized working plane");
        check(gx3de_plane_world(plane,{0,1,0},&v),"query normalized plane V axis");v=difference(v,origin,1);
        auto* frame=Tcl_NewDictObj();put(ip,frame,"origin",vecObj(origin));put(ip,frame,"normal",vecObj(normal));put(ip,frame,"u_axis",vecObj(u));put(ip,frame,"v_axis",vecObj(v));put(ip,result,"working_plane",frame);
    }
    gx3de_navcube_state cube{};cube.struct_size=sizeof cube;
    if(gx3de_view_navcube_get(state.view,&cube)==GX3DE_OK){auto* nav=Tcl_NewDictObj();put(ip,nav,"visible",Tcl_NewBooleanObj(cube.visible));put(ip,nav,"corner",Tcl_NewIntObj(cube.corner));put(ip,nav,"size_pixels",Tcl_NewIntObj(cube.size_pixels));put(ip,nav,"margin_pixels",Tcl_NewIntObj(cube.margin_pixels));put(ip,result,"navigation_cube",nav);}
    return result;
}
gx3de_vec3 projectionVector(Tcl_Interp* ip,Tcl_Obj* value,const char* name){
    int count=0;Tcl_Obj** values=nullptr;if(!value||Tcl_ListObjGetElements(ip,value,&count,&values)!=TCL_OK||count!=3)throw std::runtime_error(std::string(name)+" requires three coordinates");
    return {number(str(values[0]),name),number(str(values[1]),name),number(str(values[2]),name)};
}
Tcl_Obj* projectionFitPlane(Tcl_Interp* ip,State& state,Tcl_Obj* frame,Tcl_Obj* localBounds,const std::string& png){
    if(!state.projectionEnabled||!state.view||!state.viewport||!state.target)throw std::runtime_error("Enable projection on a rendered viewport before fitting a CAD plane");
    int count=0;Tcl_Obj** values=nullptr;if(Tcl_ListObjGetElements(ip,localBounds,&count,&values)!=TCL_OK||count!=4)throw std::runtime_error("Plane fit requires xmin ymin xmax ymax");
    double bounds[4];for(int i=0;i<4;++i)bounds[i]=number(str(values[i]),"plane fit bound");
    if(bounds[0]>bounds[2]||bounds[1]>bounds[3])throw std::runtime_error("Plane fit bounds are reversed");
    gx3de_camera oldCamera{};oldCamera.struct_size=sizeof oldCamera;check(gx3de_view_get_camera(state.view,&oldCamera),"capture camera before plane fit");
    double oldHeight=0;check(gx3de_view_orthographic_height_get(state.view,&oldHeight),"capture orthographic height before plane fit");
    gx3de_plane* plane=nullptr;gx3de_object* object=nullptr;gx3de_view* temporaryView=nullptr;bool changed=false;
    auto cleanup=[&](){if(temporaryView){gx3de_view_destroy(temporaryView);temporaryView=nullptr;}if(object){gx3de_object_destroy(object);object=nullptr;}if(plane){gx3de_plane_destroy(plane);plane=nullptr;}};
    try {
        check(gx3de_plane_create(state.scene,projectionVector(ip,get(ip,frame,"origin"),"fit plane origin"),projectionVector(ip,get(ip,frame,"normal"),"fit plane normal"),projectionVector(ip,get(ip,frame,"u_axis"),"fit plane U"),&plane),"create bounded fit plane");
        gx3de_vec3 points[4]{};const gx3de_vec3 local[]={{bounds[0],bounds[1],0},{bounds[2],bounds[1],0},{bounds[2],bounds[3],0},{bounds[0],bounds[3],0}};
        uint64_t ids[]={0,1,2,3};gx3de_scientific_cell_input cells[4]{};
        for(int i=0;i<4;++i){check(gx3de_plane_world(plane,local[i],&points[i]),"map fit corner through native plane authority");cells[i].struct_size=sizeof(cells[i]);cells[i].type=GX3DE_SCI_CELL_VERTEX;cells[i].point_ids=&ids[i];cells[i].point_count=1;}
        gx3de_scientific_polydata_spec spec{};spec.struct_size=sizeof spec;spec.points=points;spec.point_count=4;spec.cells=cells;spec.cell_count=4;
        check(gx3de_scientific_create_polydata(state.scene,&spec,&object),"create bounded temporary fit extent");
        check(gx3de_view_camera_preset(state.view,GX3DE_CAMERA_FIT_OBJECT,object),"fit planar extent through existing native camera authority");changed=true;
        gx3de_camera fitted{};fitted.struct_size=sizeof fitted;check(gx3de_view_get_camera(state.view,&fitted),"query fitted plane camera");
        if(fitted.orthographic){
            check(gx3de_view_create(state.scene,&temporaryView),"create bounded fit projection view");
            check(gx3de_view_set_camera(temporaryView,&fitted),"set native fitted camera on temporary projection view");
            double fittedHeight=0;check(gx3de_view_orthographic_height_get(temporaryView,&fittedHeight),"obtain native fitted orthographic height");
            check(gx3de_view_orthographic_height_set(state.view,fittedHeight),"apply native fitted orthographic height");
        }
        cleanup(); // No temporary object/view/plane enters the rendered scene.
        checkRender(state.target,gx3de_target_render(state.target),"render fitted CAD projection");
        check(presentationPng(state,png.c_str()),"write fitted CAD projection PNG");
        auto* reply=Tcl_NewDictObj();put(ip,reply,"camera_position",vecObj(fitted.position));put(ip,reply,"camera_target",vecObj(fitted.target));put(ip,reply,"camera_up",vecObj(fitted.up));put(ip,reply,"projection",Tcl_NewStringObj(fitted.orthographic?"orthographic":"perspective",-1));
        put(ip,reply,"vertical_fov_degrees",Tcl_NewDoubleObj(fitted.vertical_fov_degrees));put(ip,reply,"near_clip",Tcl_NewDoubleObj(fitted.near_clip));put(ip,reply,"far_clip",Tcl_NewDoubleObj(fitted.far_clip));
        double height=0;check(gx3de_view_orthographic_height_get(state.view,&height),"query fitted projection height");put(ip,reply,"orthographic_height",Tcl_NewDoubleObj(height));
        put(ip,reply,"projection_snapshot",projectionSnapshot(ip,state,true));put(ip,reply,"temporary_extent_vertices",Tcl_NewIntObj(4));put(ip,reply,"retained_extent_objects",Tcl_NewIntObj(0));return reply;
    }catch(...){cleanup();if(changed){gx3de_view_set_camera(state.view,&oldCamera);if(oldCamera.orthographic)gx3de_view_orthographic_height_set(state.view,oldHeight);}throw;}
}
int projectionCommand(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]) {
    auto& state=*static_cast<State*>(data);
    try {
        if(argc<2)throw std::runtime_error("Use projection enable|disable|snapshot|world_to_screen|screen_to_world");
        const std::string op=str(args[1]);
        if(op=="fit_plane"&&argc==5){Tcl_SetObjResult(ip,projectionFitPlane(ip,state,args[2],args[3],str(args[4])));return TCL_OK;}
        if((op=="enable"&&argc==3)||(op=="disable"&&argc==2)|| (op=="snapshot"&&argc==2)){
            bool advance=false;
            if(op=="enable"){int enabled=0;if(Tcl_GetBooleanFromObj(ip,args[2],&enabled)!=TCL_OK)throw std::runtime_error("Projection enable must be boolean");advance=enabled&&!state.projectionEnabled;state.projectionEnabled=enabled;}
            else if(op=="disable")state.projectionEnabled=false;
            auto* reply=Tcl_NewDictObj();put(ip,reply,"enabled",Tcl_NewBooleanObj(state.projectionEnabled));put(ip,reply,"ready",Tcl_NewBooleanObj(state.viewport&&state.view&&state.target));
            if(op!="disable"&&state.viewport&&state.view&&state.target)put(ip,reply,"projection_snapshot",projectionSnapshot(ip,state,advance));
            Tcl_SetObjResult(ip,reply);return TCL_OK;
        }
        if(argc!=3|| (op!="world_to_screen"&&op!="screen_to_world"))throw std::runtime_error("Projection batch expects its direction and bounded XYZ rows");
        if(!state.viewport)throw std::runtime_error("Render before projecting points");
        int count=0;Tcl_Obj** rows=nullptr;if(Tcl_ListObjGetElements(ip,args[2],&count,&rows)!=TCL_OK||count>262144)throw std::runtime_error("Projection batch exceeds262144 points");
        auto* result=Tcl_NewListObj(0,nullptr);
        for(int i=0;i<count;++i){int n=0;Tcl_Obj** row=nullptr;if(Tcl_ListObjGetElements(ip,rows[i],&n,&row)!=TCL_OK||n!=3)throw std::runtime_error("Projection XYZ/depth rows require three numbers");
            double values[3];for(int j=0;j<3;++j)values[j]=number(str(row[j]),"projection coordinate");auto* item=Tcl_NewDictObj();gx3de_vec3 p{values[0],values[1],values[2]};double x=0,y=0,depth=0;gx3de_result rc;
            if(op=="world_to_screen")rc=gx3de_viewport_world_to_screen(state.viewport,p,&x,&y,&depth);else rc=gx3de_viewport_screen_to_world(state.viewport,values[0],values[1],values[2],&p);
            put(ip,item,"valid",Tcl_NewBooleanObj(rc==GX3DE_OK));if(rc==GX3DE_OK){if(op=="world_to_screen")put(ip,item,"point",vecObj({x,y,depth}));else put(ip,item,"point",vecObj(p));}else put(ip,item,"reason",Tcl_NewStringObj(gx3de_result_name(rc),-1));Tcl_ListObjAppendElement(ip,result,item);
        }
        Tcl_SetObjResult(ip,result);return TCL_OK;
    }catch(const std::exception& e){error(ip,e);return TCL_ERROR;}
}
struct ProjectionFrameCommand {State* state;Tcl_ObjCmdProc* command;bool optionalPng;};
void projectionFrameRelease(ClientData data){delete static_cast<ProjectionFrameCommand*>(data);}
int projectionFrameDispatch(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]){
    const auto& command=*static_cast<ProjectionFrameCommand*>(data);
    const int code=command.command(command.state,ip,argc,args);
    if(code!=TCL_OK||!command.state->projectionEnabled||(command.optionalPng&&argc<4))return code;
    auto* original=Tcl_GetObjResult(ip);Tcl_IncrRefCount(original);
    auto* reply=Tcl_DuplicateObj(original);Tcl_IncrRefCount(reply);int count=0;
    if(Tcl_DictObjSize(ip,reply,&count)==TCL_OK){
        try {put(ip,reply,"projection_snapshot",projectionSnapshot(ip,*command.state,true));}
        catch(const std::exception& e){put(ip,reply,"projection_error",Tcl_NewStringObj(e.what(),-1));}
        Tcl_SetObjResult(ip,reply);
    }else Tcl_SetObjResult(ip,original);
    Tcl_DecrRefCount(reply);Tcl_DecrRefCount(original);return code;
}
void projectionFrameRegister(Tcl_Interp* ip,const char* name,Tcl_ObjCmdProc* command,State* state,bool optionalPng=false){
    Tcl_CreateObjCommand(ip,name,projectionFrameDispatch,new ProjectionFrameCommand{state,command,optionalPng},projectionFrameRelease);
}
} // namespace

extern "C" int Gx3deviewer_Init(Tcl_Interp *ip) {
    if(Tcl_InitStubs(ip,"8.6",0)==nullptr)return TCL_ERROR;
    auto *state=new State();
    Tcl_SetAssocData(ip,"GX3DEViewer",release,state);
    projectionFrameRegister(ip,"::GX3DEViewer::presentation",presentationUpdate,state);
    projectionFrameRegister(ip,"::GX3DEViewer::display_objects",displayObjects,state);
    Tcl_CreateNamespace(ip,"::GX3DEViewer",nullptr,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::capabilities",capabilities,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::frame_transport",frameTransport,state,nullptr);
    // Actor updates do not change the camera/projection generation.
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::sketch_resources",sketchResources,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::texture_anchor",textureAnchor,state,nullptr);
    projectionFrameRegister(ip,"::GX3DEViewer::render",render,state);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::cad",cadDispatch,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::validate_dataset_layer",validateDatasetLayer,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::graphics_probe",graphicsProbe,state,nullptr);
    projectionFrameRegister(ip,"::GX3DEViewer::pick",pick,state,true);
    projectionFrameRegister(ip,"::GX3DEViewer::focus_logical",focusLogical,state);
    projectionFrameRegister(ip,"::GX3DEViewer::preset",preset,state);
    projectionFrameRegister(ip,"::GX3DEViewer::camera",cameraRestore,state);
    projectionFrameRegister(ip,"::GX3DEViewer::viewport",viewportResize,state);
    projectionFrameRegister(ip,"::GX3DEViewer::scientific_axes",scientificAxes,state);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::navcube_pick",navcubePick,state,nullptr);
    projectionFrameRegister(ip,"::GX3DEViewer::navcube_click",navcubeClick,state);
    projectionFrameRegister(ip,"::GX3DEViewer::navigate",navigate,state);
    projectionFrameRegister(ip,"::GX3DEViewer::navigate_batch",navigateBatch,state);
    projectionFrameRegister(ip,"::GX3DEViewer::gizmo_select",gizmoSelect,state);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::gizmo_pick",gizmoPick,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::gizmo_begin",gizmoBegin,state,nullptr);
    projectionFrameRegister(ip,"::GX3DEViewer::gizmo_update",gizmoUpdate,state);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::gizmo_end",gizmoEnd,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::export_png",exportPng,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::export_vector",exportVector,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::export_receipt",exportReceipt,state,nullptr);
    projectionFrameRegister(ip,"::GX3DEViewer::timeline",timelineControl,state);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::timeline_capture",timelineCapture,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::plane_begin",planeBegin,state,nullptr);
    projectionFrameRegister(ip,"::GX3DEViewer::plane_update",planeUpdate,state);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::plane_end",planeEnd,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::close",close,state,nullptr);
    Tcl_CreateObjCommand(ip,"::GX3DEViewer::projection",projectionCommand,state,nullptr);
    Tcl_PkgProvide(ip,"Gx3deviewer","0.1.0");return TCL_OK;
}
