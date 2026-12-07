// SPDX-License-Identifier: GPL-3.0-or-later
// Private VTK presentation of the immutable CORE object data. Included after
// the opaque-handle definitions in native_3d_engine_api_v1.cpp.
static uint64_t renderer_sat_add(uint64_t a,uint64_t b);
static uint64_t renderer_sat_mul(uint64_t a,uint64_t b);
static uint64_t renderer_effective_gpu_budget(const gx3de_target* target);

static uint32_t renderer_shadow_map_side(const gx3de_view* view) {
    const auto requested=view->scene->engine->shadow_map_side;
    return requested?requested:(view->scene->scientific_lights.size()>4?1024u:2048u);
}
static bool shadow_cache_fits(const gx3de_target* target,uint64_t additional=0) {
    const auto budget=renderer_effective_gpu_budget(target);
    if(!budget)return true;
    uint64_t estimated=renderer_sat_add(target->gpu_estimated_bytes,
        renderer_sat_add(target->shadow_retained_depth_gpu_bytes,
            renderer_sat_add(target->glyph_mask_gpu_bytes,
                             renderer_sat_add(target->indirect_glyph_gpu_bytes,additional))));
    for(const auto* viewport:target->viewports){
        const auto* view=viewport->view;
        if(!view->scene->shadows_enabled)continue;
        const auto lights=view->scene->scientific_lights.size();
        const uint64_t side=renderer_shadow_map_side(view);
        // Allow for a floating RGBA color attachment and 32-bit depth.
        estimated=renderer_sat_add(estimated,
            renderer_sat_mul(view->lighting.light_count+lights,renderer_sat_mul(side*side,20)));
    }
    return estimated<=budget;
}

#include "native_3d_indirect_instances.inc"

struct gx3de_static_shadow_map {
    GLuint framebuffer=0,color=0,depth=0,render_depth=0;
    gx3de_target* depth_owner=nullptr;
    uint64_t retained_depth_bytes=0;
    unsigned int source_fbo=0;
    uint64_t presentation_revision=0;
    int width=0,height=0;
    std::array<double,16> matrix{};
    std::vector<vtkProp*> props;
    vtkWeakPointer<vtkTextureObject> output_color;
    std::array<int,4> changed_color{};
    bool valid=false,output_has_retained_depth=false;

    void release(){
        output_color=nullptr;
        if(render_depth)glDeleteTextures(1,&render_depth);
        render_depth=0;
        if(depth_owner)depth_owner->shadow_retained_depth_gpu_bytes-=
            std::min(depth_owner->shadow_retained_depth_gpu_bytes,retained_depth_bytes);
        depth_owner=nullptr;
        retained_depth_bytes=0;
        output_has_retained_depth=false;
        if(framebuffer)glDeleteFramebuffers(1,&framebuffer);
        if(color)glDeleteTextures(1,&color);
        if(depth)glDeleteTextures(1,&depth);
        framebuffer=color=depth=0;
        source_fbo=0;
        valid=false;
        props.clear();
    }

    static GLenum format(GLuint fbo,GLenum attachment) {
        GLint type=0,name=0,value=0;
        glGetNamedFramebufferAttachmentParameteriv(fbo,attachment,GL_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE,&type);
        if(type!=GL_TEXTURE&&type!=GL_RENDERBUFFER)return 0;
        glGetNamedFramebufferAttachmentParameteriv(fbo,attachment,GL_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME,&name);
        if(type==GL_RENDERBUFFER)glGetNamedRenderbufferParameteriv(name,GL_RENDERBUFFER_INTERNAL_FORMAT,&value);
        else glGetTextureLevelParameteriv(name,0,GL_TEXTURE_INTERNAL_FORMAT,&value);
        return static_cast<GLenum>(value);
    }

    bool initialize(GLuint input,int w,int h){
        if(framebuffer&&input==source_fbo&&w==width&&h==height)return true;
        const auto rgb=format(input,GL_COLOR_ATTACHMENT0);
        const auto z=format(input,GL_DEPTH_ATTACHMENT);
        if(!rgb||(z!=GL_DEPTH_COMPONENT16&&z!=GL_DEPTH_COMPONENT24&&
                  z!=GL_DEPTH_COMPONENT32&&z!=GL_DEPTH_COMPONENT32F))return false;
        release();
        width=w;height=h;source_fbo=input;
        glCreateFramebuffers(1,&framebuffer);
        glCreateTextures(GL_TEXTURE_2D,1,&color);
        glCreateTextures(GL_TEXTURE_2D,1,&depth);
        glTextureStorage2D(color,1,rgb,width,height);
        glTextureStorage2D(depth,1,z,width,height);
        glNamedFramebufferTexture(framebuffer,GL_COLOR_ATTACHMENT0,color,0);
        glNamedFramebufferTexture(framebuffer,GL_DEPTH_ATTACHMENT,depth,0);
        if(glCheckNamedFramebufferStatus(framebuffer,GL_FRAMEBUFFER)==GL_FRAMEBUFFER_COMPLETE)return true;
        release();return false;
    }

    void copy(GLuint input,GLuint output) const {
        glBlitNamedFramebuffer(input,output,0,0,width,height,0,0,width,height,
                               GL_COLOR_BUFFER_BIT|GL_DEPTH_BUFFER_BIT,GL_NEAREST);
    }

    struct DepthAttachment {
        GLenum type=GL_NONE;
        GLuint name=0;
        void restore(GLuint framebuffer) const {
            if(type==GL_RENDERBUFFER)
                glNamedFramebufferRenderbuffer(framebuffer,GL_DEPTH_ATTACHMENT,GL_RENDERBUFFER,name);
            else if(type==GL_TEXTURE)glNamedFramebufferTexture(framebuffer,GL_DEPTH_ATTACHMENT,name,0);
        }
    };

    DepthAttachment attach_depth(GLuint input,gx3de_target* target){
        GLint type=0,name=0;
        glGetNamedFramebufferAttachmentParameteriv(input,GL_DEPTH_ATTACHMENT,
            GL_FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE,&type);
        if(type!=GL_RENDERBUFFER&&type!=GL_TEXTURE)return {};
        if(type==GL_TEXTURE){
            GLint layered=0,level=0;
            glGetNamedFramebufferAttachmentParameteriv(input,GL_DEPTH_ATTACHMENT,
                GL_FRAMEBUFFER_ATTACHMENT_LAYERED,&layered);
            glGetNamedFramebufferAttachmentParameteriv(input,GL_DEPTH_ATTACHMENT,
                GL_FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL,&level);
            if(layered||level)return {};
        }
        glGetNamedFramebufferAttachmentParameteriv(input,GL_DEPTH_ATTACHMENT,
            GL_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME,&name);
        const DepthAttachment original{static_cast<GLenum>(type),static_cast<GLuint>(name)};
        if(!render_depth){
            const auto storage=format(input,GL_DEPTH_ATTACHMENT);
            const auto bytes=renderer_sat_mul(renderer_sat_mul(width,height),4);
            if(!storage||!shadow_cache_fits(target,bytes))return {};
            glCreateTextures(GL_TEXTURE_2D,1,&render_depth);
            if(!render_depth)return {};
            glTextureStorage2D(render_depth,1,storage,width,height);
            GLint allocated_width=0;
            glGetTextureLevelParameteriv(render_depth,0,GL_TEXTURE_WIDTH,&allocated_width);
            if(allocated_width!=width){glDeleteTextures(1,&render_depth);render_depth=0;return {};}
            retained_depth_bytes=bytes;
            depth_owner=target;
            target->shadow_retained_depth_gpu_bytes=renderer_sat_add(
                target->shadow_retained_depth_gpu_bytes,bytes);
        }
        glNamedFramebufferTexture(input,GL_DEPTH_ATTACHMENT,render_depth,0);
        if(glCheckNamedFramebufferStatus(input,GL_FRAMEBUFFER)==GL_FRAMEBUFFER_COMPLETE)return original;
        original.restore(input);
        return {};
    }

    void restore(GLuint output,vtkTextureObject* texture,bool retained_depth) const {
        const std::array<int,4> full{0,0,width,height};
        if(!texture||texture!=output_color||changed_color==full){
            copy(framebuffer,output);
            return;
        }
        // A shared VTK depth attachment has to be restored in full. When
        // budget allows a retained depth texture for this light, both
        // attachments only need the area affected by the previous draw.
        const bool shared_depth=!retained_depth||!output_has_retained_depth;
        if(shared_depth)glBlitNamedFramebuffer(framebuffer,output,0,0,width,height,0,0,width,height,
                                                GL_DEPTH_BUFFER_BIT,GL_NEAREST);
        const auto& r=changed_color;
        if(r[0]<r[2]&&r[1]<r[3])
            glBlitNamedFramebuffer(framebuffer,output,r[0],r[1],r[2],r[3],
                                   r[0],r[1],r[2],r[3],
                                   GL_COLOR_BUFFER_BIT|(shared_depth?0:GL_DEPTH_BUFFER_BIT),GL_NEAREST);
    }

    std::array<int,4> damage(vtkMatrix4x4* projection,const std::vector<vtkProp*>& casters,
        const gx3de_indirect_glyph_visibility* visibility) const {
        std::array<int,4> union_rect{width,height,0,0};
        const std::array<int,4> full{0,0,width,height};
        const double size[]={double(width),double(height)};
        for(auto* prop:casters){
            auto* actor=vtkActor::SafeDownCast(prop);
            auto* style=actor?actor->GetProperty():nullptr;
            if(!style||style->GetEdgeVisibility()||style->GetVertexVisibility()||
               style->GetRepresentation()!=VTK_SURFACE)return full;
            const auto* bounds=prop->GetBounds();
            double instance_bounds[6];
            if(vtkGlyph3DMapper::SafeDownCast(actor->GetMapper())){
                // The live glyph bounds include all admitted display meshes
                // and the float rounding of transformed instance positions.
                if(!visibility)return full;
                const auto group=visibility->offsets.find(actor);
                if(group==visibility->offsets.end())return full;
                const auto& range=visibility->group_data[group->second];
                vtkMath::UninitializeBounds(instance_bounds);
                for(size_t i=range.base;i<size_t(range.base)+range.count;++i){
                    const auto& shape=visibility->shapes[i];
                    for(int axis=0;axis<3;++axis){
                        const auto center=double(shape.center[axis]);
                        const auto width=double(shape.half_extents[axis]);
                        if(!std::isfinite(center)||!std::isfinite(width))return full;
                        instance_bounds[2*axis]=std::min(instance_bounds[2*axis],center-width);
                        instance_bounds[2*axis+1]=std::max(instance_bounds[2*axis+1],center+width);
                    }
                }
                bounds=instance_bounds;
            }
            if(!bounds||!vtkMath::AreBoundsInitialized(bounds))return full;
            std::array<double,2> lower{1e300,1e300},upper{-1e300,-1e300};
            double pixel_slack=4.;
            for(unsigned corner=0;corner<8;++corner){
                double p[]={bounds[(corner&1)!=0],bounds[2+((corner&2)!=0)],bounds[4+((corner&4)!=0)],1};
                double error[4]{};
                double clip[4]{};
                for(int row=0;row<4;++row){
                    for(int col=0;col<4;++col){
                        const auto coef=projection->GetElement(row,col);
                        clip[row]+=coef*p[col];
                        error[row]+=std::abs(coef)*(std::abs(p[col])+1.);
                    }
                    error[row]*=64*std::numeric_limits<float>::epsilon();
                }
                if(!std::isfinite(clip[3])||clip[3]<=error[3]+1e-12)return full;
                for(int axis=0;axis<2;++axis){
                    const double relative=clip[axis]/clip[3];
                    const double x=(relative*.5+.5)*size[axis];
                    const double slack=(error[axis]+std::abs(relative)*error[3])*size[axis]*.5/
                        (clip[3]-error[3]);
                    if(!std::isfinite(x)||!std::isfinite(slack))return full;
                    pixel_slack=std::max(pixel_slack,4.+slack);
                    lower[axis]=std::min(lower[axis],x);
                    upper[axis]=std::max(upper[axis],x);
                }
            }
            for(int axis=0;axis<2;++axis){
                union_rect[axis]=std::min(union_rect[axis],int(std::floor(
                    std::clamp(lower[axis]-pixel_slack,0.,size[axis]))));
                union_rect[axis+2]=std::max(union_rect[axis+2],int(std::ceil(
                    std::clamp(upper[axis]+pixel_slack,0.,size[axis]))));
            }
        }
        return union_rect;
    }
};

static void renderer_index_shadow_props(gx3de_render_viewport& viewport){
    const auto revision=viewport.shadow_presentation_revision;
    const auto policy=viewport.viewport->view->scene->engine->graphics.shadow_policy;
    if(viewport.indexed_shadow_revision==revision&&
       viewport.indexed_shadow_policy==policy)return;
    viewport.shadow_excluded_actors.clear();
    viewport.shadow_nonreceivers.clear();
    viewport.translucent_casters.clear();
    viewport.shadow_translucent_actors.clear();
    unsigned ordinal=0;
    for(const auto& prop:viewport.props){
        const auto* object=prop.object;
        // The painter and shadow baker both handle transient overlay
        // exclusions directly. They cannot change this geometry index.
        if(!object||!prop.geometry_kind)continue;
        auto* actor=prop.actor.GetPointer();
        if(policy==GX3DE_SHADOW_FULL&&object->casts_shadows&&
           object->opacity>0.0&&object->opacity<1.0){
            viewport.translucent_casters.emplace(actor,gx3de_translucent_caster{object->opacity,ordinal});
            viewport.shadow_translucent_actors.push_back(actor);
            ordinal=(ordinal+1)%4;
        }
        if(!object->casts_shadows||object->opacity<=0.0||
           (policy==GX3DE_SHADOW_OPAQUE_ONLY&&object->opacity<1.0))
            viewport.shadow_excluded_actors.insert(actor);
        if(!object->receives_shadows)viewport.shadow_nonreceivers.push_back(actor);
    }
    // Decals receive shading alongside the source mesh but do not cast.
    for(const auto& [actor,object]:viewport.texture_actors){
        viewport.shadow_excluded_actors.insert(actor);
        if(!object->receives_shadows)viewport.shadow_nonreceivers.push_back(actor);
    }
    viewport.indexed_shadow_revision=revision;
    viewport.indexed_shadow_policy=policy;
}

class gx3de_shadow_map_clear_pass final : public vtkRenderPass {
public:
    static gx3de_shadow_map_clear_pass* New(){return new gx3de_shadow_map_clear_pass;}
    vtkTypeMacro(gx3de_shadow_map_clear_pass,vtkRenderPass);
    vtkSmartPointer<vtkRenderPass> delegate;
    gx3de_render_viewport* viewport=nullptr;
    vtkShadowMapBakerPass* baker=nullptr;
    void Render(const vtkRenderState* state) override {
        const auto clear_map=[]{
            // VTK stores exp(11*z) in the floating-point shadow texture.
            const GLfloat far_depth[4]={static_cast<GLfloat>(std::exp(11.0)),0,0,1};
            glClearBufferfv(GL_COLOR,0,far_depth);
            glClear(GL_DEPTH_BUFFER_BIT);
        };
        overlay_exclusions.clear();
        if(viewport)for(const auto& actor:viewport->overlay_actors)overlay_exclusions.insert(actor);
        casters.clear();
        for(int i=0;i<state->GetPropArrayCount();++i){
            auto* prop=state->GetPropArray()[i];
            if(!overlay_exclusions.count(prop)&&
               (!viewport||!viewport->shadow_excluded_actors.count(prop)))casters.push_back(prop);
        }
        vtkRenderState filtered(state->GetRenderer());
        filtered.SetFrameBuffer(state->GetFrameBuffer());
        filtered.SetRequiredKeys(state->GetRequiredKeys());
        // vtkOpaquePass skips actors whose display opacity is below one. The
        // baker needs their geometry, while the public object opacity remains
        // available to the shadow shader for ordered coverage attenuation.
        restored.clear();
        if(viewport)for(auto* actor:viewport->shadow_translucent_actors){
            if(overlay_exclusions.count(actor)||viewport->shadow_excluded_actors.count(actor))continue;
            restored.emplace_back(actor,actor->GetProperty()->GetOpacity());
            actor->GetProperty()->SetOpacity(1.0);
        }
        this->NumberOfRenderedProps=0;
        if(delegate){
            auto draw=[&](std::vector<vtkProp*>& list){
                filtered.SetPropArrayAndCount(list.data(),int(list.size()));
                delegate->Render(&filtered);
                this->NumberOfRenderedProps+=delegate->GetNumberOfRenderedProps();
            };
            bool used_cache=false;
            if(GLEW_VERSION_4_5&&viewport&&!viewport->mobile_shadow_casters.empty()&&
               shadow_cache_fits(viewport->viewport->target)){
                owner=vtkOpenGLRenderWindow::SafeDownCast(state->GetRenderer()->GetRenderWindow());
                GLint fbo=0;glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING,&fbo);
                GLint region[4]{};glGetIntegerv(GL_VIEWPORT,region);
                if(owner&&fbo&&region[0]==0&&region[1]==0&&region[2]>0&&region[3]>0){
                    if(maps.size()<=light)maps.resize(light+1);
                    auto& map=maps[light];
                    still.clear();mobile.clear();
                    for(auto* prop:casters)
                        (viewport->mobile_shadow_casters.count(prop)?mobile:still).push_back(prop);
                    if(!still.empty()&&!mobile.empty()&&map.initialize(fbo,region[2],region[3])){
                        auto* renderer=state->GetRenderer();
                        auto* light_matrix=renderer->GetActiveCamera()->GetCompositeProjectionTransformMatrix(
                            renderer->GetTiledAspectRatio(),-1.0,1.0);
                        std::array<double,16> matrix;
                        std::copy_n(light_matrix->GetData(),matrix.size(),matrix.begin());
                        const auto revision=viewport->shadow_presentation_revision;
                        const bool hit=map.valid&&map.presentation_revision==revision&&
                            map.matrix==matrix&&map.props==still;
                        const auto* shadow_maps=baker?baker->GetShadowMaps():nullptr;
                        vtkTextureObject* output=shadow_maps&&light<shadow_maps->size()?
                            (*shadow_maps)[light].GetPointer():nullptr;
                        struct RestoreSharedDepth {
                            GLuint framebuffer;
                            gx3de_static_shadow_map::DepthAttachment original;
                            ~RestoreSharedDepth(){original.restore(framebuffer);}
                        } shared_depth{GLuint(fbo),output?
                            map.attach_depth(GLuint(fbo),viewport->viewport->target):
                            gx3de_static_shadow_map::DepthAttachment{}};
                        const bool retained_depth=shared_depth.original.type!=GL_NONE;
                        if(hit)map.restore(fbo,output,retained_depth);
                        else{
                            clear_map();
                            draw(still);
                            map.copy(fbo,map.framebuffer);
                            map.props=still;
                            map.matrix=matrix;
                            map.presentation_revision=revision;
                            map.valid=true;
                        }
                        // The retained depth attachment is the same opaque
                        // test that the moving casters would otherwise repeat.
                        // Compact only moving batches and keep all light-space
                        // shader setup and conservative depth rules intact.
                        const bool culled=mobile_visibility.update(light_matrix,*viewport,map.depth,
                                                                  &viewport->mobile_shadow_casters);
                        if(culled)renderer_active_indirect_visibility=&mobile_visibility;
                        draw(mobile);
                        if(culled){
                            mobile_visibility.end();
                            renderer_active_indirect_visibility=nullptr;
                        }
                        map.changed_color=map.damage(light_matrix,mobile,
                            culled?&mobile_visibility:nullptr);
                        map.output_color=output;
                        map.output_has_retained_depth=retained_depth;
                        used_cache=true;
                    }
                }
            }else if(!maps.empty())release_cache();
            if(!used_cache){
                clear_map();
                if(light<maps.size())maps[light].output_color=nullptr;
                draw(casters);
            }
        }
        ++light;
        for(const auto& entry:restored)
            entry.first->GetProperty()->SetOpacity(entry.second);
    }
    void ReleaseGraphicsResources(vtkWindow* window) override {
        if(delegate)delegate->ReleaseGraphicsResources(window);
        release_cache();
    }
    void ResetLights(){light=0;}
protected:
    gx3de_shadow_map_clear_pass()=default;
    ~gx3de_shadow_map_clear_pass() override{release_cache();}
private:
    void release_cache(){
        if(!maps.empty()&&owner){
            owner->PushContext();
            for(auto& map:maps)map.release();
            mobile_visibility.release();
            owner->PopContext();
        }
        maps.clear();
    }
    size_t light=0;
    std::unordered_set<vtkProp*> overlay_exclusions;
    std::vector<vtkProp*> casters,still,mobile;
    std::vector<std::pair<vtkActor*,double>> restored;
    vtkWeakPointer<vtkOpenGLRenderWindow> owner;
    std::vector<gx3de_static_shadow_map> maps;
    gx3de_indirect_glyph_visibility mobile_visibility;
};
class gx3de_shadow_baker_pass final : public vtkShadowMapBakerPass {
public:
    static gx3de_shadow_baker_pass* New(){return new gx3de_shadow_baker_pass;}
    vtkTypeMacro(gx3de_shadow_baker_pass,vtkShadowMapBakerPass);
    void SetViewport(gx3de_render_viewport* viewport){clear_pass->viewport=viewport;this->viewport=viewport;}
    void Render(const vtkRenderState* state) override {
        clear_pass->ResetLights();
        auto* renderer=state->GetRenderer();
        // The delegate owns shadow-map initialization. Preserve the existing
        // light textures across the VTK camera pass's background clear.
        struct CameraErase {
            vtkRenderer* renderer;
            vtkTypeBool original;
            ~CameraErase(){if(original)renderer->SetErase(original);}
        } erase{renderer,renderer->GetErase()};
        if(erase.original)renderer->SetErase(0);
        this->Superclass::Render(state);
        const bool translucent=viewport&&!viewport->translucent_casters.empty();
        if(auto* maps=this->GetShadowMaps())for(auto& map:*maps)if(map){
            map->SetMagnificationFilter(translucent?vtkTextureObject::Nearest:
                vtkTextureObject::Linear);
            map->SetMinificationFilter(translucent?vtkTextureObject::Nearest:
                vtkTextureObject::Linear);
        }
    }
    bool PreReplaceShaderValues(std::string& vertex,std::string& geometry,
        std::string& fragment,vtkAbstractMapper* mapper,vtkProp* prop) override {
        const bool result=this->Superclass::PreReplaceShaderValues(
            vertex,geometry,fragment,mapper,prop);
        if(!result||!viewport||!prop)return result;
        const auto caster=viewport->translucent_casters.find(prop);
        if(caster==viewport->translucent_casters.end())return result;
        const auto [opacity,translucent_ordinal]=caster->second;
        // A deterministic 4x4 ordered mask makes the fraction of shadow
        // map texels that survive approximately equal to object opacity.
        // Distinct rank shifts let overlapping translucent casters accumulate
        // coverage instead of sharing exactly the same holes.
        static const int bayer[16]={0,8,2,10,12,4,14,6,
                                    3,11,1,9,15,7,13,5};
        std::string code="int gx3de_bayer[16] = int[16](";
        for(int i=0;i<16;++i){if(i)code+=",";code+=std::to_string(bayer[i]);}
        code+=");\n";
        code+="int gx3de_bx=int(gl_FragCoord.x) & 3;\n";
        code+="int gx3de_by=int(gl_FragCoord.y) & 3;\n";
        code+="int gx3de_rank=(gx3de_bayer[gx3de_by*4+gx3de_bx]+"+
            std::to_string((translucent_ordinal*4)%16)+") & 15;\n";
        code+="if ((float(gx3de_rank)+0.5)/16.0 >= "+
            std::to_string(opacity)+") discard;\n";
        vtkShaderProgram::Substitute(fragment,"//VTK::Light::Impl",
            code+"//VTK::Light::Impl",false);
        return result;
    }
protected:
    gx3de_shadow_baker_pass(){
        this->SetResolution(2048);
        if(auto* camera=vtkCameraPass::SafeDownCast(this->GetOpaqueSequence())){
            clear_pass=vtkSmartPointer<gx3de_shadow_map_clear_pass>::New();
            clear_pass->baker=this;
            clear_pass->delegate=camera->GetDelegatePass();
            camera->SetDelegatePass(clear_pass);
        }
    }
    ~gx3de_shadow_baker_pass() override=default;
private:
    gx3de_render_viewport* viewport=nullptr;
    vtkSmartPointer<gx3de_shadow_map_clear_pass> clear_pass;
};
class gx3de_translucent_shadow_pass final : public vtkShadowMapPass {
public:
    static gx3de_translucent_shadow_pass* New(){return new gx3de_translucent_shadow_pass;}
    vtkTypeMacro(gx3de_translucent_shadow_pass,vtkShadowMapPass);
    gx3de_render_viewport* viewport=nullptr;
    bool PostReplaceShaderValues(std::string& vertex,std::string& geometry,
        std::string& fragment,vtkAbstractMapper* mapper,vtkProp* prop) override {
        const bool result=this->Superclass::PostReplaceShaderValues(
            vertex,geometry,fragment,mapper,prop);
        if(!result||!viewport||viewport->translucent_casters.empty())return result;
        const std::string old=
            "float depthCExpBlured = texture2D(shadowMap,projected).r;\n"
            "      expFactor = depthCExpBlured * depthCExpActual;";
        const std::string replacement=
            "ivec2 gx3de_size=textureSize(shadowMap,0);\n"
            "      ivec2 gx3de_base=clamp(ivec2(projected*vec2(gx3de_size)),"
            "ivec2(0),gx3de_size-ivec2(1));\n"
            "      float depthCExpBlured=texelFetch(shadowMap,gx3de_base,0).r;\n"
            "      float gx3de_sum=0.0;\n"
            "#if __VERSION__ >= 400 || defined(GL_ARB_texture_gather)\n"
            "      bool gx3de_interior=all(greaterThan(gx3de_base,ivec2(0))) && "
            "all(lessThan(gx3de_base,gx3de_size-ivec2(2)));\n"
            "      if (gx3de_interior){\n"
            "        vec2 gx3de_uv=vec2(gx3de_base)/vec2(gx3de_size);\n"
            "        vec4 gx3de_a=min(vec4(1),textureGather(shadowMap,gx3de_uv)*depthCExpActual);\n"
            "        vec4 gx3de_b=min(vec4(1),textureGatherOffset(shadowMap,gx3de_uv,ivec2(2,0))*depthCExpActual);\n"
            "        vec4 gx3de_c=min(vec4(1),textureGatherOffset(shadowMap,gx3de_uv,ivec2(0,2))*depthCExpActual);\n"
            "        vec4 gx3de_d=min(vec4(1),textureGatherOffset(shadowMap,gx3de_uv,ivec2(2,2))*depthCExpActual);\n"
            "        gx3de_sum+=gx3de_a.w; gx3de_sum+=gx3de_a.z; gx3de_sum+=gx3de_b.w; gx3de_sum+=gx3de_b.z;\n"
            "        gx3de_sum+=gx3de_a.x; gx3de_sum+=gx3de_a.y; gx3de_sum+=gx3de_b.x; gx3de_sum+=gx3de_b.y;\n"
            "        gx3de_sum+=gx3de_c.w; gx3de_sum+=gx3de_c.z; gx3de_sum+=gx3de_d.w; gx3de_sum+=gx3de_d.z;\n"
            "        gx3de_sum+=gx3de_c.x; gx3de_sum+=gx3de_c.y; gx3de_sum+=gx3de_d.x; gx3de_sum+=gx3de_d.y;\n"
            "      } else\n"
            "#endif\n"
            "      for(int gx3de_y=0;gx3de_y<4;++gx3de_y)\n"
            "        for(int gx3de_x=0;gx3de_x<4;++gx3de_x){\n"
            "          ivec2 gx3de_p=clamp(gx3de_base+ivec2(gx3de_x-1,gx3de_y-1),"
            "ivec2(0),gx3de_size-ivec2(1));\n"
            "          float gx3de_exp=texelFetch(shadowMap,gx3de_p,0).r"
            "*depthCExpActual;\n"
            "          gx3de_sum+=min(1.0,gx3de_exp);\n"
            "        }\n"
            "      expFactor=gx3de_sum/16.0;";
        const auto position=fragment.find(old);
        if(position==std::string::npos)return false;
        fragment.replace(position,old.size(),replacement);
        vtkShaderProgram::Substitute(fragment,"//VTK::System::Dec",
            "//VTK::System::Dec\n#ifdef GL_ARB_texture_gather\n"
            "#extension GL_ARB_texture_gather : enable\n#endif\n",false);
        return result;
    }
protected:
    gx3de_translucent_shadow_pass()=default;
    ~gx3de_translucent_shadow_pass() override=default;
};
static bool renderer_queryable_bounds(vtkMatrix4x4* projection,const double* bounds){
    if(!vtkMath::AreBoundsInitialized(bounds))return false;
    for(unsigned i=0;i<8;++i){
        const double world[4]={bounds[(i&1)!=0],bounds[2+((i&2)!=0)],bounds[4+((i&4)!=0)],1};
        double clip[4]{};
        projection->MultiplyPoint(world,clip);
        if(clip[3]<1.e-10||clip[2]<=-clip[3]||clip[2]>=clip[3])return false;
    }
    return true;
}


static bool renderer_combined_lods(vtkRenderer*,const gx3de_render_viewport&,
    const std::unordered_map<vtkProp*,size_t>&,const std::vector<vtkProp*>&,std::vector<uint32_t>&);

class gx3de_opaque_visibility {
public:
    ~gx3de_opaque_visibility(){release();}

    int render(const vtkRenderState* state,vtkOpaquePass* opaque,
               const gx3de_render_viewport& viewport){
        if(viewport.instance_batches.empty()||
           viewport.viewport->target->engine->graphics.execution==GX3DE_GRAPHICS_SOFTWARE)return -1;
        auto* renderer=state->GetRenderer();
        auto* window=vtkOpenGLRenderWindow::SafeDownCast(renderer->GetRenderWindow());
        if(!window||!GLEW_VERSION_4_3)return -1;
        if(owner!=window){release();owner=window;}
        auto* shader_cache=window->GetShaderCache();
        if(!query_program)query_program=shader_cache->ReadyShaderProgram(

        R"glsl(//VTK::System::Dec
uniform mat4 matrix;
uniform vec3 minimum_corner;
uniform vec3 maximum_corner;
const int corners[36]=int[36](
    0,1,3,0,3,2,4,5,7,4,7,6,0,1,5,0,5,4,
    2,3,7,2,7,6,0,2,6,0,6,4,1,3,7,1,7,5);
void main(){
    int c=corners[gl_VertexID];
    vec3 which=vec3(float(c&1),float((c>>1)&1),float((c>>2)&1));
    gl_Position=matrix*vec4(mix(minimum_corner,maximum_corner,which),1.0);
}
)glsl",
        R"glsl(//VTK::System::Dec
//VTK::Output::Dec
void main(){gl_FragData[0]=vec4(0.0);}
)glsl","");
        if(!query_program)return -1;
        auto* shader=query_program.GetPointer();

        vtkRenderState filtered(renderer);
        filtered.SetFrameBuffer(state->GetFrameBuffer());
        filtered.SetRequiredKeys(state->GetRequiredKeys());
        fixed.clear();instances.clear();instance_actors.clear();
        for(size_t i=0;i<viewport.instance_batches.size();++i)
            instance_actors.emplace(viewport.instance_batches[i].actor,i);
        for(int i=0;i<state->GetPropArrayCount();++i){
            auto* prop=state->GetPropArray()[i];
            (instance_actors.count(prop)?instances:fixed).push_back(prop);
        }
        if(fixed.empty()||instances.empty())return -1;
        draw_depth_pass(filtered,opaque,window,viewport.viewport->target);
        filtered.SetPropArrayAndCount(fixed.data(),int(fixed.size()));
        opaque->Render(&filtered);
        int drawn=opaque->GetNumberOfRenderedProps();

