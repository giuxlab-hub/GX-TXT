// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef __linux__
extern "C++" {
namespace {
using EglHandle=void*;
using EglProc=void(*)();
using GlxDrawable=unsigned long;

struct EglDispatch {
    template<class T> static T symbol(void* library,const char* name){
        return library?reinterpret_cast<T>(dlsym(library,name)):nullptr;
    }
    void* egl=dlopen("libEGL.so.1",RTLD_LAZY|RTLD_LOCAL);
    EglProc (*get_proc)(const char*)=symbol<decltype(get_proc)>(egl,"eglGetProcAddress");
    template<class T> T extension(const char* name){
        return get_proc?reinterpret_cast<T>(get_proc(name)):nullptr;
    }
    unsigned (*devices)(int,EglHandle*,int*)=extension<decltype(devices)>("eglQueryDevicesEXT");
    const char* (*device_string)(EglHandle,int)=extension<decltype(device_string)>("eglQueryDeviceStringEXT");
    EglHandle (*platform)(unsigned,EglHandle,const int*)=extension<decltype(platform)>("eglGetPlatformDisplayEXT");
    unsigned (*initialize)(EglHandle,int*,int*)=symbol<decltype(initialize)>(egl,"eglInitialize");
    unsigned (*choose)(EglHandle,const int*,EglHandle*,int,int*)=symbol<decltype(choose)>(egl,"eglChooseConfig");
    unsigned (*bind)(unsigned)=symbol<decltype(bind)>(egl,"eglBindAPI");
    unsigned (*query_api)()=symbol<decltype(query_api)>(egl,"eglQueryAPI");
    EglHandle (*create_context)(EglHandle,EglHandle,EglHandle,const int*)=symbol<decltype(create_context)>(egl,"eglCreateContext");
    EglHandle (*create_surface)(EglHandle,EglHandle,const int*)=symbol<decltype(create_surface)>(egl,"eglCreatePbufferSurface");
    unsigned (*make_current)(EglHandle,EglHandle,EglHandle,EglHandle)=symbol<decltype(make_current)>(egl,"eglMakeCurrent");
    EglHandle (*current)()=symbol<decltype(current)>(egl,"eglGetCurrentContext");
    EglHandle (*current_display)()=symbol<decltype(current_display)>(egl,"eglGetCurrentDisplay");
    EglHandle (*current_surface)(int)=symbol<decltype(current_surface)>(egl,"eglGetCurrentSurface");
    unsigned (*destroy_context)(EglHandle,EglHandle)=symbol<decltype(destroy_context)>(egl,"eglDestroyContext");
    unsigned (*destroy_surface)(EglHandle,EglHandle)=symbol<decltype(destroy_surface)>(egl,"eglDestroySurface");
    unsigned (*terminate)(EglHandle)=symbol<decltype(terminate)>(egl,"eglTerminate");

    void* glx=dlopen("libGLX.so.0",RTLD_LAZY|RTLD_LOCAL);
    void* (*glx_context)()=symbol<decltype(glx_context)>(glx,"glXGetCurrentContext");
    void* (*glx_display)()=symbol<decltype(glx_display)>(glx,"glXGetCurrentDisplay");
    GlxDrawable (*glx_drawable)()=symbol<decltype(glx_drawable)>(glx,"glXGetCurrentDrawable");
    GlxDrawable (*glx_read_drawable)()=symbol<decltype(glx_read_drawable)>(glx,"glXGetCurrentReadDrawable");
    int (*glx_make_current)(void*,GlxDrawable,GlxDrawable,void*)=
        symbol<decltype(glx_make_current)>(glx,"glXMakeContextCurrent");

    bool available()const{
        return devices&&device_string&&platform&&initialize&&choose&&bind&&query_api&&
            create_context&&create_surface&&make_current&&current&&current_display&&
            current_surface&&destroy_context&&destroy_surface&&terminate;
    }
};

static EglDispatch& egl_dispatch(){static EglDispatch dispatch;return dispatch;}
static thread_local EglHandle current_native3d_egl=nullptr;

struct CurrentOpenGLContext {
    EglHandle display=nullptr,context=nullptr,draw=nullptr,read=nullptr;
    GlxDrawable glx_draw=0,glx_read=0;
    unsigned egl_api=0;
    bool egl=false;
    bool native3d=false;

    static CurrentOpenGLContext get(){
        auto& api=egl_dispatch();
        CurrentOpenGLContext state;
        if(api.current)state.context=api.current();
        if(state.context){
            state.egl=true;
            state.egl_api=api.query_api();
            state.display=api.current_display();
            state.draw=api.current_surface(0x3059); // EGL_DRAW
            state.read=api.current_surface(0x305a); // EGL_READ
            state.native3d=state.context==current_native3d_egl;
        }else if(api.glx_context&&api.glx_display&&api.glx_drawable&&
                 api.glx_read_drawable&&api.glx_make_current){
            state.context=api.glx_context();
            if(state.context){
                state.display=api.glx_display();
                state.glx_draw=api.glx_drawable();
                state.glx_read=api.glx_read_drawable();
            }
        }
        return state;
    }

    void clear()const{
        if(!context)return;
        auto& api=egl_dispatch();
        if(egl)api.make_current(display,nullptr,nullptr,nullptr);
        else api.glx_make_current(display,0,0,nullptr);
        current_native3d_egl=nullptr;
    }

    void restore()const{
        const auto active=get();
        if(active.context==context&&active.egl==egl)return;
        active.clear();
        if(!context)return;
        auto& api=egl_dispatch();
        if(egl){
            if(egl_api)api.bind(egl_api);
            if(api.make_current(display,draw,read,context)&&native3d)current_native3d_egl=context;
        }else api.glx_make_current(display,glx_draw,glx_read,context);
    }
};

struct DeviceEglDisplay {
    EglHandle display=nullptr;
    ~DeviceEglDisplay(){if(display)egl_dispatch().terminate(display);}

    static std::shared_ptr<DeviceEglDisplay> find(){
        static std::mutex mutex;
        static std::weak_ptr<DeviceEglDisplay> shared;
        std::lock_guard<std::mutex> guard(mutex);
        if(auto existing=shared.lock())return existing;
        auto& api=egl_dispatch();
        int count=0;
        if(!api.available()||!api.devices(0,nullptr,&count)||count<=0)return {};
        std::vector<EglHandle> devices(count);
        if(!api.devices(count,devices.data(),&count))return {};
        auto result=std::make_shared<DeviceEglDisplay>();
        for(int i=0;i<count;++i){
            const auto extensions=api.device_string(devices[i],0x3055); // EGL_EXTENSIONS
            if(!extensions||std::strstr(extensions,"EGL_MESA_device_software"))continue;
            const auto display=api.platform(0x313f,devices[i],nullptr); // EGL_PLATFORM_DEVICE_EXT
            if(!display||!api.initialize(display,nullptr,nullptr))continue;
            if(result->display){
                // Leave adapter selection to the host when several are usable.
                api.terminate(display);
                return {};
            }
            result->display=display;
        }
        if(!result->display)return {};
        shared=result;
        return result;
    }
};

struct DeviceEglContext {
    std::shared_ptr<DeviceEglDisplay> owner;
    EglHandle context=nullptr,surface=nullptr;
    CurrentOpenGLContext before_destruction;
    bool restore_on_destroy=false;
    ~DeviceEglContext(){
        if(!owner)return;
        auto& api=egl_dispatch();
        if(context&&api.current()==context)CurrentOpenGLContext::get().clear();
        if(surface)api.destroy_surface(owner->display,surface);
        if(context)api.destroy_context(owner->display,context);
        if(restore_on_destroy)before_destruction.restore();
    }
};

class gx3de_egl_window final : private DeviceEglContext,public vtkGenericOpenGLRenderWindow {
public:
    static gx3de_egl_window* New(){return new gx3de_egl_window;}
    vtkTypeMacro(gx3de_egl_window,vtkGenericOpenGLRenderWindow);

    bool Connect(){
        owner=DeviceEglDisplay::find();
        if(!owner)return false;
        auto& api=egl_dispatch();
        const auto previous=CurrentOpenGLContext::get();
        const unsigned old_api=api.query_api();
        const int setup[]={0x3033,1,0x3040,8,0x3024,8,0x3023,8,0x3022,8,0x3021,8,0x3025,24,0x3038};
        const int profile[]={0x3098,4,0x30fb,5,0x30fd,1,0x3038};
        const int dimensions[]={0x3057,1,0x3056,1,0x3038};
        EglHandle config=nullptr;
        int count=0;
        if(!api.choose(owner->display,setup,&config,1,&count)||!count||!api.bind(0x30a2))return false;
        context=api.create_context(owner->display,config,nullptr,profile);
        surface=api.create_surface(owner->display,config,dimensions);
        if(context&&surface){
            Initialize();
            previous.restore();
        }
        api.bind(old_api);
        return this->Initialized;
    }

    void Initialize() override{MakeCurrent();if(!this->Initialized&&IsCurrent())OpenGLInit();}
    void OpenGLInit() override{this->vtkOpenGLRenderWindow::OpenGLInit();}
    void OpenGLInitContext() override{
        this->ContextCreationTime.Modified();
        if(this->Initialized)return;
        const auto status=glewInit();
        // The GLVND loader can initialize OpenGL without an X11 display.
        if((status!=GLEW_OK&&status!=GLEW_ERROR_NO_GLX_DISPLAY)||!GLEW_VERSION_4_5)return;
        this->GlewInitValid=true;
        this->Initialized=true;
        GLfloat range[2]{};
        glGetFloatv(GL_ALIASED_LINE_WIDTH_RANGE,range);
        this->MaximumHardwareLineWidth=range[1];
    }
    void MakeCurrent() override{
        if(!context||!surface||IsCurrent())return;
        auto& api=egl_dispatch();
        const auto previous=CurrentOpenGLContext::get();
        if(previous.context&&(!previous.egl||previous.display!=owner->display))previous.clear();
        api.bind(0x30a2); // EGL_OPENGL_API
        if(api.make_current(owner->display,surface,surface,context))current_native3d_egl=context;
        else previous.restore();
    }
    bool IsCurrent() override{return context&&egl_dispatch().current()==context;}
    int SupportsOpenGL() override{return this->Initialized;}
    vtkTypeBool IsDirect() override{return this->Initialized;}
    void PushContext() override{saved.push_back(CurrentOpenGLContext::get());MakeCurrent();}
    void PopContext() override{
        if(saved.empty())return;
        const auto previous=saved.back();
        saved.pop_back();
        previous.restore();
    }
    void Render() override{
        Initialize();
        if(this->Initialized&&IsCurrent())this->vtkOpenGLRenderWindow::Render();
    }
protected:
    ~gx3de_egl_window() override{
        if(!this->Initialized)return;
        restore_on_destroy=true;
        before_destruction=CurrentOpenGLContext::get();
        if(before_destruction.context==context)before_destruction={};
        MakeCurrent();
    }
private:
    std::vector<CurrentOpenGLContext> saved;
};

static void renderer_leave_device_context(vtkRenderWindow* next){
    if(!current_native3d_egl||gx3de_egl_window::SafeDownCast(next))return;
    if(egl_dispatch().current()==current_native3d_egl)CurrentOpenGLContext::get().clear();
    else current_native3d_egl=nullptr;
}
}
}
#endif
