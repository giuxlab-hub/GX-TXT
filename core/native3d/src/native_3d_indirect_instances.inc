// SPDX-License-Identifier: GPL-3.0-or-later
// Main-camera visibility and GPU compaction for opaque rigid mesh instances.

struct gx3de_indirect_glyph_record {
    std::array<float,16> transform;
    std::array<float,12> normal;
    std::array<float,4> color,specular;
};
static_assert(sizeof(gx3de_indirect_glyph_record)==144,"Indirect glyph storage must match std430");

struct gx3de_indirect_glyph_group {
    GLuint base,count,block,unused;
};
struct gx3de_indirect_glyph_command {
    GLuint count,instance_count,first_index;
    GLint base_vertex;
    GLuint base_instance;
};

struct gx3de_indirect_glyph_range {size_t first,count;bool cull;};

class gx3de_indirect_glyph_mapper final : public vtkOpenGLGlyph3DHelper {
public:
    static gx3de_indirect_glyph_mapper* New(){return new gx3de_indirect_glyph_mapper;}
    vtkTypeMacro(gx3de_indirect_glyph_mapper,vtkOpenGLGlyph3DHelper);
    bool merged_style=false;
    GLuint indexed_source_records=0;

    bool draw(vtkRenderer* renderer,vtkActor* actor,vtkPolyData* source,
              GLuint instances,size_t command_index,size_t command_count=1,
              const std::vector<gx3de_indirect_glyph_range>* ranges=nullptr){
        if(!source||renderer->GetSelector()||source->GetNumberOfPolys()>UINT32_MAX/3)return false;
        this->CurrentInput=source;
        this->UsingInstancing=true;
        this->RenderPieceStart(renderer,actor);
        auto& dst=this->Primitives[PrimitiveTris];
        const auto expected=source->GetNumberOfPolys()*3;
        if(!dst.IBO||dst.IBO->IndexCount!=expected){
            this->RenderPieceFinish(renderer,actor);return false;
        }
        this->DrawingVertices=false;
        this->UpdateShaders(dst,renderer,actor);
        if(!dst.Program){this->RenderPieceFinish(renderer,actor);return false;}
        dst.VAO->Bind();
        if(!indexed_source_records&&(last_program!=dst.Program||last_instance_buffer!=instances||
           attributes_mtime<dst.ShaderSourceTime.GetMTime()||attributes_mtime<dst.VAO->GetMTime())){
            GLint old_buffer=0;
            glGetIntegerv(GL_ARRAY_BUFFER_BINDING,&old_buffer);
            glBindBuffer(GL_ARRAY_BUFFER,instances);
            auto add_array=[&](const char* name,int columns,int components,size_t offset){
                const auto attribute=glGetAttribLocation(dst.Program->GetHandle(),name);
                if(attribute<0)return;
                for(int column=0;column<columns;++column){
                    glEnableVertexAttribArray(attribute+column);
                    glVertexAttribPointer(attribute+column,components,GL_FLOAT,GL_FALSE,
                        sizeof(gx3de_indirect_glyph_record),reinterpret_cast<void*>(offset+column*16));
                    glVertexAttribDivisor(attribute+column,1);
                }
            };
            add_array("GCMCMatrix",4,4,offsetof(gx3de_indirect_glyph_record,transform));
            add_array("glyphNormalMatrix",3,3,offsetof(gx3de_indirect_glyph_record,normal));
            add_array("glyphColor",1,4,offsetof(gx3de_indirect_glyph_record,color));
            if(merged_style)add_array("glyphSpecular",1,3,offsetof(gx3de_indirect_glyph_record,specular));
            glBindBuffer(GL_ARRAY_BUFFER,old_buffer);
            last_program=dst.Program;last_instance_buffer=instances;
            attributes_mtime=std::max(dst.ShaderSourceTime.GetMTime(),dst.VAO->GetMTime());
        }
        GLint saved_ssbo=0,saved_records=0,saved_indices=0;
        if(indexed_source_records){
            glGetIntegerv(GL_SHADER_STORAGE_BUFFER_BINDING,&saved_ssbo);
            glGetIntegeri_v(GL_SHADER_STORAGE_BUFFER_BINDING,4,&saved_records);
            glGetIntegeri_v(GL_SHADER_STORAGE_BUFFER_BINDING,5,&saved_indices);
            glBindBufferBase(GL_SHADER_STORAGE_BUFFER,4,indexed_source_records);
            glBindBufferBase(GL_SHADER_STORAGE_BUFFER,5,instances);
        }
        dst.IBO->Bind();
        auto* commands=reinterpret_cast<void*>(command_index*sizeof(gx3de_indirect_glyph_command));
        if(ranges&&!ranges->empty()){
            auto* coordinates=this->GetVBOs()->GetVBO("vertexMC");
            if(!coordinates||coordinates->GetDataType()!=VTK_FLOAT||
               coordinates->GetCoordShiftAndScaleEnabled())ranges=nullptr;
        }
        GLint cull_mode=GL_BACK,front_face=GL_CCW;
        if(ranges&&!ranges->empty()){
            glGetIntegerv(GL_CULL_FACE_MODE,&cull_mode);glGetIntegerv(GL_FRONT_FACE,&front_face);
        }
        if(ranges&&!ranges->empty()&&front_face==GL_CCW&&!glIsEnabled(GL_CULL_FACE)){
            if(cull_mode!=GL_BACK)glCullFace(GL_BACK);
            bool cull=false;
            for(const auto& range:*ranges){
                if(cull!=range.cull){
                    cull=range.cull;
                    if(cull)glEnable(GL_CULL_FACE);
                    else glDisable(GL_CULL_FACE);
                }
                glMultiDrawElementsIndirect(GL_TRIANGLES,GL_UNSIGNED_INT,
                    reinterpret_cast<void*>(range.first*sizeof(gx3de_indirect_glyph_command)),
                    static_cast<GLsizei>(range.count),0);
            }
            if(cull)glDisable(GL_CULL_FACE);
            if(cull_mode!=GL_BACK)glCullFace(cull_mode);
        }else if(command_count==1)glDrawElementsIndirect(GL_TRIANGLES,GL_UNSIGNED_INT,commands);
        else glMultiDrawElementsIndirect(GL_TRIANGLES,GL_UNSIGNED_INT,commands,
            static_cast<GLsizei>(command_count),0);
        dst.IBO->Release();
        if(indexed_source_records){
            glBindBufferBase(GL_SHADER_STORAGE_BUFFER,4,saved_records);
            glBindBufferBase(GL_SHADER_STORAGE_BUFFER,5,saved_indices);
            glBindBuffer(GL_SHADER_STORAGE_BUFFER,saved_ssbo);
        }
        this->RenderPieceFinish(renderer,actor);
        return true;
    }
protected:
    void ReplaceShaderValues(std::map<vtkShader::Type,vtkShader*> shaders,
                             vtkRenderer* renderer,vtkActor* actor) override {
        this->Superclass::ReplaceShaderValues(shaders,renderer,actor);
        if(indexed_source_records){
            auto& shader=*shaders[vtkShader::Vertex];
            auto vertex=shader.GetSource();
            vtkShaderProgram::Substitute(vertex,"//VTK::System::Dec",R"glsl(//VTK::System::Dec
#extension GL_ARB_shader_draw_parameters : require
#extension GL_ARB_shader_storage_buffer_object : require
struct GXInstanceRecord {mat4 model;mat3 rotation;vec4 rgba;vec4 specular;};
layout(std430,binding=4) readonly buffer GXRecords {GXInstanceRecord gxRecords[];};
layout(std430,binding=5) readonly buffer GXIndices {uint gxIndices[];};
GXInstanceRecord gxInstance;
)glsl",false);
            vtkShaderProgram::Substitute(vertex,"in mat4 GCMCMatrix;","#define GCMCMatrix gxInstance.model");
            vtkShaderProgram::Substitute(vertex,"in mat3 glyphNormalMatrix;","#define glyphNormalMatrix gxInstance.rotation");
            vtkShaderProgram::Substitute(vertex,"in vec4 glyphColor;","#define glyphColor gxInstance.rgba");
            vtkShaderProgram::Substitute(vertex,"in vec3 glyphSpecular;","#define glyphSpecular gxInstance.specular.xyz");
            const auto signature=vertex.find("void main()");
            const auto begin=signature==std::string::npos?signature:vertex.find('{',signature);
            if(begin!=std::string::npos)vertex.insert(begin+1,
                "\n gxInstance = gxRecords[gxIndices[gl_BaseInstanceARB+gl_InstanceID]];\n");
            shader.SetSource(vertex);
        }
        if(!merged_style)return;
        // Packed glyphs are untextured opaque surfaces. Their actor and
        // vertex opacity are both one, so let depth tests run before lighting.
        auto& fragment=*shaders[vtkShader::Fragment];
        auto text=fragment.GetSource();
        if(vtkShaderProgram::Substitute(text,
            "if (gl_FragData[0].a <= 0.0)\n    {\n    discard;\n    }",""))
            fragment.SetSource(text);
    }
    void ReplaceShaderColor(std::map<vtkShader::Type,vtkShader*> shaders,
                           vtkRenderer* renderer,vtkActor* actor) override {
        this->Superclass::ReplaceShaderColor(shaders,renderer,actor);
        if(!merged_style)return;
        auto& vertex=*shaders[vtkShader::Vertex];
        auto& fragment=*shaders[vtkShader::Fragment];
        auto frag=fragment.GetSource();
        if(!vtkShaderProgram::Substitute(frag,"specularIntensity * specularColorUniform;",
                                        "specularIntensity * glyphSpecularColor;"))return;
        auto vert=vertex.GetSource();
        vtkShaderProgram::Substitute(vert,"in vec4 glyphColor;",
            "in vec4 glyphColor;\nin vec3 glyphSpecular;\nflat out vec3 glyphSpecularColor;");
        vtkShaderProgram::Substitute(vert,"vertexColorVSOutput =  glyphColor;",
            "vertexColorVSOutput =  glyphColor;\nglyphSpecularColor = glyphSpecular;");
        vtkShaderProgram::Substitute(frag,"uniform vec3 specularColorUniform;",
            "flat in vec3 glyphSpecularColor;");
        vertex.SetSource(vert);
        fragment.SetSource(frag);
    }
    gx3de_indirect_glyph_mapper()=default;
    ~gx3de_indirect_glyph_mapper() override=default;
private:
    vtkWeakPointer<vtkShaderProgram> last_program;
    GLuint last_instance_buffer=0;
    vtkMTimeType attributes_mtime=0;
};