        auto* matrix=renderer->GetActiveCamera()->GetCompositeProjectionTransformMatrix(
            renderer->GetTiledAspectRatio(),-1.0,1.0);
        // The indirect draw submissions use the original opaque prop order.
        // Leave separate actors and compatibility shaders on the normal pass.
        if(viewport.viewport->target->rendered.size()==1&&
           !state->GetRequiredKeys()&&!renderer->GetSelector()&&
           renderer_combined_lods(renderer,viewport,instance_actors,instances,merged_lods)&&
           indirect_visibility.update(matrix,viewport,0,nullptr,&merged_lods)){
            renderer_active_indirect_visibility=&indirect_visibility;
            filtered.SetPropArrayAndCount(instances.data(),1);
            opaque->Render(&filtered);
            const bool drew=indirect_visibility.merged_rendered;
            indirect_visibility.end();
            renderer_active_indirect_visibility=nullptr;
            if(drew)return drawn+static_cast<int>(instances.size());
        }
        if(indirect_visibility.update(matrix,viewport))
            renderer_active_indirect_visibility=&indirect_visibility;
        auto* gl=window->GetState();
        GLboolean write_depth=GL_TRUE,write_color[4]{};
        GLint depth_test=0,vao_before=0;
        glGetBooleanv(GL_DEPTH_WRITEMASK,&write_depth);
        glGetBooleanv(GL_COLOR_WRITEMASK,write_color);
        glGetIntegerv(GL_DEPTH_FUNC,&depth_test);
        glGetIntegerv(GL_VERTEX_ARRAY_BINDING,&vao_before);
        const bool depth_enabled=glIsEnabled(GL_DEPTH_TEST);
        const bool culling=glIsEnabled(GL_CULL_FACE);
        shader_cache->ReadyShaderProgram(shader);
        vtkNew<vtkMatrix4x4> shader_matrix;
        vtkMatrix4x4::Transpose(matrix,shader_matrix);
        shader->SetUniformMatrix("matrix",shader_matrix);
        if(!vao)glGenVertexArrays(1,&vao);
        glBindVertexArray(vao);
        gl->vtkglEnable(GL_DEPTH_TEST);
        gl->vtkglDisable(GL_CULL_FACE);
        gl->vtkglDepthFunc(GL_LEQUAL);
        gl->vtkglDepthMask(GL_FALSE);
        gl->vtkglColorMask(GL_FALSE,GL_FALSE,GL_FALSE,GL_FALSE);
        if(ids.size()<instances.size()){
            const auto previous=ids.size();
            ids.resize(instances.size());
            glGenQueries(int(ids.size()-previous),ids.data()+previous);
        }
        query_ids.assign(instances.size(),0);
        for(size_t i=0;i<instances.size();++i){
            const auto* source=instances[i]->GetBounds();
            if(!vtkMath::AreBoundsInitialized(source))continue;
            double bounds[6];
            for(unsigned axis=0;axis<3;++axis){
                const auto lo=source[2*axis],hi=source[2*axis+1];
                const double scale=std::max({std::abs(lo),std::abs(hi),1.0});
                const double slack=32*std::numeric_limits<float>::epsilon()*scale;
                bounds[2*axis]=lo-slack;
                bounds[2*axis+1]=hi+slack;
            }
            // Do not test a clipped bounding box. Its surfaces might fail to
            // cover geometry where the camera's near or far plane cuts across.
            if(!renderer_queryable_bounds(matrix,bounds))continue;
            query_ids[i]=ids[i];
            const double lo[3]={bounds[0],bounds[2],bounds[4]};
            const double hi[3]={bounds[1],bounds[3],bounds[5]};
            shader->SetUniform3f("minimum_corner",lo);
            shader->SetUniform3f("maximum_corner",hi);
            glBeginQuery(GL_ANY_SAMPLES_PASSED_CONSERVATIVE,ids[i]);
            glDrawArrays(GL_TRIANGLES,0,36);
            glEndQuery(GL_ANY_SAMPLES_PASSED_CONSERVATIVE);
        }
        gl->vtkglColorMask(write_color[0],write_color[1],write_color[2],write_color[3]);
        gl->vtkglDepthMask(write_depth);
        gl->vtkglDepthFunc(depth_test);
        if(!depth_enabled)gl->vtkglDisable(GL_DEPTH_TEST);
        if(culling)gl->vtkglEnable(GL_CULL_FACE);
        glBindVertexArray(vao_before);
        shader_cache->ReleaseCurrentShader();
        for(size_t i=0;i<instances.size();++i){
            filtered.SetPropArrayAndCount(&instances[i],1);
            // Let the GPU consume its own result without synchronously
            // reading a query on the render thread.
            if(query_ids[i])glBeginConditionalRender(query_ids[i],GL_QUERY_WAIT);
            opaque->Render(&filtered);
            if(query_ids[i])glEndConditionalRender();
            drawn+=opaque->GetNumberOfRenderedProps();
        }
        if(renderer_active_indirect_visibility){
            indirect_visibility.end();
            renderer_active_indirect_visibility=nullptr;
        }
        return drawn;
    }

    void release(){
        if(owner&&(vao||!ids.empty()||indirect_visibility.reduction||!depth_mappers.empty())){
            owner->PushContext();
            indirect_visibility.release();
            if(vao)glDeleteVertexArrays(1,&vao);
            if(!ids.empty())glDeleteQueries(int(ids.size()),ids.data());
            for(const auto& entry:depth_mappers)entry.second->ReleaseGraphicsResources(owner);
            depth_actors.clear();depth_mappers.clear();
            owner->PopContext();
        }
        if(depth_target)depth_target->glyph_mask_gpu_bytes-=
            std::min(depth_target->glyph_mask_gpu_bytes,depth_gpu_bytes);
        depth_target=nullptr;depth_gpu_bytes=0;
        query_program=nullptr;
        owner=nullptr;
        vao=0;
        ids.clear();
    }

private:
    void draw_depth_pass(vtkRenderState& state,vtkOpaquePass* opaque,
                         vtkOpenGLRenderWindow* window,gx3de_target* target){
        if(target->gl_software_adapter||fixed.size()<8||
           vtkMapper::GetResolveCoincidentTopology()!=VTK_RESOLVE_OFF)return;
        auto* gl=window->GetState();
        GLint depth_function=0,region[4]{};
        glGetIntegerv(GL_DEPTH_FUNC,&depth_function);glGetIntegerv(GL_VIEWPORT,region);
        if(depth_function!=GL_LEQUAL||!gl->GetEnumState(GL_DEPTH_TEST)||region[2]<1||region[3]<1)return;
        // Prepopulate depth for uncomplicated opaque triangles only. The
        // material pass keeps its original order, including equal-depth ties.
        depth_candidates.clear();
        uint64_t triangles=0;
        for(auto* prop:fixed){
            auto* actor=vtkActor::SafeDownCast(prop);
            if(!actor||!actor->GetVisibility()||!actor->HasOpaqueGeometry()||
               actor->HasTranslucentPolygonalGeometry()||actor->GetTexture())continue;
            auto* property=actor->GetProperty();
            if(property->GetOpacity()!=1.0||property->GetRepresentation()!=VTK_SURFACE||
               property->GetEdgeVisibility())continue;
            if(property->GetNumberOfTextures())continue;
            auto* mapper=vtkPolyDataMapper::SafeDownCast(actor->GetMapper());
            if(!mapper||mapper->GetNumberOfClippingPlanes()||mapper->GetScalarVisibility())continue;
            auto* poly=mapper->GetInput();
            if(!poly||!poly->GetNumberOfPolys()||poly->GetNumberOfCells()!=poly->GetNumberOfPolys())continue;
            auto* shader=actor->GetShaderProperty();
            if(shader->GetVertexShaderCode()||shader->GetFragmentShaderCode()||
               shader->GetGeometryShaderCode()||shader->GetNumberOfShaderReplacements())continue;
            triangles=renderer_sat_add(triangles,static_cast<uint64_t>(poly->GetNumberOfPolys()));
            depth_candidates.emplace_back(actor,poly);
        }
        // Extra geometry submission pays off when it replaces substantially
        // more pixel shading than vertex work, as with stacked board layers.
        if(depth_candidates.size()<8||triangles>uint64_t(region[2])*region[3]/32)return;
        depth_target=target;
        depth_props.clear();
        for(const auto& [actor,poly]:depth_candidates){
            auto depth=depth_actors.find(actor);
            if(depth==depth_actors.end()){
                auto display=depth_mappers.find(poly);
                if(display==depth_mappers.end()){
                    const auto bytes=renderer_sat_add(renderer_sat_mul(poly->GetNumberOfPoints(),16),
                        renderer_sat_mul(poly->GetPolys()->GetNumberOfConnectivityIds(),sizeof(GLuint)));
                    const auto budget=renderer_effective_gpu_budget(target);
                    const auto used=renderer_sat_add(target->gpu_estimated_bytes,
                        renderer_sat_add(target->glyph_mask_gpu_bytes,target->indirect_glyph_gpu_bytes));
                    if((budget&&renderer_sat_add(used,bytes)>budget)||
                       (shadow_cache_fits(target)&&!shadow_cache_fits(target,bytes)))continue;
                    vtkNew<vtkPolyDataMapper> mapper;
                    mapper->SetInputData(poly);
                    mapper->ScalarVisibilityOff();
                    display=depth_mappers.emplace(poly,mapper.GetPointer()).first;
                    depth_gpu_bytes=renderer_sat_add(depth_gpu_bytes,bytes);
                    target->glyph_mask_gpu_bytes=renderer_sat_add(target->glyph_mask_gpu_bytes,bytes);
                }
                vtkNew<vtkActor> proxy;
                proxy->GetProperty()->DeepCopy(actor->GetProperty());
                proxy->GetProperty()->LightingOff();
                proxy->SetMapper(display->second);
                proxy->GetShaderProperty()->SetFragmentShaderCode(R"glsl(//VTK::System::Dec
//VTK::Output::Dec
void main(){gl_FragData[0]=vec4(0.0);}
)glsl");
                depth=depth_actors.emplace(actor,proxy.GetPointer()).first;
            }
            auto* matrix=actor->GetMatrix();
            if(depth->second->GetUserMatrix()!=matrix)depth->second->SetUserMatrix(matrix);
            depth_props.push_back(depth->second);
        }
        if(depth_props.empty())return;
        GLboolean color[4]{};glGetBooleanv(GL_COLOR_WRITEMASK,color);
        gl->vtkglColorMask(GL_FALSE,GL_FALSE,GL_FALSE,GL_FALSE);
        state.SetPropArrayAndCount(depth_props.data(),int(depth_props.size()));
        opaque->Render(&state);
        gl->vtkglColorMask(color[0],color[1],color[2],color[3]);
    }
    gx3de_target* depth_target=nullptr;
    uint64_t depth_gpu_bytes=0;
    std::unordered_map<vtkActor*,vtkSmartPointer<vtkActor>> depth_actors;
    std::unordered_map<vtkPolyData*,vtkSmartPointer<vtkPolyDataMapper>> depth_mappers;
    std::vector<std::pair<vtkActor*,vtkPolyData*>> depth_candidates;
    std::vector<vtkProp*> depth_props;
    vtkWeakPointer<vtkOpenGLRenderWindow> owner;
    vtkWeakPointer<vtkShaderProgram> query_program;
    gx3de_indirect_glyph_visibility indirect_visibility;
    GLuint vao=0;
    std::vector<GLuint> ids,query_ids;
    std::vector<uint32_t> merged_lods;
    std::vector<vtkProp*> fixed,instances;
    std::unordered_map<vtkProp*,size_t> instance_actors;
};

class gx3de_shadow_opaque_sequence final : public vtkRenderPass {
public:
    static gx3de_shadow_opaque_sequence* New(){return new gx3de_shadow_opaque_sequence;}
    vtkTypeMacro(gx3de_shadow_opaque_sequence,vtkRenderPass);
    gx3de_render_viewport* viewport=nullptr;
    vtkShadowMapPass* shadow=nullptr;
    void Render(const vtkRenderState* state) override {
        // The stock VTK shadow pass marks every prop as a receiver. Remove its
        // shader key only for nonreceivers and editor overlays while its
        // ordinary lights/opaque sequence runs, then restore the key for VTK.
        exempt.clear();
        auto exclude=[&](vtkActor* actor){
            auto* info=actor->GetPropertyKeys();
            if(info){info->Remove(vtkOpenGLRenderPass::RenderPasses(),shadow);
                exempt.push_back(actor);}
        };
        if(viewport){
            for(auto& actor:viewport->overlay_actors)exclude(actor);
            for(auto* actor:viewport->shadow_nonreceivers)exclude(actor);
        }
        lights->Render(state);
        const int conditional=viewport?visibility.render(state,opaque,*viewport):-1;
        if(conditional<0){
            opaque->Render(state);
            this->NumberOfRenderedProps=opaque->GetNumberOfRenderedProps();
        }else this->NumberOfRenderedProps=conditional;
        for(auto* actor:exempt){auto* info=actor->GetPropertyKeys();
            if(info)info->Append(vtkOpenGLRenderPass::RenderPasses(),shadow);}
    }
    void ReleaseGraphicsResources(vtkWindow*) override {visibility.release();}
protected:
    gx3de_shadow_opaque_sequence()=default;
    ~gx3de_shadow_opaque_sequence() override=default;
private:
    vtkNew<vtkLightsPass> lights;
    vtkNew<vtkOpaquePass> opaque;
    std::vector<vtkActor*> exempt;
    gx3de_opaque_visibility visibility;
};
static bool renderer_translucent_box_outside(vtkRenderer* renderer,vtkProp* prop,
                                              int width=0,int height=0,double* screen_pixels=nullptr){
    if(screen_pixels)*screen_pixels=std::numeric_limits<double>::infinity();
    auto* actor=vtkActor::SafeDownCast(prop);
    auto* mapper=actor?vtkPolyDataMapper::SafeDownCast(actor->GetMapper()):nullptr;
    if(!mapper||actor->GetProperty()->GetRepresentation()!=VTK_SURFACE||
       actor->GetProperty()->GetEdgeVisibility()||actor->GetProperty()->GetVertexVisibility())
        return false;
    auto* data=mapper->GetInput();
    auto* shader=actor->GetShaderProperty();
    if(!data||data->GetNumberOfVerts()||data->GetNumberOfLines()||
       data->GetNumberOfStrips()||shader->HasVertexShaderCode()||
       shader->HasGeometryShaderCode()||shader->GetNumberOfShaderReplacements())
        return false;
    const auto* bounds=prop->GetBounds();
    if(!vtkMath::AreBoundsInitialized(bounds))return false;
    auto* projection=renderer->GetActiveCamera()->GetCompositeProjectionTransformMatrix(
        renderer->GetTiledAspectRatio(),-1.0,1.0);
    // An entire AABB must lie outside one clip plane. Objects crossing the
    // near plane and line/point geometry keep the ordinary translucent pass.
    unsigned outside=0x3f;
    double lower[2]={1.,1.},upper[2]={-1.,-1.};
    bool screen_bound=screen_pixels!=nullptr;
    for(unsigned corner=0;corner<8;++corner){
        const double point[]={bounds[(corner&1)!=0],bounds[2+((corner&2)!=0)],bounds[4+((corner&4)!=0)],1};
        double clip[4]{};
        projection->MultiplyPoint(point,clip);
        double scale=0.0;
        for(unsigned axis=0;axis<4;++axis)
            for(unsigned k=0;k<4;++k)scale+=std::abs(projection->GetElement(axis,k)*point[k]);
        if(!std::isfinite(scale))return false;
        const double pad=scale*128*std::numeric_limits<float>::epsilon()+1.e-7;
        for(unsigned axis=0;axis<3;++axis){
            if(clip[3]+clip[axis]>=-pad)outside&=~(1u<<(2*axis));
            if(clip[3]-clip[axis]>=-pad)outside&=~(1u<<(2*axis+1));
        }
        if(!outside&&!screen_pixels)return false;
        if(screen_bound){
            if(clip[3]<=pad){screen_bound=false;continue;}
            for(unsigned axis=0;axis<2;++axis){
                const auto lo=clip[axis]-pad,hi=clip[axis]+pad;
                const auto w_near=clip[3]-pad,w_far=clip[3]+pad;
                lower[axis]=std::min(lower[axis],std::clamp(std::min(lo/w_near,lo/w_far),-1.,1.));
                upper[axis]=std::max(upper[axis],std::clamp(std::max(hi/w_near,hi/w_far),-1.,1.));
            }
        }
    }
    if(screen_bound){
        // Perspective extrema on a box with positive clip W occur at its
        // corners. Round both extents outward to cover sample centers.
        *screen_pixels=std::ceil((upper[0]-lower[0])*.5*width+2)*
                       std::ceil((upper[1]-lower[1])*.5*height+2);
    }
    return outside!=0;
}

class gx3de_conditional_dual_peeling final : public vtkDualDepthPeelingPass {
public:
    static gx3de_conditional_dual_peeling* New(){return new gx3de_conditional_dual_peeling;}
    vtkTypeMacro(gx3de_conditional_dual_peeling,vtkDualDepthPeelingPass);
    bool single_peel=false;
    void Render(const vtkRenderState* state) override {
        if(!single_peel||this->IsRenderingVolumes()){
            this->Superclass::Render(state);
            return;
        }
        auto* window=vtkOpenGLRenderWindow::SafeDownCast(state->GetRenderer()->GetRenderWindow());
        this->State=window->GetState();
        this->PreRender(state);
        this->Initialize(state);
        this->Prepare();
        this->InitializeTargetsForTranslucentPass();
        this->PeelTranslucentGeometry();
        this->StartTranslucentOcclusionQuery();
        this->BlendBackBuffer();
        // The coverage bound puts this pass below VTK's stopping threshold.
        // Leave the query result on the GPU for the existing alpha cleanup.
        glEndQuery(GL_SAMPLES_PASSED);
        this->SwapFrontBufferSourceDest();
        this->SwapDepthBufferSourceDest();
        this->CurrentPeel=1;
        glBeginConditionalRender(this->TranslucentOcclusionQueryId,GL_QUERY_WAIT);
        this->AlphaBlendRender();
        glEndConditionalRender();
        this->TranslucentWrittenPixels=0;
        this->Finalize();
        this->PostRender(state);
    }
};
class gx3de_shadow_renderer final : public vtkOpenGLRenderer {
public:
    static gx3de_shadow_renderer* New(){return new gx3de_shadow_renderer;}
    vtkTypeMacro(gx3de_shadow_renderer,vtkOpenGLRenderer);
    void DeviceRender() override {
        if(viewport&&this->GetUseShadows())renderer_index_shadow_props(*viewport);
        this->Superclass::DeviceRender();
        // VTK 9.3's UseShadows branch omits its normal translucent stage.
        // Render transparent actors after the opaque shadow pass. Their
        // shadow-map coverage is handled separately by the baker above.
        if(this->GetUseShadows())this->RenderShadowTranslucency();
        if(composite_fxaa){
            // VTK's normal FXAA slot precedes the supplemental translucent
            // pass above. Filter the completed composite instead.
            if(!this->FXAAFilter)this->FXAAFilter=vtkOpenGLFXAAFilter::New();
            this->FXAAFilter->UpdateConfiguration(this->GetFXAAOptions());
            this->FXAAFilter->Execute(this);
        }
    }
    void SetCompositeFXAA(bool enabled){composite_fxaa=enabled;}
    void Configure(gx3de_render_viewport* viewport){
        this->viewport=viewport;
        vtkNew<gx3de_shadow_baker_pass> baker;baker->SetViewport(viewport);
        baker->SetResolution(renderer_shadow_map_side(viewport->viewport->view));
        vtkNew<gx3de_translucent_shadow_pass> shadow;
        vtkNew<gx3de_shadow_opaque_sequence> opaque;
        opaque->viewport=viewport;opaque->shadow=shadow;
        shadow->viewport=viewport;
        shadow->SetShadowMapBakerPass(baker);
        shadow->SetOpaqueSequence(opaque);
        if(this->ShadowMapPass)this->ShadowMapPass->Delete();
        this->ShadowMapPass=shadow;this->ShadowMapPass->Register(this);
        this->UseShadowsOn();
    }
protected:
    gx3de_shadow_renderer()=default;
    ~gx3de_shadow_renderer() override=default;
private:
    void RenderShadowTranslucency(){
        const auto* target=viewport?viewport->viewport->target:nullptr;
        bool translucent=this->GetUseDepthPeelingForVolumes();
        const bool conditional_supported=target&&!target->gl_software_adapter&&GLEW_VERSION_3_0&&
            this->GetUseDepthPeeling()&&!translucent;
        bool single_peel=conditional_supported;
        int width=0,height=0,x=0,y=0;
        if(single_peel)this->GetTiledSizeAndOrigin(&width,&height,&x,&y);
        single_peel=single_peel&&width>0&&height>0&&int64_t(width)*height<=INT_MAX;
        const double limit=std::floor(double(width)*height*this->GetOcclusionRatio());
        double covered=0.0;
        for(int i=0;i<this->PropArrayCount&&(single_peel||!translucent);++i){
            auto* prop=this->PropArray[i];
            if(!prop->HasTranslucentPolygonalGeometry())continue;
            double pixels=0.0;
            if(renderer_translucent_box_outside(this,prop,width,height,single_peel?&pixels:nullptr))
                continue;
            translucent=true;
            covered+=pixels;
            // Each back blend writes at most one sample per pixel. The
            // sum is still an upper bound when the rectangles overlap.
            single_peel=single_peel&&covered<=limit;
        }
        if(!translucent){
            this->LastRenderingUsedDepthPeeling=0;
            return;
        }
        auto* pass=gx3de_conditional_dual_peeling::SafeDownCast(this->DepthPeelingPass);
        // Share one pass and its framebuffer resources across both modes.
        if(conditional_supported&&!this->DepthPeelingPass&&this->IsDualDepthPeelingSupported()){
            pass=gx3de_conditional_dual_peeling::New();
            vtkNew<vtkTranslucentPass> translucent_pass;
            pass->SetTranslucentPass(translucent_pass);
            this->DepthPeelingPass=pass;
        }
        if(pass)pass->single_peel=single_peel;
        this->DeviceRenderTranslucentPolygonalGeometry();
    }
    gx3de_render_viewport* viewport=nullptr;
    bool composite_fxaa=false;
};
static vtkSmartPointer<vtkPolyData> renderer_mesh_poly(const Mesh& mesh,bool smooth=false) {
    vtkNew<vtkPoints> points;points->SetDataTypeToDouble();
    const auto point_count=static_cast<vtkIdType>(mesh.vertices.size());
    points->SetNumberOfPoints(point_count);
    if(point_count){
        static_assert(sizeof(gx3de_vec3)==3*sizeof(double));
        auto* xyz=vtkDoubleArray::SafeDownCast(points->GetData());
        std::memcpy(xyz->GetPointer(0),mesh.vertices.data(),mesh.vertices.size()*sizeof(gx3de_vec3));
    }
    vtkNew<vtkCellArray> faces;
    if(!mesh.triangles.empty()){
        vtkNew<vtkIdTypeArray> indices;
        auto* data=indices->WritePointer(0,static_cast<vtkIdType>(mesh.triangles.size()));
        std::copy(mesh.triangles.begin(),mesh.triangles.end(),data);
        faces->SetData(3,indices);
    }
    auto poly=vtkSmartPointer<vtkPolyData>::New();poly->SetPoints(points);poly->SetPolys(faces);
    if(smooth){
        vtkNew<vtkPolyDataNormals> normals;
        normals->SetInputData(poly);
        normals->ComputePointNormalsOn();
        normals->ComputeCellNormalsOff();
        normals->SplittingOn();
        normals->SetFeatureAngle(60.0);
        normals->ConsistencyOn();
        normals->Update();
        poly->ShallowCopy(normals->GetOutput());
    }
    return poly;
}

static vtkSmartPointer<vtkPolyData> renderer_retained_mesh_poly(gx3de_engine* engine,
    const std::shared_ptr<const Mesh>& mesh,bool smooth) {
    auto& cache=engine->display_lods;
    using Poly=vtkSmartPointer<vtkPolyData>;
    if(auto retained=cache.find_presentation(mesh,smooth))
        return *std::static_pointer_cast<const Poly>(retained);
    auto poly=renderer_mesh_poly(*mesh,smooth);
    const auto bytes=renderer_sat_mul(poly->GetActualMemorySize(),1024);
    cache.remember_presentation(mesh,smooth,std::make_shared<const Poly>(poly),bytes);
    return poly;
}

static std::shared_ptr<const Mesh> renderer_lod_mesh(gx3de_engine* engine,
        const gx3de_object* object,uint32_t level,std::string& error) {
    if(level==GX3DE_LOD_FULL||object->mesh->triangles.size()<300)return object->mesh;
    auto& cache=engine->display_lods;
    if(auto stored=cache.find(object->mesh,level))return stored;
    Mesh derived;
    /* A sparse progressive preview can have valid faces yet be unsuitable
     * for quadric reduction. Keep its source geometry visible; the normal
     * display triangle and GPU budgets still apply to that fallback. */
    gx3de_backend::MeshDiskCacheKey deferred;
    if(!engine_mesh_lod(object,level,derived,error,&deferred))return object->mesh;
    auto stored=cache.remember(object->mesh,level,std::make_shared<const Mesh>(std::move(derived)));
    if(!deferred.source_sha256_hex.empty())
        engine->display_lod_writer.enqueue(engine->disk_cache_root,deferred,stored,mesh_cache_limit(engine));
    return stored;
}

static uint32_t renderer_display_lod(const gx3de_target* target) {
    const auto& policy=target->engine->graphics;
    return target->interaction_active&&policy.interaction_lod_enabled?
        policy.interaction_lod:policy.normal_lod;
}

static std::shared_ptr<const Mesh> renderer_display_mesh(gx3de_target* target,
        const gx3de_object* object,std::string& error) {
    return renderer_lod_mesh(target->engine,object,renderer_display_lod(target),error);
}
using PreparedDisplayMeshes=std::unordered_map<const Mesh*,std::shared_ptr<const Mesh>>;

static PreparedDisplayMeshes renderer_prepare_display_meshes(gx3de_target* target){
    PreparedDisplayMeshes prepared;
    auto* engine=target->engine;
    const auto parallelism=engine->lod_preparation_workers?
        engine->lod_preparation_workers:std::max(1u,std::thread::hardware_concurrency());
    const auto level=renderer_display_lod(target);
    if(parallelism<2||level==GX3DE_LOD_FULL)return prepared;

    struct Work {
        const gx3de_object* object;
        std::shared_ptr<const Mesh> mesh;
    };
    std::vector<Work> pending;
    for(const auto* viewport:target->viewports){
        for(const auto* object:viewport->view->scene->objects){
            if(!object->visible||object->opacity<=0||!object->mesh||
               object->mesh->triangles.size()<300)continue;
            auto [entry,inserted]=prepared.try_emplace(object->mesh.get());
            if(!inserted)continue;
            entry->second=engine->display_lods.find(object->mesh,level);
            if(!entry->second)pending.push_back({object,{}});
        }
    }
    if(!pending.empty()){
        std::atomic<size_t> next{0};
        std::vector<std::future<void>> workers;
        auto work=[&]{
            while(true){
                const auto index=next.fetch_add(1,std::memory_order_relaxed);
                if(index>=pending.size())return;
                auto& entry=pending[index];
                std::string error;
                entry.mesh=renderer_lod_mesh(engine,entry.object,level,error);
            }
        };
        const auto count=std::min<uint64_t>(parallelism,pending.size());
        workers.reserve(count-1);
        for(size_t i=1;i<count;++i){
            try {workers.push_back(std::async(std::launch::async,work));}
            catch(const std::system_error&){break;}
        }
        work();
        for(auto& worker:workers)worker.get();
    }
    for(auto& entry:pending)prepared.at(entry.object->mesh.get())=std::move(entry.mesh);
    return prepared;
}

#ifdef GX3DE_WITH_OCCT
static std::shared_ptr<const Mesh> renderer_brep_display_mesh(gx3de_target* target,const gx3de_object* object,
                                              std::string& error) {
    const auto& policy=target->engine->graphics;
    const uint32_t level=target->interaction_active&&policy.interaction_lod_enabled?
        policy.interaction_lod:policy.normal_lod;
    auto& cache=target->engine->display_lods;
    const auto triangle_limit=policy.display_triangle_budget;
    const auto user_limit=target->engine->brep_display_triangles;
    const auto triangles=user_limit?std::min(triangle_limit,user_limit):triangle_limit;
    const auto storage=uint64_t(std::numeric_limits<std::ptrdiff_t>::max());
    const auto user_workspace=target->engine->brep_display_bytes;
    const auto workspace=user_workspace?std::min(storage,user_workspace):storage;
    if(auto stored=cache.find(object->brep,level)){
        const auto bytes=renderer_sat_add(renderer_sat_mul(stored->vertices.size(),sizeof(gx3de_vec3)),
            renderer_sat_mul(stored->triangles.size(),sizeof(uint32_t)));
        if(stored->triangles.size()/3<=triangles&&bytes<=workspace)return stored;
        error="B-Rep tessellation exceeds the configured model mesh budget";
        return {};
    }
    const double linear[]={0,0.7,0.5,0.25,0.1,0.05};
    const double angular[]={0,1.2,1.0,0.8,0.6,0.4};
    Mesh mesh;
    if(!gx3de_backend::tessellate_brep(*object->brep,linear[level],angular[level],1e-9,
        triangles,workspace,mesh,error))return {};
    return cache.remember(object->brep,level,std::make_shared<const Mesh>(std::move(mesh)));
}
#endif

using PreparedBrepDisplayMeshes=std::unordered_map<const void*,std::shared_ptr<const Mesh>>;
static gx3de_result renderer_prepare_display_breps(gx3de_target* target,PreparedBrepDisplayMeshes& prepared){
#ifdef GX3DE_WITH_OCCT
    for(const auto* viewport:target->viewports){
        const auto* scene=viewport->view->scene;
        for(const auto* object:scene->objects){
            if(!object->visible||object->opacity<=0||!object->brep||object->mesh||
               prepared.count(object->brep.get()))continue;
            if(std::any_of(scene->repeats.begin(),scene->repeats.end(),[&](const auto* repeat){
                return repeat->presentation_enabled&&repeat->source==object;
            }))continue;
            std::string error;
            auto mesh=renderer_brep_display_mesh(target,object,error);
            if(!mesh){
                target->diagnostic="B-Rep display tessellation failed: "+error;
                return error.find("mesh budget")!=std::string::npos?GX3DE_RANGE:GX3DE_DEGENERATE;
            }
            prepared.emplace(object->brep.get(),std::move(mesh));
        }
    }
#else
    (void)target;(void)prepared;
#endif
    return GX3DE_OK;
}

static vtkSmartPointer<vtkMatrix4x4> renderer_matrix(const gx3de_mat4& pose) {
    auto matrix=vtkSmartPointer<vtkMatrix4x4>::New();
    for(int row=0;row<4;++row)for(int col=0;col<4;++col)
        matrix->SetElement(row,col,pose.m[col*4+row]);
    return matrix;
}

static vtkSmartPointer<vtkLookupTable> renderer_lut(const gx3de_scientific_presentation& p) {
    auto lut=vtkSmartPointer<vtkLookupTable>::New();lut->SetNumberOfTableValues(256);
    constexpr double viridis[][3]={{0.267,0.005,0.329},{0.283,0.141,0.458},
        {0.254,0.265,0.530},{0.207,0.372,0.553},{0.164,0.471,0.558},
        {0.128,0.567,0.551},{0.267,0.749,0.441},{0.478,0.821,0.318},
        {0.741,0.873,0.150},{0.993,0.906,0.144}};
    constexpr double coolwarm[][3]={{0.230,0.299,0.754},{0.554,0.690,0.996},
        {0.865,0.865,0.865},{0.956,0.598,0.477},{0.706,0.016,0.150}};
    for(int i=0;i<256;++i){const double t=double(i)/255.0;double rgb[3]{};
        if(p.colormap==GX3DE_COLORMAP_GRAYSCALE){rgb[0]=rgb[1]=rgb[2]=t;}
        else {const double (*stops)[3]=p.colormap==GX3DE_COLORMAP_COOL_WARM?coolwarm:viridis;
            const int n=p.colormap==GX3DE_COLORMAP_COOL_WARM?5:10;
            const double index=t*(n-1);const int lo=std::min(n-2,int(index));const double f=index-lo;
            for(int j=0;j<3;++j)rgb[j]=stops[lo][j]*(1-f)+stops[lo+1][j]*f;}
        lut->SetTableValue(i,rgb[0],rgb[1],rgb[2],1.0);}
    lut->Build();return lut;
}
static bool renderer_valid_rgb(gx3de_rgb c) {
    return std::isfinite(c.r)&&std::isfinite(c.g)&&std::isfinite(c.b)&&
           c.r>=0&&c.r<=1&&c.g>=0&&c.g<=1&&c.b>=0&&c.b<=1;
}

static void renderer_apply_clips(vtkAbstractMapper* mapper,const gx3de_view* view) {
    for(const auto& c:view->clips)if(c.enabled){vtkNew<vtkPlane> plane;
        plane->SetOrigin(c.origin.x,c.origin.y,c.origin.z);
        const double sign=c.keep_positive?1.0:-1.0;
        plane->SetNormal(sign*c.normal.x,sign*c.normal.y,sign*c.normal.z);
        mapper->AddClippingPlane(plane);}
    if(view->clip_box.enabled){const auto& b=view->clip_box.world_bounds;
        const gx3de_vec3 origins[6]={{b.min.x,0,0},{b.max.x,0,0},
            {0,b.min.y,0},{0,b.max.y,0},{0,0,b.min.z},{0,0,b.max.z}};
        const gx3de_vec3 normals[6]={{1,0,0},{-1,0,0},{0,1,0},{0,-1,0},{0,0,1},{0,0,-1}};
        for(int i=0;i<6;++i){vtkNew<vtkPlane> plane;
            plane->SetOrigin(origins[i].x,origins[i].y,origins[i].z);
            plane->SetNormal(normals[i].x,normals[i].y,normals[i].z);
            mapper->AddClippingPlane(plane);}}
}
static void renderer_apply_style(vtkActor* actor,const gx3de_object* object,
                                 const gx3de_view* view) {
    const auto& s=object->style;auto* property=actor->GetProperty();
    property->SetColor(s.color.r,s.color.g,s.color.b);
    property->SetLineWidth(s.line_width);property->SetPointSize(s.point_size);
    property->SetBackfaceCulling(s.backface_culling);
    if(s.mode==GX3DE_DISPLAY_WIREFRAME)property->SetRepresentationToWireframe();
    else if(s.mode==GX3DE_DISPLAY_POINTS)property->SetRepresentationToPoints();
    else {property->SetRepresentationToSurface();
        property->SetEdgeVisibility(s.mode==GX3DE_DISPLAY_SURFACE_EDGES);}
    property->SetOpacity(object->opacity);
    bool scientific_lighting=false;
    for(const auto* light:view->scene->scientific_lights)
        if(light->spec.enabled){scientific_lighting=true;break;}
    if(view->lighting.enabled||scientific_lighting){property->LightingOn();
        property->SetAmbient(view->lighting.ambient);
        property->SetDiffuse(view->lighting.diffuse);
        property->SetSpecular(view->lighting.specular);
        property->SetSpecularPower(24);}
    else property->LightingOff();
}

