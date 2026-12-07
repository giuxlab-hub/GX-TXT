// SPDX-License-Identifier: GPL-3.0-only
// Presentation copies belong to this renderer. Retained source actors and
// their Scientific Dataset payloads remain intact across all display changes.
struct DisplayRule {
    bool hidden=false, highlighted=false;
    std::vector<uint64_t> hiddenCells, highlightedCells;
    bool useMask=false;
    gx3de_rgb maskColor{};
};
constexpr gx3de_rgb displayAccent{0.12,0.87,1.0};

std::vector<uint64_t> displayCellIds(Tcl_Interp* ip,Tcl_Obj* value) {
    if(!value)return {};
    int count=0;Tcl_Obj** entries=nullptr;
    if(Tcl_ListObjGetElements(ip,value,&count,&entries)!=TCL_OK)
        throw std::runtime_error("Expected a list of logical cell identifiers");
    std::vector<uint64_t> ids;
    for(int i=0;i<count;++i)ids.push_back(integer(str(entries[i]),"logical cell ID"));
    std::sort(ids.begin(),ids.end());
    return ids;
}

std::unique_ptr<DisplayMesh> cacheDisplayMesh(const DisplayObject& base) {
    auto mesh=std::make_unique<DisplayMesh>();
    gx3de_scientific_info info{};info.struct_size=sizeof info;
    check(gx3de_scientific_info_get(base.original,&info),"read retained display surface");
    auto readArray=[&](uint64_t index,uint32_t components,std::vector<double>& values) {
        values.resize(info.cell_count*components);
        uint64_t required=0;
        check(gx3de_scientific_array_values(base.original,index,0,info.cell_count,
            values.data(),values.size(),&required),"read retained cell presentation array");
        if(required!=values.size())throw std::runtime_error("Invalid cell presentation array");
    };
    uint64_t index=0;
    check(gx3de_scientific_array_find(base.original,GX3DE_SCI_ASSOC_CELL,"logical_cell_id",&index),
        "find retained logical cell identifiers");
    readArray(index,1,mesh->logicalIds);
    int64_t colors=-1;
    check(gx3de_scientific_color_array_get(base.original,&colors),"read retained color role");
    if(colors>=0)readArray(uint64_t(colors),3,mesh->colors);
    if(gx3de_scientific_array_find(base.original,GX3DE_SCI_ASSOC_CELL,"assembly_mask",&index)==GX3DE_OK)
        readArray(index,1,mesh->mask);
    mesh->points.resize(info.point_count);
    for(size_t i=0;i<mesh->points.size();++i)
        check(gx3de_scientific_point(base.original,i,0,&mesh->points[i]),"read retained surface point");
    mesh->cells.reserve(info.cell_count);
    for(size_t i=0;i<info.cell_count;++i) {
        gx3de_scientific_cell_info cell{};cell.struct_size=sizeof cell;
        check(gx3de_scientific_cell_info_get(base.original,i,&cell),"read retained surface cell");
        // The VTP reader reports four-vertex PolyData faces as VTK_QUAD,
        // which the public cell enum groups with other cell types.
        if(cell.type==GX3DE_SCI_CELL_OTHER&&cell.point_count==4)cell.type=GX3DE_SCI_CELL_POLYGON;
        mesh->cells.push_back({cell.type,mesh->indices.size(),size_t(cell.point_count)});
        for(size_t j=0;j<cell.point_count;++j) {
            uint64_t point=0;
            check(gx3de_scientific_cell_point_id(base.original,i,j,&point),"read retained connectivity");
            mesh->indices.push_back(point);
        }
    }
    return mesh;
}