struct gx3de_indirect_glyph_visibility {
    GLuint reduction=0,selection=0;
    GLuint tiles=0,centers=0,sampler=0;
    GLuint groups=0,source_records=0,compacted_records=0,commands=0,meshlets_buffer=0;
    size_t tile_bytes=0,shape_capacity=0;
    uint64_t mapper_gpu_bytes=0,reserved_gpu_bytes=0;
    GLint group_limit=0;
    bool shaders_unavailable=false;
    gx3de_target* target=nullptr;
    GLint reduction_origin=-1,reduction_extent=-1,selection_projection=-1,selection_extent=-1;
    GLint prior_indirect_buffer=0;
    std::unordered_map<const vtkActor*,size_t> offsets;
    std::vector<gx3de_indirect_glyph_group> group_data;
    std::vector<gx3de_indirect_glyph_record> record_data;
    std::vector<gx3de_indirect_glyph_command> command_data;
    bool merged=false,merged_rendered=false;
    GLint merged_mode=-1;
    bool meshlets=false;
    GLint meshlet_mode=-1;
    struct Bounds {std::array<float,4> center,half_extents;};
    struct Meshlet {Bounds bounds;std::array<GLuint,4> draw;};
    struct SourceMeshlet {Bounds bounds;GLuint first,count;};
    std::unordered_map<vtkPolyData*,std::vector<SourceMeshlet>> source_meshlets;
    std::vector<Meshlet> meshlet_data;
    static constexpr uint32_t use_whole_mesh=0x80000000u;
    static constexpr vtkIdType batch_triangles=128;
    size_t index_capacity=0;
    uint64_t meshlet_gpu_bytes=0;
    vtkSmartPointer<vtkPolyData> combined_geometry;
    vtkSmartPointer<gx3de_indirect_glyph_mapper> combined_mapper;
    vtkWeakPointer<vtkOpenGLRenderWindow> combined_owner;
    std::unordered_map<vtkPolyData*,GLuint> geometry_offsets;
    std::unordered_map<vtkPolyData*,bool> closed_boxes;
    std::vector<gx3de_indirect_glyph_range> draw_ranges;
    std::vector<size_t> batch_command_starts;