static void renderer_add_prop(gx3de_render_viewport& rv,gx3de_object* object,
    uint32_t kind,vtkPolyData* poly,const gx3de_mat4& pose,const gx3de_view* view,
    bool scalar=false,uint32_t association=0,int array_index=-1,vtkDataArray* array=nullptr,
    bool direct_rgba=false,bool translucent_rgba=false,
    vtkPolyDataMapper* shared_mapper=nullptr,bool submit_actor=true) {
    if(!poly||poly->GetNumberOfPoints()==0)return;
    vtkSmartPointer<vtkPolyDataMapper> owned_mapper;
    auto* mapper=shared_mapper;
    if(!mapper){
        owned_mapper=vtkSmartPointer<vtkPolyDataMapper>::New();
        mapper=owned_mapper;
        mapper->SetInputData(poly);
        if(direct_rgba){if(poly->GetCellData()->GetArray("__gx3de_display_rgba"))mapper->SetScalarModeToUseCellFieldData();else mapper->SetScalarModeToUsePointFieldData();
            mapper->SelectColorArray("__gx3de_display_rgba");
            mapper->SetColorModeToDirectScalars();mapper->ScalarVisibilityOn();}
        else if(scalar&&array&&object->style.scalar_coloring){if(association==GX3DE_SCI_ASSOC_CELL)mapper->SetScalarModeToUseCellFieldData();
            else mapper->SetScalarModeToUsePointFieldData();
            if(array->GetName()&&array->GetName()[0])mapper->SelectColorArray(array->GetName());
            else mapper->SelectColorArray(array_index);
            mapper->SetColorModeToMapScalars();mapper->SetLookupTable(renderer_lut(object->presentation));
            double range[2];array->GetRange(range);
            if(object->presentation.use_scalar_range){range[0]=object->presentation.scalar_min;
                range[1]=object->presentation.scalar_max;}
            if(range[0]==range[1])range[1]=range[0]+1;
            mapper->SetScalarRange(range);mapper->ScalarVisibilityOn();
        }else mapper->ScalarVisibilityOff();
        renderer_apply_clips(mapper,view);
    }
    vtkNew<vtkActor> actor;actor->SetMapper(mapper);actor->SetUserMatrix(renderer_matrix(pose));
    renderer_apply_style(actor,object,view);
    if(direct_rgba){actor->GetProperty()->SetOpacity(1.0);
        if(translucent_rgba)actor->ForceTranslucentOn();}
    if(poly->GetPointData()->GetNormals())actor->GetProperty()->SetInterpolationToPhong();
    if(submit_actor)rv.renderer->AddActor(actor);
    rv.props.push_back({actor,object,kind,pose});
    rv.props.back().pending_draw=!submit_actor;
    rv.props.back().object_pose_revision=object->pose_revision;
}

using RendererMeshMappers=std::map<std::pair<uintptr_t,uint32_t>,vtkSmartPointer<vtkPolyDataMapper>>;

static bool renderer_can_share_mesh_mapper(const gx3de_object* object) {
    // Translucent shadow shaders carry actor-specific coverage and opacity.
    return object->opacity==1.0;
}

static auto renderer_mesh_mapper_key(const gx3de_object* object,const void* source) {
    // The source is owned by a scene object for the entire viewport build.
    // The derived LOD object can be evicted while building another actor.
    return std::make_pair(reinterpret_cast<uintptr_t>(source),object->style.mode);
}

static bool renderer_batch_eligible(const gx3de_object* object) {
    return object->opacity==1.0&&object->style.mode==GX3DE_DISPLAY_SURFACE&&
        object->casts_shadows&&object->receives_shadows&&object->planar_textures.empty()&&
        object->curved_textures.empty();
}

static void renderer_add_mesh_prop(gx3de_render_viewport& viewport,gx3de_object* object,
    uint32_t kind,const std::shared_ptr<const Mesh>& mesh,const void* source,const gx3de_mat4& pose,
    const gx3de_view* view,bool smooth,RendererMeshMappers& mappers,bool batch_candidates=false) {
    auto* engine=viewport.viewport->target->engine;
    if(!renderer_can_share_mesh_mapper(object)){
        renderer_add_prop(viewport,object,kind,renderer_retained_mesh_poly(engine,mesh,smooth),pose,view);
        return;
    }
    const auto key=renderer_mesh_mapper_key(object,source);
    auto found=mappers.find(key);
    if(found==mappers.end()){
        auto mapper=vtkSmartPointer<vtkPolyDataMapper>::New();
        mapper->SetInputData(renderer_retained_mesh_poly(engine,mesh,smooth));
        mapper->ScalarVisibilityOff();
        renderer_apply_clips(mapper,view);
        found=mappers.emplace(key,std::move(mapper)).first;
    }
    auto* mapper=found->second.GetPointer();
    const bool submit=!batch_candidates||kind!=GX3DE_PICK_MESH||!renderer_batch_eligible(object);
    renderer_add_prop(viewport,object,kind,mapper->GetInput(),pose,view,false,0,-1,nullptr,
                      false,false,mapper,submit);
}

static bool renderer_instance_pose(const gx3de_mat4& pose,double (&orientation)[4]) {
    const gx3de_vec3 x{pose.m[0],pose.m[1],pose.m[2]};
    const gx3de_vec3 y{pose.m[4],pose.m[5],pose.m[6]};
    const gx3de_vec3 z{pose.m[8],pose.m[9],pose.m[10]};
    if(!similarity_transform(pose)||std::abs(dot(x,x)-1.)>1.e-12||dot(cross(x,y),z)<0.)
        return false;
    const double rotation[3][3]={{x.x,y.x,z.x},{x.y,y.y,z.y},{x.z,y.z,z.z}};
    vtkMath::Matrix3x3ToQuaternion(rotation,orientation);
    return true;
}

static bool renderer_refresh_instances(gx3de_render_viewport& viewport) {
    for(auto& batch:viewport.instance_batches){
        if(!batch.pose_changed)continue;
        bool changed=false;
        auto* points=batch.instances->GetPoints();
        for(size_t i=0;i<batch.props.size();++i){
            auto& prop=viewport.props[batch.props[i]];
            if(!prop.instance_pose_dirty)continue;
            const auto& pose=prop.pose;
            double orientation[4];
            if(!renderer_instance_pose(pose,orientation))return false;
            points->SetPoint(static_cast<vtkIdType>(i),pose.m[12],pose.m[13],pose.m[14]);
            batch.orientations->SetTypedTuple(static_cast<vtkIdType>(i),orientation);
            prop.instance_pose_dirty=false;
            changed=true;
        }
        if(changed){
            points->Modified();
            batch.orientations->Modified();
            batch.instances->Modified();
            batch.actor->Modified(); // The shadow baker tracks caster modification time.
            viewport.mobile_shadow_casters.insert(batch.actor);
        }
        batch.pose_changed=false;
    }
    return true;
}

static bool renderer_can_update_rigid_poses(const gx3de_scene* scene);

struct gx3de_glyph_frustum {
    vtkWeakPointer<vtkCamera> main_camera;
    gx3de_target* target=nullptr;
    vtkMTimeType revision=0;
    double aspect=0;
    std::array<double,24> planes{};

    const std::array<double,24>& view_planes(vtkRenderer* renderer) {
        const auto mtime=main_camera->GetMTime();
        const auto ratio=renderer->GetTiledAspectRatio();
        if(revision!=mtime||aspect!=ratio){
            main_camera->GetFrustumPlanes(ratio,planes.data());
            revision=mtime;
            aspect=ratio;
        }
        return planes;
    }
};

class gx3de_adaptive_glyph_mapper final : public vtkOpenGLGlyph3DMapper {
public:
    static gx3de_adaptive_glyph_mapper* New(){return new gx3de_adaptive_glyph_mapper;}
    vtkTypeMacro(gx3de_adaptive_glyph_mapper,vtkOpenGLGlyph3DMapper);
    struct Alternate {
        vtkSmartPointer<vtkGlyph3DMapper> mapper;
        double diameter=0,sampled_surface_error=0,diameter_limit=64,projected_error_limit=.35;
    };
    std::array<Alternate,2> alternates;
    std::shared_ptr<gx3de_glyph_frustum> frustum;
    std::pair<vtkGlyph3DMapper*,size_t> select(vtkRenderer* renderer){
        vtkGlyph3DMapper* selected=this;
        size_t lod_index=0;
        for(size_t i=0;i<alternates.size();++i){
            const auto& lod=alternates[i];
            if(!lod.mapper)continue;
            const double scale=pixel_scale(renderer,lod.sampled_surface_error);
            if(lod.diameter*scale<=lod.diameter_limit&&lod.sampled_surface_error*scale<=lod.projected_error_limit){
                selected=lod.mapper;
                lod_index=i+1;
                break;
            }
        }
        return {selected,lod_index};
    }
    void Render(vtkRenderer* renderer,vtkActor* actor) override {
        auto [selected,lod_index]=select(renderer);
        if(renderer_active_indirect_visibility){
            auto& visibility=*renderer_active_indirect_visibility;
            if(visibility.merged){
                visibility.merged_rendered=visibility.combined_mapper->draw(renderer,actor,
                    visibility.combined_geometry,visibility.compacted_records,0,visibility.command_data.size(),
                    &visibility.draw_ranges);
                return;
            }
            auto found=visibility.offsets.find(actor);
            if(found!=renderer_active_indirect_visibility->offsets.end()){
                auto& helper=indirect[lod_index];
                if(!helper){
                    helper=vtkSmartPointer<gx3de_indirect_glyph_mapper>::New();
                    helper->SetInputData(selected->GetSource());
                    helper->ScalarVisibilityOff();
                }
                const auto& group=renderer_active_indirect_visibility->group_data[found->second];
                if(helper->draw(renderer,actor,selected->GetSource(),renderer_active_indirect_visibility->compacted_records,
                                group.block+lod_index))return;
            }
        }
        // A light camera still needs off-screen casters. Cull only in
        // the main camera and leave the full actors available to picking.
        if(frustum&&frustum->main_camera==renderer->GetActiveCamera()&&
           !frustum->target->gl_software_adapter&&
           frustum->target->engine->graphics.execution!=GX3DE_GRAPHICS_SOFTWARE){
            const auto visibility=update_visibility(renderer,selected);
            if(visibility==Visibility::Hidden)return;
            if(visibility==Visibility::Partial){
                if(auto* mapper=masked_mapper(selected,lod_index)){
                    mapper->Render(renderer,actor);
                    return;
                }
            }
        }
        if(selected==this)this->Superclass::Render(renderer,actor);
        else selected->Render(renderer,actor);
    }
    void ReleaseGraphicsResources(vtkWindow* window) override {
        for(auto& lod:alternates)if(lod.mapper)lod.mapper->ReleaseGraphicsResources(window);
        for(auto& mapper:masked_mappers)if(mapper)mapper->ReleaseGraphicsResources(window);
        for(auto& helper:indirect)if(helper)helper->ReleaseGraphicsResources(window);
        this->Superclass::ReleaseGraphicsResources(window);
    }
protected:
    gx3de_adaptive_glyph_mapper()=default;
    ~gx3de_adaptive_glyph_mapper() override=default;
private:
    std::array<vtkSmartPointer<vtkGlyph3DMapper>,3> masked_mappers;
    std::array<vtkSmartPointer<gx3de_indirect_glyph_mapper>,3> indirect;
    vtkSmartPointer<vtkPolyData> masked_input;
    vtkSmartPointer<vtkBitArray> visible;
    std::vector<unsigned char> flags;

    vtkGlyph3DMapper* masked_mapper(vtkGlyph3DMapper* source,size_t lod_index) {
        auto& mapper=masked_mappers[lod_index];
        if(mapper)return mapper;
        auto* target=frustum->target;
        auto* prototype=source->GetSource();
        const auto budget=renderer_effective_gpu_budget(target);
        auto bytes=renderer_sat_add(renderer_sat_mul(prototype->GetNumberOfPoints(),48),
                                    renderer_sat_mul(prototype->GetNumberOfPolys(),12));
        bytes=renderer_sat_add(bytes,renderer_sat_mul(masked_input->GetNumberOfPoints(),256));
        const auto extra=renderer_sat_add(target->glyph_mask_gpu_bytes,bytes);
        if(budget&&(renderer_sat_add(renderer_sat_add(target->gpu_estimated_bytes,target->indirect_glyph_gpu_bytes),extra)>budget||
                   (shadow_cache_fits(target)&&!shadow_cache_fits(target,bytes))))return nullptr;
        mapper=vtkSmartPointer<vtkGlyph3DMapper>::New();
        mapper->SetSourceData(prototype);
        mapper->SetInputData(masked_input);
        mapper->SetOrientationArray("orientation");
        mapper->SetOrientationModeToQuaternion();
        mapper->ScalingOff();
        mapper->ScalarVisibilityOff();
        mapper->SetMaskArray("gx3de visible");
        mapper->MaskingOn();
        target->glyph_mask_gpu_bytes=extra;
        return mapper;
    }

    enum class Visibility { Hidden, Partial, Whole };
    Visibility update_visibility(vtkRenderer* renderer,vtkGlyph3DMapper* selected) {
        const auto* local=selected->GetSource()->GetBounds();
        const double radius=std::hypot(
            std::max(std::abs(local[0]),std::abs(local[1])),
            std::max(std::abs(local[2]),std::abs(local[3])),
            std::max(std::abs(local[4]),std::abs(local[5])));
        auto* input=vtkPolyData::SafeDownCast(selected->GetInput());
        auto* points=input->GetPoints();
        const auto count=points->GetNumberOfPoints();
        if(count<8||!std::isfinite(radius))return Visibility::Whole;
        const auto& planes=frustum->view_planes(renderer);
        vtkIdType accepted=0;
        flags.resize(static_cast<size_t>(count));
        for(vtkIdType i=0;i<count;++i){
            auto* p=points->GetPoint(i);
            const double margin=32*std::numeric_limits<float>::epsilon()*
                std::max({std::abs(p[0]),std::abs(p[1]),std::abs(p[2]),radius,1.0});
            bool display=true;
            for(unsigned j=0;j<24;j+=4){
                if(planes[j]*p[0]+planes[j+1]*p[1]+planes[j+2]*p[2]+planes[j+3]<-radius-margin){
                    display=false;
                    break;
                }
            }
            flags[i]=display;
            accepted+=display;
        }
        if(accepted==0)return Visibility::Hidden;
        // A small reduction is cheaper to let the regular instance draw
        // clip than to upload a different instance layout.
        if(accepted>count-count/5)return Visibility::Whole;
        if(!masked_input){
            masked_input=vtkSmartPointer<vtkPolyData>::New();
            masked_input->ShallowCopy(input);
            visible=vtkSmartPointer<vtkBitArray>::New();
            visible->SetName("gx3de visible");
            visible->SetNumberOfValues(count);
            for(vtkIdType i=0;i<count;++i)visible->SetValue(i,1);
            masked_input->GetPointData()->AddArray(visible);
        }
        bool changed=false;
        for(vtkIdType i=0;i<count;++i)if(visible->GetValue(i)!=flags[i]){
            visible->SetValue(i,flags[i]);
            changed=true;
        }
        if(changed){visible->Modified();masked_input->Modified();}
        return Visibility::Partial;
    }
    double pixel_scale(vtkRenderer* renderer,double sampled_surface_error) {
        auto* camera=renderer->GetActiveCamera();
        const auto* size=renderer->GetSize();
        if(camera->GetParallelProjection())return size[1]/(2*camera->GetParallelScale());
        const double tangent=std::tan(camera->GetViewAngle()*3.141592653589793/360.0);
        const auto* bounds=this->GetBounds();
        const auto* eye=camera->GetPosition();
        const auto* direction=camera->GetDirectionOfProjection();
        double nearest=0;
        for(int axis=0;axis<3;++axis)
            nearest+=(bounds[2*axis+(direction[axis]<0)]-eye[axis])*direction[axis];
        nearest-=sampled_surface_error;
        if(nearest<=camera->GetClippingRange()[0]||tangent<=0)return std::numeric_limits<double>::infinity();
        return size[camera->GetUseHorizontalViewAngle()?0:1]/(2*nearest*tangent);
    }
};

struct gx3de_planar_triangle {std::array<vtkIdType,3> points;};

static gx3de_vec3 renderer_poly_point(vtkPolyData* poly,vtkIdType index) {
    double xyz[3];
    poly->GetPoint(index,xyz);
    return {xyz[0],xyz[1],xyz[2]};
}

// Replace only a tessellated, independent convex plane with the same outline.
// The original presentation mesh still drives picking and non-instanced draws.
struct gx3de_planar_boundary {
    std::vector<vtkIdType> loop,corners;
    vtkIdType interior=-1;
};

static gx3de_planar_boundary renderer_flat_patch_outline(
    vtkPolyData* poly,const std::vector<gx3de_planar_triangle>& triangles,bool strips) {
    if(triangles.size()<(strips?4:8))return {};
    const auto& seed=triangles.front().points;
    const auto origin=renderer_poly_point(poly,seed[0]);
    const auto ab=sub(renderer_poly_point(poly,seed[1]),origin);
    const auto ac=sub(renderer_poly_point(poly,seed[2]),origin);
    const auto seed_normal=cross(ab,ac);
    const auto normal_length=length(seed_normal);
    if(!std::isfinite(normal_length)||normal_length==0)return {};
    const auto normal=mul(seed_normal,1./normal_length);
    auto* shading=poly->GetPointData()->GetNormals();
    double reference_shading[3]{};
    std::array<double,3> shade_b{},shade_c{};
    const auto aa=dot(ab,ab),cc=dot(ac,ac),mixed=dot(ab,ac);
    const auto determinant=aa*cc-mixed*mixed;
    if(shading){
        shading->GetTuple(seed[0],reference_shading);
        shading->GetTuple(seed[1],shade_b.data());
        shading->GetTuple(seed[2],shade_c.data());
        if(strips&&(!(determinant>std::numeric_limits<double>::epsilon()*aa*cc)||
            !std::isfinite(determinant)))return {};
    }
    using Edge=std::pair<vtkIdType,vtkIdType>;
    struct EdgeUse {unsigned count=0;bool forward=false;};
    std::map<Edge,EdgeUse> edges;
    double area=0.0;
    for(const auto& triangle:triangles){
        const auto& indices=triangle.points;
        std::array<gx3de_vec3,3> points;
        for(unsigned i=0;i<points.size();++i){
            points[i]=sub(renderer_poly_point(poly,indices[i]),origin);
            if(std::abs(dot(normal,points[i]))>2.e-13*std::max(length(points[i]),1.))return {};
            if(shading){
                double values[3];
                shading->GetTuple(indices[i],values);
                if(!strips){
                    if(!std::equal(std::begin(values),std::end(values),reference_shading))return {};
                }else {
                    const auto projection_a=dot(ab,points[i]),projection_b=dot(ac,points[i]);
                    const auto u=(cc*projection_a-mixed*projection_b)/determinant;
                    const auto v=(aa*projection_b-mixed*projection_a)/determinant;
                    for(int k=0;k<3;++k){
                        const auto expected=reference_shading[k]+u*(shade_b[k]-reference_shading[k])+
                            v*(shade_c[k]-reference_shading[k]);
                        if(!std::isfinite(expected)||!std::isfinite(values[k])||
                           std::abs(values[k]-expected)>1.e-6)return {};
                    }
                }
            }
            const auto next=indices[(i+1)%indices.size()];
            const bool forward=indices[i]<next;
            auto& edge=edges[std::minmax(indices[i],next)];
            if(edge.count>1||(edge.count==1&&edge.forward==forward))return {};
            edge.forward=forward;
            ++edge.count;
        }
        const double signed_area=dot(normal,cross(sub(points[1],points[0]),sub(points[2],points[0])));
        if(signed_area<=0)return {};
        area+=signed_area;
    }
    std::map<vtkIdType,vtkIdType> boundary;
    for(const auto& [edge,use]:edges)if(use.count==1){
        const auto from=use.forward?edge.first:edge.second;
        const auto to=use.forward?edge.second:edge.first;
        if(!boundary.emplace(from,to).second)return {};
    }
    if(boundary.size()<3)return {};
    std::vector<vtkIdType> loop;
    const auto start=boundary.begin()->first;
    auto index=start;
    do{
        auto edge=boundary.find(index);
        if(edge==boundary.end()||loop.size()>=boundary.size())return {};
        loop.push_back(index);
        index=edge->second;
    }while(index!=start);
    if(loop.size()!=boundary.size())return {};
    std::vector<vtkIdType> corners;
    for(size_t i=0;i<loop.size();++i){
        const auto previous=renderer_poly_point(poly,loop[(i+loop.size()-1)%loop.size()]);
        const auto point=renderer_poly_point(poly,loop[i]);
        const auto next=renderer_poly_point(poly,loop[(i+1)%loop.size()]);
        const auto incoming=sub(point,previous);
        const auto outgoing=sub(next,point);
        const auto turn=dot(normal,cross(incoming,outgoing));
        const auto tolerance=2.e-13*length(incoming)*length(outgoing);
        if(turn < -tolerance)return {};
        if(turn > tolerance)corners.push_back(loop[i]);
        else if(dot(incoming,outgoing)<=0)return {};
    }
    // Limiting this to triangles and convex quads also excludes concave
    // polygons, holes, and multiply covered boundary walks.
    if(corners.size()<3||corners.size()>4)return {};
    double covered=0.0;
    const auto first=renderer_poly_point(poly,corners.front());
    for(size_t i=1;i+1<corners.size();++i){
        const auto p=sub(renderer_poly_point(poly,corners[i]),first);
        const auto q=sub(renderer_poly_point(poly,corners[i+1]),first);
        covered+=dot(normal,cross(p,q));
    }
    if(!std::isfinite(covered)||!std::isfinite(area)||
       std::abs(covered-area)>2.e-12*area||(!strips&&loop.size()>=triangles.size()))return {};
    vtkIdType interior=-1;
    for(const auto& triangle:triangles){
        for(const auto id:triangle.points)if(!boundary.count(id)){interior=id;break;}
        if(interior>=0)break;
    }
    if(interior<0){
        if(!strips)return {};
        return {std::move(loop),std::move(corners),-1};
    }
    const auto center=renderer_poly_point(poly,interior);
    for(size_t i=0;i<loop.size();++i){
        const auto p=sub(renderer_poly_point(poly,loop[i]),center);
        const auto q=sub(renderer_poly_point(poly,loop[(i+1)%loop.size()]),center);
        if(dot(normal,cross(p,q))<=0)return {};
    }
    return {std::move(loop),std::move(corners),interior};
}

static vtkSmartPointer<vtkPolyData> renderer_compact_coplanar_patches(vtkPolyData* source){
    using Edge=std::pair<vtkIdType,vtkIdType>;
    using Position=std::array<double,3>;
    struct EdgeHash {
        size_t operator()(const Edge& value)const{
            return std::hash<vtkIdType>{}(value.first) ^
                (std::hash<vtkIdType>{}(value.second)+0x9e3779b9+(size_t(value.first)<<6));
        }
    };
    struct Surface {gx3de_vec3 normal;double offset=0;};
    std::vector<gx3de_planar_triangle> faces;
    std::vector<Surface> surfaces;
    std::vector<size_t> parents;
    std::unordered_map<Edge,size_t,EdgeHash> edges;
    const auto total=source->GetNumberOfPolys();
    const auto triangle_count=static_cast<size_t>(total);
    if(triangle_count>std::numeric_limits<size_t>::max()/2)return source;
    faces.reserve(triangle_count);surfaces.reserve(triangle_count);parents.reserve(triangle_count);
    edges.reserve(triangle_count*2);
    auto root=[&](size_t i){
        while(i!=parents[i]){parents[i]=parents[parents[i]];i=parents[i];}
        return i;
    };
    auto* cells=source->GetPolys();
    vtkIdType n=0;
    const vtkIdType* ids=nullptr;
    for(cells->InitTraversal();cells->GetNextCell(n,ids);){
        if(n!=3)return source;
        const auto i=faces.size();
        faces.push_back({{ids[0],ids[1],ids[2]}});
        parents.push_back(i);
        const auto a=renderer_poly_point(source,ids[0]),b=renderer_poly_point(source,ids[1]);
        const auto c=renderer_poly_point(source,ids[2]);
        auto normal=cross(sub(b,a),sub(c,a));
        const auto norm=length(normal);
        if(!std::isfinite(norm)||norm==0){surfaces.push_back({});continue;}
        normal=mul(normal,1./norm);
        surfaces.push_back({normal,dot(normal,a)});
        for(int edge=0;edge<3;++edge){
            const auto key=std::minmax(ids[edge],ids[(edge+1)%3]);
            auto [other,inserted]=edges.emplace(key,i);
            if(inserted)continue;
            const auto& base=surfaces[other->second];
            const auto difference=length(sub(base.normal,normal));
            if(difference>2.e-12||std::abs(base.offset-surfaces[i].offset)>2.e-12*
               std::max({std::abs(base.offset),std::abs(surfaces[i].offset),1.}))continue;
            parents[root(other->second)]=root(i);
        }
    }
    struct Patch {std::vector<gx3de_planar_triangle> triangles;gx3de_planar_boundary boundary;bool emitted=false;};
    std::unordered_map<size_t,Patch> patches;
    for(size_t i=0;i<faces.size();++i)patches[root(i)].triangles.push_back(faces[i]);
    std::map<Position,bool> held;
    auto position=[&](vtkIdType id){
        const auto p=renderer_poly_point(source,id);
        return Position{float(p.x),float(p.y),float(p.z)};
    };
    for(vtkIdType i=0;i<source->GetNumberOfPoints();++i){
        const auto p=position(i);
        if(!std::all_of(p.begin(),p.end(),[](double value){return std::isfinite(value);}))return source;
    }
    bool proposed=false;
    for(auto& [key,patch]:patches){
        patch.boundary=renderer_flat_patch_outline(source,patch.triangles,true);
        proposed|=!patch.boundary.loop.empty();
        if(patch.boundary.loop.empty()){
            for(const auto& t:patch.triangles)for(const auto id:t.points)held.emplace(position(id),true);
        }else {
            for(const auto id:patch.boundary.corners)held.emplace(position(id),true);
            // Compare the coordinates the draw shader will receive.
            // Retain every real change of direction, including float
            // conversion of an authored edge that was collinear in doubles.
            const auto& loop=patch.boundary.loop;
            const auto& corners=patch.boundary.corners;
            for(size_t c=0;c<corners.size();++c){
                const auto first=corners[c],last=corners[(c+1)%corners.size()];
                const auto start=position(first),end=position(last);
                const gx3de_vec3 step={end[0]-start[0],end[1]-start[1],end[2]-start[2]};
                size_t i=std::find(loop.begin(),loop.end(),first)-loop.begin();
                for(i=(i+1)%loop.size();loop[i]!=last;i=(i+1)%loop.size()){
                    const auto p=position(loop[i]);
                    const gx3de_vec3 d={p[0]-start[0],p[1]-start[1],p[2]-start[2]};
                    const auto off=cross(step,d);
                    if(off.x!=0.||off.y!=0.||off.z!=0.)held.emplace(p,true);
                }
            }
        }
    }
    if(!proposed)return source;
    bool smaller=false;
    for(auto& [key,patch]:patches){
        auto& loop=patch.boundary.loop;
        if(loop.empty())continue;
        loop.erase(std::remove_if(loop.begin(),loop.end(),
            [&](vtkIdType id){return !held.count(position(id));}),loop.end());
        const auto clips=patch.boundary.interior>=0?loop.size():loop.size()-2;
        smaller|=clips<patch.triangles.size();
    }
    if(!smaller)return source;
    vtkNew<vtkCellArray> reduced;
    for(size_t i=0;i<faces.size();++i){
        auto& patch=patches.at(root(i));
        const auto& loop=patch.boundary.loop;
        if(loop.empty()){reduced->InsertNextCell(3,faces[i].points.data());continue;}
        if(patch.emitted)continue;
        patch.emitted=true;
        const auto interior=patch.boundary.interior;
        if(interior>=0){
            for(size_t j=0;j<loop.size();++j){
                const vtkIdType triangle[]={interior,loop[j],loop[(j+1)%loop.size()]};
                reduced->InsertNextCell(3,triangle);
            }
        }else {
            // Keep every prescribed border edge. A corner fan from a
            // collinear edge can silently drop an intermediate vertex.
            auto ring=loop;
            const auto corner_a=renderer_poly_point(source,patch.boundary.corners[0]);
            const auto corner_b=renderer_poly_point(source,patch.boundary.corners[1]);
            const auto corner_c=renderer_poly_point(source,patch.boundary.corners[2]);
            const auto axis=cross(sub(corner_b,corner_a),sub(corner_c,corner_a));
            const auto normal=mul(axis,1./length(axis));
            while(ring.size()>3){
                bool clipped=false;
                for(size_t j=0;j<ring.size();++j){
                    const size_t left=(j+ring.size()-1)%ring.size(),right=(j+1)%ring.size();
                    const auto a=renderer_poly_point(source,ring[left]);
                    const auto b=renderer_poly_point(source,ring[j]);
                    const auto c=renderer_poly_point(source,ring[right]);
                    const auto u=sub(b,a),v=sub(c,a);
                    if(!(dot(normal,cross(u,v))>2.e-13*length(u)*length(v)))continue;
                    bool diagonal_touches=false;
                    const auto length2=dot(v,v);
                    for(size_t q=0;q<ring.size();++q){
                        if(q==left||q==right||q==j)continue;
                        const auto d=sub(renderer_poly_point(source,ring[q]),a);
                        const auto along=dot(d,v);
                        const auto tolerance=2.e-13*length(d)*length(v);
                        if(along>=-tolerance&&along<=length2+tolerance&&
                           std::abs(dot(normal,cross(v,d)))<=tolerance){
                            diagonal_touches=true;break;
                        }
                    }
                    if(diagonal_touches)continue;
                    const vtkIdType ear[]={ring[left],ring[j],ring[right]};
                    reduced->InsertNextCell(3,ear);
                    ring.erase(ring.begin()+j);
                    clipped=true;
                    break;
                }
                // Refuse the full prototype update if a boundary cannot be
                // retriangulated as a manifold with the chosen vertices.
                if(!clipped)return source;
            }
            const auto origin=renderer_poly_point(source,ring[0]);
            const auto first=sub(renderer_poly_point(source,ring[1]),origin);
            const auto last=sub(renderer_poly_point(source,ring[2]),origin);
            if(!(dot(normal,cross(first,last))>2.e-13*length(first)*length(last)))return source;
            reduced->InsertNextCell(3,ring.data());
        }
    }
    if(reduced->GetNumberOfCells()>=total)return source;
    vtkNew<vtkPolyData> mesh;
    mesh->ShallowCopy(source);
    mesh->SetPolys(reduced);
    return vtkSmartPointer<vtkPolyData>(mesh);
}

static vtkSmartPointer<vtkPolyData> renderer_compact_flat_instances(vtkPolyData* source) {
    if(source->GetNumberOfPolys()<8)return source;
    // Retriangulate only independently certified display patches.
    // The full geometry and exact pick actors retain the source mesh.
    if(source->GetNumberOfPolys()>=128){
        try {
            auto compacted=renderer_compact_coplanar_patches(source);
            if(compacted.GetPointer()!=source)return compacted;
        }catch(const std::bad_alloc&){return source;}
    }
    std::vector<vtkIdType> parents(static_cast<size_t>(source->GetNumberOfPoints()));
    std::iota(parents.begin(),parents.end(),vtkIdType(0));
    auto root=[&](vtkIdType id){
        while(id!=parents[id]){
            parents[id]=parents[parents[id]];
            id=parents[id];
        }
        return id;
    };
    auto* cells=source->GetPolys();
    vtkIdType count;
    const vtkIdType* indices=nullptr;
    for(cells->InitTraversal();cells->GetNextCell(count,indices);){
        if(count!=3)return source;
        const auto first=root(indices[0]);
        for(unsigned i=1;i<3;++i)parents[root(indices[i])]=first;
    }
    struct Patch {
        std::vector<gx3de_planar_triangle> triangles;
        gx3de_planar_boundary boundary;
        bool emitted=false;
    };
    std::unordered_map<vtkIdType,Patch> patches;
    for(cells->InitTraversal();cells->GetNextCell(count,indices);)
        patches[root(indices[0])].triangles.push_back({{indices[0],indices[1],indices[2]}});
    bool compacted=false;
    for(auto& [id,patch]:patches){
        patch.boundary=renderer_flat_patch_outline(source,patch.triangles,false);
        compacted|=!patch.boundary.loop.empty();
    }
    if(!compacted)return source;
    vtkNew<vtkCellArray> faces;
    for(cells->InitTraversal();cells->GetNextCell(count,indices);){
        auto& patch=patches.at(root(indices[0]));
        const auto& loop=patch.boundary.loop;
        if(loop.empty())faces->InsertNextCell(count,indices);
        else if(!patch.emitted){
            patch.emitted=true;
            // Keep each boundary edge as authored so adjacent patches still
            // meet at the same rasterized vertices.
            for(size_t i=0;i<loop.size();++i){
                const vtkIdType triangle[]={patch.boundary.interior,loop[i],loop[(i+1)%loop.size()]};
                faces->InsertNextCell(3,triangle);
            }
        }
    }
    auto view=vtkSmartPointer<vtkPolyData>::New();
    view->ShallowCopy(source);
    view->SetPolys(faces);
    return view;
}

using InstanceIndices=std::vector<size_t>::iterator;