gx3de_object* deriveDisplayMesh(State& state,DisplayObject& base,const DisplayRule& rule) {
    if(!base.mesh)base.mesh=cacheDisplayMesh(base);
    const auto& mesh=*base.mesh;
    // A view change that does not affect a single cell reuses the original actor.
    if(!rule.useMask&&std::none_of(mesh.logicalIds.begin(),mesh.logicalIds.end(),[&](double id) {
        return std::binary_search(rule.hiddenCells.begin(),rule.hiddenCells.end(),uint64_t(id))||
               std::binary_search(rule.highlightedCells.begin(),rule.highlightedCells.end(),uint64_t(id));
    }))return base.original;
    std::vector<gx3de_scientific_cell_input> cells;
    std::vector<gx3de_vec3> points;
    std::vector<uint64_t> indices, pointMap(mesh.points.size(),UINT64_MAX);
    std::vector<double> ids, colors;
    cells.reserve(mesh.cells.size());
    indices.reserve(mesh.indices.size());
    for(size_t i=0;i<mesh.cells.size();++i) {
        const uint64_t id=uint64_t(mesh.logicalIds[i]);
        if(std::binary_search(rule.hiddenCells.begin(),rule.hiddenCells.end(),id))continue;
        const auto& cell=mesh.cells[i];
        const size_t first=indices.size();
        for(size_t j=0;j<cell.count;++j) {
            const uint64_t original=mesh.indices[cell.first+j];
            auto& mapped=pointMap[original];
            if(mapped==UINT64_MAX) {mapped=points.size();points.push_back(mesh.points[original]);}
            indices.push_back(mapped);
        }
        cells.push_back({sizeof(gx3de_scientific_cell_input),cell.type,indices.data()+first,cell.count,{}});
        ids.push_back(mesh.logicalIds[i]);
        auto color=base.style.color;
        if(!mesh.colors.empty())color={mesh.colors[3*i],mesh.colors[3*i+1],mesh.colors[3*i+2]};
        if(rule.useMask&&!mesh.mask.empty()&&mesh.mask[i]!=0)color=rule.maskColor;
        if(std::binary_search(rule.highlightedCells.begin(),rule.highlightedCells.end(),id)) {
            // Tint the real surface and keep its copper, silkscreen and body details visible.
            color={0.28*color.r+0.72*displayAccent.r,0.28*color.g+0.72*displayAccent.g,
                   0.28*color.b+0.72*displayAccent.b};
        }
        colors.insert(colors.end(),{color.r,color.g,color.b});
    }
    if(cells.empty())return nullptr;
    const gx3de_scientific_array_input arrays[]={
        {sizeof(gx3de_scientific_array_input),GX3DE_SCI_ASSOC_CELL,1,0,"logical_cell_id",ids.data(),ids.size(),{}},
        {sizeof(gx3de_scientific_array_input),GX3DE_SCI_ASSOC_CELL,3,0,"display_rgb",colors.data(),ids.size(),{}}};
    gx3de_scientific_polydata_spec spec{};
    spec.struct_size=sizeof spec;
    spec.points=points.data();spec.point_count=points.size();
    spec.cells=cells.data();spec.cell_count=cells.size();spec.arrays=arrays;spec.array_count=2;
    gx3de_object* object=nullptr;
    check(gx3de_scientific_create_polydata(state.scene,&spec,&object),"create retained presentation surface");
    try {
        uint64_t rgbIndex=0;
        check(gx3de_scientific_array_find(object,GX3DE_SCI_ASSOC_CELL,"display_rgb",&rgbIndex),"find presentation color array");
        check(gx3de_scientific_color_array_set(object,rgbIndex),"set presentation cell colors");
        gx3de_mat4 transform{};
        check(gx3de_object_get_transform(base.original,&transform),"read retained transform");
        check(gx3de_object_set_transform(object,&transform),"reuse retained transform");
        check(gx3de_object_style_set(object,&base.style),"reuse retained presentation style");
        check(gx3de_object_set_opacity(object,base.opacity),"reuse retained opacity");
        check(gx3de_object_set_visible(object,base.visible),"reuse retained visibility");
    }catch(...) {gx3de_object_destroy(object);throw;}
    return object;
}