    static bool source_is_box_shells(vtkPolyData* poly){
        using Position=std::array<double,3>;
        using Edge=std::pair<size_t,size_t>;
        std::map<Position,size_t> indices;
        std::vector<Position> vertices;
        std::vector<size_t> source_to_welded(poly->GetNumberOfPoints());
        for(vtkIdType i=0;i<poly->GetNumberOfPoints();++i){
            Position p{};
            poly->GetPoint(i,p.data());
            if(!std::isfinite(p[0])||!std::isfinite(p[1])||!std::isfinite(p[2]))return false;
            // Match the native glyph buffer. Face corners can differ in the
            // authored doubles while quantizing to the same GPU position.
            for(double& coordinate:p){
                coordinate=static_cast<float>(coordinate);
                if(!std::isfinite(coordinate))return false;
            }
            auto [it,inserted]=indices.emplace(p,vertices.size());
            if(inserted)vertices.push_back(p);
            source_to_welded[i]=it->second;
        }
        std::vector<size_t> roots(vertices.size());
        std::vector<bool> used(vertices.size(),false);
        std::iota(roots.begin(),roots.end(),size_t(0));
        auto root=[&](size_t i){
            while(roots[i]!=i){roots[i]=roots[roots[i]];i=roots[i];}
            return i;
        };
        struct EdgeUse{int balance=0,count=0;};
        std::map<Edge,EdgeUse> edges;
        std::vector<std::array<size_t,3>> faces;
        faces.reserve(poly->GetNumberOfPolys());
        vtkIdType n=0;const vtkIdType* ids=nullptr;
        auto* cells=poly->GetPolys();
        for(cells->InitTraversal();cells->GetNextCell(n,ids);){
            if(n!=3)return false;
            std::array<size_t,3> points{source_to_welded[ids[0]],source_to_welded[ids[1]],source_to_welded[ids[2]]};
            for(int i=0;i<3;++i){
                const auto a=points[i],b=points[(i+1)%3];
                if(a==b)return false;
                used[a]=true;
                auto& edge=edges[std::minmax(a,b)];
                ++edge.count;edge.balance+=a<b?1:-1;
                if(edge.count>2)return false;
                roots[root(b)]=root(a);
            }
            faces.push_back(points);
        }
        if(edges.empty())return false;
        for(const auto& [edge,use]:edges)if(use.count!=2||use.balance!=0)return false;

        struct Box{Position lo,hi;std::array<double,6> areas{};};
        std::unordered_map<size_t,Box> shells;
        for(size_t i=0;i<vertices.size();++i){
            if(!used[i])continue;
            const auto& p=vertices[i];
            auto [item,inserted]=shells.try_emplace(root(i),Box{p,p});
            for(int axis=0;axis<3;++axis){
                item->second.lo[axis]=std::min(item->second.lo[axis],p[axis]);
                item->second.hi[axis]=std::max(item->second.hi[axis],p[axis]);
            }
        }
        for(const auto& t:faces){
            auto& box=shells.at(root(t[0]));
            const auto& a=vertices[t[0]];const auto& b=vertices[t[1]];const auto& c=vertices[t[2]];
            bool planar=false;
            for(int axis=0;axis<3;++axis){
                if(a[axis]!=b[axis]||a[axis]!=c[axis]||
                   (a[axis]!=box.lo[axis]&&a[axis]!=box.hi[axis]))continue;
                const int u=(axis+1)%3,v=(axis+2)%3;
                const bool high=a[axis]==box.hi[axis];
                const double area=((b[u]-a[u])*(c[v]-a[v])-(b[v]-a[v])*(c[u]-a[u]))*(high?1.:-1.);
                if(!(area>0)||!std::isfinite(area))return false;
                box.areas[2*axis+high]+=area;
                planar=true;
                break;
            }
            if(!planar)return false;
        }
        for(const auto& [id,box]:shells){
            for(int axis=0;axis<3;++axis){
                const auto u=(axis+1)%3,v=(axis+2)%3;
                const auto area=2*(box.hi[u]-box.lo[u])*(box.hi[v]-box.lo[v]);
                if(!(area>0)||!std::isfinite(area)||
                   std::abs(box.areas[2*axis]-area)>1e-11*area||
                   std::abs(box.areas[2*axis+1]-area)>1e-11*area)return false;
            }
        }
        return true;
    }

    struct UploadState {vtkActor* actor;vtkMTimeType revision;};
    bool combine_sources(vtkOpenGLRenderWindow* owner,bool split){
        source_meshlets.clear();closed_boxes.clear();
        // Use the display prototypes already prepared for the individual
        // glyph batches. Source mesh IDs and exact pick actors stay intact.
        std::unordered_map<vtkPolyData*,GLuint> offsets;
        vtkNew<vtkPoints> points;
        points->SetDataTypeToDouble();
        vtkNew<vtkFloatArray> normals;
        normals->SetNumberOfComponents(3);
        bool has_normal_sources=false,has_flat_sources=false;
        vtkNew<vtkCellArray> triangles;
        for(const auto* batch:active_batches)for(const auto& candidate:batch->direct_sources){
            auto* poly=candidate.GetPointer();
            if(!poly||offsets.count(poly))continue;
            auto* normal=poly->GetPointData()->GetNormals();
            if(normal){
                if(normal->GetNumberOfTuples()!=poly->GetNumberOfPoints())return false;
                has_normal_sources=true;
            }else{
                has_flat_sources=true;
            }
            // A packed mapper must use the original normal calculation for
            // all its sources, including derivative normals on flat meshes.
            if(has_normal_sources&&has_flat_sources)return false;
            const auto first=points->GetNumberOfPoints();
            if(first+poly->GetNumberOfPoints()>INT_MAX||triangles->GetNumberOfCells()+
               poly->GetNumberOfPolys()>UINT32_MAX/3)return false;
            offsets.emplace(poly,static_cast<GLuint>(triangles->GetNumberOfCells()*3));
            bool safe=false;
            try{safe=source_is_box_shells(poly);}catch(const std::bad_alloc&){}
            closed_boxes.emplace(poly,safe);
            for(vtkIdType i=0;i<poly->GetNumberOfPoints();++i){
                double row[3];
                poly->GetPoint(i,row);
                points->InsertNextPoint(row);
                if(normal){
                    normal->GetTuple(i,row);
                    normals->InsertNextTuple(row);
                }
            }
            auto* cells=poly->GetPolys();
            vtkIdType n=0;
            const vtkIdType* ids=nullptr;
            auto& packets=source_meshlets[poly];
            std::array<double,3> lo,hi;
            auto reset_bounds=[&](){
                lo.fill(std::numeric_limits<double>::infinity());
                hi.fill(-std::numeric_limits<double>::infinity());
            };
            const auto packet_first_source=triangles->GetNumberOfCells();
            const auto packet_end=packet_first_source+poly->GetNumberOfPolys();
            bool split_source=split&&poly->GetNumberOfPolys()>batch_triangles;
            reset_bounds();
            auto packet_first=packet_first_source;
            for(cells->InitTraversal();cells->GetNextCell(n,ids);){
                if(n!=3)return false;
                const vtkIdType indices[]{first+ids[0],first+ids[1],first+ids[2]};
                triangles->InsertNextCell(3,indices);
                if(!split_source)continue;
                for(int v=0;v<3;++v){
                    double xyz[3];
                    poly->GetPoint(ids[v],xyz);
                    for(int axis=0;axis<3;++axis){
                        lo[axis]=std::min(lo[axis],xyz[axis]);
                        hi[axis]=std::max(hi[axis],xyz[axis]);
                    }
                }
                const auto end=triangles->GetNumberOfCells();
                if(end-packet_first>=batch_triangles||end==packet_end){
                    Bounds bounds{};
                    for(int axis=0;axis<3;++axis){
                        bounds.center[axis]=float(lo[axis]*.5+hi[axis]*.5);
                        bounds.half_extents[axis]=float((hi[axis]-lo[axis])*.5+
                            8*std::numeric_limits<float>::epsilon()*
                            std::max({std::abs(hi[axis]),std::abs(lo[axis]),1.}));
                    }
                    packets.push_back({bounds,GLuint(packet_first*3),GLuint((end-packet_first)*3)});
                    packet_first=end;
                    reset_bounds();
                }
            }
        }
        if(points->GetNumberOfPoints()==0)return false;
        if(combined_mapper&&combined_owner)combined_mapper->ReleaseGraphicsResources(combined_owner);
        geometry_offsets=std::move(offsets);
        combined_owner=owner;
        combined_geometry=vtkSmartPointer<vtkPolyData>::New();
        combined_geometry->SetPoints(points);
        if(has_normal_sources)combined_geometry->GetPointData()->SetNormals(normals);
        combined_geometry->SetPolys(triangles);
        combined_mapper=vtkSmartPointer<gx3de_indirect_glyph_mapper>::New();
        combined_mapper->SetInputData(combined_geometry);
        combined_mapper->ScalarVisibilityOff();
        combined_mapper->merged_style=true;
        return true;
    }
    std::vector<UploadState> uploaded;
    std::vector<std::pair<size_t,size_t>> changed_spans;
    std::vector<Bounds> shapes;
    std::vector<const gx3de_instance_batch*> active_batches;