static void renderer_make_instance_batch(gx3de_render_viewport& viewport,
    InstanceIndices begin,InstanceIndices end) {
    const auto count=static_cast<size_t>(end-begin);
    // Batching small groups costs more than their standalone draws.
    if(count<8)return;
    std::vector<size_t> accepted;
    accepted.reserve(count);
    vtkNew<vtkPoints> points;
    points->SetDataTypeToDouble();
    points->Allocate(static_cast<vtkIdType>(count));
    vtkNew<vtkDoubleArray> rotations;
    rotations->SetName("orientation");
    rotations->SetNumberOfComponents(4);
    rotations->Allocate(static_cast<vtkIdType>(count*4));
    gx3de_instance_batch batch;
    for(auto it=begin;it!=end;++it){
        const auto index=*it;
        const auto& pose=viewport.props[index].pose;
        double orientation[4];
        if(!renderer_instance_pose(pose,orientation))continue;
        points->InsertNextPoint(pose.m[12],pose.m[13],pose.m[14]);
        rotations->InsertNextTypedTuple(orientation);
        accepted.push_back(index);
    }
    if(accepted.size()<8)return;
    auto& first=viewport.props[accepted.front()];
    auto* source=vtkPolyDataMapper::SafeDownCast(first.actor->GetMapper())->GetInput();
    batch.instances=vtkSmartPointer<vtkPolyData>::New();
    batch.instances->SetPoints(points);
    batch.instances->GetPointData()->AddArray(rotations);
    vtkNew<gx3de_adaptive_glyph_mapper> mapper;
    if(!viewport.glyph_frustum){
        viewport.glyph_frustum=std::make_shared<gx3de_glyph_frustum>();
        viewport.glyph_frustum->target=viewport.viewport->target;
        viewport.glyph_frustum->main_camera=viewport.renderer->GetActiveCamera();
    }
    mapper->frustum=viewport.glyph_frustum;
    auto prepare=[&](vtkGlyph3DMapper* holder,vtkPolyData* prototype){
        holder->SetSourceData(prototype);
        holder->SetInputData(batch.instances);
        holder->SetOrientationArray("orientation");
        holder->SetOrientationModeToQuaternion();
        holder->ScalingOff();
        holder->ScalarVisibilityOff();
    };
    auto compact=[&](vtkPolyData* poly){
        auto [stored,inserted]=viewport.instance_prototypes.try_emplace(poly);
        if(inserted)stored->second=renderer_compact_flat_instances(poly);
        return stored->second.GetPointer();
    };
    prepare(mapper,compact(source));
    source->GetBounds(batch.source_bounds.data());
    auto track_indirect_source=[&](vtkGlyph3DMapper* holder,size_t level){
        auto* poly=holder->GetSource();
        batch.direct_sources[level]=poly;
        const auto cells=static_cast<uint64_t>(poly->GetNumberOfPolys());
        if(cells<=UINT32_MAX/3)batch.source_index_counts[level]=static_cast<GLuint>(cells*3);
        batch.indirect_mapper_gpu_bytes=renderer_sat_add(batch.indirect_mapper_gpu_bytes,
            renderer_sat_add(renderer_sat_mul(poly->GetNumberOfPoints(),48),renderer_sat_mul(cells,12)));
    };
    track_indirect_source(mapper,0);
    auto* target=viewport.viewport->target;
    const auto level=renderer_display_lod(target);
    if(level==GX3DE_LOD_HIGH&&source->GetNumberOfPolys()>1000){
        auto [slot,inserted]=viewport.adaptive_prototypes.try_emplace(first.object->mesh.get());
        constexpr unsigned levels[]={GX3DE_LOD_LOW,GX3DE_LOD_MEDIUM};
        const auto* original=first.object->mesh.get();
        const auto alternate_budget=renderer_sat_add(renderer_sat_mul(original->vertices.size(),48),
            renderer_sat_mul(original->triangles.size(),4));
        for(size_t i=0;i<slot->second.size();++i){
            auto& prototype=slot->second[i];
            if(inserted){
                std::string lod_error;
                auto reduced=renderer_lod_mesh(target->engine,first.object,levels[i],lod_error);
                const auto max_triangles=static_cast<size_t>(source->GetNumberOfPolys()*(i?.8:.5));
                if(reduced->triangles.size()/3<max_triangles){
                    auto poly=renderer_retained_mesh_poly(target->engine,reduced,true);
                    vtkNew<vtkHausdorffDistancePointSetFilter> distance;
                    distance->SetInputData(0,source);
                    distance->SetInputData(1,poly);
                    distance->SetTargetDistanceMethodToPointToCell();
                    distance->Update();
                    const double error=distance->GetHausdorffDistance();
                    double bounds[6];source->GetBounds(bounds);
                    const double diameter=std::hypot(bounds[1]-bounds[0],bounds[3]-bounds[2],bounds[5]-bounds[4]);
                    const auto upload=renderer_sat_add(renderer_sat_mul(poly->GetNumberOfPoints(),48),
                        renderer_sat_mul(reduced->triangles.size(),4));
                    // Both alternate mappers can have live uploads. Keep
                    // their total within the single alternate accounted for
                    // by the GPU admission estimate.
                    if(std::isfinite(error)&&error<=diameter*0.02&&
                       (i==0||renderer_sat_add(slot->second[0].upload_bytes,upload)<=alternate_budget)){
                        prototype.poly=poly;
                        prototype.diameter=diameter;
                        prototype.sampled_surface_error=error;
                        prototype.upload_bytes=upload;
                    }
                }
            }
            if(prototype.poly){
                auto& alt=mapper->alternates[i];
                alt.diameter=prototype.diameter;
                alt.sampled_surface_error=prototype.sampled_surface_error;
                if(i){alt.diameter_limit=128;alt.projected_error_limit=.22;}
                alt.mapper=vtkSmartPointer<vtkGlyph3DMapper>::New();
                prepare(alt.mapper,compact(prototype.poly));
                double bounds[6];prototype.poly->GetBounds(bounds);
                for(unsigned axis=0;axis<3;++axis){
                    batch.source_bounds[axis*2]=std::min(batch.source_bounds[axis*2],bounds[axis*2]);
                    batch.source_bounds[axis*2+1]=std::max(batch.source_bounds[axis*2+1],bounds[axis*2+1]);
                }
                track_indirect_source(alt.mapper,i+1);
            }
        }
    }
    batch.actor=vtkSmartPointer<vtkActor>::New();
    batch.actor->SetMapper(mapper);
    batch.actor->GetProperty()->DeepCopy(first.actor->GetProperty());
    batch.orientations=rotations;
    batch.props=std::move(accepted);
    // Keep individual actors for exact picking. They were never inserted
    // into the renderer's prop collection.
    for(auto index:batch.props){
        auto& prop=viewport.props[index];
        prop.pending_draw=false;
        prop.instanced=true;
        prop.instance_batch=viewport.instance_batches.size();
    }
    viewport.instance_batches.push_back(std::move(batch));
}

static bool renderer_combined_lods(vtkRenderer* renderer,const gx3de_render_viewport& viewport,
    const std::unordered_map<vtkProp*,size_t>& indices,const std::vector<vtkProp*>& drawn,
    std::vector<uint32_t>& lods){
    constexpr size_t minimum_batches=8;
    if(drawn.size()<minimum_batches)return false;
    lods.assign(viewport.instance_batches.size(),UINT32_MAX);
    auto* first_actor=vtkActor::SafeDownCast(drawn.front());
    if(!first_actor)return false;
    auto* first=first_actor->GetProperty();
    size_t previous=0;
    bool started=false;
    for(auto* prop:drawn){
        auto found=indices.find(prop);
        if(found==indices.end()||(started&&found->second<=previous))return false;
        previous=found->second;
        started=true;
        auto* actor=viewport.instance_batches[previous].actor.GetPointer();
        auto* style=actor->GetProperty();
        if(!actor->GetVisibility()||actor->GetTexture()||actor->GetBackfaceProperty()||
           style->GetRepresentation()!=VTK_SURFACE||style->GetEdgeVisibility()||
           style->GetVertexVisibility()||style->GetOpacity()!=1.0||
           style->GetInterpolation()==VTK_PBR||style->GetInterpolation()!=first->GetInterpolation()||
           style->GetBackfaceCulling()!=first->GetBackfaceCulling()||
           style->GetFrontfaceCulling()!=first->GetFrontfaceCulling()||
           style->GetAmbient()!=first->GetAmbient()||style->GetDiffuse()!=first->GetDiffuse()||
           style->GetSpecular()!=first->GetSpecular()||style->GetSpecularPower()!=first->GetSpecularPower()||
           style->GetLighting()!=first->GetLighting())return false;
        auto* mapper=gx3de_adaptive_glyph_mapper::SafeDownCast(actor->GetMapper());
        if(!mapper)return false;
        auto [source,index]=mapper->select(renderer);
        if(!source)return false;
        lods[previous]=static_cast<uint32_t>(index);
    }
    return true;
}

static void renderer_partition_instances(gx3de_render_viewport& viewport,
    InstanceIndices begin,InstanceIndices end,size_t batch_size) {
    const auto count=static_cast<size_t>(end-begin);
    if(count<=batch_size){
        renderer_make_instance_batch(viewport,begin,end);
        return;
    }
    auto center=[&](size_t index,int axis){return viewport.props[index].pose.m[12+axis];};
    // Nearby instances share a mapper. The render passes can reject an
    // entire out-of-view group using the ordinary conservative prop bounds.
    double low[3],high[3];
    for(int dim=0;dim<3;++dim)low[dim]=high[dim]=center(*begin,dim);
    for(auto it=begin+1;it!=end;++it)for(int dim=0;dim<3;++dim){
        const double value=center(*it,dim);
        low[dim]=std::min(low[dim],value);
        high[dim]=std::max(high[dim],value);
    }
    int axis=0;
    for(int dim=1;dim<3;++dim)if(high[dim]-low[dim]>high[axis]-low[axis])axis=dim;
    const auto middle=begin+count/2;
    std::nth_element(begin,middle,end,[&](size_t a,size_t b){return center(a,axis)<center(b,axis);});
    renderer_partition_instances(viewport,begin,middle,batch_size);
    renderer_partition_instances(viewport,middle,end,batch_size);
}

static bool renderer_batch_candidates(const gx3de_view* view) {
    return renderer_can_update_rigid_poses(view->scene)&&!view->figure.enabled&&!view->clip_box.enabled&&
        std::none_of(view->clips.begin(),view->clips.end(),[](const auto& clip){return clip.enabled;});
}

static void renderer_batch_instances(gx3de_render_viewport& viewport) {
    using Key=std::tuple<uintptr_t,double,double,double,bool>;
    std::map<Key,std::vector<size_t>> groups;
    size_t instances=0;
    for(size_t index=0;index<viewport.props.size();++index){
        const auto& prop=viewport.props[index];
        const auto* object=prop.object;
        if(!prop.pending_draw)continue;
        auto* mapper=vtkPolyDataMapper::SafeDownCast(prop.actor->GetMapper());
        if(!mapper||mapper->GetInput()->GetNumberOfPolys()==0)continue;
        const auto color=object->style.color;
        groups[{reinterpret_cast<uintptr_t>(mapper),color.r,color.g,color.b,
                bool(object->style.backface_culling)}].push_back(index);
        ++instances;
    }
    const auto* target=viewport.viewport->target;
    const auto requested=target->engine->glyph_batch_instances;
    const unsigned maximum=target->gl_max_compute_width?target->gl_max_compute_width:128;
    unsigned width=std::min(maximum,128u);
    if(requested)width=static_cast<unsigned>(std::min<uint64_t>(requested,maximum));
    else {
        // Keep ordinary scenes in spatially tight batches and limit the
        // number of small indirect draws made by much larger scenes.
        while(width<maximum&&instances>128ull*width)
            width=width<=maximum/2?2*width:maximum;
    }
    viewport.glyph_batch_width=width;
    for(auto& [key,indices]:groups)
        renderer_partition_instances(viewport,indices.begin(),indices.end(),width);
    for(auto& prop:viewport.props)if(prop.pending_draw){
        viewport.renderer->AddActor(prop.actor);
        prop.pending_draw=false;
    }
    for(auto& batch:viewport.instance_batches)viewport.renderer->AddActor(batch.actor);
}

static void renderer_sync_pick_pose(gx3de_render_prop& prop);

static void renderer_unbatch_instances(gx3de_render_viewport& viewport,const gx3de_object* object) {
    auto& batches=viewport.instance_batches;
    for(auto batch=batches.begin();batch!=batches.end();++batch){
        if(std::none_of(batch->props.begin(),batch->props.end(),[&](size_t index){
            return viewport.props[index].object==object;
        }))continue;
        viewport.renderer->RemoveActor(batch->actor);
        viewport.mobile_shadow_casters.erase(batch->actor);
        for(size_t index:batch->props){
            auto& prop=viewport.props[index];
            renderer_sync_pick_pose(prop);
            prop.instanced=false;
            prop.instance_batch=SIZE_MAX;
            prop.instance_pose_dirty=false;
            viewport.renderer->AddActor(prop.actor);
        }
        const auto first=static_cast<size_t>(batch-batches.begin());
        batches.erase(batch);
        for(size_t i=first;i<batches.size();++i)for(auto index:batches[i].props)
            viewport.props[index].instance_batch=i;
        return;
    }
}

/* Opaque closed particle geometry uses the normal depth, lighting and shadow
 * passes. No transmission model or synthetic shadow is applied. */
static vtkPolyData* renderer_cloud_geometry(gx3de_particle_cloud* cloud){
    if(cloud->geometry)return cloud->geometry;
    static constexpr double phi=1.618033988749895;
    static const double vertices[12][3]={
        {-1,phi,0},{1,phi,0},{-1,-phi,0},{1,-phi,0},
        {0,-1,phi},{0,1,phi},{0,-1,-phi},{0,1,-phi},
        {phi,0,-1},{phi,0,1},{-phi,0,-1},{-phi,0,1}};
    static const int faces[20][3]={
        {0,11,5},{0,5,1},{0,1,7},{0,7,10},{0,10,11},
        {1,5,9},{5,11,4},{11,10,2},{10,7,6},{7,1,8},
        {3,9,4},{3,4,2},{3,2,6},{3,6,8},{3,8,9},
        {4,9,5},{2,4,11},{6,2,10},{8,6,7},{9,8,1}};
    vtkNew<vtkPoints> points;vtkNew<vtkCellArray> polys;
    vtkNew<vtkFloatArray> normals;normals->SetNumberOfComponents(3);
    vtkNew<vtkUnsignedCharArray> colors;colors->SetNumberOfComponents(3);
    colors->SetName("particle_rgb");
    points->Allocate(static_cast<vtkIdType>(cloud->particles.size()*12));
    for(const auto& particle:cloud->particles){
        const double radius=(particle.flags&GX3DE_PARTICLE_RADIUS)?particle.radius:cloud->style.radius;
        const auto color=(particle.flags&GX3DE_PARTICLE_COLOR)?particle.color:cloud->style.color;
        const unsigned char rgb[3]={static_cast<unsigned char>(std::lround(color.r*255)),
            static_cast<unsigned char>(std::lround(color.g*255)),
            static_cast<unsigned char>(std::lround(color.b*255))};
        const vtkIdType base=points->GetNumberOfPoints();
        for(const auto& vertex:vertices){
            const double inv=1.0/std::sqrt(vertex[0]*vertex[0]+vertex[1]*vertex[1]+vertex[2]*vertex[2]);
            const float normal[3]={float(vertex[0]*inv),float(vertex[1]*inv),float(vertex[2]*inv)};
            points->InsertNextPoint(particle.position.x+radius*normal[0],
                particle.position.y+radius*normal[1],particle.position.z+radius*normal[2]);
            normals->InsertNextTypedTuple(normal);colors->InsertNextTypedTuple(rgb);
        }
        for(const auto& face:faces){const vtkIdType ids[3]={base+face[0],base+face[1],base+face[2]};
            polys->InsertNextCell(3,ids);}
    }
    vtkNew<vtkPolyData> poly;poly->SetPoints(points);poly->SetPolys(polys);
    poly->GetPointData()->SetNormals(normals);poly->GetPointData()->SetScalars(colors);
    cloud->geometry=poly;return cloud->geometry;
}
static void renderer_add_cloud(gx3de_render_viewport& rv,gx3de_particle_cloud* cloud){
    if(!cloud->visible||cloud->style.opacity<=0||cloud->particles.empty())return;
    vtkNew<vtkPolyDataMapper> mapper;mapper->SetInputData(renderer_cloud_geometry(cloud));
    mapper->SetColorModeToDirectScalars();mapper->SetScalarModeToUsePointData();
    mapper->ScalarVisibilityOn();renderer_apply_clips(mapper,rv.viewport->view);
    vtkNew<vtkActor> actor;actor->SetMapper(mapper);
    actor->SetUserMatrix(renderer_matrix(cloud->transform));
    auto* property=actor->GetProperty();property->SetOpacity(cloud->style.opacity);
    const auto& lighting=rv.viewport->view->lighting;
    bool scientific_lighting=false;
    for(const auto* light:rv.viewport->view->scene->scientific_lights)
        if(light->spec.enabled){scientific_lighting=true;break;}
    if(lighting.enabled||scientific_lighting){property->LightingOn();property->SetAmbient(lighting.ambient);
        property->SetDiffuse(lighting.diffuse);property->SetSpecular(lighting.specular);
        property->SetSpecularPower(22);property->SetInterpolationToPhong();}
    else property->LightingOff();
    rv.renderer->AddActor(actor);rv.props.push_back({actor,nullptr,0,cloud->transform});
}

/* Evidence geometry follows the scientific centerline state. Translucent,
 * nonpickable tubes are visual aids and do not enter the shadow-map baker. */
static void renderer_add_scientific_beams(gx3de_render_viewport& rv){
    for(const auto* light:rv.viewport->view->scene->scientific_lights){
        const auto& s=light->spec;if(!s.enabled||!s.beam_visible||s.intensity<=0)continue;
        const auto spectral=scientific_light_rgb(s.wavelength_nm);
        if(spectral.r+spectral.g+spectral.b<=0)continue;
        auto add_segment=[&](double start,double end,double optical){
            if(end-start<=1e-6||optical<=0)return;
            const auto a=add(s.position,mul(s.direction,start));
            const auto b=add(s.position,mul(s.direction,end));
            vtkNew<vtkPoints> points;points->InsertNextPoint(a.x,a.y,a.z);
            points->InsertNextPoint(b.x,b.y,b.z);
            vtkNew<vtkCellArray> lines;vtkIdType ids[2]={0,1};lines->InsertNextCell(2,ids);
            vtkNew<vtkPolyData> line;line->SetPoints(points);line->SetLines(lines);
            vtkNew<vtkTubeFilter> tube;tube->SetInputData(line);
            tube->SetRadius(s.beam_radius);tube->SetNumberOfSides(7);tube->CappingOn();
            vtkNew<vtkPolyDataMapper> mapper;mapper->SetInputConnection(tube->GetOutputPort());
            vtkNew<vtkActor> actor;actor->SetMapper(mapper);actor->PickableOff();
            actor->GetProperty()->LightingOff();
            const double brightness=std::clamp(optical,0.0,1.0);
            actor->GetProperty()->SetColor(spectral.r*brightness,spectral.g*brightness,
                                            spectral.b*brightness);
            actor->GetProperty()->SetOpacity(.72);actor->ForceTranslucentOn();
            rv.renderer->AddActor(actor);
        };
        double start=0,optical=1;
        for(const auto& exit:scientific_beam_exits(light)){
            add_segment(start,exit.distance,optical);
            start=exit.distance;optical*=exit.transmittance;
        }
        add_segment(start,s.beam_range,optical);
        vtkNew<vtkSphereSource> sphere;sphere->SetCenter(s.position.x,s.position.y,s.position.z);
        sphere->SetRadius(std::max(s.beam_radius*2.4,.045));sphere->SetThetaResolution(12);
        sphere->SetPhiResolution(8);
        vtkNew<vtkPolyDataMapper> mapper;mapper->SetInputConnection(sphere->GetOutputPort());
        vtkNew<vtkActor> actor;actor->SetMapper(mapper);actor->PickableOff();
        actor->GetProperty()->LightingOff();actor->GetProperty()->SetColor(spectral.r,spectral.g,spectral.b);
        actor->GetProperty()->SetOpacity(.78);actor->ForceTranslucentOn();rv.renderer->AddActor(actor);
    }
}

static void renderer_add_planar_textures(gx3de_render_viewport& rv,gx3de_object* object,
                                         const gx3de_mat4& pose,const gx3de_view* view) {
    auto add_texture=[&](vtkPolyData* patch,vtkImageData* pixels){
        vtkNew<vtkPolyDataMapper> mapper;mapper->SetInputData(patch);
        mapper->ScalarVisibilityOff();renderer_apply_clips(mapper,view);
        // Spatial placement lives on the patch. Assignments of the same
        // immutable pixels can retain one texture and sampler per viewport.
        auto [stored,inserted]=rv.uploaded_textures.try_emplace(pixels);
        auto& texture=stored->second;
        if(inserted){
            texture=vtkSmartPointer<vtkTexture>::New();
            texture->SetInputData(pixels);
            texture->InterpolateOn();texture->RepeatOff();texture->EdgeClampOn();
        }
        vtkNew<vtkActor> actor;actor->SetMapper(mapper);
        actor->SetUserMatrix(renderer_matrix(pose));
        renderer_apply_style(actor,object,view);
        actor->GetProperty()->SetColor(1.0,1.0,1.0);
        actor->GetProperty()->SetRepresentationToSurface();
        actor->GetProperty()->SetEdgeVisibility(false);
        actor->GetProperty()->SetInterpolationToPhong();
        actor->SetTexture(texture);actor->PickableOff();
        // The renderer owns this static scene actor until the static state is
        // rebuilt. Camera-only reuse clears overlay_actors, so a texture must
        // never be registered there.
        rv.renderer->AddActor(actor);
        rv.texture_actors.emplace_back(actor,object);
    };
    for(const auto* assignment:object->planar_textures)
        add_texture(assignment->patch,assignment->image->pixels);
    for(const auto* assignment:object->curved_textures)
        add_texture(assignment->patch,assignment->image->pixels);
}

static gx3de_result renderer_add_scientific(gx3de_render_viewport& rv,gx3de_object* object,
    uint64_t& displayed_triangles,uint64_t display_budget) {
    auto* data=object->scientific->dataset.GetPointer();if(!data)return GX3DE_DEGENERATE;
    const auto& limits=object->scene->engine->scientific_display;
    auto over_budget=[&](uint64_t count,uint64_t budget,const char* resource){
        if(!renderer_scientific_limit_exceeded(count,budget))return false;
        rv.viewport->target->diagnostic=std::string(resource)+" requires "+std::to_string(count)+
            " elements, exceeding the configured limit of "+std::to_string(budget);
        return true;
    };
    if(object->volume_style.enabled){
        auto* image=vtkImageData::SafeDownCast(data);
        if(!image)return GX3DE_DEGENERATE;
        if(over_budget(data->GetNumberOfPoints(),limits.volume_points,"Scientific volume"))
            return GX3DE_RANGE;
        uint32_t association=0;
        auto* scalar=scientific_array_by_index(*object->scientific,
            object->volume_style.scalar_array,&association);
        if(!scalar||association!=GX3DE_SCI_ASSOC_POINT||
           scalar->GetNumberOfComponents()!=1||!scalar->GetName())return GX3DE_DEGENERATE;
        vtkNew<vtkSmartVolumeMapper> mapper;mapper->SetInputData(image);
        mapper->SetRequestedRenderModeToDefault();
        mapper->SetScalarModeToUsePointFieldData();
        mapper->SelectScalarArray(scalar->GetName());
        mapper->SetAutoAdjustSampleDistances(0);
        mapper->SetInteractiveAdjustSampleDistances(0);
        mapper->SetSampleDistance(static_cast<float>(object->volume_style.sample_distance));
        renderer_apply_clips(mapper,rv.viewport->view);
        vtkNew<vtkColorTransferFunction> colors;
        vtkNew<vtkPiecewiseFunction> opacity;
        for(uint32_t i=0;i<object->volume_style.transfer_count;++i){
            const auto& p=object->volume_style.transfer[i];
            colors->AddRGBPoint(p.scalar,p.red,p.green,p.blue);
            opacity->AddPoint(p.scalar,p.opacity*object->opacity);
        }
        vtkNew<vtkVolumeProperty> property;property->SetColor(colors);
        property->SetScalarOpacity(opacity);property->SetInterpolationTypeToLinear();
        property->SetShade(rv.viewport->view->lighting.enabled!=0);
        vtkNew<vtkVolume> volume;volume->SetMapper(mapper);volume->SetProperty(property);
        volume->SetUserMatrix(renderer_matrix(world(object)));
        rv.renderer->AddVolume(volume);
        rv.volumes.emplace_back(volume,object);
        return GX3DE_OK;
    }
    if(over_budget(std::max(data->GetNumberOfPoints(),data->GetNumberOfCells()),limits.input_elements,
                   "Scientific input geometry"))return GX3DE_RANGE;
    if(auto* grid=vtkUnstructuredGrid::SafeDownCast(data)){
        uint64_t worst_case_faces=0;
        for(vtkIdType i=0;i<grid->GetNumberOfCells();++i){const int kind=grid->GetCellType(i);
            worst_case_faces+=kind==VTK_HEXAHEDRON?6u:kind==VTK_TETRA?4u:1u;
            if(over_budget(worst_case_faces,limits.surface_elements,"Scientific surface"))return GX3DE_RANGE;}}
    vtkSmartPointer<vtkPolyData> poly;
    if(auto* p=vtkPolyData::SafeDownCast(data)){poly=p;}
    else {vtkNew<vtkGeometryFilter> geometry;geometry->SetInputData(data);geometry->Update();
        poly=vtkSmartPointer<vtkPolyData>::New();poly->ShallowCopy(geometry->GetOutput());}
    if(over_budget(std::max(poly->GetNumberOfCells(),poly->GetNumberOfPoints()),limits.surface_elements,
                   "Scientific surface"))return GX3DE_RANGE;
    if(poly->GetNumberOfCells()==0&&poly->GetNumberOfPoints()>0){vtkNew<vtkVertexGlyphFilter> glyph;
        glyph->SetInputData(poly);glyph->Update();auto pts=vtkSmartPointer<vtkPolyData>::New();
        pts->ShallowCopy(glyph->GetOutput());poly=pts;}
    auto roles=object->field_roles;
    vtkDataArray* scalar=nullptr;uint32_t scalar_assoc=0;int array_id=-1;
    if(roles.scalar_array>=0){scalar=scientific_array_by_index(*object->scientific,
        static_cast<uint64_t>(roles.scalar_array),&scalar_assoc);
        if(scalar){vtkFieldData* fd=scalar_assoc==GX3DE_SCI_ASSOC_POINT?
            static_cast<vtkFieldData*>(data->GetPointData()):static_cast<vtkFieldData*>(data->GetCellData());
            for(int i=0;i<fd->GetNumberOfArrays();++i)if(fd->GetArray(i)==scalar){array_id=i;break;}}}
    if(roles.tube_radius>0&&poly->GetLines()&&poly->GetLines()->GetNumberOfCells()>0){
        if(over_budget(poly->GetLines()->GetNumberOfCells(),limits.tube_lines,"Scientific tube lines"))
            return GX3DE_RANGE;
        vtkIdType line_points=0;poly->GetLines()->InitTraversal();vtkIdType count=0;
        const vtkIdType* ids=nullptr;
        while(poly->GetLines()->GetNextCell(count,ids)){
            line_points+=count;
            if(over_budget(line_points,limits.tube_points,"Scientific tube points"))return GX3DE_RANGE;
        }
        vtkNew<vtkTubeFilter> tube;tube->SetInputData(poly);tube->SetRadius(roles.tube_radius);
        tube->SetNumberOfSides(12);tube->CappingOn();tube->Update();
        auto tube_poly=vtkSmartPointer<vtkPolyData>::New();tube_poly->ShallowCopy(tube->GetOutput());poly=tube_poly;
        if(over_budget(std::max(poly->GetNumberOfCells(),poly->GetNumberOfPoints()),
                       limits.surface_elements,"Scientific tube surface"))return GX3DE_RANGE;
    }
    bool direct_rgba=false,translucent_rgba=false;
    if(object->color_array>=0||object->opacity_array>=0){
        uint32_t direct_assoc=GX3DE_SCI_ASSOC_POINT;
        if(object->color_array>=0)scientific_array_by_index(*object->scientific,static_cast<uint64_t>(object->color_array),&direct_assoc);
        const bool cell_color=direct_assoc==GX3DE_SCI_ASSOC_CELL;
        if(cell_color&&object->opacity_array>=0)return GX3DE_UNSUPPORTED;
        vtkFieldData* fields=cell_color?static_cast<vtkFieldData*>(data->GetCellData()):static_cast<vtkFieldData*>(data->GetPointData());
        auto display_array=[&](int64_t index)->vtkDataArray*{
            if(index<0)return nullptr;
            auto* source=scientific_array_by_index(*object->scientific,
                static_cast<uint64_t>(index),nullptr);
            if(!source)return nullptr;
            for(int j=0;j<fields->GetNumberOfArrays();++j)
                if(fields->GetArray(j)==source)return cell_color?poly->GetCellData()->GetArray(j):poly->GetPointData()->GetArray(j);
            return nullptr;};
        const auto tuples=cell_color?poly->GetNumberOfCells():poly->GetNumberOfPoints();
        vtkDataArray* direct=display_array(object->color_array);
        vtkDataArray* opacity=display_array(object->opacity_array);
        if((object->color_array>=0&&!direct)||(object->opacity_array>=0&&!opacity)||
           (direct&&direct->GetNumberOfTuples()!=tuples)||
           (opacity&&opacity->GetNumberOfTuples()!=poly->GetNumberOfPoints()))
            return GX3DE_DEGENERATE;
        vtkDataArray* scalar_values=nullptr;
        if(!direct&&scalar&&scalar_assoc==GX3DE_SCI_ASSOC_POINT&&object->style.scalar_coloring){
            if(scalar->GetName())scalar_values=poly->GetPointData()->GetArray(scalar->GetName());
            else if(array_id>=0)scalar_values=poly->GetPointData()->GetArray(array_id);}
        auto lut=renderer_lut(object->presentation);
        if(scalar_values){double range[2];scalar->GetRange(range);
            if(object->presentation.use_scalar_range){range[0]=object->presentation.scalar_min;
                range[1]=object->presentation.scalar_max;}
            if(range[0]==range[1])range[1]=range[0]+1;
            lut->SetTableRange(range);lut->Build();}
        vtkNew<vtkUnsignedCharArray> colors;colors->SetName("__gx3de_display_rgba");
        colors->SetNumberOfComponents(4);colors->SetNumberOfTuples(tuples);
        for(vtkIdType i=0;i<tuples;++i){
            double rgb[3]={object->style.color.r,object->style.color.g,object->style.color.b};
            if(direct)for(int j=0;j<3;++j)rgb[j]=direct->GetComponent(i,j);
            else if(scalar_values&&i<scalar_values->GetNumberOfTuples())
                lut->GetColor(scalar_values->GetComponent(i,0),rgb);
            double alpha=object->opacity;
            if(opacity)alpha*=opacity->GetComponent(i,0);
            if(direct&&direct->GetNumberOfComponents()==4)alpha*=direct->GetComponent(i,3);
            alpha=std::clamp(alpha,0.0,1.0);
            if(alpha<1.0-1.0/255.0)translucent_rgba=true;
            colors->SetTuple4(i,std::lround(std::clamp(rgb[0],0.0,1.0)*255),
                std::lround(std::clamp(rgb[1],0.0,1.0)*255),
                std::lround(std::clamp(rgb[2],0.0,1.0)*255),std::lround(alpha*255));}
        auto display=vtkSmartPointer<vtkPolyData>::New();display->ShallowCopy(poly);
        if(cell_color)display->GetCellData()->AddArray(colors);else display->GetPointData()->AddArray(colors);poly=display;direct_rgba=true;
    }
    if((object->presentation.sphere_glyphs||roles.radius_array>=0)&&poly->GetNumberOfPoints()>0){
        const auto glyph_count=static_cast<uint64_t>(poly->GetNumberOfPoints());
        vtkNew<vtkSphereSource> sphere;
        sphere->SetThetaResolution(glyph_count>20000?8:12);
        sphere->SetPhiResolution(glyph_count>20000?6:8);
        sphere->SetRadius(1.0);
        sphere->Update();
        const auto faces=static_cast<uint64_t>(sphere->GetOutput()->GetNumberOfPolys());
        if(over_budget(glyph_count,limits.sphere_glyphs,"Scientific sphere glyphs"))return GX3DE_RANGE;
        if(faces==0||displayed_triangles>display_budget||
           glyph_count>(display_budget-displayed_triangles)/faces)return GX3DE_RANGE;
        displayed_triangles+=glyph_count*faces;
        vtkNew<vtkGlyph3DMapper> mapper;mapper->SetInputData(poly);
        mapper->SetSourceConnection(sphere->GetOutputPort());
        if(roles.radius_array>=0){auto* radius=scientific_array_by_index(*object->scientific,
            static_cast<uint64_t>(roles.radius_array),nullptr);
            if(radius&&radius->GetName()){mapper->SetScaleArray(radius->GetName());
                mapper->SetScaleModeToScaleByMagnitude();mapper->SetScaleFactor(1.0);}}
        else {double b[6];poly->GetBounds(b);const double span=std::max({b[1]-b[0],b[3]-b[2],b[5]-b[4],1.0});
            mapper->SetScaleModeToNoDataScaling();mapper->SetScaleFactor(span*0.012);}
        if(direct_rgba){mapper->SetScalarModeToUsePointFieldData();
            mapper->SelectColorArray("__gx3de_display_rgba");
            mapper->SetColorModeToDirectScalars();mapper->ScalarVisibilityOn();}
        else if(scalar&&scalar_assoc==GX3DE_SCI_ASSOC_POINT&&object->style.scalar_coloring){mapper->SetScalarModeToUsePointFieldData();
            if(scalar->GetName())mapper->SelectColorArray(scalar->GetName());
            mapper->SetLookupTable(renderer_lut(object->presentation));
            double r[2];scalar->GetRange(r);if(object->presentation.use_scalar_range){r[0]=object->presentation.scalar_min;r[1]=object->presentation.scalar_max;}
            mapper->SetScalarRange(r);mapper->ScalarVisibilityOn();}
        else mapper->ScalarVisibilityOff();
        renderer_apply_clips(mapper,rv.viewport->view);
        vtkNew<vtkActor> actor;actor->SetMapper(mapper);actor->SetUserMatrix(renderer_matrix(world(object)));
        renderer_apply_style(actor,object,rv.viewport->view);
        if(direct_rgba){actor->GetProperty()->SetOpacity(1.0);
            if(translucent_rgba)actor->ForceTranslucentOn();}
        rv.renderer->AddActor(actor);rv.props.push_back({actor,object,GX3DE_PICK_SCIENTIFIC,world(object)});
    }else renderer_add_prop(rv,object,GX3DE_PICK_SCIENTIFIC,poly,world(object),rv.viewport->view,
                           scalar!=nullptr,scalar_assoc,array_id,scalar,direct_rgba,translucent_rgba);
    if(object->presentation.show_vectors&&roles.vector_array>=0){
        const uint64_t requested=object->presentation.max_vector_glyphs?
            object->presentation.max_vector_glyphs:2000;
        const auto max_samples=limits.vector_glyphs?std::min(requested,limits.vector_glyphs):requested;
        uint64_t count=0;auto rc=gx3de_scientific_vector_samples(object,
            static_cast<uint64_t>(roles.vector_array),max_samples,1,nullptr,0,&count);
        if(rc!=GX3DE_RANGE&&rc!=GX3DE_OK)return rc;
        std::vector<gx3de_scientific_vector_sample> samples(count);
        for(auto& s:samples)s.struct_size=sizeof(s);
        rc=gx3de_scientific_vector_samples(object,static_cast<uint64_t>(roles.vector_array),
            max_samples,1,samples.data(),count,&count);if(rc!=GX3DE_OK)return rc;
        vtkNew<vtkPoints> points;vtkNew<vtkDoubleArray> vectors;vectors->SetName("gx3de_display_vectors");
        vectors->SetNumberOfComponents(3);double largest=0;
        for(const auto& s:samples){points->InsertNextPoint(s.position.x,s.position.y,s.position.z);
            vectors->InsertNextTuple3(s.vector.x,s.vector.y,s.vector.z);
            largest=std::max(largest,length(s.vector));}
        if(points->GetNumberOfPoints()>0&&largest>0){vtkNew<vtkPolyData> vector_poly;
            vector_poly->SetPoints(points);vector_poly->GetPointData()->AddArray(vectors);
            vtkNew<vtkArrowSource> arrow;vtkNew<vtkGlyph3DMapper> glyph;
            glyph->SetInputData(vector_poly);glyph->SetSourceConnection(arrow->GetOutputPort());
            glyph->SetOrientationArray("gx3de_display_vectors");glyph->SetOrientationModeToDirection();
            glyph->SetScaleArray("gx3de_display_vectors");glyph->SetScaleModeToScaleByMagnitude();
            double b[6];data->GetBounds(b);double span=std::max({b[1]-b[0],b[3]-b[2],b[5]-b[4],1.0});
            glyph->SetScaleFactor(span/(50*largest));glyph->ScalarVisibilityOff();
            renderer_apply_clips(glyph,rv.viewport->view);
            vtkNew<vtkActor> actor;actor->SetMapper(glyph);actor->GetProperty()->SetColor(1.0,0.45,0.15);
            actor->GetProperty()->SetOpacity(object->opacity);rv.renderer->AddActor(actor);
            rv.props.push_back({actor,object,GX3DE_PICK_SCIENTIFIC,identity()});}}
    return GX3DE_OK;
}