int displayObjects(ClientData data,Tcl_Interp* ip,int argc,Tcl_Obj* const args[]) {
    if(argc!=3){Tcl_WrongNumArgs(ip,1,args,"layer_rules PNG");return TCL_ERROR;}
    auto& state=*static_cast<State*>(data);
    struct Change {size_t index;std::string key;gx3de_object* object;DisplayRule rule;};
    std::vector<Change> changes;
    try {
        if(!state.target)throw std::runtime_error("Render before changing retained object presentation");
        for(size_t i=0;i<state.objects.size();++i) {
            const auto& entry=state.objects[i];
            auto* values=get(ip,args[1],entry.second.c_str());
            const std::string key=values?str(values):"";
            auto base=state.displayedObjects.find(i);
            if(base==state.displayedObjects.end()) {
                if(!values)continue;
                DisplayObject item;
                item.original=entry.first;
                item.style.struct_size=sizeof item.style;
                check(gx3de_object_style_get(item.original,&item.style),"read retained layer style");
                check(gx3de_object_get_visible(item.original,&item.visible),"read retained layer visibility");
                check(gx3de_object_get_opacity(item.original,&item.opacity),"read retained layer opacity");
                gx3de_scientific_color_array_get(item.original,&item.colorArray);
                base=state.displayedObjects.emplace(i,std::move(item)).first;
            }
            auto& item=base->second;
            if(item.applied==key)continue;
            DisplayRule rule;
            if(values) {
                rule.hidden=yes(field(ip,values,"hidden"));
                rule.highlighted=yes(field(ip,values,"highlighted"));
                rule.hiddenCells=displayCellIds(ip,get(ip,values,"hidden_cells"));
                rule.highlightedCells=displayCellIds(ip,get(ip,values,"highlighted_cells"));
                const auto mask=field(ip,values,"mask_color");
                rule.useMask=!mask.empty();
                if(rule.useMask)rule.maskColor=rgb(mask,"mask color");
            }
            auto* object=item.original;
            if(!rule.hidden&&(rule.useMask||!rule.hiddenCells.empty()||!rule.highlightedCells.empty()))
                object=deriveDisplayMesh(state,item,rule);
            changes.push_back({i,key,object,std::move(rule)});
        }
    }catch(const std::exception& e) {
        for(const auto& change:changes) {
            if(change.object&&change.object!=state.displayedObjects.at(change.index).original)
                gx3de_object_destroy(change.object);
        }
        error(ip,e);return TCL_ERROR;
    }
    try {
        for(const auto& change:changes) {
            auto& entry=state.objects[change.index];
            auto& base=state.displayedObjects.at(change.index);
            if(entry.first!=base.original) {
                state.navigationBounds.erase(entry.first);
                check(gx3de_object_destroy(entry.first),"release superseded presentation surface");
            }
            entry.first=change.object?change.object:base.original;
            auto style=base.style;
            auto opacity=base.opacity;
            if(change.rule.highlighted) {
                style.color=displayAccent;
                opacity=std::max(opacity,0.65);
            }
            if (base.colorArray>=0)
                check(gx3de_scientific_color_array_set(base.original,change.rule.highlighted?-1:base.colorArray),
                    "set retained layer color role");
            check(gx3de_object_style_set(base.original,&style),"set retained layer highlight");
            check(gx3de_object_set_opacity(base.original,opacity),"set retained highlight opacity");
            check(gx3de_object_set_visible(base.original,base.visible&&change.object==base.original&&!change.rule.hidden),
                "set retained layer visibility");
            base.applied=change.key;
        }
        if(!changes.empty()) {
            checkRender(state.target,gx3de_target_render(state.target),"render retained object presentation");
        }
        check(presentationPng(state,str(args[2]).c_str()),"write retained object presentation");
        auto* result=Tcl_NewDictObj();
        put(ip,result,"updated_layers",Tcl_NewWideIntObj(changes.size()));
        Tcl_SetObjResult(ip,result);return TCL_OK;
    }catch(const std::exception& e){error(ip,e);return TCL_ERROR;}
}