    static GLuint compile(const char* source){
        const auto shader=glCreateShader(GL_COMPUTE_SHADER);
        glShaderSource(shader,1,&source,nullptr);glCompileShader(shader);
        GLint status=0;glGetShaderiv(shader,GL_COMPILE_STATUS,&status);
        if(!status){glDeleteShader(shader);return 0;}
        const auto program=glCreateProgram();glAttachShader(program,shader);
        glLinkProgram(program);glDeleteShader(shader);glGetProgramiv(program,GL_LINK_STATUS,&status);
        if(status)return program;
        glDeleteProgram(program);return 0;
    }

    bool initialize(unsigned batch_width){
        if(reduction&&selection)return true;
        if(shaders_unavailable)return false;
        GLint bindings=0;
        glGetIntegerv(GL_MAX_SHADER_STORAGE_BUFFER_BINDINGS,&bindings);
        glGetIntegeri_v(GL_MAX_COMPUTE_WORK_GROUP_COUNT,0,&group_limit);
        if(bindings<7||group_limit<1){shaders_unavailable=true;return false;}
        constexpr const char* reduce=R"glsl(#version 430
layout(local_size_x=8,local_size_y=8) in;
layout(binding=0) uniform sampler2D opaque_depth;
layout(std430,binding=0) buffer Dest { float farthest[]; };
uniform ivec2 origin;
uniform ivec2 extent;
shared float values[64];
void main(){
    ivec2 start=ivec2(gl_WorkGroupID.xy)*16+ivec2(gl_LocalInvocationID.xy)*2;
    float depth=0.0;
    for(int y=0;y<2;++y)for(int x=0;x<2;++x){
        ivec2 pixel=start+ivec2(x,y);
        depth=max(depth,all(lessThan(pixel,extent))?texelFetch(opaque_depth,origin+pixel,0).r:1.0);
    }
    uint lane=gl_LocalInvocationIndex;
    values[lane]=depth;
    barrier();
    for(uint step=32;step>0;step>>=1){
        if(lane<step)values[lane]=max(values[lane],values[lane+step]);
        barrier();
    }
    if(lane==0)farthest[gl_WorkGroupID.x+gl_WorkGroupID.y*gl_NumWorkGroups.x]=values[0];
}
)glsl";
        constexpr const char* masks=R"glsl(#version 430
layout(local_size_x=GX3DE_BATCH_WIDTH) in;
layout(std430,binding=0) readonly buffer Tiles { float farthest[]; };
struct Bounds { vec4 center; vec4 half_extents; };
layout(std430,binding=1) readonly buffer Shapes { Bounds boxes[]; };
layout(std430,binding=2) readonly buffer Groups { uvec4 groups[]; };
struct Record { mat4 transform; mat3 normal; vec4 color; vec4 specular; };
struct Command { uint count; uint active_count; uint first_index; int base_vertex; uint base_instance; };
layout(std430,binding=3) readonly buffer SourceRecords { Record source_records[]; };
layout(std430,binding=4) writeonly buffer VisibleRecords { Record visible_records[]; };
layout(std430,binding=4) writeonly buffer VisibleIndices { uint visible_indices[]; };
layout(std430,binding=5) buffer Commands { Command draw_commands[]; };
struct Meshlet {Bounds bounds;uvec4 draw;};
layout(std430,binding=6) readonly buffer Meshlets { Meshlet meshlets[]; };
shared uint prefix[GX3DE_BATCH_WIDTH];
uniform mat4 projection;
uniform int merged_mode;
uniform int meshlet_mode;
uniform ivec2 extent;
bool beyond_plane(vec4 center,vec4 x,vec4 y,vec4 z,int n,float sign,float expand){
    float c=expand*center.w+sign*center[n];
    float bound=abs(expand*x.w+sign*x[n])+abs(expand*y.w+sign*y[n])+abs(expand*z.w+sign*z[n]);
    float error=6.e-5*(1.+abs(center.w)+abs(center[n])+
        abs(x.w)+abs(x[n])+abs(y.w)+abs(y[n])+abs(z.w)+abs(z[n]));
    return c+bound < -error;
}
bool should_draw(Bounds bounds){
    if(any(isnan(bounds.center))||any(isinf(bounds.center))||
       any(isnan(bounds.half_extents))||any(isinf(bounds.half_extents)))return true;
    vec2 lo=vec2(1e30),hi=vec2(-1e30);
    float closest=1.0;
    vec4 center=projection*vec4(bounds.center.xyz,1);
    vec4 x=projection[0]*bounds.half_extents.x;
    vec4 y=projection[1]*bounds.half_extents.y;
    vec4 z=projection[2]*bounds.half_extents.z;
    // Reject a box only when the complete transformed bound lies outside
    // a clip plane. Keep the pixel margin and leave near-plane intersection
    // cases to the existing conservative depth test.
    vec2 expand=1.+4./vec2(extent);
    if(beyond_plane(center,x,y,z,0,1.,expand.x)||beyond_plane(center,x,y,z,0,-1.,expand.x)||
       beyond_plane(center,x,y,z,1,1.,expand.y)||beyond_plane(center,x,y,z,1,-1.,expand.y)||
       beyond_plane(center,x,y,z,2,1.,1.)||beyond_plane(center,x,y,z,2,-1.,1.))return false;
    for(int i=0;i<8;++i){
        vec3 direction=vec3((i&1)!=0?1.0:-1.0,(i&2)!=0?1.0:-1.0,(i&4)!=0?1.0:-1.0);
        vec4 clip=center+direction.x*x+direction.y*y+direction.z*z;
        if(clip.w<=1e-9||clip.z+clip.w<=1e-6*max(1.,clip.w))return true;
        vec3 unit=clip.xyz/clip.w*0.5+0.5;
        closest=min(closest,unit.z);
        vec2 pixel=unit.xy*vec2(extent);
        lo=min(lo,pixel);hi=max(hi,pixel);
    }
    if(any(lessThan(hi,vec2(-2.0)))||any(greaterThan(lo,vec2(extent)+2.0))){
        return false;
    }
    ivec2 first=ivec2(clamp(lo-2.0,vec2(0),vec2(extent-1)))/16;
    ivec2 last=ivec2(clamp(hi+2.0,vec2(0),vec2(extent-1)))/16;
    int pitch=(extent.x+15)/16;
    for(int y=first.y;y<=last.y;++y)for(int x=first.x;x<=last.x;++x)
        if(farthest[y*pitch+x]>=closest-2.e-5)return true;
    return false;
}
void main(){
    uint packet=gl_WorkGroupID.x;
    uvec4 group=groups[meshlet_mode!=0?meshlets[packet].draw.x:packet];
    uint lane=gl_LocalInvocationID.x;
    uint id=group.x+lane;
    const uint whole_mesh=0x80000000u;
    uint packet_kind=meshlet_mode!=0?meshlets[packet].draw.w:0u;
    if(meshlet_mode!=0){
        bool use_whole=(group.w&whole_mesh)!=0u;
        uint lod=group.w&~whole_mesh;
        if(lod!=meshlets[packet].draw.y||(packet_kind==1u&&use_whole)||(packet_kind==2u&&!use_whole)){
            if(lane==0u)draw_commands[packet].active_count=0u;
            return;
        }
    }
    bool keep=false;
    if(lane<group.y){
        if(meshlet_mode!=0&&packet_kind==1u){
            mat4 pose=source_records[id].transform;
            Bounds local=meshlets[packet].bounds,world;
            world.center=pose*vec4(local.center.xyz,1);
            vec3 c0=abs(pose[0].xyz),c1=abs(pose[1].xyz),c2=abs(pose[2].xyz);
            vec3 e=c0*local.half_extents.x+c1*local.half_extents.y+c2*local.half_extents.z;
            vec3 grow=abs(pose[3].xyz)+c0*abs(local.center.x)+c1*abs(local.center.y)+
                c2*abs(local.center.z)+e+1.;
            world.half_extents=vec4(e+3.82e-6*grow,0);
            keep=should_draw(world);
        }else keep=should_draw(boxes[id]);
    }
    prefix[lane]=keep?1u:0u;
    barrier();
    for(uint step=1u;step<uint(GX3DE_BATCH_WIDTH);step*=2u){
        uint value=lane>=step?prefix[lane-step]:0u;
        barrier();
        prefix[lane]+=value;
        barrier();
    }
    if(keep){
        uint offset=meshlet_mode!=0?meshlets[packet].draw.z:group.x;
        uint destination=offset+prefix[lane]-1u;
        if(meshlet_mode!=0)visible_indices[destination]=id;
        else visible_records[destination]=source_records[id];
    }
    if(lane==uint(GX3DE_BATCH_WIDTH-1)){
        if(meshlet_mode!=0)draw_commands[packet].active_count=prefix[GX3DE_BATCH_WIDTH-1];
        else for(uint i=0u;i<3u;++i)
            draw_commands[group.z+i].active_count=(merged_mode==0||group.w==i)?prefix[GX3DE_BATCH_WIDTH-1]:0;
    }
}
)glsl";
        reduction=compile(reduce);
        std::string source=masks;
        source.insert(source.find('\n')+1,"#define GX3DE_BATCH_WIDTH "+std::to_string(batch_width)+"\n");
        selection=compile(source.c_str());
        if(!reduction||!selection){release();shaders_unavailable=true;return false;}
        reduction_origin=glGetUniformLocation(reduction,"origin");
        reduction_extent=glGetUniformLocation(reduction,"extent");
        selection_projection=glGetUniformLocation(selection,"projection");
        merged_mode=glGetUniformLocation(selection,"merged_mode");
        meshlet_mode=glGetUniformLocation(selection,"meshlet_mode");
        selection_extent=glGetUniformLocation(selection,"extent");
        glCreateBuffers(1,&tiles);glCreateBuffers(1,&centers);glCreateBuffers(1,&groups);
        glCreateBuffers(1,&source_records);glCreateBuffers(1,&compacted_records);glCreateBuffers(1,&commands);
        glCreateBuffers(1,&meshlets_buffer);
        glGenSamplers(1,&sampler);
        glSamplerParameteri(sampler,GL_TEXTURE_MIN_FILTER,GL_NEAREST);
        glSamplerParameteri(sampler,GL_TEXTURE_MAG_FILTER,GL_NEAREST);
        glSamplerParameteri(sampler,GL_TEXTURE_COMPARE_MODE,GL_NONE);
        return true;
    }

    void release(){
        if(reduction)glDeleteProgram(reduction);
        if(selection)glDeleteProgram(selection);
        if(tiles)glDeleteBuffers(1,&tiles);
        if(centers)glDeleteBuffers(1,&centers);
        if(groups)glDeleteBuffers(1,&groups);
        if(source_records)glDeleteBuffers(1,&source_records);
        if(compacted_records)glDeleteBuffers(1,&compacted_records);
        if(commands)glDeleteBuffers(1,&commands);
        if(meshlets_buffer)glDeleteBuffers(1,&meshlets_buffer);
        meshlets_buffer=0;index_capacity=0;meshlet_gpu_bytes=0;meshlets=false;
        meshlet_data.clear();source_meshlets.clear();
        if(sampler)glDeleteSamplers(1,&sampler);
        reduction=selection=tiles=centers=groups=source_records=compacted_records=commands=sampler=0;
        tile_bytes=shape_capacity=mapper_gpu_bytes=0;
        uploaded.clear();
        if(combined_mapper&&combined_owner)combined_mapper->ReleaseGraphicsResources(combined_owner);
        combined_mapper=nullptr;combined_geometry=nullptr;combined_owner=nullptr;geometry_offsets.clear();merged=false;
        if(target)target->indirect_glyph_gpu_bytes-=
            std::min(target->indirect_glyph_gpu_bytes,reserved_gpu_bytes);
        reserved_gpu_bytes=0;
    }

    bool update(vtkMatrix4x4* matrix,const gx3de_render_viewport& viewport,GLuint available_depth=0,
                const std::unordered_set<vtkProp*>* moving=nullptr,const std::vector<uint32_t>* lods=nullptr,
                bool allow_packets=true){
        target=viewport.viewport->target;
        if(!GLEW_VERSION_4_5||target->gl_software_adapter||
           target->engine->graphics.execution==GX3DE_GRAPHICS_SOFTWARE)return false;
        GLint framebuffer=0,depth=0,kind=0,samples=0,region[4]{};
        glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING,&framebuffer);
        glGetIntegerv(GL_SAMPLES,&samples);glGetIntegerv(GL_VIEWPORT,region);
        if(!framebuffer||samples||region[2]<=0||region[3]<=0)return false;
        if(available_depth)depth=static_cast<GLint>(available_depth);
        else{
            glGetNamedFramebufferAttachmentParameteriv(framebuffer,GL_DEPTH_ATTACHMENT,GL_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE,&kind);
            if(kind!=GL_TEXTURE)return false;
            glGetNamedFramebufferAttachmentParameteriv(framebuffer,GL_DEPTH_ATTACHMENT,GL_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME,&depth);
        }
        if(!depth)return false;
        active_batches.clear();
        uint64_t active_indices=0;
        for(const auto& batch:viewport.instance_batches){
            if(moving&&!moving->count(batch.actor))continue;
            active_batches.push_back(&batch);
            if(moving||lods)active_indices=renderer_sat_add(active_indices,
                renderer_sat_mul(batch.props.size(),batch.source_index_counts[0]));
        }
        // A depth reduction costs more than drawing a few simple moving meshes.
        if(active_batches.empty()||(moving&&active_indices<300000)||!initialize(viewport.glyph_batch_width)||
           active_batches.size()>static_cast<size_t>(group_limit))return false;
        const auto& batches=active_batches;
        const int columns=(region[2]+15)/16,rows=(region[3]+15)/16;
        const auto wanted_tiles=renderer_sat_mul(renderer_sat_mul(columns,rows),sizeof(float));
        const auto* packet_policy=std::getenv("GXTXT_NATIVE3D_MESHLETS");
        const bool want_meshlets=allow_packets&&lods&&active_indices>=3000000&&GLEW_ARB_shader_draw_parameters&&
            (!packet_policy||std::strcmp(packet_policy,"0")!=0);
        bool topology_changed=uploaded.size()!=batches.size()||merged!=(lods!=nullptr)||meshlets!=want_meshlets;
        if(!topology_changed){
            for(size_t i=0;i<batches.size();++i)if(uploaded[i].actor!=batches[i]->actor.GetPointer()){
                topology_changed=true;break;
            }
        }
        size_t wanted_shapes=shapes.size();
        if(topology_changed){
            wanted_shapes=0;
            mapper_gpu_bytes=0;
            for(const auto* entry:batches){
                const auto& batch=*entry;
                if(batch.props.size()>viewport.glyph_batch_width||batch.props.empty()||
                   batch.props.size()>static_cast<size_t>(INT_MAX)-wanted_shapes)return false;
                wanted_shapes+=batch.props.size();
                mapper_gpu_bytes=renderer_sat_add(mapper_gpu_bytes,batch.indirect_mapper_gpu_bytes);
            }
        }
        auto additional=renderer_sat_add(wanted_tiles,mapper_gpu_bytes);
        additional=renderer_sat_add(additional,renderer_sat_mul(std::max(wanted_shapes,shape_capacity),
            2*sizeof(gx3de_indirect_glyph_record)+sizeof(shapes.front())));
        additional=renderer_sat_add(additional,renderer_sat_mul(batches.size(),
            sizeof(gx3de_indirect_glyph_group)+3*sizeof(gx3de_indirect_glyph_command)));
        uint64_t packet_bytes=meshlet_gpu_bytes;
        if(topology_changed&&want_meshlets){
            uint64_t packet_count=0,index_count=0;
            for(const auto* batch:batches)for(auto count:batch->source_index_counts){
                if(!count)continue;
                const uint64_t per_source=(count+3ull*batch_triangles-1)/(3ull*batch_triangles);
                const auto commands=per_source==1?1:per_source+1;
                packet_count=renderer_sat_add(packet_count,commands);
                index_count=renderer_sat_add(index_count,renderer_sat_mul(commands,batch->props.size()));
            }
            GLint64 max_storage=0;
            glGetInteger64v(GL_MAX_SHADER_STORAGE_BLOCK_SIZE,&max_storage);
            if(max_storage<=0||packet_count>static_cast<uint64_t>(group_limit)||index_count>UINT32_MAX||
               renderer_sat_mul(index_count,sizeof(GLuint))>uint64_t(max_storage)||
               renderer_sat_mul(packet_count,sizeof(Meshlet))>uint64_t(max_storage)||
               renderer_sat_mul(wanted_shapes,sizeof(gx3de_indirect_glyph_record))>uint64_t(max_storage))
                return update(matrix,viewport,available_depth,moving,lods,false);
            packet_bytes=renderer_sat_add(renderer_sat_mul(packet_count,sizeof(Meshlet)+sizeof(gx3de_indirect_glyph_command)),
                renderer_sat_mul(index_count,sizeof(GLuint)));
        }
        additional=renderer_sat_add(additional,packet_bytes);
        const auto added=additional>reserved_gpu_bytes?additional-reserved_gpu_bytes:0;
        const auto budget=renderer_effective_gpu_budget(target);
        if(budget&&added){
            const auto used=renderer_sat_add(target->gpu_estimated_bytes,
                renderer_sat_add(target->glyph_mask_gpu_bytes,target->indirect_glyph_gpu_bytes));
            if(renderer_sat_add(used,added)>budget||(shadow_cache_fits(target)&&!shadow_cache_fits(target,added)))
                return want_meshlets&&update(matrix,viewport,available_depth,moving,lods,false);
        }
        if(lods&&topology_changed){
            auto* owner=vtkOpenGLRenderWindow::SafeDownCast(viewport.renderer->GetRenderWindow());
            if(!owner||!combine_sources(owner,want_meshlets))return false;
        }
        merged=lods!=nullptr;
        meshlets=want_meshlets;
        meshlet_gpu_bytes=packet_bytes;
        if(merged&&combined_mapper)combined_mapper->indexed_source_records=meshlets?source_records:0;
        merged_rendered=false;
        if(topology_changed){
            shapes.clear();offsets.clear();group_data.clear();record_data.clear();command_data.clear();uploaded.clear();
            meshlet_data.clear();batch_command_starts.clear();
            size_t base=0,output_offset=0;
            for(const auto* entry:batches){
                batch_command_starts.push_back(command_data.size());
                const auto& batch=*entry;
                offsets.emplace(batch.actor,group_data.size());
                group_data.push_back({static_cast<GLuint>(base),static_cast<GLuint>(batch.props.size()),
                                      static_cast<GLuint>(command_data.size()),0});
                for(size_t level=0;level<batch.source_index_counts.size();++level){
                    const auto* source=batch.direct_sources[level].GetPointer();
                    const auto offset=merged&&source?geometry_offsets.at(batch.direct_sources[level]):0u;
                    if(meshlets&&source){
                        const auto found=source_meshlets.find(batch.direct_sources[level]);
                        if(found==source_meshlets.end())return false;
                        auto append=[&](const Bounds& bounds,GLuint count,GLuint first,GLuint kind){
                            meshlet_data.push_back({bounds,{GLuint(group_data.size()-1),GLuint(level),
                                GLuint(output_offset),kind}});
                            command_data.push_back({count,0,first,0,GLuint(output_offset)});
                            output_offset+=batch.props.size();
                        };
                        const auto& parts=found->second;
                        append({},batch.source_index_counts[level],offset,parts.empty()?0u:2u);
                        for(const auto& part:parts)append(part.bounds,part.count,part.first,1u);
                    }else if(!meshlets)
                        command_data.push_back({batch.source_index_counts[level],0,offset,0,static_cast<GLuint>(base)});
                }
                uploaded.push_back({batch.actor,0});
                base+=batch.props.size();
            }
            batch_command_starts.push_back(command_data.size());
            shapes.resize(base);
            record_data.resize(base);
            if(meshlets&&(meshlet_data.empty()||meshlet_data.size()>size_t(group_limit))){
                uploaded.clear();
                return false;
            }
            index_capacity=output_offset;
        }
        changed_spans.clear();
        bool selection_changed=false;
        for(size_t b=0;b<batches.size();++b){
            const auto& batch=*batches[b];
            const auto revision=batch.instances->GetMTime();
            if(uploaded[b].revision==revision)continue;
            uploaded[b].revision=revision;
            const size_t base=group_data[b].base;
            const size_t count=batch.props.size();
            if(!changed_spans.empty()&&changed_spans.back().second==base)
                changed_spans.back().second+=count;
            else changed_spans.emplace_back(base,base+count);
            const auto* bounds=batch.source_bounds.data();
            std::array<double,3> offset{},half_extents{};
            for(unsigned axis=0;axis<3;++axis){
                offset[axis]=0.5*bounds[2*axis]+0.5*bounds[2*axis+1];
                half_extents[axis]=(bounds[2*axis+1]-bounds[2*axis])*0.5;
            }
            std::array<float,4> color{};
            const auto* rgb=batch.actor->GetProperty()->GetColor();
            for(unsigned channel=0;channel<3;++channel)
                color[channel]=float(std::lround(255*rgb[channel]))/255.f;
            color[3]=1.0f;
            const auto* specular=batch.actor->GetProperty()->GetSpecularColor();
            for(size_t i=0;i<count;++i){
                auto& record=record_data[base+i];
                const auto& pose=viewport.props[batch.props[i]].pose;
                auto& box=shapes[base+i];
                for(unsigned axis=0;axis<3;++axis){
                    const double position=pose.m[12+axis];
                    double center=position,extent=0.0,roundoff=std::abs(position)+1.0;
                    for(unsigned column=0;column<3;++column){
                        const auto linear=pose.m[4*column+axis];
                        center+=linear*offset[column];
                        extent+=std::abs(linear)*half_extents[column];
                        roundoff+=std::abs(linear*offset[column]);
                    }
                    // Expand the bound for the float conversion of both mesh
                    // vertices and the transform used by the drawing shaders.
                    const auto slack=32*std::numeric_limits<float>::epsilon()*(roundoff+extent);
                    box.center[axis]=float(center);
                    box.half_extents[axis]=float(extent+slack);
                }
                std::copy_n(pose.m,16,record.transform.begin());
                for(int column=0;column<3;++column)for(int row=0;row<3;++row)
                    record.normal[column*4+row]=float(pose.m[column*4+row]);
                record.color=color;
                record.specular={float(specular[0]),float(specular[1]),float(specular[2]),0.f};
            }
            if(meshlets){
                // Packet-major draws would reorder the surfaces of different
                // instances on contact. Keep original order for contacting
                // or overlapping instances by drawing their complete source.
                bool overlap=false;
                for(size_t i=0;i<count&&!overlap;++i)for(size_t j=0;j<i;++j){
                    const auto& p=shapes[base+i];
                    const auto& q=shapes[base+j];
                    if(std::abs(p.center[0]-q.center[0])>p.half_extents[0]+q.half_extents[0]||
                       std::abs(p.center[1]-q.center[1])>p.half_extents[1]+q.half_extents[1]||
                       std::abs(p.center[2]-q.center[2])>p.half_extents[2]+q.half_extents[2])continue;
                    overlap=true;
                    break;
                }
                const auto before=group_data[b].unused;
                group_data[b].unused=(before&~use_whole_mesh)|(overlap?use_whole_mesh:0);
                if(group_data[b].unused!=before)selection_changed=true;
            }
        }
        target->indirect_glyph_gpu_bytes=renderer_sat_add(target->indirect_glyph_gpu_bytes,added);
        reserved_gpu_bytes=std::max(reserved_gpu_bytes,additional);
        if(wanted_tiles!=tile_bytes){glNamedBufferData(tiles,wanted_tiles,nullptr,GL_DYNAMIC_COPY);tile_bytes=wanted_tiles;}
        if(topology_changed||shapes.size()>shape_capacity){
            glNamedBufferData(centers,shapes.size()*sizeof(shapes.front()),nullptr,GL_DYNAMIC_DRAW);
            glNamedBufferData(source_records,shapes.size()*sizeof(gx3de_indirect_glyph_record),nullptr,GL_DYNAMIC_DRAW);
            const auto output_bytes=meshlets?std::max(index_capacity,shapes.size())*sizeof(GLuint):
                shapes.size()*sizeof(gx3de_indirect_glyph_record);
            glNamedBufferData(compacted_records,output_bytes,nullptr,GL_DYNAMIC_COPY);
            shape_capacity=shapes.size();
        }
        for(const auto& [first,last]:changed_spans){
            glNamedBufferSubData(centers,first*sizeof(shapes.front()),(last-first)*sizeof(shapes.front()),
                                 shapes.data()+first);
            glNamedBufferSubData(source_records,first*sizeof(record_data.front()),(last-first)*sizeof(record_data.front()),
                                 record_data.data()+first);
        }
        if(lods)for(size_t i=0;i<group_data.size();++i){
            const auto flags=group_data[i].unused&use_whole_mesh;
            const auto mode=meshlets?(flags|((*lods)[i]&~use_whole_mesh)):(*lods)[i];
            if(group_data[i].unused!=mode){
                group_data[i].unused=mode;
                selection_changed=true;
            }
        }
        draw_ranges.clear();
        if(lods&&!closed_boxes.empty()){
            std::array<double,4> near{};
            for(int i=0;i<4;++i)near[i]=matrix->GetElement(2,i)+matrix->GetElement(3,i);
            for(size_t b=0;b<batches.size();++b){
                const auto lod=(*lods)[b];
                const auto& batch=*batches[b];
                const auto poly=lod<batch.direct_sources.size()?batch.direct_sources[lod].GetPointer():nullptr;
                auto flag=closed_boxes.find(poly);
                bool cull=flag!=closed_boxes.end()&&flag->second;
                if(cull){
                    const size_t base=group_data[b].base;
                    for(size_t i=0;i<batch.props.size();++i){
                        const auto& box=shapes[base+i];
                        double distance=near[3],extent=0,magnitude=std::abs(near[3])+1;
                        for(int axis=0;axis<3;++axis){
                            distance+=box.center[axis]*near[axis];
                            extent+=box.half_extents[axis]*std::abs(near[axis]);
                            magnitude+=std::abs(box.center[axis]*near[axis]);
                        }
                        if(!(distance-extent>1e-5*(magnitude+extent))){
                            cull=false;
                            break;
                        }
                    }
                }
                const auto count=batch_command_starts[b+1]-batch_command_starts[b];
                if(!draw_ranges.empty()&&draw_ranges.back().cull==cull)draw_ranges.back().count+=count;
                else draw_ranges.push_back({batch_command_starts[b],count,cull});
            }
            if(draw_ranges.size()==1&&!draw_ranges.front().cull)draw_ranges.clear();
        }
        if(topology_changed){
            glNamedBufferData(groups,group_data.size()*sizeof(group_data.front()),group_data.data(),GL_STATIC_DRAW);
            glNamedBufferData(commands,command_data.size()*sizeof(command_data.front()),command_data.data(),GL_DYNAMIC_COPY);
            if(meshlets)glNamedBufferData(meshlets_buffer,meshlet_data.size()*sizeof(meshlet_data.front()),
                meshlet_data.data(),GL_STATIC_DRAW);
        }else if(selection_changed)
            glNamedBufferSubData(groups,0,group_data.size()*sizeof(group_data.front()),group_data.data());
        GLint prior_program=0,active_slot=0,prior_texture=0,prior_sampler=0,prior_buffer=0,prior_ssbo[7]{};
        glGetIntegerv(GL_CURRENT_PROGRAM,&prior_program);glGetIntegerv(GL_ACTIVE_TEXTURE,&active_slot);
        for(unsigned i=0;i<7;++i)glGetIntegeri_v(GL_SHADER_STORAGE_BUFFER_BINDING,i,&prior_ssbo[i]);
        glGetIntegerv(GL_SHADER_STORAGE_BUFFER_BINDING,&prior_buffer);
        glActiveTexture(GL_TEXTURE0);glGetIntegerv(GL_TEXTURE_BINDING_2D,&prior_texture);
        glGetIntegerv(GL_SAMPLER_BINDING,&prior_sampler);
        glBindTexture(GL_TEXTURE_2D,depth);glBindSampler(0,sampler);
        glBindBufferBase(GL_SHADER_STORAGE_BUFFER,0,tiles);
        glUseProgram(reduction);
        glUniform2i(reduction_origin,region[0],region[1]);
        glUniform2i(reduction_extent,region[2],region[3]);
        glDispatchCompute(columns,rows,1);
        glMemoryBarrier(GL_SHADER_STORAGE_BARRIER_BIT);
        glBindBufferBase(GL_SHADER_STORAGE_BUFFER,1,centers);
        glBindBufferBase(GL_SHADER_STORAGE_BUFFER,2,groups);
        glBindBufferBase(GL_SHADER_STORAGE_BUFFER,3,source_records);
        glBindBufferBase(GL_SHADER_STORAGE_BUFFER,4,compacted_records);
        glBindBufferBase(GL_SHADER_STORAGE_BUFFER,5,commands);
        if(meshlets)glBindBufferBase(GL_SHADER_STORAGE_BUFFER,6,meshlets_buffer);
        glUseProgram(selection);
        std::array<float,16> coefficients;
        std::copy_n(matrix->GetData(),coefficients.size(),coefficients.begin());
        glUniformMatrix4fv(selection_projection,1,GL_TRUE,coefficients.data());
        glUniform2i(selection_extent,region[2],region[3]);
        glUniform1i(merged_mode,merged?1:0);
        glUniform1i(meshlet_mode,meshlets?1:0);
        glDispatchCompute(static_cast<GLuint>(meshlets?meshlet_data.size():group_data.size()),1,1);
        glMemoryBarrier(GL_VERTEX_ATTRIB_ARRAY_BARRIER_BIT|GL_COMMAND_BARRIER_BIT|GL_SHADER_STORAGE_BARRIER_BIT);
        glUseProgram(prior_program);
        for(unsigned i=0;i<7;++i)glBindBufferBase(GL_SHADER_STORAGE_BUFFER,i,prior_ssbo[i]);
        glGetIntegerv(GL_DRAW_INDIRECT_BUFFER_BINDING,&prior_indirect_buffer);
        glBindBuffer(GL_DRAW_INDIRECT_BUFFER,commands);
        glBindBuffer(GL_SHADER_STORAGE_BUFFER,prior_buffer);
        glBindSampler(0,prior_sampler);glBindTexture(GL_TEXTURE_2D,prior_texture);glActiveTexture(active_slot);
        return true;
    }

    void end(){glBindBuffer(GL_DRAW_INDIRECT_BUFFER,prior_indirect_buffer);}
};

static thread_local gx3de_indirect_glyph_visibility* renderer_active_indirect_visibility=nullptr;