static gx3de_result renderer_add_repeats(gx3de_render_viewport& rv,
                                         uint64_t& displayed_triangles,uint64_t budget) {
    auto* scene=rv.viewport->view->scene;
    for(auto* result:scene->repeats){if(!result->presentation_enabled||!result->source||
            !result->source->visible||result->source->opacity<=0)continue;
        const auto count=result->data.matches.size();
        const auto triangles=result->data.prototype.triangles.size()/3;
        if(count>100000||triangles>budget||displayed_triangles>budget||
           count*triangles+result->data.remainder.triangles.size()/3>
           budget-displayed_triangles)return GX3DE_RANGE;
        displayed_triangles+=count*triangles+result->data.remainder.triangles.size()/3;
        auto poly=renderer_mesh_poly(result->data.prototype);
        vtkNew<vtkPolyDataMapper> shared;shared->SetInputData(poly);shared->ScalarVisibilityOff();
        renderer_apply_clips(shared,rv.viewport->view);
        for(size_t i=0;i<count;++i){const auto& m=result->data.matches[i];
            auto placement=identity();
            for(int row=0;row<3;++row)for(int col=0;col<3;++col)
                placement.m[col*4+row]=m.rotation[row][col];
            for(int axis=0;axis<3;++axis)placement.m[12+axis]=m.center[axis];
            const auto pose=product(result->source_world,placement);
            vtkNew<vtkActor> actor;actor->SetMapper(shared);actor->SetUserMatrix(renderer_matrix(pose));
            renderer_apply_style(actor,result->source,rv.viewport->view);
            rv.renderer->AddActor(actor);
            rv.props.push_back({actor,result->source,GX3DE_PICK_REPEAT,pose});}
        if(!result->data.remainder.triangles.empty()){
            auto rest=renderer_mesh_poly(result->data.remainder);
            renderer_add_prop(rv,result->source,GX3DE_PICK_REPEAT,rest,
                              result->source_world,rv.viewport->view);}}
    return GX3DE_OK;
}

static double renderer_pixel_world(const gx3de_viewport* vp,gx3de_vec3 center,double px) {
    const auto& c=vp->view->camera;
    const double distance=c.orthographic?length(sub(c.position,c.target)):
        std::max(1e-6,length(sub(c.position,center)));
    return std::max(1e-9,2*distance*std::tan(c.vertical_fov_degrees*
        3.141592653589793/360.0)*px/std::max<uint32_t>(1,vp->height));
}
static bool renderer_clip_world_segment(const gx3de_view* view,gx3de_segment3& segment) {
    double t0=0,t1=1;const auto start=segment.a,delta=sub(segment.b,segment.a);
    auto halfspace=[&](gx3de_vec3 origin,gx3de_vec3 normal)->bool {
        const double a=dot(sub(start,origin),normal),b=dot(delta,normal);
        if(std::abs(b)<1e-15)return a>=-1e-10;
        const double t=-a/b;
        if(b>0)t0=std::max(t0,t);else t1=std::min(t1,t);
        return t0<=t1+1e-12;
    };
    for(const auto& clip:view->clips)if(clip.enabled){const double sign=clip.keep_positive?1.0:-1.0;
        if(!halfspace(clip.origin,mul(clip.normal,sign)))return false;}
    if(view->clip_box.enabled){const auto& b=view->clip_box.world_bounds;
        const gx3de_vec3 origins[6]={{b.min.x,0,0},{b.max.x,0,0},
            {0,b.min.y,0},{0,b.max.y,0},{0,0,b.min.z},{0,0,b.max.z}};
        const gx3de_vec3 normals[6]={{1,0,0},{-1,0,0},{0,1,0},{0,-1,0},{0,0,1},{0,0,-1}};
        for(int i=0;i<6;++i)if(!halfspace(origins[i],normals[i]))return false;}
    if(t1<0||t0>1)return false;
    t0=std::clamp(t0,0.0,1.0);t1=std::clamp(t1,0.0,1.0);
    if(t1<t0)return false;
    segment.a=add(start,mul(delta,t0));segment.b=add(start,mul(delta,t1));return true;
}
static bool renderer_point_inside(const gx3de_view* view,gx3de_vec3 point) {
    gx3de_segment3 tiny{point,point};return renderer_clip_world_segment(view,tiny);
}
static void renderer_add_world_lines(gx3de_render_viewport& rv,
    const std::vector<gx3de_segment3>& segments,const gx3de_curve_style& style,
    gx3de_gizmo* gizmo=nullptr,uint32_t handle=0) {
    if(!style.visible||style.opacity<=0||segments.empty())return;
    vtkNew<vtkPoints> points;points->SetDataTypeToDouble();vtkNew<vtkCellArray> lines;
    for(auto seg:segments){if(!renderer_clip_world_segment(rv.viewport->view,seg))continue;
        const vtkIdType a=points->InsertNextPoint(seg.a.x,seg.a.y,seg.a.z);
        const vtkIdType b=points->InsertNextPoint(seg.b.x,seg.b.y,seg.b.z);
        vtkIdType ids[2]={a,b};lines->InsertNextCell(2,ids);}
    if(points->GetNumberOfPoints()==0)return;
    vtkNew<vtkPolyData> poly;poly->SetPoints(points);poly->SetLines(lines);
    vtkNew<vtkPolyDataMapper> mapper;mapper->SetInputData(poly);mapper->ScalarVisibilityOff();
    renderer_apply_clips(mapper,rv.viewport->view);
    vtkNew<vtkActor> actor;actor->SetMapper(mapper);actor->GetProperty()->LightingOff();
    actor->GetProperty()->SetColor(style.color.r,style.color.g,style.color.b);
    actor->GetProperty()->SetLineWidth(style.line_width);
    actor->GetProperty()->SetOpacity(style.opacity);rv.renderer->AddActor(actor);
    rv.overlay_actors.push_back(actor);
    if(gizmo)rv.props.push_back({actor,gizmo->spec.object,0,identity(),gizmo,handle});
}
static void renderer_add_gizmos(gx3de_render_viewport& rv) {
    auto* view=rv.viewport->view;
    auto axis=[&](const gx3de_mat4& pose,int i){return gx3de_vec3{
        pose.m[4*i],pose.m[4*i+1],pose.m[4*i+2]};};
    const gx3de_rgb colors[3]={{1.0,0.25,0.23},{0.25,0.94,0.31},{0.27,0.53,1.0}};
    auto line=[&](std::vector<gx3de_segment3> parts,gx3de_rgb color,double width,
                  gx3de_gizmo* gizmo,uint32_t handle){gx3de_curve_style s{
        sizeof(s),1,color,width,1.0,{}};renderer_add_world_lines(rv,parts,s,gizmo,handle);};
    if(view->axes.show_world||view->axes.show_local||view->axes.show_reference){
        auto draw=[&](gx3de_vec3 pivot,const gx3de_mat4& pose){
            const double span=renderer_pixel_world(rv.viewport,pivot,view->axes.size_pixels);
            for(int i=0;i<3;++i){auto direction=axis(pose,i);
                const double length_axis=length(direction);if(length_axis<1e-12)continue;
                line({{pivot,add(pivot,mul(direction,span/length_axis))}},colors[i],2,nullptr,0);}};
        if(view->axes.show_world)draw({0,0,0},identity());
        if(view->axes.show_local&&view->axes.local_object)
            draw(apply(world(view->axes.local_object),{0,0,0}),world(view->axes.local_object));
        if(view->axes.show_reference&&view->axes.reference_axis){gx3de_vec3 at{},direction{};
            if(gx3de_anchor_position(view->axes.reference_axis,&at)==GX3DE_OK&&
               (gx3de_anchor_tangent(view->axes.reference_axis,&direction)==GX3DE_OK||
                gx3de_anchor_normal(view->axes.reference_axis,&direction)==GX3DE_OK)){
                const double magnitude=length(direction);
                if(magnitude>1e-12){const double span=renderer_pixel_world(rv.viewport,at,
                    view->axes.size_pixels);
                    direction=mul(direction,span/magnitude);
                    line({{sub(at,direction),add(at,direction)}},
                        {1.0,0.78,0.19},2.0,nullptr,0);}}}}
    for(auto* gizmo:view->gizmos){const auto& s=gizmo->spec;
        if(!s.visible||!s.object||!s.object->visible)continue;
        gx3de_vec3 pivot{};
        if(s.pivot_mode==GX3DE_GIZMO_PIVOT_EXPLICIT)pivot=s.world_pivot;
        else if(s.pivot_mode==GX3DE_GIZMO_PIVOT_ANCHOR){
            if(!s.anchor||gx3de_anchor_position(s.anchor,&pivot)!=GX3DE_OK)continue;}
        else pivot=apply(world(s.object),{0,0,0});
        const auto pose=world(s.object);
        gx3de_vec3 basis[3]{};for(int i=0;i<3;++i){basis[i]=s.space==GX3DE_GIZMO_SPACE_WORLD?
            gx3de_vec3{i==0?1.0:0.0,i==1?1.0:0.0,i==2?1.0:0.0}:axis(pose,i);
            const double n=length(basis[i]);if(n>1e-12)basis[i]=mul(basis[i],1.0/n);}
        const double span=renderer_pixel_world(rv.viewport,pivot,s.size_pixels);
        if(!(span>0)||!std::isfinite(span))continue;
        for(uint32_t handle=1;handle<=10;++handle){
            const uint32_t family=handle<=3?1u:handle<=6?2u:handle==7?4u:8u;
            if(!(s.families&family))continue;
            std::vector<gx3de_segment3> parts;gx3de_rgb color=colors[(handle-1)%3];
            if(handle<=3){const auto end=add(pivot,mul(basis[handle-1],span));
                parts.push_back({pivot,end});
                auto flank=basis[handle%3];
                parts.push_back({end,add(add(pivot,mul(basis[handle-1],span*.83)),mul(flank,span*.07))});
                parts.push_back({end,sub(add(pivot,mul(basis[handle-1],span*.83)),mul(flank,span*.07))});}
            else if(handle<=6){const int first=handle==4?0:handle==5?1:2;
                const int second=(first+1)%3;
                const auto a=add(pivot,mul(basis[first],span*.32));
                const auto b=add(pivot,mul(basis[second],span*.32));
                const auto corner=add(a,mul(basis[second],span*.32));
                parts={{a,corner},{corner,b},{b,a}};color={0.95,0.76,0.2};}
            else if(handle==7){const auto a=mul(basis[0],span*.09),b=mul(basis[1],span*.09);
                parts={{sub(pivot,a),add(pivot,a)},{sub(pivot,b),add(pivot,b)}};
                color={0.95,0.95,0.95};}
            else {const int normal_axis=int(handle)-8,first=(normal_axis+1)%3,
                           second=(normal_axis+2)%3;
                constexpr int steps=48;const double radius=span*.79;
                for(int j=0;j<steps;++j){const double a=2*3.141592653589793*j/steps,
                    b=2*3.141592653589793*(j+1)/steps;
                    const auto p=add(pivot,add(mul(basis[first],radius*std::cos(a)),
                        mul(basis[second],radius*std::sin(a))));
                    const auto q=add(pivot,add(mul(basis[first],radius*std::cos(b)),
                        mul(basis[second],radius*std::sin(b))));parts.push_back({p,q});}
                color=colors[normal_axis];}
            if(gizmo->active==handle||gizmo->hover==handle)color={1.0,0.91,0.28};
            line(std::move(parts),color,gizmo->active==handle?5.0:3.0,gizmo,handle);
        }
    }
}
static void renderer_add_planar_gizmos(gx3de_render_viewport& rv) {
    const auto* view=rv.viewport->view;
    const auto forward=sub(view->camera.target,view->camera.position);
    if(length(forward)<1e-12)return;
    auto right=cross(forward,view->camera.up);
    if(length(right)<1e-12)return;
    right=mul(right,1.0/length(right));
    auto up=cross(right,forward);up=mul(up,1.0/length(up));
    auto draw=[&](const std::vector<gx3de_segment3>& parts,gx3de_rgb color,double width){
        gx3de_curve_style style{sizeof(style),1,color,width,1.0,{}};
        renderer_add_world_lines(rv,parts,style);
    };
    for(auto* object:view->scene->objects)if(object->visible&&object->opacity>0)
    for(auto* assignment:object->planar_textures)if(assignment->gizmo_visible){
        gx3de_vec3 points[9]{};bool okay=true;
        for(uint32_t h=1;h<=8;++h)
            if(gx3de_planar_texture_gizmo_handle_world(assignment,h,&points[h])!=GX3DE_OK)
                okay=false;
        if(!okay)continue;
        draw({{points[2],points[3]},{points[3],points[4]},
              {points[4],points[5]},{points[5],points[2]}},{0.08,0.95,0.98},3);
        const auto top=mul(add(points[4],points[5]),.5);
        draw({{top,points[8]}},{.91,.44,1.0},2);
        for(uint32_t h=1;h<=8;++h){
            const double span=renderer_pixel_world(rv.viewport,points[h],h==1?9.0:7.0);
            if(!(span>0))continue;
            const auto r=mul(right,span*.5),u=mul(up,span*.5);
            if(h==1)draw({{sub(points[h],r),add(points[h],r)},
                          {sub(points[h],u),add(points[h],u)}},{1.0,.90,.12},3);
            else if(h==8)draw({{add(points[h],r),add(points[h],u)},
                               {add(points[h],u),sub(points[h],r)},
                               {sub(points[h],r),sub(points[h],u)},
                               {sub(points[h],u),add(points[h],r)}},{.91,.44,1.0},3);
            else {const auto a=add(add(points[h],r),u),b=add(sub(points[h],r),u),
                            c=sub(sub(points[h],r),u),d=sub(add(points[h],r),u);
                draw({{a,b},{b,c},{c,d},{d,a}},h<=5?gx3de_rgb{1,1,1}:
                    gx3de_rgb{1.0,.52,.08},2.5);}
        }
    }
    for(auto* object:view->scene->objects)if(object->visible&&object->opacity>0)
    for(auto* assignment:object->curved_textures)if(assignment->gizmo_visible){
        std::vector<gx3de_segment3> footprint;
        footprint.reserve(assignment->boundary.size());
        const auto pose=world(object);
        for(const auto& segment:assignment->boundary)
            footprint.push_back({apply(pose,segment.a),apply(pose,segment.b)});
        if(!footprint.empty())draw(footprint,{0.08,0.95,0.98},2.0);
        for(uint32_t h=1;h<=8;++h){
            gx3de_vec3 p{};
            if(gx3de_curved_texture_gizmo_handle_world(assignment,h,&p)!=GX3DE_OK)continue;
            const double span=renderer_pixel_world(rv.viewport,p,h==1?9.0:7.0);
            if(!(span>0))continue;
            const auto r=mul(right,span*.5),u=mul(up,span*.5);
            draw({{sub(p,r),add(p,r)},{sub(p,u),add(p,u)}},
                 h==1?gx3de_rgb{1.0,.90,.12}:gx3de_rgb{1,1,1},2.5);
        }
    }
}
static void renderer_add_marker_geometry(gx3de_render_viewport& rv,
    gx3de_anchor* anchor,const gx3de_marker_style& style,
    std::vector<gx3de_segment3>* batch=nullptr) {
    if(!anchor||!style.visible)return;
    if(anchor->object&&(!anchor->object->visible||anchor->object->opacity<=0))return;
    gx3de_vec3 at{};if(gx3de_anchor_position(anchor,&at)!=GX3DE_OK||
        !renderer_point_inside(rv.viewport->view,at))return;
    const double span=renderer_pixel_world(rv.viewport,at,style.size_pixels);
    if(style.kind==GX3DE_MARKER_CROSS){gx3de_curve_style line{
        sizeof(gx3de_curve_style),1,style.color,style.line_width,1.0,{}};
        const gx3de_segment3 segments[]={{{at.x-span/2,at.y,at.z},{at.x+span/2,at.y,at.z}},
            {{at.x,at.y-span/2,at.z},{at.x,at.y+span/2,at.z}},
            {{at.x,at.y,at.z-span/2},{at.x,at.y,at.z+span/2}}};
        if(batch)batch->insert(batch->end(),std::begin(segments),std::end(segments));
        else renderer_add_world_lines(rv,{std::begin(segments),std::end(segments)},line);
    }else {vtkNew<vtkSphereSource> sphere;sphere->SetCenter(at.x,at.y,at.z);
        sphere->SetRadius(span*(style.highlighted?0.65:0.5));
        sphere->SetThetaResolution(12);sphere->SetPhiResolution(8);
        vtkNew<vtkPolyDataMapper> mapper;mapper->SetInputConnection(sphere->GetOutputPort());
        renderer_apply_clips(mapper,rv.viewport->view);
        vtkNew<vtkActor> actor;actor->SetMapper(mapper);actor->GetProperty()->LightingOff();
        actor->GetProperty()->SetColor(style.color.r,style.color.g,style.color.b);
        rv.renderer->AddActor(actor);rv.overlay_actors.push_back(actor);}
    gx3de_vec3 tangent{};bool indicator=false;
    if(style.kind==GX3DE_MARKER_NORMAL)
        indicator=gx3de_anchor_normal(anchor,&tangent)==GX3DE_OK;
    else if(style.kind==GX3DE_MARKER_TANGENT)
        indicator=gx3de_anchor_tangent(anchor,&tangent)==GX3DE_OK;
    if(indicator){const double n=length(tangent);
        if(std::isfinite(n)&&n>1e-12){gx3de_curve_style line{
            sizeof(gx3de_curve_style),1,style.color,style.line_width,1.0,{}};
            renderer_add_world_lines(rv,{{at,add(at,mul(tangent,span*3.0/n))}},line);}}
    if(style.highlighted&&anchor->object&&anchor->object->mesh){
        const auto& m=*anchor->object->mesh;std::vector<gx3de_segment3> edges;
        const auto pose=world(anchor->object);
        if(anchor->kind==GX3DE_ANCHOR_EDGE&&anchor->vertex<m.vertices.size()&&
           anchor->vertex_b<m.vertices.size())edges.push_back({
            apply(pose,m.vertices[anchor->vertex]),apply(pose,m.vertices[anchor->vertex_b])});
        else if(anchor->kind==GX3DE_ANCHOR_FACE&&anchor->triangle<m.triangles.size()/3){
            const size_t base=size_t(anchor->triangle)*3;
            for(size_t i=0;i<3;++i)edges.push_back({
                apply(pose,m.vertices[m.triangles[base+i]]),
                apply(pose,m.vertices[m.triangles[base+(i+1)%3]])});}
        if(!edges.empty()){gx3de_curve_style line{sizeof(gx3de_curve_style),1,
            style.color,std::max(style.line_width,3.0),1.0,{}};
            renderer_add_world_lines(rv,edges,line);}}
}

static gx3de_result renderer_add_overlays(gx3de_render_viewport& rv) {
    auto* scene=rv.viewport->view->scene;
    const auto& limits=scene->engine->overlays;
    if(limits.gizmos&&rv.viewport->view->gizmos.size()>limits.gizmos)return GX3DE_RANGE;
    uint64_t segments=0,markers=0,measurements=0;
    auto reserve_segments=[&](size_t added){
        if(added>UINT64_MAX-segments||(limits.segments&&added>limits.segments-segments))
            return false;
        segments+=added;
        return true;
    };
    if(auto* plane=rv.viewport->view->working_plane){
        double extent=renderer_pixel_world(rv.viewport,plane->origin,110.0);
        gx3de_bounds bounds{};bool have_bounds=false;
        for(auto* object:scene->objects)if(object->visible){gx3de_bounds b{};
            if(gx3de_object_bounds(object,1,&b)!=GX3DE_OK)continue;
            if(!have_bounds){bounds=b;have_bounds=true;}
            else {bounds.min={std::min(bounds.min.x,b.min.x),std::min(bounds.min.y,b.min.y),
                std::min(bounds.min.z,b.min.z)};
                bounds.max={std::max(bounds.max.x,b.max.x),std::max(bounds.max.y,b.max.y),
                std::max(bounds.max.z,b.max.z)};}}
        if(have_bounds)extent=std::max(extent,0.6*length(sub(bounds.max,bounds.min)));
        if(!std::isfinite(extent)||extent<=0)return GX3DE_RANGE;
        extent=std::min(extent,1000000.0);
        std::vector<gx3de_segment3> grid,outline;
        auto position=[&](double u,double v){return add(plane->origin,
            add(mul(plane->u,u*extent),mul(plane->v,v*extent)));};
        for(int i=-5;i<=5;++i){const double t=i/5.0;
            grid.push_back({position(t,-1),position(t,1)});
            grid.push_back({position(-1,t),position(1,t)});}
        outline={{position(-1,-1),position(1,-1)},
                 {position(1,-1),position(1,1)},
                 {position(1,1),position(-1,1)},
                 {position(-1,1),position(-1,-1)}};
        gx3de_curve_style grid_style{sizeof(grid_style),1,{0.34,0.45,0.53},1.0,0.56,{}};
        gx3de_curve_style outline_style{sizeof(outline_style),1,{0.53,0.68,0.75},2.0,0.85,{}};
        renderer_add_world_lines(rv,grid,grid_style);
        renderer_add_world_lines(rv,outline,outline_style);
    }
    for(auto* section:scene->sections)if(section->style.visible){
        if(!reserve_segments(section->segments.size()))return GX3DE_RANGE;
        renderer_add_world_lines(rv,section->segments,section->style);}
    for(auto* profile:scene->profiles)if(profile->style.visible){
        std::vector<gx3de_segment3> lines;
        size_t expected=0;
        for(const auto& contour:profile->contours){
            const auto count=contour.points.size();
            const auto added=count>1?count-1+(contour.closed&&count>2):0;
            if(added>lines.max_size()-expected||!reserve_segments(added))return GX3DE_RANGE;
            expected+=added;
        }
        lines.reserve(expected);
        for(const auto& contour:profile->contours){
            for(size_t i=1;i<contour.points.size();++i)
                lines.push_back({contour.points[i-1],contour.points[i]});
            if(contour.closed&&contour.points.size()>2)
                lines.push_back({contour.points.back(),contour.points.front()});}
        renderer_add_world_lines(rv,lines,profile->style);}
    std::vector<gx3de_segment3> crosses;
    const gx3de_marker_style* previous_cross=nullptr;
    auto flush_crosses=[&]{
        if(!crosses.empty()){
            const gx3de_curve_style line{sizeof(line),1,previous_cross->color,
                previous_cross->line_width,1.0,{}};
            renderer_add_world_lines(rv,crosses,line);
            crosses.clear();
        }
        previous_cross=nullptr;
    };
    for(auto* marker:scene->markers){
        if((marker->view&&marker->view!=rv.viewport->view)||!marker->style.visible)continue;
        if(limits.markers&&++markers>limits.markers)return GX3DE_RANGE;
        const auto& style=marker->style;
        if(style.kind!=GX3DE_MARKER_CROSS||style.highlighted){
            flush_crosses();
            renderer_add_marker_geometry(rv,marker->anchor,style);
            continue;
        }
        if(previous_cross&&(style.line_width!=previous_cross->line_width||
            style.color.r!=previous_cross->color.r||style.color.g!=previous_cross->color.g||
            style.color.b!=previous_cross->color.b))flush_crosses();
        previous_cross=&style;
        // Only consecutive opaque markers with identical line appearance
        // share a draw, preserving original order around other overlays.
        renderer_add_marker_geometry(rv,marker->anchor,style,&crosses);
    }
    flush_crosses();
    if(rv.viewport->view->selection){gx3de_marker_style selected{
        sizeof(gx3de_marker_style),1,GX3DE_MARKER_POINT,1,{1.0,0.92,0.12},12.0,3.0,{}};
        renderer_add_marker_geometry(rv,rv.viewport->view->selection,selected);}
    for(auto* measurement:scene->measurements)if(measurement->style.visible){
        if(limits.measurements&&++measurements>limits.measurements)return GX3DE_RANGE;
        gx3de_anchor* anchors[]={measurement->a,measurement->b,measurement->c,measurement->d};
        std::vector<gx3de_vec3> points;
        gx3de_marker_style marker{sizeof(gx3de_marker_style),1,GX3DE_MARKER_POINT,0,
            measurement->style.color,measurement->style.marker_size_pixels,
            measurement->style.line_width,{}};
        for(auto* anchor:anchors)if(anchor){gx3de_vec3 point{};
            if(gx3de_anchor_position(anchor,&point)==GX3DE_OK){points.push_back(point);
                renderer_add_marker_geometry(rv,anchor,marker);}}
        if(points.size()>1){std::vector<gx3de_segment3> lines;
            if(measurement->kind==GX3DE_ANGLE_THREE_POINTS&&points.size()>=3){
                lines.push_back({points[0],points[1]});lines.push_back({points[1],points[2]});}
            else lines.push_back({points[0],points[1]});
            gx3de_curve_style line{sizeof(gx3de_curve_style),1,measurement->style.color,
                measurement->style.line_width,1.0,{}};
            renderer_add_world_lines(rv,lines,line);}
        if(measurement->style.show_value&&!points.empty()){
            gx3de_measure_value value{};value.struct_size=sizeof(value);
            if(gx3de_measure_evaluate(measurement,&value)==GX3DE_OK){
                char label[48];std::snprintf(label,sizeof(label),"%.5g",value.value);
                vtkNew<vtkVectorText> text;text->SetText(label);
                vtkNew<vtkPolyDataMapper> mapper;mapper->SetInputConnection(text->GetOutputPort());
                const auto at=points.size()>1?mul(add(points[0],points[1]),0.5):points[0];
                vtkNew<vtkFollower> actor;actor->SetMapper(mapper);actor->SetCamera(rv.renderer->GetActiveCamera());
                actor->SetPosition(at.x,at.y,at.z);
                const double scale=renderer_pixel_world(rv.viewport,at,14.0);
                actor->SetScale(scale,scale,scale);actor->GetProperty()->LightingOff();
                actor->GetProperty()->SetColor(measurement->style.color.r,
                    measurement->style.color.g,measurement->style.color.b);
                rv.renderer->AddActor(actor);rv.overlay_actors.push_back(actor);}}
    }
    renderer_add_gizmos(rv);
    renderer_add_planar_gizmos(rv);
    return GX3DE_OK;
}

static void renderer_key_add(std::string& key,const void* bytes,size_t count) {
    key.append(static_cast<const char*>(bytes),count);
}
static void renderer_checkerboard(gx3de_render_viewport& rv) {
    const auto& b=rv.viewport->view->checkerboard;
    if(!b.enabled){rv.renderer->TexturedBackgroundOff();return;}
    const int width=int(rv.viewport->width),height=int(rv.viewport->height);
    vtkNew<vtkImageData> image;image->SetDimensions(width,height,1);
    image->AllocateScalars(VTK_UNSIGNED_CHAR,3);
    for(int y=0;y<height;++y)for(int x=0;x<width;++x){
        auto* pixel=static_cast<unsigned char*>(image->GetScalarPointer(x,y,0));
        const auto& color=((x/b.checker_pixels+y/b.checker_pixels)&1)?b.first:b.second;
        pixel[0]=static_cast<unsigned char>(std::lround(255*color.r));
        pixel[1]=static_cast<unsigned char>(std::lround(255*color.g));
        pixel[2]=static_cast<unsigned char>(std::lround(255*color.b));
    }
    vtkNew<vtkTexture> texture;texture->SetInputData(image);texture->InterpolateOff();
    texture->RepeatOff();rv.renderer->SetBackgroundTexture(texture);
    rv.renderer->TexturedBackgroundOn();rv.renderer->GradientBackgroundOff();
}
static void renderer_navcube(gx3de_target* target,gx3de_render_viewport& rv) {
    const auto& s=rv.viewport->view->navcube;
    const double size=std::min({double(s.size_pixels),
        double(rv.viewport->width)-2*s.margin_pixels,
        double(rv.viewport->height)-2*s.margin_pixels});
    if(!s.visible||size<=0){if(rv.navcube_renderer)target->window->RemoveRenderer(rv.navcube_renderer);
        rv.navcube_renderer=nullptr;rv.navcube_actors.clear();return;}
    if(!rv.navcube_renderer){
        rv.navcube_renderer=vtkSmartPointer<vtkRenderer>::New();
        rv.navcube_renderer->SetLayer(1);
        rv.navcube_renderer->SetPreserveColorBuffer(true);
        rv.navcube_renderer->SetInteractive(false);
        rv.navcube_renderer->AutomaticLightCreationOff();
        for(int sx=-1;sx<=1;++sx)for(int sy=-1;sy<=1;++sy)
            for(int sz=-1;sz<=1;++sz){
                if(!sx&&!sy&&!sz)continue;
                vtkNew<vtkCubeSource> box;
                box->SetCenter(sx*.79,sy*.79,sz*.79);
                box->SetXLength(sx?.40:1.16);
                box->SetYLength(sy?.40:1.16);
                box->SetZLength(sz?.40:1.16);
                vtkNew<vtkPolyDataMapper> mapper;mapper->SetInputConnection(box->GetOutputPort());
                vtkNew<vtkActor> actor;actor->SetMapper(mapper);
                actor->GetProperty()->SetAmbient(1);actor->GetProperty()->SetDiffuse(0);
                actor->GetProperty()->EdgeVisibilityOn();
                actor->GetProperty()->SetEdgeColor(.10,.12,.16);
                actor->GetProperty()->SetLineWidth(1.0);
                rv.navcube_renderer->AddActor(actor);rv.navcube_actors.push_back(actor);
            }
        target->window->AddRenderer(rv.navcube_renderer);
    }
    const double left=(s.corner&1u)?rv.viewport->width-s.margin_pixels-size:s.margin_pixels;
    const double top=(s.corner&2u)?rv.viewport->height-s.margin_pixels-size:s.margin_pixels;
    const double W=target->width,H=target->height;
    rv.navcube_renderer->SetViewport((rv.viewport->x+left)/W,
        1.0-(rv.viewport->y+top+size)/H,(rv.viewport->x+left+size)/W,
        1.0-(rv.viewport->y+top)/H);
    auto* camera=rv.navcube_renderer->GetActiveCamera();
    const auto& c=rv.viewport->view->camera;
    auto direction=sub(c.position,c.target);direction=mul(direction,1.0/length(direction));
    camera->SetPosition(direction.x*5,direction.y*5,direction.z*5);
    camera->SetFocalPoint(0,0,0);camera->SetViewUp(c.up.x,c.up.y,c.up.z);
    camera->SetViewAngle(35);camera->SetClippingRange(.1,20);
    camera->SetParallelProjection(false);
    const uint32_t synced=navcube_synced(rv.viewport->view);
    size_t actor_index=0;
    for(int sx=-1;sx<=1;++sx)for(int sy=-1;sy<=1;++sy)
        for(int sz=-1;sz<=1;++sz){
            if(!sx&&!sy&&!sz)continue;
            const uint32_t region=uint32_t(1+9*(sx+1)+3*(sy+1)+(sz+1));
            auto* property=rv.navcube_actors[actor_index++]->GetProperty();
            if(region==s.hover_region)property->SetColor(1,.63,.20);
            else if(region==s.active_region||region==synced)
                property->SetColor(.98,.82,.38);
            else if(sz)property->SetColor(.42,.66,.92);
            else if(sx)property->SetColor(.89,.45,.46);
            else property->SetColor(.49,.79,.58);
        }
}
static void renderer_orientation_indicator(gx3de_target* target,gx3de_render_viewport& rv) {
    const auto& s=rv.viewport->view->orientation;
    const double size=std::min({double(s.size_pixels),double(rv.viewport->width)-2*s.margin_pixels,
        double(rv.viewport->height)-2*s.margin_pixels});
    if(!s.visible||size<=0){if(rv.orientation_renderer)target->window->RemoveRenderer(rv.orientation_renderer);
        rv.orientation_renderer=nullptr;return;}
    if(!rv.orientation_renderer){
        rv.orientation_renderer=vtkSmartPointer<vtkRenderer>::New();
        auto* renderer=rv.orientation_renderer.GetPointer();
        renderer->SetLayer(1);renderer->SetPreserveColorBuffer(true);renderer->InteractiveOff();
        vtkNew<vtkAxesActor> axes;axes->SetTotalLength(1,1,1);
        axes->SetShaftTypeToCylinder();axes->SetCylinderRadius(.025);
        for(auto* label:{axes->GetXAxisCaptionActor2D(),axes->GetYAxisCaptionActor2D(),axes->GetZAxisCaptionActor2D()}) {
            label->GetCaptionTextProperty()->SetColor(.12,.15,.2);
            label->GetCaptionTextProperty()->ShadowOff();
        }
        renderer->AddActor(axes);target->window->AddRenderer(renderer);
    }
    const double left=(s.corner&1u)?rv.viewport->width-s.margin_pixels-size:s.margin_pixels;
    const double top=(s.corner&2u)?rv.viewport->height-s.margin_pixels-size:s.margin_pixels;
    rv.orientation_renderer->SetViewport((rv.viewport->x+left)/target->width,
        1.-(rv.viewport->y+top+size)/target->height,(rv.viewport->x+left+size)/target->width,
        1.-(rv.viewport->y+top)/target->height);
    // Center the presentation axes in their own viewport, independent of the
    // scientific origin, pan, zoom, units and model bounds. Follow camera roll.
    const auto& c=rv.viewport->view->camera;
    auto direction=sub(c.position,c.target);direction=mul(direction,1./length(direction));
    auto* camera=rv.orientation_renderer->GetActiveCamera();
    camera->SetFocalPoint(.5,.5,.5);
    camera->SetPosition(.5+5*direction.x,.5+5*direction.y,.5+5*direction.z);
    camera->SetViewUp(c.up.x,c.up.y,c.up.z);camera->ParallelProjectionOn();
    camera->SetParallelScale(1.15);camera->SetClippingRange(.1,20);
}
static bool renderer_can_update_rigid_poses(const gx3de_scene* scene) {
    // Repeated and scientific props can bake world-space information into
    // geometry or beam intersections. Keep their original rebuild path.
    return scene->repeats.empty() && scene->scientific_lights.empty() &&
           std::none_of(scene->objects.begin(),scene->objects.end(),
                        [](const auto* object){return bool(object->scientific);});
}

