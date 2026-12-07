// SPDX-License-Identifier: GPL-3.0-or-later
// Experimental additive bridge over the existing public Native3D C ABI.
// No renderer, camera, scientific kernel, or persistent model implementation.
std::string sketchLayerId(const std::string& key,const std::string& layer) {
    return "sketch-resource/"+key+"/"+layer;
}
void createSketchActors(Tcl_Interp* ip,State& state,const std::string& key,SketchResource& resource,
                        uint64_t& remaining) {
    resource.points=0;
    const auto start=remaining;
    chargeGeometryWorkspace(remaining,1,sizeof(SketchResource)+key.size()+resource.revision.size());
    Tcl_DictSearch search;Tcl_Obj *name=nullptr,*layer=nullptr;int done=0;
    if(Tcl_DictObjFirst(ip,resource.layers,&search,&name,&layer,&done)!=TCL_OK)
        throw std::runtime_error("Invalid Sketch layer collection");
    try {
        while(!done) {
            const auto layerName=str(name);
            if(layerName.empty()||layerName.size()>128||field(ip,layer,"source_mode")!="memory_geometry"||
               !field(ip,layer,"texture").empty()||!field(ip,layer,"local_transform").empty())
                throw std::runtime_error("Sketch resources require native world curves");
            chargeGeometryWorkspace(remaining,1,sizeof(gx3de_object*)+sizeof(std::string)+layerName.size());
            uint64_t bytes=0,points=0;
            auto* object=memoryLines(ip,state.scene,layer,remaining,&bytes,&points);
            try {resource.objects.push_back(object);}
            catch(...) {gx3de_object_destroy(object);throw;}
            remaining-=bytes;
            resource.points+=points;
            state.add(ip,object,sketchLayerId(key,layerName),layer,
                resource.visible&&yes(field(ip,layer,"visible")),number(field(ip,layer,"opacity"),"opacity"));
            Tcl_DictObjNext(&search,&name,&layer,&done);
        }
    } catch(...) {Tcl_DictObjDone(&search);throw;}
    Tcl_DictObjDone(&search);
    resource.bytes=start-remaining;
}
void releaseSketchActors(State& state,SketchResource& resource) {
    for(auto* object:resource.objects) {
        if(state.selectionObject==object){check(gx3de_view_set_selection(state.view,nullptr),"retire Sketch selection anchor");state.selectionObject=nullptr;}
        if(state.gizmoObject==object) {
            if(state.gizmo)gx3de_gizmo_destroy(state.gizmo);
            state.gizmo=nullptr;state.gizmoObject=nullptr;state.gizmoLayer.clear();
        }
        state.objects.erase(std::remove_if(state.objects.begin(),state.objects.end(),
            [&](const auto& entry){return entry.first==object;}),state.objects.end());
        // The existing C ABI detaches all anchors/relationships safely.
        check(gx3de_object_destroy(object),"release derived Sketch actor");
    }
    resource.objects.clear();
}
void restoreSketchResources(Tcl_Interp* ip,State& state) {
    auto remaining=memoryGeometryWorkspace(state.modelResources);
    for(auto& item:state.sketchResources) {
        createSketchActors(ip,state,item.first,*item.second,remaining);++state.sketchReplays;
    }
}
int sketchResources(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj*const args[]) {
    if(argc!=4){Tcl_WrongNumArgs(ip,1,args,"sync changes PNG | status {} {} ");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    try {
        const auto operation=str(args[1]);
        if(operation!="sync"&&operation!="status")throw std::runtime_error("Unknown Sketch resource operation");
        uint64_t changed=0,reused=0;
        const auto begin=std::chrono::steady_clock::now();
        if(operation=="sync") {
            if(!state.scene||!state.viewport||!state.target)throw std::runtime_error("Render the owning scene before admitting Sketch resources");
            std::map<std::string,std::unique_ptr<SketchResource>> pending;
            std::map<std::string,bool> visibility;
            std::vector<std::string> removals;
            Tcl_DictSearch search;Tcl_Obj *keyObj=nullptr,*spec=nullptr;int done=0;
            if(Tcl_DictObjFirst(ip,args[2],&search,&keyObj,&spec,&done)!=TCL_OK)throw std::runtime_error("Invalid Sketch changes");
            try {
                while(!done) {
                    const auto key=str(keyObj);
                    if(key.empty()||key.size()>128||key.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-")!=std::string::npos)
                        throw std::runtime_error("Invalid opaque Sketch resource identity");
                    auto old=state.sketchResources.find(key);
                    int members=0;
                    if(Tcl_DictObjSize(nullptr,spec,&members)!=TCL_OK&&str(spec)=="remove") {
                        removals.push_back(key);
                    } else {
                        const auto revision=field(ip,spec,"revision");
                        if(revision.empty()||revision.size()>256)throw std::runtime_error("Sketch display revision is required");
                        const bool visible=yes(field(ip,spec,"visible"));
                        if(old!=state.sketchResources.end()&&old->second->revision==revision) {
                            visibility[key]=visible;++reused;
                        } else {
                            auto item=std::make_unique<SketchResource>();item->layers=get(ip,spec,"layers");
                            if(!item->layers)throw std::runtime_error("New Sketch revision requires layers");
                            Tcl_IncrRefCount(item->layers);item->revision=revision;item->visible=visible;
                            pending.emplace(key,std::move(item));
                        }
                    }
                    Tcl_DictObjNext(&search,&keyObj,&spec,&done);
                }
            } catch(...) {Tcl_DictObjDone(&search);throw;}
            Tcl_DictObjDone(&search);
            // Charge the staging peak while previous visible actors remain live.
            auto remaining=memoryGeometryWorkspace(state.modelResources);
            for(const auto& item:state.sketchResources)
                remaining-=std::min(remaining,item.second->bytes);
            try {for(auto& item:pending)createSketchActors(ip,state,item.first,*item.second,remaining);}
            catch(...) {for(auto& item:pending)releaseSketchActors(state,*item.second);throw;}
            for(const auto& key:removals) {
                auto found=state.sketchResources.find(key);if(found==state.sketchResources.end())continue;
                releaseSketchActors(state,*found->second);state.sketchResources.erase(found);++changed;
            }
            for(auto& item:pending) {
                auto found=state.sketchResources.find(item.first);
                if(found!=state.sketchResources.end())releaseSketchActors(state,*found->second);
                state.sketchResources[item.first]=std::move(item.second);++changed;
            }
            for(const auto& item:visibility) {
                auto& resource=*state.sketchResources.at(item.first);
                if(resource.visible!=item.second) {
                    resource.visible=item.second;Tcl_DictSearch rows;Tcl_Obj *name=nullptr,*layer=nullptr;int end=0;size_t i=0;
                    Tcl_DictObjFirst(ip,resource.layers,&rows,&name,&layer,&end);
                    while(!end){check(gx3de_object_set_visible(resource.objects.at(i++),item.second&&yes(field(ip,layer,"visible"))),"show Sketch resource");Tcl_DictObjNext(&rows,&name,&layer,&end);}
                    Tcl_DictObjDone(&rows);++changed;
                }
            }
            state.sketchUpdates+=changed;state.sketchReuses+=reused;
            if(!str(args[3]).empty()) {
                checkRender(state.target,gx3de_target_render(state.target),"render resident Sketches");
                check(presentationPng(state,str(args[3]).c_str()),"write resident Sketch frame");
            }
        }
        uint64_t points=0,bytes=0,actors=0;
        for(const auto& item:state.sketchResources){points+=item.second->points;bytes+=item.second->bytes;actors+=item.second->objects.size();}
        Tcl_Obj* reply=Tcl_NewDictObj();
        Tcl_Obj* identities=Tcl_NewDictObj();
        for(const auto& item:state.sketchResources) {
            auto* row=Tcl_NewDictObj();put(ip,row,"revision",Tcl_NewStringObj(item.second->revision.c_str(),-1));
            put(ip,row,"visible",Tcl_NewBooleanObj(item.second->visible));
            put(ip,identities,item.first.c_str(),row);
        }
        put(ip,reply,"resource_states",identities);
        put(ip,reply,"resources",Tcl_NewWideIntObj(state.sketchResources.size()));put(ip,reply,"actors",Tcl_NewWideIntObj(actors));
        put(ip,reply,"points",Tcl_NewWideIntObj(points));
        put(ip,reply,"model_bytes",Tcl_NewWideIntObj(bytes));
        put(ip,reply,"model_budget",Tcl_NewWideIntObj(state.modelResources.mesh_memory_bytes));
        put(ip,reply,"updates",Tcl_NewWideIntObj(state.sketchUpdates));put(ip,reply,"reuses",Tcl_NewWideIntObj(state.sketchReuses));put(ip,reply,"replays",Tcl_NewWideIntObj(state.sketchReplays));
        put(ip,reply,"changed",Tcl_NewWideIntObj(changed));put(ip,reply,"camera_unchanged",Tcl_NewIntObj(1));
        put(ip,reply,"elapsed_us",Tcl_NewWideIntObj(std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-begin).count()));
        Tcl_SetObjResult(ip,reply);return TCL_OK;
    } catch(const std::exception& exception) {Tcl_SetObjResult(ip,Tcl_NewStringObj(exception.what(),-1));return TCL_ERROR;}
}