static void renderer_update_actor_pose(vtkActor* actor,const gx3de_mat4& pose) {
    auto* matrix=actor->GetUserMatrix();
    if(!matrix){
        actor->SetUserMatrix(renderer_matrix(pose));
        return;
    }
    // VTK matrices are row major. Updating the existing matrix invalidates
    // actor bounds and uniforms while keeping the mapper and GPU data live.
    double values[16];
    for(int row=0;row<4;++row)
        for(int column=0;column<4;++column)
            values[row*4+column]=pose.m[column*4+row];
    if(!std::equal(std::begin(values),std::end(values),matrix->GetData()))
        matrix->DeepCopy(values);
}

static void renderer_sync_pick_pose(gx3de_render_prop& prop) {
    if(!prop.pick_pose_dirty)return;
    renderer_update_actor_pose(prop.actor,prop.pose);
    prop.pick_pose_dirty=false;
}

static bool renderer_own_pose(const gx3de_render_prop& prop) {
    return prop.object&&(prop.geometry_kind==GX3DE_PICK_MESH||prop.geometry_kind==GX3DE_PICK_BREP_DISPLAY);
}

static void renderer_index_viewport_poses(gx3de_render_viewport& viewport){
    if(!viewport.may_update_rigid_poses)return;
    auto* scene=viewport.viewport->view->scene;
    // Once the journal is longer than a full scene traversal, a lagging
    // viewport can catch up faster by reading current poses directly.
    if(scene->pose_changes.size()!=scene->objects.size()){
        scene->pose_changes.assign(scene->objects.size(),0);
        scene->pose_history_start=scene->pose_revision;
    }
    viewport.pose_dependents.reserve(viewport.props.size());
    for(size_t i=0;i<viewport.props.size();++i){
        const auto& prop=viewport.props[i];
        if(renderer_own_pose(prop))for(auto* node=prop.object;node;node=node->parent)
            viewport.pose_dependents.emplace(reinterpret_cast<uintptr_t>(node),i);
    }
}

static bool renderer_update_rigid_poses(gx3de_render_viewport& viewport) {
    const auto* scene=viewport.viewport->view->scene;
    const auto revision=scene->pose_revision, previous=viewport.scene_pose_revision;
    if(previous==revision)return false;
    const auto elapsed=revision-previous;
    bool instances_dirty=false;
    viewport.scene_pose_revision=revision;
    auto update=[&](gx3de_render_prop& prop){
        if(!renderer_own_pose(prop)||prop.applied_scene_pose_revision==revision)return;
        prop.applied_scene_pose_revision=revision;
        const auto& object=*prop.object;
        // A parent motion can affect a child whose local pose is unchanged.
        if(!object.parent&&prop.object_pose_revision==object.pose_revision)return;
        prop.object_pose_revision=object.pose_revision;
        const gx3de_mat4 grouped=object.parent?world(&object):gx3de_mat4{};
        const auto& pose=object.parent?grouped:object.transform;
        if(std::equal(std::begin(pose.m),std::end(pose.m),prop.pose.m))return;
        prop.pose=pose;
        if(prop.instanced){
            prop.instance_pose_dirty=true;
            prop.pick_pose_dirty=true;
            viewport.instance_batches[prop.instance_batch].pose_changed=true;
            instances_dirty=true;
        }else{
            renderer_update_actor_pose(prop.actor,pose);
            viewport.mobile_shadow_casters.insert(prop.actor);
        }
    };
    if(previous>=scene->pose_history_start&&elapsed<=scene->pose_changes.size()){
        for(uint64_t offset=0;offset<elapsed;++offset){
            const auto group=scene->pose_changes[(previous+1+offset)%scene->pose_changes.size()];
            const auto [first,last]=viewport.pose_dependents.equal_range(group);
            for(auto entry=first;entry!=last;++entry)update(viewport.props[entry->second]);
        }
    }else for(auto& prop:viewport.props)update(prop);
    for(const auto& [actor,object]:viewport.texture_actors)
        renderer_update_actor_pose(actor,world(object));
    return instances_dirty;
}

static bool renderer_viewport_rigid_objects(gx3de_viewport* viewport) {
    const auto* scene=viewport->view->scene;
    if(!scene->repeats.empty()||!scene->scientific_lights.empty())return false;
    if(viewport->object_revision!=scene->object_revision){
        viewport->detailed_object_keys.clear();
        viewport->scientific_objects=false;
        for(auto* object:scene->objects){
            viewport->scientific_objects|=bool(object->scientific);
            bool regular=object->mesh&&object->planar_textures.empty()&&object->curved_textures.empty();
#ifdef GX3DE_WITH_OCCT
            regular=regular&&!object->brep;
#endif
            if(!regular)viewport->detailed_object_keys.push_back(object);
        }
        viewport->object_revision=scene->object_revision;
    }
    return !viewport->scientific_objects;
}

static const std::string& renderer_static_state_key(gx3de_target* target) {
    auto& key=target->render_key_scratch;
    key.clear();
#define GX3DE_RENDER_KEY(value) renderer_key_add(key,&(value),sizeof(value))
    GX3DE_RENDER_KEY(target->width);GX3DE_RENDER_KEY(target->height);
    GX3DE_RENDER_KEY(target->quality);GX3DE_RENDER_KEY(target->native_kind);
    const auto& graphics=target->engine->graphics;
    const uint32_t display_level=target->interaction_active&&graphics.interaction_lod_enabled?
        graphics.interaction_lod:graphics.normal_lod;
    GX3DE_RENDER_KEY(display_level);GX3DE_RENDER_KEY(graphics.shadow_policy);
    GX3DE_RENDER_KEY(target->engine->scientific_display);
    GX3DE_RENDER_KEY(target->engine->brep_display_triangles);
    GX3DE_RENDER_KEY(target->engine->brep_display_bytes);
    GX3DE_RENDER_KEY(target->engine->glyph_batch_instances);
    GX3DE_RENDER_KEY(target->engine->shadow_map_side);
    GX3DE_RENDER_KEY(target->engine->maximum_peels);
    for(auto* vp:target->viewports){
        GX3DE_RENDER_KEY(vp);GX3DE_RENDER_KEY(vp->x);GX3DE_RENDER_KEY(vp->y);
        GX3DE_RENDER_KEY(vp->width);GX3DE_RENDER_KEY(vp->height);
        const auto* v=vp->view;GX3DE_RENDER_KEY(v);
        GX3DE_RENDER_KEY(v->background);GX3DE_RENDER_KEY(v->checkerboard);
        GX3DE_RENDER_KEY(v->lighting);
        GX3DE_RENDER_KEY(v->positional_lights);
        GX3DE_RENDER_KEY(v->shadow_light_mask);
        GX3DE_RENDER_KEY(v->clip_box);GX3DE_RENDER_KEY(v->clips);
        GX3DE_RENDER_KEY(v->axes);GX3DE_RENDER_KEY(v->orientation);GX3DE_RENDER_KEY(v->selection);
        GX3DE_RENDER_KEY(v->working_plane);GX3DE_RENDER_KEY(v->interaction);
        const auto* s=v->scene;GX3DE_RENDER_KEY(s);GX3DE_RENDER_KEY(s->shadows_enabled);
        GX3DE_RENDER_KEY(s->object_revision);
        const bool update_rigid_poses=renderer_viewport_rigid_objects(vp);
        GX3DE_RENDER_KEY(update_rigid_poses);
        for(const auto* light:s->scientific_lights){GX3DE_RENDER_KEY(light);
            GX3DE_RENDER_KEY(light->spec);}
        for(const auto* cloud:s->particle_clouds){GX3DE_RENDER_KEY(cloud);
            GX3DE_RENDER_KEY(cloud->revision);GX3DE_RENDER_KEY(cloud->style);
            GX3DE_RENDER_KEY(cloud->transform);GX3DE_RENDER_KEY(cloud->visible);}
        const auto& detailed=update_rigid_poses?vp->detailed_object_keys:s->objects;
        for(const auto* o:detailed){
            GX3DE_RENDER_KEY(o);GX3DE_RENDER_KEY(o->mesh);GX3DE_RENDER_KEY(o->scientific);
#ifdef GX3DE_WITH_OCCT
            GX3DE_RENDER_KEY(o->brep);
#endif
            GX3DE_RENDER_KEY(o->parent);
            if(!update_rigid_poses)GX3DE_RENDER_KEY(o->transform);
            GX3DE_RENDER_KEY(o->visible);GX3DE_RENDER_KEY(o->opacity);
            GX3DE_RENDER_KEY(o->scientific_transmittance);
            GX3DE_RENDER_KEY(o->casts_shadows);GX3DE_RENDER_KEY(o->receives_shadows);
            GX3DE_RENDER_KEY(o->style);
            if(o->scientific){
                GX3DE_RENDER_KEY(o->field_roles);GX3DE_RENDER_KEY(o->presentation);
                GX3DE_RENDER_KEY(o->opacity_array);GX3DE_RENDER_KEY(o->color_array);
                GX3DE_RENDER_KEY(o->volume_style);
            }
            GX3DE_RENDER_KEY(o->projection_source);GX3DE_RENDER_KEY(o->projection_plane);
            for(const auto* texture:o->planar_textures){
                GX3DE_RENDER_KEY(texture);
                GX3DE_RENDER_KEY(texture->spec);
                const auto* image=texture->image.get();GX3DE_RENDER_KEY(image);
            }
            for(const auto* texture:o->curved_textures){
                GX3DE_RENDER_KEY(texture);GX3DE_RENDER_KEY(texture->spec);
                const auto* image=texture->image.get();GX3DE_RENDER_KEY(image);
                GX3DE_RENDER_KEY(texture->gizmo_visible);
            }
            if(o->scientific){const auto mtime=o->scientific->dataset->GetMTime();
                GX3DE_RENDER_KEY(mtime);}
        }
        for(const auto* r:s->repeats){GX3DE_RENDER_KEY(r);GX3DE_RENDER_KEY(r->source);
            GX3DE_RENDER_KEY(r->source_world);GX3DE_RENDER_KEY(r->visible);
            GX3DE_RENDER_KEY(r->opacity);GX3DE_RENDER_KEY(r->presentation_enabled);}
        for(const auto* marker:s->markers){GX3DE_RENDER_KEY(marker);
            GX3DE_RENDER_KEY(marker->view);GX3DE_RENDER_KEY(marker->anchor);
            GX3DE_RENDER_KEY(marker->style);}
        for(const auto* section:s->sections){GX3DE_RENDER_KEY(section);
            GX3DE_RENDER_KEY(section->style);}
        for(const auto* profile:s->profiles){GX3DE_RENDER_KEY(profile);
            GX3DE_RENDER_KEY(profile->style);}
        for(const auto* measurement:s->measurements){GX3DE_RENDER_KEY(measurement);
            GX3DE_RENDER_KEY(measurement->style);}
        for(const auto* gizmo:v->gizmos){GX3DE_RENDER_KEY(gizmo);
            GX3DE_RENDER_KEY(gizmo->spec);GX3DE_RENDER_KEY(gizmo->hover);
            GX3DE_RENDER_KEY(gizmo->active);}
    }
#undef GX3DE_RENDER_KEY
    return key;
}
static std::string renderer_scientific_layout_error(gx3de_target* target);
static bool renderer_scientific_transparent(const gx3de_view* view) {
    return view->figure.enabled&&scientific_style(view,"transparent_background",0)!=0;
}
static gx3de_result renderer_readback(gx3de_target* target,vtkRenderer* matte) {
    if(!target->window)return GX3DE_NOT_FOUND;
#ifdef __linux__
    renderer_leave_device_context(target->window);
#endif
    const auto width=static_cast<int>(target->width),height=static_cast<int>(target->height);
    const auto* size=target->window->GetSize();
    if(size[0]!=width||size[1]!=height)return GX3DE_DEGENERATE;
    if(!target->readback_pixels)target->readback_pixels=vtkSmartPointer<vtkUnsignedCharArray>::New();
    const auto wanted=static_cast<vtkIdType>(width)*height*4;
    // Read the resolved back buffer directly and reuse its storage. The image
    // filter would construct a pipeline and copy these pixels into a dataset.
    const auto pixels=[&]()->const uint8_t* {
        auto* raw=target->readback_pixels.GetPointer();
        if(!target->window->GetRGBACharPixelData(0,0,width-1,height-1,0,raw)||
           raw->GetNumberOfValues()!=wanted)return nullptr;
        return raw->GetPointer(0);
    };
    const auto* source=pixels();
    if(!source)return GX3DE_DEGENERATE;
    target->rgba.resize(size_t(target->width)*target->height*4);
    const size_t stride=static_cast<size_t>(target->width)*4;
    for(uint32_t y=0;y<target->height;++y)
        std::memcpy(target->rgba.data()+size_t(y)*stride,
            source+size_t(target->height-1-y)*stride,stride);
    if(matte){
        // VTK's framebuffer alpha depends on the prop's blend stage. Read
        // native RGB over black and white to recover source-over coverage
        // for all props, including white geometry and translucent fragments.
        matte->SetBackground(1,1,1);
        target->window->Render();
        source=pixels();
        matte->SetBackground(0,0,0);
        if(!source){
            target->rgba.clear();
            target->diagnostic="Native scientific white matte readback failed";
            return GX3DE_DEGENERATE;
        }
        for(uint32_t y=0;y<target->height;++y){
            auto* black=target->rgba.data()+size_t(y)*stride;
            const auto* white=source+size_t(target->height-1-y)*stride;
            for(uint32_t x=0;x<target->width;++x,black+=4,white+=4){
                const int r=int(white[0])-black[0],g=int(white[1])-black[1],
                    b=int(white[2])-black[2];
                const int low=std::min({r,g,b}),high=std::max({r,g,b});
                if(low<-1||high-low>2){
                    target->rgba.clear();
                    target->diagnostic="Native scientific matte frames cannot yield consistent transparency";
                    return GX3DE_UNSUPPORTED;
                }
                const unsigned alpha=255-std::clamp(r+g+b-low-high,0,255);
                black[3]=alpha;
                for(unsigned c=0;c<3;++c)
                    black[c]=alpha?std::min(255u,(black[c]*255u+alpha/2)/alpha):0;
            }
        }
    }
    return GX3DE_OK;
}

static gx3de_result renderer_materialize_frame(gx3de_target* target) {
    if(!target->readback_pending)return target->rgba.empty()?GX3DE_NOT_FOUND:GX3DE_OK;
    if(target->render_owner!=std::this_thread::get_id())return GX3DE_WRONG_OWNER;
    try {
        const auto result=renderer_readback(target,nullptr);
        if(result==GX3DE_OK)target->readback_pending=false;
        return result;
    } catch(const std::bad_alloc&) {
        target->rgba.clear();
        return GX3DE_OUT_OF_MEMORY;
    } catch(const std::exception&) {
        target->rgba.clear();
        return GX3DE_DEGENERATE;
    }
}

static gx3de_result renderer_capture(gx3de_target* target) {
    const auto transparent=std::find_if(target->rendered.begin(),target->rendered.end(),
        [](const auto& rv){return renderer_scientific_transparent(rv.viewport->view);});
    vtkRenderer* matte=nullptr;
    if(transparent!=target->rendered.end()){
        const auto* vp=transparent->viewport;
        if(target->rendered.size()!=1||vp->x||vp->y||vp->width!=target->width||
           vp->height!=target->height||!transparent->figure_renderer){
            target->rgba.clear();
            target->diagnostic="Transparent scientific capture requires one full-canvas figure";
            return GX3DE_UNSUPPORTED;
        }
        matte=transparent->figure_renderer.GetPointer();
    }
    // VTK depth peeling and a multisampled FBO cannot be combined. Resolve
    // the peeled composite with FXAA when the caller requested antialiasing.
    bool peeling=false;
    if(target->quality.transparency_mode==GX3DE_TRANSPARENCY_DEPTH_PEEL)
        for(auto& rv:target->rendered){auto* props=rv.renderer->GetViewProps();props->InitTraversal();while(auto* prop=props->GetNextProp())if(prop->HasTranslucentPolygonalGeometry()){peeling=true;break;}}
    const bool fxaa_fallback=peeling&&target->quality.msaa_samples&&!matte;
    const auto& graphics=target->engine->graphics;
    const auto lod=target->interaction_active&&graphics.interaction_lod_enabled?
        graphics.interaction_lod:graphics.normal_lod;
    const bool default_fxaa=lod>=GX3DE_LOD_HIGH&&target->quality.msaa_samples==0;
    for(auto& rv:target->rendered){
        auto* shadow=gx3de_shadow_renderer::SafeDownCast(rv.renderer);
        if(shadow)shadow->SetCompositeFXAA(fxaa_fallback);
        rv.renderer->SetUseFXAA(default_fxaa||(fxaa_fallback&&!shadow));
    }
    target->window->SetMultiSamples(peeling?0:int(target->quality.msaa_samples));
#ifdef __linux__
    renderer_leave_device_context(target->window);
#endif
    target->window->Render();
    if(auto error=renderer_scientific_layout_error(target);!error.empty()){
        // Report after VTK completes so its render lifecycle remains usable
        // for a corrected declaration or a larger target. No stale pixels.
        target->rgba.clear();target->diagnostic=std::move(error);return GX3DE_RANGE;
    }
    std::string msaa_report;
    if(peeling&&target->quality.msaa_samples){
        msaa_report="GX3DE depth peeling active; effective MSAA 0; ";
        msaa_report+=fxaa_fallback?"FXAA applied to the composite\n":"scientific alpha matte capture\n";
    }
    if(target->quality.msaa_samples&&!peeling){
        /* VTK rasterizes into RenderFramebuffer, then resolves/blits to the
         * caller's window. GL_SAMPLES on the post-Render default framebuffer
         * describes that host window, not the scene's MSAA target. */
        auto* window=vtkOpenGLRenderWindow::SafeDownCast(target->window);
        auto* render_fbo=window?window->GetRenderFramebuffer():nullptr;
        if(!render_fbo){
            target->diagnostic="requested MSAA "+std::to_string(target->quality.msaa_samples)+
                "x is unavailable; OpenGL render framebuffer was not created";
            target->rgba.clear();return GX3DE_UNSUPPORTED;
        }
        window->MakeCurrent();
        GLint max_samples=0;
        glGetIntegerv(GL_MAX_SAMPLES,&max_samples);
        render_fbo->SaveCurrentBindingsAndBuffers();
        render_fbo->Bind();
        GLint actual=0;
        glGetIntegerv(GL_SAMPLES,&actual);
        render_fbo->RestorePreviousBindingsAndBuffers();
        GLint previous_draw=0,previous_read=0,host_samples=0;
        glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING,&previous_draw);
        glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING,&previous_read);
        glBindFramebuffer(GL_FRAMEBUFFER,0);
        glGetIntegerv(GL_SAMPLES,&host_samples);
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER,GLuint(previous_draw));
        glBindFramebuffer(GL_READ_FRAMEBUFFER,GLuint(previous_read));
        if(actual<int(target->quality.msaa_samples)){
            target->diagnostic="requested MSAA "+std::to_string(target->quality.msaa_samples)+
                "x is unavailable on the VTK render framebuffer ("+
                std::to_string(actual)+" samples); OpenGL GL_MAX_SAMPLES="+
                std::to_string(max_samples)+"; host/default framebuffer="+
                std::to_string(host_samples)+" samples";
            target->rgba.clear();return GX3DE_UNSUPPORTED;}
        msaa_report="GX3DE MSAA requested "+std::to_string(target->quality.msaa_samples)+
            "x; effective render framebuffer "+std::to_string(actual)+
            " samples; host/default framebuffer "+std::to_string(host_samples)+
            " samples; OpenGL GL_MAX_SAMPLES="+std::to_string(max_samples)+
            "; resolved to display\n";
    }
    if(target->defer_readback&&!matte)target->readback_pending=true;
    else if(const auto result=renderer_readback(target,matte);result!=GX3DE_OK)return result;
    auto* gl_window=vtkOpenGLRenderWindow::SafeDownCast(target->window);
    const auto context=gl_window?gl_window->GetContextCreationTime():0;
    if(target->gl_capabilities.empty()||target->capabilities_context!=context){
        const auto* report=target->window->ReportCapabilities();
        target->gl_capabilities.clear();
        if(report)target->gl_capabilities.assign(report,std::min<size_t>(std::strlen(report),4096));
        target->capabilities_context=context;
        target->gl_device_parsed=false;
    }
    target->diagnostic=msaa_report;
    target->diagnostic+=target->gl_capabilities;
    return GX3DE_OK;
}
static uint64_t renderer_sat_add(uint64_t a,uint64_t b){
    return b>UINT64_MAX-a?UINT64_MAX:a+b;
}
static uint64_t renderer_sat_mul(uint64_t a,uint64_t b){
    return a&&b>UINT64_MAX/a?UINT64_MAX:a*b;
}
/* Conservative planned-upload estimate, not a VRAM measurement. Count each
 * viewport separately because backends may not share its device geometry. */
static uint64_t renderer_gpu_estimate(gx3de_target* target,
    const PreparedBrepDisplayMeshes* prepared_breps=nullptr){
    target->largest_texture_side=0;
    target->largest_shadow_map_side=0;
    const uint64_t pixels=uint64_t(target->width)*target->height;
    const uint64_t samples=target->quality.msaa_samples?target->quality.msaa_samples:1;
    const uint64_t peel=target->quality.transparency_mode==GX3DE_TRANSPARENCY_DEPTH_PEEL?2:0;
    uint64_t bytes=renderer_sat_mul(pixels,8*(samples+peel));
    for(auto* vp:target->viewports){
        bytes=renderer_sat_add(bytes,4ull*1024*1024); /* overlays, mappers and transient buffers */
        if(vp->view->scene->shadows_enabled&&
           target->engine->graphics.shadow_policy!=GX3DE_SHADOW_OFF){
            const auto lights=vp->view->lighting.light_count+vp->view->scene->scientific_lights.size();
            if(lights){
                const uint64_t side=renderer_shadow_map_side(vp->view);
                target->largest_shadow_map_side=std::max(target->largest_shadow_map_side,
                    static_cast<uint32_t>(side));
                bytes=renderer_sat_add(bytes,renderer_sat_mul(lights,renderer_sat_mul(side*side,8)));
            }
        }
        struct MeshUpload {
            uint64_t geometry_bytes=0;
            uint64_t instance_candidates=0;
        };
        std::map<std::pair<uintptr_t,uint32_t>,MeshUpload> mesh_uploads;
        std::unordered_set<const vtkImageData*> shared_texture_uploads;
        auto account_texture=[&](const auto* assignment){
            const auto& image=*assignment->image;
            target->largest_texture_side=std::max({target->largest_texture_side,image.width,image.height});
            if(shared_texture_uploads.insert(image.pixels).second)
                bytes=renderer_sat_add(bytes,renderer_sat_mul(
                    renderer_sat_mul(image.width,image.height),image.channels));
            bytes=renderer_sat_add(bytes,renderer_sat_mul(assignment->patch->GetNumberOfPoints(),40));
        };
        const bool shared_mappers=target->backend_preference!=GX3DE_RENDER_BACKEND_D3D11;
        const bool batch_candidates=shared_mappers&&renderer_batch_candidates(vp->view);
        for(auto* object:vp->view->scene->objects){
            if(!object->visible||object->opacity<=0)continue;
            if(object->mesh){
                const auto geometry=renderer_sat_add(renderer_sat_mul(object->mesh->vertices.size(),48),
                    renderer_sat_mul(object->mesh->triangles.size(),4));
                if(shared_mappers&&renderer_can_share_mesh_mapper(object)){
                    auto& upload=mesh_uploads[renderer_mesh_mapper_key(object,object->mesh.get())];
                    upload.geometry_bytes=geometry;
                    if(batch_candidates&&renderer_batch_eligible(object)){
                        ++upload.instance_candidates;
                        bytes=renderer_sat_add(bytes,256); // Pose, index and instance attributes.
                    }
                }else bytes=renderer_sat_add(bytes,geometry);
                for(const auto* assignment:object->planar_textures)account_texture(assignment);
                for(const auto* assignment:object->curved_textures)account_texture(assignment);
            }
#ifdef GX3DE_WITH_OCCT
            else if(object->brep){
                if(!prepared_breps){
                    bytes=renderer_sat_add(bytes,256ull*1024*1024);
                    continue;
                }
                const auto mesh=prepared_breps->find(object->brep.get());
                if(mesh==prepared_breps->end())continue;
                const auto geometry=renderer_sat_add(renderer_sat_mul(mesh->second->vertices.size(),48),
                    renderer_sat_mul(mesh->second->triangles.size(),4));
                if(renderer_can_share_mesh_mapper(object))
                    mesh_uploads[renderer_mesh_mapper_key(object,object->brep.get())].geometry_bytes=geometry;
                else bytes=renderer_sat_add(bytes,geometry);
            }
#endif
            else if(object->scientific){
                const auto kib=uint64_t(object->scientific->dataset->GetActualMemorySize());
                bytes=renderer_sat_add(bytes,renderer_sat_mul(kib,4096));
                const auto& limits=target->engine->scientific_display;
                const auto points=uint64_t(object->scientific->dataset->GetNumberOfPoints());
                if(object->presentation.sphere_glyphs||object->field_roles.radius_array>=0)
                    bytes=renderer_sat_add(bytes,renderer_sat_mul(points,shared_mappers?256:4096));
                if(object->presentation.show_vectors&&object->field_roles.vector_array>=0){
                    uint64_t vectors=object->presentation.max_vector_glyphs?object->presentation.max_vector_glyphs:2000;
                    if(limits.vector_glyphs)vectors=std::min(vectors,limits.vector_glyphs);
                    bytes=renderer_sat_add(bytes,renderer_sat_mul(std::min(points,vectors),shared_mappers?256:1024));
                }
            }
        }
        for(const auto& [key,upload]:mesh_uploads){
            // A mapper can submit shared non-instanced geometry. Each
            // additional glyph batch contains at least eight instances and
            // may hold a second geometry LOD alongside the first one.
            const uint64_t batch_uploads=upload.instance_candidates/8;
            const uint64_t copies=1+batch_uploads*(renderer_display_lod(target)==GX3DE_LOD_HIGH?2:1);
            bytes=renderer_sat_add(bytes,renderer_sat_mul(upload.geometry_bytes,copies));
        }
        for(auto* repeat:vp->view->scene->repeats)if(repeat->presentation_enabled){
            bytes=renderer_sat_add(bytes,renderer_sat_mul(repeat->data.prototype.vertices.size(),48));
            bytes=renderer_sat_add(bytes,renderer_sat_mul(repeat->data.prototype.triangles.size(),4));
            bytes=renderer_sat_add(bytes,renderer_sat_mul(repeat->data.matches.size(),128));
        }
        for(const auto* cloud:vp->view->scene->particle_clouds)
            if(cloud->visible&&cloud->style.opacity>0)
                bytes=renderer_sat_add(bytes,renderer_sat_mul(cloud->particles.size(),12*32+20*3*8));
    }
    return bytes;
}
static uint64_t renderer_auto_gpu_budget(uint64_t dedicated_bytes) {
    return dedicated_bytes-dedicated_bytes/4-(dedicated_bytes%4!=0);
}
static bool renderer_admit_gpu_estimate(gx3de_target* target,uint64_t dedicated_bytes) {
    const bool automatic=target->gpu_budget_bytes==GX3DE_GPU_BUDGET_AUTO;
    const auto budget=automatic?renderer_auto_gpu_budget(dedicated_bytes):target->gpu_budget_bytes;
    if(budget&&target->gpu_estimated_bytes>budget){
        target->gpu_last_rejected_bytes=target->gpu_estimated_bytes;
        target->diagnostic="estimated GPU resource use "+std::to_string(target->gpu_estimated_bytes)+
            " bytes exceeds "+(automatic?"automatic budget ":"configured budget ")+
            std::to_string(budget)+" bytes; exact driver allocation unavailable";
        return false;
    }
    return true;
}
#include "native_3d_d3d11_renderer_impl.inc"

static uint64_t renderer_effective_gpu_budget(const gx3de_target* target) {
    if(target->gpu_budget_bytes!=GX3DE_GPU_BUDGET_AUTO)return target->gpu_budget_bytes;
#ifdef _WIN32
    if(target->backend_preference==GX3DE_RENDER_BACKEND_D3D11){
        auto state=std::static_pointer_cast<gx3de_d3d_state>(target->d3d_state);
        return state?renderer_auto_gpu_budget(state->dedicated_vram_bytes):0;
    }
#endif
    return renderer_auto_gpu_budget(target->gl_dedicated_vram_bytes);
}

static void renderer_ensure_window(gx3de_target* target) {
    if(target->window)return;
#ifdef __linux__
    const auto* use_egl=std::getenv("GXTXT_NATIVE3D_EGL");
    const auto* software=std::getenv("LIBGL_ALWAYS_SOFTWARE");
    if(!target->native_kind&&target->engine->graphics.execution!=GX3DE_GRAPHICS_SOFTWARE&&
       (!use_egl||std::strcmp(use_egl,"0")!=0)&&(!software||std::strcmp(software,"0")==0)&&
       !std::getenv("DRI_PRIME")&&!std::getenv("__NV_PRIME_RENDER_OFFLOAD")){
        auto device=vtkSmartPointer<gx3de_egl_window>::New();
        if(device->Connect())target->window=device;
    }
    if(!target->window)renderer_leave_device_context(nullptr);
#endif
    if(!target->window)target->window=vtkSmartPointer<vtkRenderWindow>::New();
    target->window->AlphaBitPlanesOn();
    target->window->SetNumberOfLayers(3);
    target->window->SetOffScreenRendering(target->native_kind?0:1);
    // Headless consumers read the rendered framebuffer directly. Swapping an
    // invisible X11 window can stall that completed frame on display pacing.
    if(!target->native_kind)target->window->SwapBuffersOff();
    if(target->native_kind){
        const std::string id=std::to_string(target->native_id);
        target->window->SetWindowInfo(id.c_str());
    }
    // A small offscreen context can report device limits before allocation
    // of the requested framebuffer. Use the actual size for native windows.
    target->window->SetSize(target->native_kind?int(target->width):1,
                            target->native_kind?int(target->height):1);
    target->window->SetMultiSamples(int(target->quality.msaa_samples));
}

static void renderer_detect_gl_vram(gx3de_target* target) {
    if(target->gl_vram_detected)return;
    renderer_ensure_window(target);
    auto* window=vtkOpenGLRenderWindow::SafeDownCast(target->window);
    if(!window)return;
    window->Initialize();
    window->MakeCurrent();
    if(!window->IsCurrent())return;
    target->gl_vram_detected=true;
    target->gl_max_compute_width=0;
    if(GLEW_VERSION_4_3){
        GLint dimension=0,invocations=0,shared_bytes=0;
        glGetIntegeri_v(GL_MAX_COMPUTE_WORK_GROUP_SIZE,0,&dimension);
        glGetIntegerv(GL_MAX_COMPUTE_WORK_GROUP_INVOCATIONS,&invocations);
        glGetIntegerv(GL_MAX_COMPUTE_SHARED_MEMORY_SIZE,&shared_bytes);
        const auto capacity=std::min(dimension,std::min(invocations,shared_bytes/int(sizeof(GLuint))));
        if(capacity>=8)target->gl_max_compute_width=static_cast<uint32_t>(capacity);
    }
    GLint texture=0,renderbuffer=0,viewport[2]={};
    glGetIntegerv(GL_MAX_TEXTURE_SIZE,&texture);
    target->gl_max_texture_size=texture>0?static_cast<uint32_t>(texture):0;
    glGetIntegerv(GL_MAX_RENDERBUFFER_SIZE,&renderbuffer);
    glGetIntegerv(GL_MAX_VIEWPORT_DIMS,viewport);
    if(texture>0&&renderbuffer>0&&viewport[0]>0&&viewport[1]>0){
        target->gl_max_framebuffer_width=std::min({texture,renderbuffer,viewport[0]});
        target->gl_max_framebuffer_height=std::min({texture,renderbuffer,viewport[1]});
    }
    const auto* vendor=reinterpret_cast<const char*>(glGetString(GL_VENDOR));
    // Mesa software rendering may advertise NVX with emulated capacities.
    if(vendor&&std::strcmp(vendor,"NVIDIA Corporation")==0&&GLEW_NVX_gpu_memory_info){
        GLint kib=0;
        glGetIntegerv(GL_GPU_MEMORY_INFO_DEDICATED_VIDMEM_NVX,&kib);
        if(kib>0)target->gl_dedicated_vram_bytes=uint64_t(kib)*1024;
    }
}

// vtkAxisActor's polygon follower uses vtkVectorText, whose alphabet is ASCII.
// Supply the same follower with FreeType outlines for UTF-8 captions so the
// ordinary camera, layout measurement and vector export all see the same ink.
static bool figure_title_font_covers(vtkTextRenderer* renderer, vtkTextProperty* font,
                                     const std::string& title) {
    vtkNew<vtkPath> glyph;
    for (size_t i = 0; i < title.size();) {
        const size_t first = i++;
        while (i < title.size() && (static_cast<unsigned char>(title[i]) & 0xc0) == 0x80) ++i;
        if (i - first == 1) continue;
        const auto character = title.substr(first, i - first);
        glyph->Reset();
        if (!renderer->StringToPath(font, character, glyph, 72, vtkTextRenderer::FreeType)) return false;
        if (glyph->GetNumberOfPoints()) continue;
        // Unit labels can use Unicode space separators. Check their advance
        // between two visible letters: a missing character also has no outline.
        const bool space = character == u8"\u00a0" || character == u8"\u1680" ||
            (character >= u8"\u2000" && character <= u8"\u200a") ||
            character == u8"\u202f" || character == u8"\u205f" || character == u8"\u3000";
        if (!space) return false;
        vtkNew<vtkPath> joined, separated;
        if (!renderer->StringToPath(font, "HH", joined, 72, vtkTextRenderer::FreeType) ||
            !renderer->StringToPath(font, "H" + character + "H", separated, 72, vtkTextRenderer::FreeType) ||
            separated->GetBounds()[1] <= joined->GetBounds()[1]) return false;
    }
    return true;
}

// Use the native face when it contains every glyph and space in the caption.
static bool scientific_title_select_font(vtkTextRenderer* renderer, vtkTextProperty* font,
                                         const std::string& title) {
    if (!renderer) return false;
    if (figure_title_font_covers(renderer, font, title)) return true;
    const char* fallback = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf";
    std::error_code error;
    if (!std::filesystem::is_regular_file(fallback, error)) return false;
    font->SetFontFamily(VTK_FONT_FILE);
    font->SetFontFile(fallback);
    return figure_title_font_covers(renderer, font, title);
}

static vtkSmartPointer<vtkPolyData> figure_title_mesh(const std::string& title,
                                                       vtkTextProperty* style) {
    auto* renderer = vtkTextRenderer::GetInstance();
    if (!renderer) return nullptr;
    vtkNew<vtkTextProperty> font;
    font->ShallowCopy(style);
    font->SetFontSize(64);
    font->SetOrientation(0);
    font->SetJustificationToLeft();
    font->SetVerticalJustificationToBottom();
    if (!scientific_title_select_font(renderer, font, title)) return nullptr;
    vtkNew<vtkPath> path, capital;
    if (!renderer->StringToPath(font, title, path, 72, vtkTextRenderer::FreeType) ||
        !renderer->StringToPath(font, "H", capital, 72, vtkTextRenderer::FreeType)) return nullptr;
    if (path->GetNumberOfPoints() == 0) return vtkSmartPointer<vtkPolyData>::New();
    const auto* cap = capital->GetBounds();
    if (cap[3] <= cap[2]) return nullptr;
    // Use the cap height and baseline of the original vtkVectorText follower.
    vtkNew<vtkVectorText> reference;
    reference->SetText("H");
    reference->Update();
    const auto* target = reference->GetOutput()->GetBounds();
    const double unit = (target[3] - target[2]) / (cap[3] - cap[2]);
    vtkNew<vtkPoints> points;
    vtkNew<vtkCellArray> segments;
    vtkIdType first = -1, last = -1;
    auto close = [&]() {
        if (last >= 0 && first != last) {
            const vtkIdType edge[] = {last, first};
            segments->InsertNextCell(2, edge);
        }
    };
    using Point = std::array<double, 3>;
    Point start{}, previous{};
    for (vtkIdType i = 0; i < path->GetNumberOfPoints();) {
        const int code = path->GetCodes()->GetValue(i);
        if (code == vtkPath::MOVE_TO) {
            close();
            path->GetPoint(i++, start.data());
            previous = start;
            first = last = points->InsertNextPoint(start[0] * unit,
                (start[1] - cap[2]) * unit + target[2], 0);
            continue;
        }
        // VTK represents quadratic and cubic segments with two and three
        // successive control points. Sample in font space before projection.
        if (first < 0 || code < vtkPath::LINE_TO || code > vtkPath::CUBIC_CURVE ||
            i + code > path->GetNumberOfPoints()) return nullptr;
        std::array<Point, 4> control{previous};
        for (int j = 1; j <= code; ++j, ++i) {
            if (path->GetCodes()->GetValue(i) != code) return nullptr;
            path->GetPoint(i, control[j].data());
        }
        const int steps = code == vtkPath::LINE_TO ? 1 : 8;
        for (int step = 1; step <= steps; ++step) {
            const double t = double(step) / steps;
            auto curve = control;
            for (int n = code; n > 0; --n)
                for (int j = 0; j < n; ++j)
                    for (int k = 0; k < 2; ++k)
                        curve[j][k] += t * (curve[j + 1][k] - curve[j][k]);
            const auto& p = step == steps ? control[code] : curve[0];
            if (p == previous) continue;
            const vtkIdType next = p == start ? first : points->InsertNextPoint(
                p[0] * unit, (p[1] - cap[2]) * unit + target[2], 0);
            const vtkIdType edge[] = {last, next};
            segments->InsertNextCell(2, edge);
            last = next;
            previous = p;
        }
    }
    close();
    vtkNew<vtkPolyData> outlines;
    outlines->SetPoints(points);
    outlines->SetLines(segments);
    vtkNew<vtkContourTriangulator> fill;
    fill->SetInputData(outlines);
    fill->Update();
    if (fill->GetTriangulationError() || !fill->GetOutput()->GetNumberOfPolys()) return nullptr;
    return fill->GetOutput();
}

// Configure explicit major steps on the existing CubeAxes constituent actors.
// The original bounds, camera, fly-mode selection and rendering remain in VTK.
class gx3de_scientific_axes final : public vtkCubeAxesActor {
public:
    static gx3de_scientific_axes* New(){return new gx3de_scientific_axes;}
    vtkTypeMacro(gx3de_scientific_axes,vtkCubeAxesActor);
    std::array<std::vector<std::string>,3> presentation_labels;
    const gx3de_view* source_view=nullptr;
    vtkRenderer* annotation_renderer=nullptr;
    vtkTextActor* legend_actor=nullptr;
    bool initialized=false;
    std::string layout_error;
    bool SetTitleMeshes() {
        vtkAxisActor** edges[] = {this->XAxes, this->YAxes, this->ZAxes};
        const char* titles[] = {this->GetXTitle(), this->GetYTitle(), this->GetZTitle()};
        for (int axis = 0; axis < 3; ++axis) {
            const std::string title(titles[axis] ? titles[axis] : "");
            if (std::none_of(title.begin(), title.end(), [](unsigned char c) { return c >= 128; }))
                continue;
            auto mesh = figure_title_mesh(title, this->GetTitleTextProperty(axis));
            if (!mesh) {
                layout_error = "Native3D cannot draw the complete scientific axis title: " + title;
                return false;
            }
            for (int edge = 0; edge < NUMBER_OF_ALIGNED_AXIS; ++edge)
                vtkPolyDataMapper::SafeDownCast(edges[axis][edge]->GetTitleActor()->GetMapper())
                    ->SetInputData(mesh);
        }
        return true;
    }
    int RenderOpaqueGeometry(vtkViewport* viewport) override {
        if(!layout_error.empty())return 0;
        if(initialized)return this->Superclass::RenderOpaqueGeometry(viewport);
        if(!SetTitleMeshes())return 0;
        // VTK's CubeAxes has a process-wide initialRender flag. Every new
        // scientific prop still needs its own complete follower initialization.
        // Prime the original actors without exposing an intermediate raster.
        {
            auto* renderer=vtkRenderer::SafeDownCast(viewport);
            auto* window=renderer?vtkOpenGLRenderWindow::SafeDownCast(renderer->GetRenderWindow()):nullptr;
            if(!window)return this->Superclass::RenderOpaqueGeometry(viewport);
            auto* state=window->GetState();
            vtkOpenGLState::ScopedglEnableDisable restore(state,GL_RASTERIZER_DISCARD);
            state->vtkglEnable(GL_RASTERIZER_DISCARD);
            this->Superclass::RenderOpaqueGeometry(viewport);
            const bool calibrated=source_view&&CalibrateTicks(source_view);
            for(int i=0;i<NUMBER_OF_ALIGNED_AXIS;++i){
                this->XAxes[i]->BuildAxis(viewport,true);
                this->YAxes[i]->BuildAxis(viewport,true);
                this->ZAxes[i]->BuildAxis(viewport,true);
            }
            // SetLabels can replace every follower when a calibrated axis has
            // a different tick count. Let the original CubeAxes render path
            // rescale the positioned actors before measuring their glyphs.
            // Rasterization remains suppressed by the existing priming scope.
            if(calibrated)this->Superclass::RenderOpaqueGeometry(viewport);
            FitCaptions(renderer);
        }
        initialized=true;
        if(!layout_error.empty())return 0;
        return this->Superclass::RenderOpaqueGeometry(viewport);
    }
    // Measure the original vector glyphs after VTK has initialized its axis
    // followers. World bounds or estimated character widths miss rotated
    // title extents, especially at compact sizes.
    struct GlyphBounds {
        double left=INFINITY,bottom=INFINITY,right=-INFINITY,top=-INFINITY;
        bool valid()const{return std::isfinite(left)&&std::isfinite(bottom)&&std::isfinite(right)&&std::isfinite(top);}
        double centerX()const{return (left+right)/2;}
        double centerY()const{return (bottom+top)/2;}
    };
    static GlyphBounds GlyphExtent(vtkAxisFollower* actor,vtkRenderer* renderer){
        GlyphBounds bounds;if(!actor||!actor->GetVisibility())return bounds;
        auto* mapper=vtkPolyDataMapper::SafeDownCast(actor->GetMapper());
        if(!mapper)return bounds;mapper->Update();auto* glyphs=mapper->GetInput();
        if(!glyphs)return bounds;actor->ComputeTransformMatrix(renderer);auto* transform=actor->GetMatrix();
        for(vtkIdType i=0;i<glyphs->GetNumberOfPoints();++i){
            double point[4]={0,0,0,1},world[4];glyphs->GetPoint(i,point);transform->MultiplyPoint(point,world);
            renderer->SetWorldPoint(world);renderer->WorldToDisplay();const auto* display=renderer->GetDisplayPoint();
            if(!std::isfinite(display[0])||!std::isfinite(display[1]))continue;
            bounds.left=std::min(bounds.left,display[0]);bounds.right=std::max(bounds.right,display[0]);
            bounds.bottom=std::min(bounds.bottom,display[1]);bounds.top=std::max(bounds.top,display[1]);
        }
        return bounds;
    }
    static bool Fits(const GlyphBounds& box,const GlyphBounds& frame){
        return box.valid()&&box.left>=frame.left-.1&&box.bottom>=frame.bottom-.1&&
            box.right<=frame.right+.1&&box.top<=frame.top+.1;
    }
    static bool Occupies(const GlyphBounds& box){
        // An edge-on vector glyph has no raster area to reserve.
        return box.valid()&&box.right-box.left>.01&&box.top-box.bottom>.01;
    }
    static bool Intersects(const GlyphBounds& a,const GlyphBounds& b,double gap=2){
        return Occupies(b)&&a.left<b.right+gap&&a.right>b.left-gap&&
            a.bottom<b.top+gap&&a.top>b.bottom-gap;
    }
    static bool MoveGlyph(vtkAxisFollower* actor,vtkRenderer* renderer,double left,double bottom){
        // Use the original follower's projected offset basis. Finite differences
        // retain perspective and axis orientation without estimating typography.
        for(int iteration=0;iteration<6;++iteration){
            const auto box=GlyphExtent(actor,renderer);if(!box.valid())return false;
            const double dx=left-box.left,dy=bottom-box.bottom;
            if(std::abs(dx)<.02&&std::abs(dy)<.02)return true;
            const auto* value=actor->GetScreenOffsetVector();const double x=value[0],y=value[1];
            actor->SetScreenOffsetVector(x+1,y);const auto horizontal=GlyphExtent(actor,renderer);
            actor->SetScreenOffsetVector(x,y+1);const auto vertical=GlyphExtent(actor,renderer);
            actor->SetScreenOffsetVector(x,y);
            const double ax=horizontal.left-box.left,ay=horizontal.bottom-box.bottom;
            const double bx=vertical.left-box.left,by=vertical.bottom-box.bottom;
            const double determinant=ax*by-ay*bx;
            if(!std::isfinite(determinant)||std::abs(determinant)<1e-8)return false;
            actor->SetScreenOffsetVector(x+(dx*by-dy*bx)/determinant,y+(ax*dy-ay*dx)/determinant);
        }
        const auto box=GlyphExtent(actor,renderer);
        return box.valid()&&std::abs(box.left-left)<.1&&std::abs(box.bottom-bottom)<.1;
    }
    static bool FitGlyph(vtkAxisFollower* actor,vtkRenderer* renderer,
                         const GlyphBounds& frame,const std::vector<vtkAxisFollower*>& obstacles,
                         double separation=2,const std::vector<vtkAxisFollower*>* separatedPeers=nullptr,
                         const std::vector<GlyphBounds>* annotations=nullptr){
        const auto box=GlyphExtent(actor,renderer);
        if(!Occupies(box))return true;
        if(Fits(box,frame)){
            // A label can fit the viewport and still intersect another axis.
            // Keep other fitting glyphs fixed; reuse the existing placement
            // only when the measured different-axis glyph bounds collide.
            bool collision=false;
            if(separatedPeers)for(auto* other:*separatedPeers)
                if(other!=actor&&Intersects(box,GlyphExtent(other,renderer))) {collision=true;break;}
            if(annotations)for(const auto& other:*annotations)
                if(Intersects(box,other)) {collision=true;break;}
            if(!collision)return true;
        }
        const double width=box.right-box.left,height=box.top-box.bottom;
        if(width>frame.right-frame.left||height>frame.top-frame.bottom)return false;
        std::vector<std::pair<GlyphBounds,double>> occupied;
        if(annotations)for(const auto& other:*annotations)
            if(Occupies(other))occupied.push_back({other,2});
        for(auto* other:obstacles)if(other!=actor){const auto bounds=GlyphExtent(other,renderer);
            const bool separated=separatedPeers&&std::find(separatedPeers->begin(),separatedPeers->end(),other)!=separatedPeers->end();
            if(Occupies(bounds))occupied.push_back({bounds,separated?separation:2});}
        const double x=std::max(frame.left,std::min(box.left,frame.right-width));
        const double y=std::max(frame.bottom,std::min(box.bottom,frame.top-height));
        std::vector<double> xs={x,frame.left,frame.right-width},ys={y,frame.bottom,frame.top-height};
        for(const auto& entry:occupied){const auto& other=entry.first;const double gap=entry.second+.1;
            xs.push_back(other.left-gap-width);xs.push_back(other.right+gap);
            ys.push_back(other.bottom-gap-height);ys.push_back(other.top+gap);}
        std::vector<std::array<double,3>> candidates;
        for(double px:xs)for(double py:ys){
            GlyphBounds proposed{px,py,px+width,py+height};if(!Fits(proposed,frame))continue;
            bool clear=true;for(const auto& other:occupied)if(Intersects(proposed,other.first,other.second)){clear=false;break;}
            if(clear)candidates.push_back({(px-box.left)*(px-box.left)+(py-box.bottom)*(py-box.bottom),px,py});
        }
        std::sort(candidates.begin(),candidates.end());
        const auto* value=actor->GetScreenOffsetVector();const double originalX=value[0],originalY=value[1];
        for(const auto& candidate:candidates){
            actor->SetScreenOffsetVector(originalX,originalY);
            if(!MoveGlyph(actor,renderer,candidate[1],candidate[2]))continue;
            const auto placed=GlyphExtent(actor,renderer);if(!Fits(placed,frame))continue;
            bool clear=true;for(const auto& other:occupied)if(Intersects(placed,other.first,other.second)){clear=false;break;}
            if(clear)return true;
        }
        actor->SetScreenOffsetVector(originalX,originalY);return false;
    }
    void FitCaptions(vtkRenderer* renderer){
        // FlyModeOuterEdges retains one annotated edge per direction. Its
        // original InertiaLocs excludes the extra grid-only far edges.
        vtkAxisActor** groups[]={this->XAxes,this->YAxes,this->ZAxes};
        const int selected[]={this->InertiaLocs[0],this->InertiaLocs[1],this->InertiaLocs[2]};
        for(int index:selected)if(index<0||index>=NUMBER_OF_ALIGNED_AXIS)return;
        const auto* origin=renderer->GetOrigin();const auto* size=renderer->GetSize();
        double rectangleX,rectangleY,rectangleWidth,rectangleHeight;
        if(source_view&&!figure_rect(source_view,rectangleX,rectangleY,rectangleWidth,rectangleHeight,size[1],size[0])){
            layout_error="Scientific legend and axes cannot fit the viewport; enlarge the Plot or reduce the declared legend font";return;
        }
        // Tight vector bounds can otherwise land one pixel from the viewport
        // edge, where antialiasing and adjacent host controls clip the caption.
        // Move only existing glyph followers; scientific framing is unchanged.
        const double captionInset=std::max(8.,.6*this->GetScreenSize());
        const GlyphBounds frame{origin[0]+captionInset,origin[1]+captionInset,
            origin[0]+size[0]-captionInset,origin[1]+size[1]-captionInset};
        // The existing legend is a figure text actor. Reserve its actual VTK
        // text rectangle when fitting axes, without moving or redrawing it.
        std::vector<GlyphBounds> annotations;
        if(source_view&&source_view->figure.legend_utf8[0]){
            auto* overlay=annotation_renderer?annotation_renderer:renderer;
            auto* props=overlay->GetViewProps();vtkCollectionSimpleIterator cursor;props->InitTraversal(cursor);
            while(auto* prop=props->GetNextProp(cursor)){
                auto* text=vtkTextActor::SafeDownCast(prop);
                if(!text||text!=legend_actor||!text->GetVisibility()||!text->GetInput())continue;
                double box[4];text->GetBoundingBox(overlay,box);
                const auto* offset=text->GetPositionCoordinate()->GetComputedDisplayValue(overlay);
                GlyphBounds bounds{box[0]+offset[0],box[2]+offset[1],box[1]+offset[0],box[3]+offset[1]};
                GlyphBounds legendFrame=frame;
                if(int(scientific_style(source_view,"legend_placement",0))==1){
                    legendFrame={origin[0]+rectangleX*size[0]+1,origin[1]+rectangleY*size[1]+1,
                        origin[0]+(rectangleX+rectangleWidth)*size[0]-1,
                        origin[1]+(rectangleY+rectangleHeight)*size[1]-1};
                }
                if(bounds.right-bounds.left>legendFrame.right-legendFrame.left||bounds.top-bounds.bottom>legendFrame.top-legendFrame.bottom){
                    layout_error="Scientific legend cannot fit the viewport; enlarge the Plot or reduce the declared legend font";return;
                }
                const double dx=std::max(legendFrame.left-bounds.left,std::min(0.,legendFrame.right-bounds.right));
                const double dy=std::max(legendFrame.bottom-bounds.bottom,std::min(0.,legendFrame.top-bounds.top));
                if(dx||dy){const auto* position=text->GetPosition();text->SetPosition(position[0]+dx,position[1]+dy);}
                bounds.left+=dx;bounds.right+=dx;bounds.bottom+=dy;bounds.top+=dy;
                annotations.push_back(bounds);
            }
        }
        std::vector<vtkAxisFollower*> titles,ticks;
        std::array<std::vector<vtkAxisFollower*>,3> axisTicks;
        for(int axis=0;axis<3;++axis){auto* a=groups[axis][selected[axis]];
            if(a->GetDrawGridlinesOnly())continue;
            if(a->GetTitleVisibility())titles.push_back(a->GetTitleActor());
            if(a->GetLabelVisibility())for(int i=0;i<a->GetNumberOfLabelsBuilt();++i){
                auto* label=a->GetLabelActors()[i];ticks.push_back(label);axisTicks[axis].push_back(label);}
        }
        // Keep every already fitting native glyph fixed. Fit clipped numeric
        // labels first, reserving fitting labels and titles. Then place clipped
        // titles in the nearest free space, so a compact title cannot cover its
        // own numeric calibration. Only existing follower offsets change.
        std::vector<vtkAxisFollower*> occupied=ticks;
        for(auto* actor:titles)if(Fits(GlyphExtent(actor,renderer),frame))occupied.push_back(actor);
        // Relocating different-axis values onto the same edge must leave a
        // font-sized gutter, otherwise they can read as a single number even
        // when their tight vector bounds do not quite intersect. Preserve the
        // original spacing within each axis and around its title.
        for(int axis=0;axis<3;++axis){
            std::vector<vtkAxisFollower*> peers;
            for(int other=0;other<3;++other)if(other!=axis)
                peers.insert(peers.end(),axisTicks[other].begin(),axisTicks[other].end());
            for(auto* actor:axisTicks[axis])if(!FitGlyph(actor,renderer,frame,occupied,2*this->GetScreenSize(),&peers,&annotations)){
                layout_error="Scientific axis labels cannot fit the viewport; enlarge the Plot or reduce its declared axis font";return;
            }
        }
        occupied=ticks;occupied.insert(occupied.end(),titles.begin(),titles.end());
        for(auto* actor:titles)if(!FitGlyph(actor,renderer,frame,occupied,2,nullptr,&annotations)){
            layout_error="Scientific axis title cannot fit the viewport without covering its labels; enlarge the Plot or reduce its declared title font";return;
        }
    }
    bool CalibrateTicks(const gx3de_view* view) {
        const auto& labels=presentation_labels;
        bool custom=false;const char* names[]={"x","y","z"};
        for(int axis=0;axis<3;++axis)
            custom=custom||scientific_style(view,(std::string(names[axis])+"_tick_step").c_str(),0)>0;
        if(!custom)return false;
        vtkAxisActor** groups[]={this->XAxes,this->YAxes,this->ZAxes};
        double bounds[6];this->GetBounds(bounds);
        for(int axis=0;axis<3;++axis){
            const double step=scientific_style(view,(std::string(names[axis])+"_tick_step").c_str(),0);
            if(!(step>0))continue;
            const double start=scientific_style(view,(std::string(names[axis])+"_tick_start").c_str(),0);
            vtkNew<vtkStringArray> strings;for(const auto& label:labels[axis])strings->InsertNextValue(label);
            const double worldStep=step*(bounds[2*axis+1]-bounds[2*axis]);
            const double worldStart=bounds[2*axis]+start*(bounds[2*axis+1]-bounds[2*axis]);
            for(int i=0;i<NUMBER_OF_ALIGNED_AXIS;++i){
                auto* actor=groups[axis][i];
                actor->SetMajorRangeStart(start);actor->SetMinorRangeStart(start);
                actor->SetDeltaRangeMajor(step);actor->SetDeltaRangeMinor(step/5);
                actor->SetLabels(strings);
                for(auto** group:groups){group[i]->SetMajorStart(axis,worldStart);group[i]->SetDeltaMajor(axis,worldStep);}
            }
        }
        return true;
    }
};
static std::string renderer_scientific_layout_error(gx3de_target* target){
    for(const auto& viewport:target->rendered)if(viewport.scientific_axes){
        const auto* axes=static_cast<gx3de_scientific_axes*>(viewport.scientific_axes.GetPointer());
        if(!axes->layout_error.empty())return axes->layout_error;
    }
    return {};
}
// Generic native scientific figure: calibrated box axes track the native camera.
// Presentation props are view-owned; camera/toggle updates retain scientific actors.
static void renderer_scientific_figure(gx3de_target* target,gx3de_render_viewport& rv) {
    const auto* vp=rv.viewport;const auto& f=vp->view->figure;
    if(!f.enabled){
        if(rv.figure_foreground){target->window->RemoveRenderer(rv.figure_foreground);rv.figure_foreground=nullptr;}
        if(rv.figure_renderer){
            target->window->RemoveRenderer(rv.figure_renderer);rv.figure_renderer=nullptr;rv.scientific_axes=nullptr;
            rv.renderer->SetLayer(0);rv.renderer->SetBackgroundAlpha(0.0);
            const double W=target->width,H=target->height;
            rv.renderer->SetViewport(vp->x/W,1-(vp->y+vp->height)/H,(vp->x+vp->width)/W,1-vp->y/H);
        }
        return;
    }
    const double W=target->width,H=target->height;
    double sx,sy,sw,sh;const bool legendLayoutFits=figure_rect(vp->view,sx,sy,sw,sh,vp->height,vp->width);
    const bool transparent=renderer_scientific_transparent(vp->view);
    rv.renderer->SetBackgroundAlpha(1.0);rv.renderer->SetLayer(1);
    rv.renderer->SetViewport((vp->x+sx*vp->width)/W,
        1-(vp->y+(1-sy)*vp->height)/H,
        (vp->x+(sx+sw)*vp->width)/W,1-(vp->y+(1-sy-sh)*vp->height)/H);
    const auto bg=vp->view->background.bottom;
    const double ink=(.2126*bg.r+.7152*bg.g+.0722*bg.b)>.45?.12:.94;
    const double grid=ink>.5?.42:.68;
    const double scale=std::max(.8,std::min(double(vp->width)/900,double(vp->height)/640));
    if(!rv.figure_renderer){rv.figure_renderer=vtkSmartPointer<vtkRenderer>::New();
        rv.figure_renderer->SetLayer(0);rv.figure_renderer->InteractiveOff();
        target->window->AddRenderer(rv.figure_renderer);}
    auto* fr=rv.figure_renderer.GetPointer();fr->RemoveAllViewProps();
    fr->SetViewport(vp->x/W,1-(vp->y+vp->height)/H,(vp->x+vp->width)/W,1-vp->y/H);
    if(transparent)fr->SetBackground(0,0,0);
    else fr->SetBackground(bg.r,bg.g,bg.b);
    fr->SetBackgroundAlpha(1.0);
    fr->SetBackground2(vp->view->background.top.r,vp->view->background.top.g,vp->view->background.top.b);
    fr->SetGradientBackground(!transparent&&vp->view->background.gradient!=0);
    // Reuse the original figure annotation props in a foreground compositing
    // layer. Filled scientific geometry must not paint over an inside/manual
    // legend. Background and calibrated CubeAxes retain their original layer.
    if(!f.legend_utf8[0]&&rv.figure_foreground){target->window->RemoveRenderer(rv.figure_foreground);rv.figure_foreground=nullptr;}
    if(f.legend_utf8[0]&&!rv.figure_foreground){
        rv.figure_foreground=vtkSmartPointer<vtkRenderer>::New();
        rv.figure_foreground->SetLayer(2);rv.figure_foreground->InteractiveOff();
        rv.figure_foreground->SetPreserveColorBuffer(true);
        target->window->AddRenderer(rv.figure_foreground);
    }
    auto* annotationRenderer=rv.figure_foreground?rv.figure_foreground.GetPointer():fr;
    if(annotationRenderer!=fr){annotationRenderer->RemoveAllViewProps();
        annotationRenderer->SetViewport(vp->x/W,1-(vp->y+vp->height)/H,(vp->x+vp->width)/W,1-vp->y/H);}
    // An uncropped figure camera has exactly the scene's world/pixel mapping.
    // Expand its frustum and translate its window center, preserving native pose.
    auto* fc=fr->GetActiveCamera();fc->DeepCopy(rv.renderer->GetActiveCamera());
    fc->SetParallelScale(fc->GetParallelScale()/sh);
    fc->SetViewAngle(2*std::atan(std::tan(fc->GetViewAngle()*3.141592653589793/360)/sh)*180/3.141592653589793);
    fc->SetWindowCenter(1-2*(sx+sw/2),1-2*(sy+sh/2));

    // CubeAxes' automatic numeric tick count ignores projected space. Keep its
    // calibrated axes and native major ticks, but label only the interior ticks
    // that fit. Blank corner labels prevent adjacent axes from overprinting.
    // The full array must match VTK 9.3's generated interval count: shorter
    // arrays can change the interval or cause string subsampling.
    auto axisLabels=vp->view->figure_axis_labels;
    const double font=scientific_style(vp->view,"font_size",12*scale);
    const double lows[3]={f.world_bounds.min.x,f.world_bounds.min.y,f.world_bounds.min.z};
    const double highs[3]={f.world_bounds.max.x,f.world_bounds.max.y,f.world_bounds.max.z};
    auto project=[&](const double* point){
        fr->SetWorldPoint(point[0],point[1],point[2],1.0);fr->WorldToDisplay();
        const auto* p=fr->GetDisplayPoint();return std::array<double,2>{p[0],p[1]};
    };
    auto footprint=[&](const double* point,double glyphDiagonal){
        const auto* camera=fc->GetPosition();const auto* direction=fc->GetDirectionOfProjection();
        double distance=0,depth=0;
        for(int j=0;j<3;++j){double delta=point[j]-camera[j];distance+=delta*delta;depth+=delta*direction[j];}
        const double tangent=std::tan(fc->GetViewAngle()*3.141592653589793/360);
        const double h=std::max(1,fr->GetSize()[1]);
        // Match CubeAxes::AutoScale, then its actual camera projection. The
        // glyph diagonal bounds labels at any follower orientation.
        const double worldScale=2*font*tangent*std::sqrt(distance)/h;
        const double pixels=fc->GetParallelProjection()?h/(2*fc->GetParallelScale()):
            (depth>0?h/(2*tangent*depth):std::numeric_limits<double>::infinity());
        return glyphDiagonal*worldScale*pixels;
    };
    for(int axis=0;axis<3;++axis){
        if(!axisLabels[axis].empty()){
            // Preserve every requested tick/grid position and exact format,
            // but suppress text that cannot fit its projected native edge.
            const auto original=axisLabels[axis];const int n=int(original.size());
            if(n>1){
                const char* names[]={"x_tick_step","y_tick_step","z_tick_step"};
                const double delta=scientific_style(vp->view,names[axis],1.0/(n-1));
                std::vector<double> sizes;
                for(const auto& label:original){if(label.empty()){sizes.push_back(0);continue;}vtkNew<vtkVectorText> glyph;glyph->SetText(label.c_str());glyph->Update();double b[6];glyph->GetOutput()->GetBounds(b);sizes.push_back(std::hypot(b[1]-b[0],b[3]-b[2]));}
                for(int stride=1;stride<n;++stride){
                    bool fits=true;
                    for(int edge=0;edge<4;++edge){
                        double point[3];int bit=0;for(int j=0;j<3;++j)if(j!=axis)point[j]=(edge&(1<<bit++))?highs[j]:lows[j];
                        std::array<double,2> previous{};double previousSize=0;
                        for(int i=0;i<n;i+=stride){if(original[i].empty())continue;point[axis]=lows[axis]+i*delta*(highs[axis]-lows[axis]);const auto pixel=project(point);const double size=footprint(point,sizes[i]);if(i){const double gap=std::hypot(pixel[0]-previous[0],pixel[1]-previous[1]);if(!std::isfinite(gap)||!std::isfinite(size)||gap<(previousSize+size)/2+6*scale)fits=false;}previous=pixel;previousSize=size;}
                    }
                    if(fits){axisLabels[axis].assign(n,{});for(int i=0;i<n;i+=stride)axisLabels[axis][i]=original[i];break;}
                    if(stride==n-1){axisLabels[axis].assign(n,{});axisLabels[axis][n/2]=original[n/2];}
                }
            }
            continue;
        }
        const double range=f.axis_max[axis]-f.axis_min[axis];
        if(!(range>0)||!std::isfinite(range))continue;
        // Match vtkCubeAxesActor::AdjustTicksComputeRange for its retained
        // linear numeric range (FFix truncates; GetNumTicks adds one).
        double decade=std::log10(range);
        if(decade!=0)decade=std::copysign(std::abs(decade)+1e-9,decade);
        if(decade<0)decade-=1;
        const double base=std::pow(10.0,std::trunc(decade));
        if(!(base>0)||!std::isfinite(base))continue;
        const int baseTicks=int(std::trunc(range/base))+1;
        const double major=base/(baseTicks<=2?5.0:baseTicks<5?2.0:1.0);
        const double worldLength=highs[axis]-lows[axis];
        const double worldMajor=major*(worldLength/range);
        if(!(worldMajor>0)||!std::isfinite(worldMajor))continue;
        const double intervalCount=worldLength/worldMajor;
        if(!std::isfinite(intervalCount)||intervalCount<3||intervalCount>62)continue;
        const int ticks=int(std::floor(intervalCount+2*std::numeric_limits<float>::epsilon()))+1;
        if(ticks<int(std::trunc(range/major))+1)continue;
        for(int count=std::min(3,ticks-2);count>=2;--count){
            std::vector<int> indices;
            for(int i=0;i<count;++i)indices.push_back(1+i*(ticks-3)/(count-1));
            std::vector<std::string> labels;
            for(int precision=5;precision<=17;++precision){
                labels.clear();
                for(int i=0;i<count;++i){
                    const double value=f.axis_min[axis]+indices[i]*major;
                    char text[64];std::snprintf(text,sizeof(text),"%.*g",precision,value);labels.emplace_back(text);
                }
                if(std::adjacent_find(labels.begin(),labels.end())==labels.end())break;
            }
            if(std::adjacent_find(labels.begin(),labels.end())!=labels.end())continue;
            auto labelsFit=[&](const std::vector<std::string>& candidate){
                std::vector<double> diagonals;
                for(const auto& label:candidate){
                    vtkNew<vtkVectorText> glyph;glyph->SetText(label.c_str());glyph->Update();
                    double bounds[6];glyph->GetOutput()->GetBounds(bounds);
                    diagonals.push_back(std::hypot(bounds[1]-bounds[0],bounds[3]-bounds[2]));
                }
                bool fits=true;
                for(int edge=0;edge<4;++edge){
                    double point[3];int bit=0;
                    for(int j=0;j<3;++j)if(j!=axis)point[j]=(edge&(1<<bit++))?highs[j]:lows[j];
                    std::array<double,2> previous{};double previousSize=0;
                    for(int i=0;i<count;++i){
                        const double t=indices[i]*major/range;point[axis]=(1-t)*lows[axis]+t*highs[axis];
                        const auto pixel=project(point);const double size=footprint(point,diagonals[i]);
                        if(i){const double gap=std::hypot(pixel[0]-previous[0],pixel[1]-previous[1]);
                            if(!std::isfinite(gap)||!std::isfinite(size)||gap<(previousSize+size)/2+6*scale)fits=false;}
                        previous=pixel;previousSize=size;
                    }
                }
                return fits;
            };
            bool fits=labelsFit(labels);
            if(!fits){
                // Compact tick text may use fewer significant digits when its
                // rounding stays below a tenth of one native major interval.
                // Raw source values and calibration remain exact and unchanged.
                for(int precision=4;precision>=3;--precision){
                    std::vector<std::string> compact;bool accurate=true;
                    for(int i=0;i<count;++i){
                        const double value=f.axis_min[axis]+indices[i]*major;
                        char text[64];std::snprintf(text,sizeof(text),"%.*g",precision,value);
                        const double rounded=std::strtod(text,nullptr);
                        if(!std::isfinite(rounded)||std::abs(rounded-value)>major*.1)accurate=false;
                        compact.emplace_back(text);
                    }
                    if(accurate&&std::adjacent_find(compact.begin(),compact.end())==compact.end()&&labelsFit(compact)){
                        labels=std::move(compact);fits=true;break;
                    }
                }
            }
            if(fits){
                axisLabels[axis].assign(ticks,{});
                for(int i=0;i<count;++i)axisLabels[axis][indices[i]]=std::move(labels[i]);
                break;
            }
            if(count==2){
                // A genuinely foreshortened axis cannot fit two values. Keep
                // one interior value rather than knowingly overprinting text.
                const int middle=ticks/2;const double value=f.axis_min[axis]+middle*major;
                char text[64];std::snprintf(text,sizeof(text),"%.5g",value);
                axisLabels[axis].assign(ticks,{});axisLabels[axis][middle]=text;
            }
        }
    }
    // CubeAxes retains projected label/follower caches across camera renders.
    // An unchanged caption list does not invalidate those caches after orbit,
    // pan or Fit, so the immediate frame can differ from a cold frame at the
    // exact same pose. Rebuild only this disposable presentation prop; native
    // scientific geometry, calibration, camera and source actors stay intact.
    rv.scientific_axes=nullptr;
    if(!rv.scientific_axes){
        rv.scientific_axes=vtkSmartPointer<gx3de_scientific_axes>::New();
        auto* a=rv.scientific_axes.GetPointer();
        a->SetBounds(f.world_bounds.min.x,f.world_bounds.max.x,
            f.world_bounds.min.y,f.world_bounds.max.y,f.world_bounds.min.z,f.world_bounds.max.z);
        a->SetXAxisRange(f.axis_min[0],f.axis_max[0]);
        a->SetYAxisRange(f.axis_min[1],f.axis_max[1]);
        a->SetZAxisRange(f.axis_min[2],f.axis_max[2]);
        a->SetXTitle(f.axis_labels_utf8[0]);a->SetYTitle(f.axis_labels_utf8[1]);a->SetZTitle(f.axis_labels_utf8[2]);
        a->SetCamera(fc);a->SetFlyModeToOuterEdges();
        a->SetUseTextActor3D(false);a->GetProperty()->SetColor(ink,ink,ink);
        a->SetGridLineLocation(vtkCubeAxesActor::VTK_GRID_LINES_FURTHEST);
        a->SetDrawXGridlines(true);a->SetDrawYGridlines(true);a->SetDrawZGridlines(true);
        a->XAxisMinorTickVisibilityOff();a->YAxisMinorTickVisibilityOff();a->ZAxisMinorTickVisibilityOff();
        a->SetTickLocationToOutside();a->SetScreenSize(12*scale);
        a->SetLabelOffset(8*scale);double offset[2]={28*scale,28*scale};a->SetTitleOffset(offset);
        a->SetXLabelFormat("%.5g");a->SetYLabelFormat("%.5g");a->SetZLabelFormat("%.5g");
        a->GetXAxesLinesProperty()->SetColor(ink,ink,ink);
        a->GetYAxesLinesProperty()->SetColor(ink,ink,ink);
        a->GetZAxesLinesProperty()->SetColor(ink,ink,ink);
        a->GetXAxesGridlinesProperty()->SetColor(grid,grid,grid);
        a->GetYAxesGridlinesProperty()->SetColor(grid,grid,grid);
        a->GetZAxesGridlinesProperty()->SetColor(grid,grid,grid);
        for(int i=0;i<3;++i){a->GetTitleTextProperty(i)->SetColor(ink,ink,ink);
            a->GetLabelTextProperty(i)->SetColor(ink,ink,ink);
            a->GetTitleTextProperty(i)->ShadowOff();a->GetLabelTextProperty(i)->ShadowOff();
            a->GetTitleTextProperty(i)->BoldOff();a->GetLabelTextProperty(i)->BoldOff();}
        a->PickableOff();
    }
    auto* calibrated=rv.scientific_axes.GetPointer();
    calibrated->SetBounds(f.world_bounds.min.x,f.world_bounds.max.x,f.world_bounds.min.y,f.world_bounds.max.y,f.world_bounds.min.z,f.world_bounds.max.z);
    calibrated->SetXAxisRange(f.axis_min[0],f.axis_max[0]);calibrated->SetYAxisRange(f.axis_min[1],f.axis_max[1]);calibrated->SetZAxisRange(f.axis_min[2],f.axis_max[2]);
    // VTK9.3 adds a far grid-only axis for every direction when any grid is
    // enabled. A direction with DrawGridlines=false then paints ordinary
    // labels/titles instead of taking AxisActor's grid-only early return.
    // Preserve its stable edge selection and mask only the original grid ink.
    calibrated->SetDrawXGridlines(true);calibrated->SetDrawYGridlines(true);calibrated->SetDrawZGridlines(true);
    calibrated->GetXAxesGridlinesProperty()->SetOpacity(scientific_style(vp->view,"xgrid",1)!=0?1:0);
    calibrated->GetYAxesGridlinesProperty()->SetOpacity(scientific_style(vp->view,"ygrid",1)!=0?1:0);
    calibrated->GetZAxesGridlinesProperty()->SetOpacity(scientific_style(vp->view,"zgrid",1)!=0?1:0);
    calibrated->SetScreenSize(font);
    const bool explicitLabels=!vp->view->figure_axis_labels[0].empty()||!vp->view->figure_axis_labels[1].empty()||!vp->view->figure_axis_labels[2].empty();
    calibrated->SetLabelOffset(explicitLabels?std::max(8*scale,4*font):8*scale);
    double titleOffset[2]={explicitLabels?5*font:28*scale,explicitLabels?5*font:28*scale};calibrated->SetTitleOffset(titleOffset);
    for(int axis=0;axis<3;++axis){calibrated->GetTitleTextProperty(axis)->SetFontSize(int(scientific_style(vp->view,"axis_label_font_size",14*scale)));calibrated->GetLabelTextProperty(axis)->SetFontSize(int(scientific_style(vp->view,"font_size",12*scale)));}
    double gr=scientific_style(vp->view,"grid_r",grid),gg=scientific_style(vp->view,"grid_g",grid),gb=scientific_style(vp->view,"grid_b",grid);calibrated->GetXAxesGridlinesProperty()->SetColor(gr,gg,gb);calibrated->GetYAxesGridlinesProperty()->SetColor(gr,gg,gb);calibrated->GetZAxesGridlinesProperty()->SetColor(gr,gg,gb);
    calibrated->SetXTitle(f.axis_labels_utf8[0]);calibrated->SetYTitle(f.axis_labels_utf8[1]);calibrated->SetZTitle(f.axis_labels_utf8[2]);
    for(int axis=0;axis<3;++axis){
        const char* steps[]={"x_tick_step","y_tick_step","z_tick_step"};
        // CubeAxes' first BuildAxes computes text scales from its generated
        // label subset. Initialize it with full numeric strings: a thinned
        // subset can otherwise sample only empty strings and poison its layout.
        const auto& labels=scientific_style(vp->view,steps[axis],0)>0?
            vp->view->figure_axis_labels[axis]:axisLabels[axis];
        if(labels.empty()){calibrated->SetAxisLabels(axis,nullptr);continue;}
        vtkNew<vtkStringArray> values;for(const auto& label:labels)values->InsertNextValue(label);
        // CubeAxes sizes its text before the calibrated actors receive their
        // exact labels. Keep its sizing fallback out of the retained ticks.
        if(labels.size()==1)values->InsertNextValue(labels.front());
        calibrated->SetAxisLabels(axis,values);
    }

    static_cast<gx3de_scientific_axes*>(calibrated)->presentation_labels=axisLabels;
    static_cast<gx3de_scientific_axes*>(calibrated)->source_view=vp->view;
    static_cast<gx3de_scientific_axes*>(calibrated)->annotation_renderer=annotationRenderer;
    if(!legendLayoutFits)static_cast<gx3de_scientific_axes*>(calibrated)->layout_error=
        "Scientific legend and axes cannot fit the viewport; enlarge the Plot or reduce the declared legend font";
    rv.scientific_axes->SetVisibility(f.axes_grid_visible);
    fr->AddActor(rv.scientific_axes);
    auto text=[&](const char* value,double x,double y,int size,bool scalarTitle,bool isLegend=false){
        if(!value||!value[0])return;
        vtkNew<vtkTextActor> t;t->SetInput(value);
        t->SetPosition(x*vp->width,y*vp->height);
        auto* p=t->GetTextProperty();p->SetColor(ink,ink,ink);p->SetFontSize(int(size*scale));
        p->ShadowOff();p->BoldOff();p->ItalicOff();p->SetFontFamilyToArial();p->SetJustificationToCentered();p->SetVerticalJustificationToCentered();
        if (scalarTitle) {
            // Check horizontal glyph advances before rotating the colorbar title.
            if (!scientific_title_select_font(vtkTextRenderer::GetInstance(), p, value)) {
                static_cast<gx3de_scientific_axes*>(calibrated)->layout_error =
                    "Native3D cannot draw the complete scientific colorbar title: " + std::string(value);
                return;
            }
            p->SetOrientation(90);
        }
        if(isLegend){int alignment=int(scientific_style(vp->view,"legend_alignment",1));if(alignment==0)p->SetJustificationToLeft();else if(alignment==2)p->SetJustificationToRight();if(scientific_style(vp->view,"legend_background",0)!=0){p->SetBackgroundColor(scientific_style(vp->view,"legend_background_r",1),scientific_style(vp->view,"legend_background_g",1),scientific_style(vp->view,"legend_background_b",1));p->SetBackgroundOpacity(1);}if(scientific_style(vp->view,"legend_border",0)!=0){p->FrameOn();p->SetFrameColor(scientific_style(vp->view,"legend_border_r",.5),scientific_style(vp->view,"legend_border_g",.5),scientific_style(vp->view,"legend_border_b",.5));}}
        if(isLegend){
            static_cast<gx3de_scientific_axes*>(calibrated)->legend_actor=t;
            double box[4];t->GetBoundingBox(annotationRenderer,box);
            const auto* offset=t->GetPositionCoordinate()->GetComputedDisplayValue(annotationRenderer);
            const auto* origin=annotationRenderer->GetOrigin();const auto* size=annotationRenderer->GetSize();
            double left=origin[0]+1,bottom=origin[1]+1,right=origin[0]+size[0]-1,top=origin[1]+size[1]-1;
            if(int(scientific_style(vp->view,"legend_placement",0))==1){
                left=origin[0]+sx*size[0]+1;bottom=origin[1]+sy*size[1]+1;
                right=origin[0]+(sx+sw)*size[0]-1;top=origin[1]+(sy+sh)*size[1]-1;
            }
            if(box[1]-box[0]>right-left||box[3]-box[2]>top-bottom)
                static_cast<gx3de_scientific_axes*>(calibrated)->layout_error=
                    "Scientific legend cannot fit the viewport; enlarge the Plot or reduce the declared legend font";
            else{
                const double dx=std::max(left-box[0]-offset[0],std::min(0.,right-box[1]-offset[0]));
                const double dy=std::max(bottom-box[2]-offset[1],std::min(0.,top-box[3]-offset[1]));
                if(dx||dy){const auto* position=t->GetPosition();t->SetPosition(position[0]+dx,position[1]+dy);}
            }
        }
        annotationRenderer->AddActor2D(t);
    };
    const double titleFont=scientific_style(vp->view,"title_font_size",18*scale);
    const double legendFont=scientific_style(vp->view,"legend_font_size",12*scale);
    // The automatic legend uses the existing top annotation band rather than
    // the projected X-title row. An explicitly requested legend_y is retained.
    double legendX=scientific_style(vp->view,"legend_x",.45);
    double legendY=scientific_style(vp->view,"legend_y",.95-(titleFont/2+legendFont/2+8*scale)/std::max(1u,vp->height));
    const int placement=int(scientific_style(vp->view,"legend_placement",0));
    if(f.legend_utf8[0]&&placement>=1&&placement<=5){
        double width,height;scientific_legend_size(vp->view,vp->width,vp->height,width,height);
        const double margin=scientific_style(vp->view,"legend_margin_px",12);
        const int alignment=int(scientific_style(vp->view,"legend_external_alignment",1));
        if(placement==1){
            const double horizontal=(width/2+margin)/vp->width,vertical=(height/2+margin)/vp->height;
            legendX=legendX<.4?sx+horizontal:legendX>.6?sx+sw-horizontal:sx+sw/2;
            legendY=legendY<.4?sy+vertical:legendY>.6?sy+sh-vertical:sy+sh/2;
        }else if(placement==2||placement==3){
            legendX=alignment==0?sx+width/(2*vp->width):alignment==2?sx+sw-width/(2*vp->width):sx+sw/2;
            legendY=placement==2?(height/2+margin)/vp->height:.95-(titleFont/2+height/2+margin)/vp->height;
        }else{
            legendX=placement==4?sx-(width/2+margin)/vp->width:sx+sw+(width/2+margin)/vp->width;
            legendY=alignment==0?sy+sh-height/(2*vp->height):alignment==2?sy+height/(2*vp->height):sy+sh/2;
        }
    }
    text(f.title_utf8,.45,.95,int(titleFont/scale),false);
    const auto legendText=scientific_legend_text(vp->view,vp->width,vp->height);
    text(legendText.c_str(),legendX,legendY,int(legendFont/scale),false,true);
    if(f.colorbar_visible){
        vtkNew<vtkLookupTable> lut;lut->SetNumberOfTableValues(f.palette_count);
        lut->SetRange(f.scalar_min,f.scalar_max);lut->Build();
        for(uint32_t i=0;i<f.palette_count;++i){const auto rgb=f.palette[i];lut->SetTableValue(i,rgb.r,rgb.g,rgb.b,1);}
        vtkNew<vtkScalarBarActor> bar;bar->SetLookupTable(lut);bar->SetTitle("");
        bar->SetPosition(.84,.20);bar->SetWidth(.10);bar->SetHeight(.57);
        bar->SetNumberOfLabels(6);bar->SetLabelFormat("%.5g");bar->SetMaximumNumberOfColors(f.palette_count);
        bar->GetLabelTextProperty()->SetColor(ink,ink,ink);bar->GetLabelTextProperty()->ShadowOff();bar->GetLabelTextProperty()->BoldOff();bar->GetLabelTextProperty()->ItalicOff();bar->GetLabelTextProperty()->SetFontSize(int(14*scale));
        bar->UnconstrainedFontSizeOn();bar->SetBarRatio(.30);bar->SetTextPad(int(5*scale));
        annotationRenderer->AddActor2D(bar);text(f.scalar_label_utf8,.974,.485,14,true);
    }
}
static bool renderer_dimensions_representable(uint32_t width,uint32_t height) {
    if(width>std::numeric_limits<int>::max()||height>std::numeric_limits<int>::max())return false;
    return uint64_t(width)*height*4<=std::numeric_limits<std::ptrdiff_t>::max();
}

static gx3de_result renderer_rebuild(gx3de_target* target) {
    if(!target)return GX3DE_INVALID_ARGUMENT;
    if(std::this_thread::get_id()!=target->render_owner){
        target->diagnostic="render target used from a non-owner thread";
        target->invalidate_frame();return GX3DE_UNSUPPORTED;}
    target->diagnostic.clear();
    // A failed attempt never leaves pixels from a prior successful frame
    // readable as though they represented the current scene/view state.
    target->invalidate_frame();
    const uint64_t bytes=uint64_t(target->width)*target->height*4;
    const auto budget=target->engine->framebuffer_budget_bytes;
    if(budget&&bytes>budget){
        target->diagnostic="RGBA frame requires "+std::to_string(bytes)+
            " bytes, exceeding the configured "+std::to_string(budget)+" byte frame budget";
        return GX3DE_RANGE;}
    target->gpu_last_rejected_bytes=0;
    if(target->backend_preference==GX3DE_RENDER_BACKEND_D3D11){
        target->gpu_estimate_matches_render_key=false;
        target->gpu_estimated_bytes=renderer_gpu_estimate(target);
        if(target->gpu_budget_bytes!=GX3DE_GPU_BUDGET_AUTO&&
           !renderer_admit_gpu_estimate(target,0))return GX3DE_RANGE;
        for(auto* vp:target->viewports)if(vp->view->figure.enabled){target->diagnostic="Scientific figure axes/scalar bar require the VTK Native3D backend";return GX3DE_UNSUPPORTED;}
        for(auto* vp:target->viewports)for(auto* o:vp->view->scene->objects)if(o->scientific&&o->color_array>=0){
            uint32_t assoc=0;scientific_array_by_index(*o->scientific,static_cast<uint64_t>(o->color_array),&assoc);
            if(assoc==GX3DE_SCI_ASSOC_CELL){target->diagnostic="Cell-associated direct RGB requires the VTK Native3D backend";return GX3DE_UNSUPPORTED;}}

#ifdef _WIN32
        const auto rc=gx3de_d3d_render(target);
        if(rc!=GX3DE_OK)target->rgba.clear();
        return rc;
#else
        target->diagnostic="D3D11 presentation requires Windows";
        return GX3DE_UNSUPPORTED;
#endif
    }
#if !defined(_WIN32)
    if(!std::getenv("DISPLAY")){target->diagnostic="X11 DISPLAY is unset";
        return GX3DE_UNSUPPORTED;}
    if(const char* indirect=std::getenv("LIBGL_ALWAYS_INDIRECT"))
        if(indirect[0]=='1'){target->diagnostic=
            "indirect GLX requested; use an isolated direct/Mesa renderer process";
            return GX3DE_UNSUPPORTED;}
#endif
    try{
        const auto& state_key=renderer_static_state_key(target);
        PreparedBrepDisplayMeshes prepared_breps;
        if(!target->gpu_estimate_matches_render_key||target->render_key!=state_key){
            target->gpu_estimate_matches_render_key=false;
            const auto preparation=renderer_prepare_display_breps(target,prepared_breps);
            if(preparation!=GX3DE_OK)return preparation;
            target->gpu_estimated_bytes=renderer_gpu_estimate(target,&prepared_breps);
        }
        if(target->gpu_budget_bytes!=GX3DE_GPU_BUDGET_AUTO&&
           !renderer_admit_gpu_estimate(target,0))return GX3DE_RANGE;
        renderer_detect_gl_vram(target);
        if(target->gl_max_texture_size&&target->largest_texture_side>target->gl_max_texture_size){
            target->diagnostic="Native3D surface texture side "+std::to_string(target->largest_texture_side)+
                " pixels exceeds the OpenGL device limit of "+std::to_string(target->gl_max_texture_size);
            return GX3DE_RANGE;
        }
        if((target->gl_max_texture_size&&target->largest_shadow_map_side>target->gl_max_texture_size)||
           (target->gl_max_framebuffer_width&&target->largest_shadow_map_side>target->gl_max_framebuffer_width)||
           (target->gl_max_framebuffer_height&&target->largest_shadow_map_side>target->gl_max_framebuffer_height)){
            target->diagnostic="Native3D shadow map side "+std::to_string(target->largest_shadow_map_side)+
                " pixels exceeds the OpenGL framebuffer or texture limit";
            return GX3DE_RANGE;
        }
        if(target->gl_max_framebuffer_width&&
           (target->width>target->gl_max_framebuffer_width||target->height>target->gl_max_framebuffer_height)){
            target->diagnostic="OpenGL device supports framebuffers up to "+
                std::to_string(target->gl_max_framebuffer_width)+" × "+
                std::to_string(target->gl_max_framebuffer_height)+" pixels";
            return GX3DE_RANGE;
        }
        if(target->gpu_budget_bytes==GX3DE_GPU_BUDGET_AUTO&&
           !renderer_admit_gpu_estimate(target,target->gl_dedicated_vram_bytes))return GX3DE_RANGE;
        if(target->window&&!target->rendered.empty()&&target->render_key==state_key){
            for(auto& rv:target->rendered){
                if(!rv.may_update_rigid_poses)continue;
                if(renderer_update_rigid_poses(rv)&&!renderer_refresh_instances(rv)){
                    target->render_key.clear();
                    break;
                }
            }
        }
        if(target->window&&!target->rendered.empty()&&target->render_key==state_key){
            for(auto& rv:target->rendered){const auto* vp=rv.viewport;
                auto* camera=rv.renderer->GetActiveCamera();const auto& c=vp->view->camera;
                camera->SetPosition(c.position.x,c.position.y,c.position.z);
                camera->SetFocalPoint(c.target.x,c.target.y,c.target.z);
                camera->SetViewUp(c.up.x,c.up.y,c.up.z);
                camera->SetViewAngle(c.vertical_fov_degrees);
                camera->SetClippingRange(c.near_clip,c.far_clip);
                camera->SetParallelProjection(c.orthographic);
                camera->SetParallelScale(vp->view->orthographic_height>0?
                    vp->view->orthographic_height*0.5:
                    length(sub(c.position,c.target))*
                    std::tan(c.vertical_fov_degrees*3.141592653589793/360.0));
                for(const auto& actor:rv.overlay_actors)rv.renderer->RemoveActor(actor);
                rv.overlay_actors.clear();
                rv.props.erase(std::remove_if(rv.props.begin(),rv.props.end(),
                    [](const gx3de_render_prop& prop){return prop.gizmo!=nullptr;}),
                    rv.props.end());
                const auto overlay_status=renderer_add_overlays(rv);
                if(overlay_status!=GX3DE_OK){target->render_key.clear();
                    target->diagnostic="overlay display budget exceeded";return overlay_status;}
                renderer_scientific_figure(target,rv);
                renderer_navcube(target,rv);
                renderer_orientation_indicator(target,rv);
            }
            auto rc=renderer_capture(target);
            if(rc!=GX3DE_OK)target->render_key.clear();
            else {target->gpu_estimate_matches_render_key=true;
                ++target->completed_frames;++target->geometry_reuse_frames;}
            return rc;
        }
        renderer_ensure_window(target);
        target->window->SetSize(int(target->width),int(target->height));
        target->window->SetMultiSamples(int(target->quality.msaa_samples));
        target->render_key.clear();
        target_release_viewport_renderers(target);
        target->rendered.reserve(target->viewports.size());
        target->glyph_mask_gpu_bytes=0;target->indirect_glyph_gpu_bytes=0;
        target->shadow_retained_depth_gpu_bytes=0;
        target->rgba.clear();
        uint64_t display_triangles=0;
        const auto prepared_meshes=renderer_prepare_display_meshes(target);
        for(auto* viewport:target->viewports){gx3de_render_viewport rv{};rv.viewport=viewport;
            rv.may_update_rigid_poses=renderer_can_update_rigid_poses(viewport->view->scene);
            rv.scene_pose_revision=viewport->view->scene->pose_revision;
            unsigned clipping_planes=viewport->view->clip_box.enabled?6u:0u;
            for(const auto& plane:viewport->view->clips)clipping_planes+=plane.enabled?1u:0u;
            if(clipping_planes>6){target->diagnostic=
                "VTK OpenGL supports at most 6 simultaneous clipping planes; disable planes or clip box";
                return GX3DE_UNSUPPORTED;}
            rv.renderer=viewport->view->scene->shadows_enabled&&
                target->engine->graphics.shadow_policy!=GX3DE_SHADOW_OFF?
                vtkSmartPointer<vtkRenderer>(vtkSmartPointer<gx3de_shadow_renderer>::New()):
                vtkSmartPointer<vtkRenderer>::New();
            const double W=target->width,H=target->height;
            rv.renderer->SetViewport(viewport->x/W,1.0-(viewport->y+viewport->height)/H,
                                     (viewport->x+viewport->width)/W,1.0-viewport->y/H);
            const auto& bg=viewport->view->background;
            rv.renderer->SetBackground(bg.bottom.r,bg.bottom.g,bg.bottom.b);
            rv.renderer->SetBackground2(bg.top.r,bg.top.g,bg.top.b);
            rv.renderer->SetGradientBackground(bg.gradient!=0);
            renderer_checkerboard(rv);
            rv.renderer->SetUseDepthPeeling(target->quality.transparency_mode==
                                            GX3DE_TRANSPARENCY_DEPTH_PEEL);
            rv.renderer->SetMaximumNumberOfPeels(target->engine->maximum_peels);
            rv.renderer->SetOcclusionRatio(0.1);
            rv.renderer->AutomaticLightCreationOff();rv.renderer->RemoveAllLights();
            if(viewport->view->lighting.enabled){for(uint32_t li=0;li<viewport->view->lighting.light_count;++li){
                const auto& light=viewport->view->lighting.lights[li];vtkNew<vtkLight> vtk_light;
                vtk_light->SetLightTypeToSceneLight();vtk_light->SetPositional(false);
                vtk_light->SetPosition(-light.direction.x,-light.direction.y,-light.direction.z);
                vtk_light->SetFocalPoint(0,0,0);
                vtk_light->SetColor(light.color.r,light.color.g,light.color.b);
                vtk_light->SetShadowAttenuation((viewport->view->shadow_light_mask>>li)&1u);
                vtk_light->SetIntensity(light.intensity);
                const auto& point=viewport->view->positional_lights[li];
                if(point.enabled){vtk_light->SetPositional(true);
                    vtk_light->SetPosition(point.position.x,point.position.y,point.position.z);
                    vtk_light->SetFocalPoint(0,0,0);vtk_light->SetConeAngle(180);
                    vtk_light->SetColor(point.color.r,point.color.g,point.color.b);
                    vtk_light->SetIntensity(point.intensity);
                    vtk_light->SetAttenuationValues(point.attenuation_constant,
                        point.attenuation_linear,point.attenuation_quadratic);}
                rv.renderer->AddLight(vtk_light);}}
            for(const auto* source:viewport->view->scene->scientific_lights){
                const auto& s=source->spec;if(!s.enabled||s.intensity<=0)continue;
                const auto color=scientific_light_rgb(s.wavelength_nm);
                vtkNew<vtkLight> vtk_light;vtk_light->SetLightTypeToSceneLight();
                vtk_light->SetPositional(true);
                vtk_light->SetPosition(s.position.x,s.position.y,s.position.z);
                vtk_light->SetFocalPoint(s.position.x+s.direction.x,
                    s.position.y+s.direction.y,s.position.z+s.direction.z);
                vtk_light->SetConeAngle(s.cone_angle_degrees);
                vtk_light->SetExponent(s.falloff_exponent);
                vtk_light->SetColor(color.r,color.g,color.b);
                vtk_light->SetIntensity(std::min(s.intensity,10.0));
                vtk_light->SetAttenuationValues(s.attenuation_constant,
                    s.attenuation_linear,s.attenuation_quadratic);
                vtk_light->SetShadowAttenuation(s.shadows_enabled?1.0:0.0);
                rv.renderer->AddLight(vtk_light);
            }
            auto* camera=rv.renderer->GetActiveCamera();const auto& c=viewport->view->camera;
            camera->SetPosition(c.position.x,c.position.y,c.position.z);
            camera->SetFocalPoint(c.target.x,c.target.y,c.target.z);
            camera->SetViewUp(c.up.x,c.up.y,c.up.z);
            camera->SetViewAngle(c.vertical_fov_degrees);
            camera->SetClippingRange(c.near_clip,c.far_clip);
            camera->SetParallelProjection(c.orthographic);
            camera->SetParallelScale(viewport->view->orthographic_height>0?
                viewport->view->orthographic_height*0.5:
                length(sub(c.position,c.target))*
                std::tan(c.vertical_fov_degrees*3.141592653589793/360.0));
            RendererMeshMappers mesh_mappers;
            const bool batch_candidates=renderer_batch_candidates(viewport->view);
            for(auto* object:viewport->view->scene->objects){
                if(!object->visible||object->opacity<=0)continue;
                bool replaced=false;for(auto* repeat:viewport->view->scene->repeats)
                    if(repeat->presentation_enabled&&repeat->source==object){replaced=true;break;}
                if(replaced)continue;
                if(object->mesh){std::string lod_error;
                    auto prepared=prepared_meshes.find(object->mesh.get());
                    auto mesh=prepared==prepared_meshes.end()?renderer_display_mesh(target,object,lod_error):prepared->second;
                    if(!mesh){target->diagnostic="display LOD derivation failed: "+lod_error;
                        return GX3DE_DEGENERATE;}
                    display_triangles+=mesh->triangles.size()/3;
                    if(display_triangles>target->engine->graphics.display_triangle_budget){target->diagnostic=
                        "configured display triangle budget exceeded";return GX3DE_RANGE;}
                    const auto& policy=target->engine->graphics;
                    const uint32_t level=target->interaction_active&&policy.interaction_lod_enabled?
                        policy.interaction_lod:policy.normal_lod;
                    const auto pose=world(object);
                    renderer_add_mesh_prop(rv,object,GX3DE_PICK_MESH,mesh,object->mesh.get(),pose,
                                           viewport->view,level>=GX3DE_LOD_HIGH,mesh_mappers,batch_candidates);
                    renderer_add_planar_textures(rv,object,pose,viewport->view);
                    rv.props.back().derived_lod=mesh!=object->mesh;}
#ifdef GX3DE_WITH_OCCT
                else if(object->brep){std::string error;
                    const auto prepared=prepared_breps.find(object->brep.get());
                    auto mesh=prepared==prepared_breps.end()?renderer_brep_display_mesh(target,object,error):prepared->second;
                    if(!mesh){
                        target->diagnostic="B-Rep display tessellation failed: "+error;
                        return GX3DE_DEGENERATE;}
                    display_triangles+=mesh->triangles.size()/3;if(display_triangles>target->engine->graphics.display_triangle_budget){
                        target->diagnostic="configured display triangle budget exceeded";return GX3DE_RANGE;}
                    const auto& policy=target->engine->graphics;
                    const uint32_t level=target->interaction_active&&policy.interaction_lod_enabled?
                        policy.interaction_lod:policy.normal_lod;
                    renderer_add_mesh_prop(rv,object,GX3DE_PICK_BREP_DISPLAY,mesh,object->brep.get(),
                                           world(object),viewport->view,level>=GX3DE_LOD_HIGH,mesh_mappers);}
#endif
                else if(object->scientific){auto rc=renderer_add_scientific(rv,object,
                    display_triangles,target->engine->graphics.display_triangle_budget);
                    if(rc!=GX3DE_OK){
                        if(target->diagnostic.empty())target->diagnostic=rc==GX3DE_RANGE?
                            "configured scientific display or triangle limit exceeded":
                            "scientific display data or vector sampling failed";
                        return rc;
                    }}
            }
            if(batch_candidates)renderer_batch_instances(rv);
            for(auto* cloud:viewport->view->scene->particle_clouds){
                if(!cloud->visible||cloud->style.opacity<=0)continue;
                if(cloud->particles.size()>(target->engine->graphics.display_triangle_budget-display_triangles)/20){
                    target->diagnostic="configured display triangle budget exceeded by particle cloud";
                    return GX3DE_RANGE;}
                display_triangles+=cloud->particles.size()*20;
                renderer_add_cloud(rv,cloud);
            }
            renderer_add_scientific_beams(rv);
            auto repeat_status=renderer_add_repeats(rv,display_triangles,
                target->engine->graphics.display_triangle_budget);
            if(repeat_status!=GX3DE_OK){target->diagnostic="repeated-component display budget exceeded";
                return repeat_status;}
            renderer_index_viewport_poses(rv);
            auto overlay_status=renderer_add_overlays(rv);
            if(overlay_status!=GX3DE_OK){target->diagnostic="overlay display budget exceeded";
                return overlay_status;}
            renderer_scientific_figure(target,rv);
            target->window->AddRenderer(rv.renderer);target->rendered.push_back(std::move(rv));
            renderer_navcube(target,target->rendered.back());
            renderer_orientation_indicator(target,target->rendered.back());
            if(viewport->view->scene->shadows_enabled&&
               target->engine->graphics.shadow_policy!=GX3DE_SHADOW_OFF)
                gx3de_shadow_renderer::SafeDownCast(target->rendered.back().renderer)
                    ->Configure(&target->rendered.back());
        }
        auto rc=renderer_capture(target);
        if(rc==GX3DE_OK){target->render_key=state_key;
            target->gpu_estimate_matches_render_key=true;
            ++target->completed_frames;++target->geometry_rebuild_frames;}
        else target->render_key.clear();
        return rc;
    }catch(const std::bad_alloc&){target->invalidate_frame();target->diagnostic="render out of memory";
        return GX3DE_OUT_OF_MEMORY;
    }catch(const std::exception& e){target->invalidate_frame();target->diagnostic=e.what();
        return GX3DE_DEGENERATE;}
}
