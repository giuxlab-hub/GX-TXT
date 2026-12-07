// SPDX-License-Identifier: GPL-3.0-only
#pragma once

namespace perf {

inline QString componentType(const Object &fields, const Object &recipe) {
    const auto specified=text(fields.value(u"perfboard_mount"_s).toObject(),u"component_type"_s);
    if(!specified.isEmpty()) return specified;
    const auto label=(text(fields,u"category"_s)+u" "_s+text(fields,u"subcategory"_s)+u" "_s+
        text(fields,u"component_kind"_s)+u" "_s+text(recipe,u"family"_s)).toLower();
    for(const auto &[keyword,kind]:QList<QPair<QString,QString>>{
        {u"adapter"_s,u"adapter"_s},{u"mosfet"_s,u"mosfet"_s},{u"regulator"_s,u"regulator"_s},
        {u"transistor"_s,u"transistor"_s},{u"bjt"_s,u"transistor"_s},{u"resistor"_s,u"resistor"_s},
        {u"capacitor"_s,u"capacitor"_s},{u"diode"_s,u"diode"_s},{u"rectifier"_s,u"diode"_s},
        {u"inductor"_s,u"inductor"_s},{u"dip"_s,u"integrated_circuit"_s},{u"integrated circuit"_s,u"integrated_circuit"_s}}) {
        if(label.contains(keyword)) return kind;
    }
    return {};
}

inline QList<Object> packagePins(const Object &recipe) {
    QList<Object> pins;
    for(const auto &item:array(recipe,u"terminals"_s)) {
        const auto terminal=item.toObject();
        vector(terminal.value(u"position_mm"_s));
        const auto name=identity(terminal,u"number"_s);
        if(std::any_of(pins.begin(),pins.end(),[&](const auto &pin){return text(pin,u"number"_s)==name;}))
            fail(u"Terminal numbers must be unique."_s);
        pins.append(terminal);
    }
    if(pins.size()<2||pins.size()>64) fail(u"Perfboard placement needs 2–64 numbered terminals."_s);
    bool numeric=std::all_of(pins.begin(),pins.end(),[](const auto &pin){
        bool ok=false; text(pin,u"number"_s).toInt(&ok);return ok;
    });
    if(numeric) std::sort(pins.begin(),pins.end(),[](const auto &a,const auto &b){
        return text(a,u"number"_s).toInt()<text(b,u"number"_s).toInt();
    });
    return pins;
}

inline QString packageFamily(const Object &recipe) {
    const auto name=(text(recipe,u"family"_s)+u" "_s+text(recipe,u"definition"_s)).toLower();
    for(const auto &family:{u"to-220"_s,u"to-247"_s,u"to-92"_s,u"to-3"_s,u"do-201ad"_s,u"do-41"_s,u"do-35"_s})
        if(name.contains(family)) return family;
    const auto family=text(recipe,u"family"_s).toLower();
    if(family.startsWith(u"dip")||family==u"pdip") return u"dip"_s;
    return family;
}

inline Object placementTemplate(const Object &record, const Object &pin) {
    const auto fields=record.value(u"fields"_s).toObject();
    const auto recipe=fields.value(u"package_model"_s).toObject();
    const auto mount=fields.value(u"perfboard_mount"_s).toObject();
    const auto type=componentType(fields,recipe);
    if(mount.isEmpty()||type.isEmpty()) fail(u"Choose a generic perfboard component definition."_s);
    const auto mode=text(mount,u"mode"_s);
    const auto pins=packagePins(recipe);
    if((mode==u"pair"&&pins.size()!=2)||(mode!=u"pair"&&mode!=u"formed"&&mode!=u"fixed"))
        fail(u"The component has no supported mounting pattern."_s);
    const auto dimensions=recipe.value(u"parameters_mm"_s).toObject();
    const auto shape=text(recipe,u"body_style"_s);
    auto result=Object{{u"id"_s,u"U1"_s},{u"value"_s,text(record,u"label"_s)},
        {u"form"_s,text(recipe,u"layout"_s)==u"axial"?u"axial"_s:u"block"_s},
        {u"body_mm"_s,Array{number(dimensions,u"body_length"_s,.1,100),
            number(dimensions,u"body_width"_s,.1,100),number(dimensions,u"body_height"_s,.1,100)}},
        {u"lead_mm"_s,number(dimensions,u"lead_thickness"_s,.12,2.4)},
        {u"package_recipe"_s,recipe},{u"mount"_s,mount}};
    if(!pin.isEmpty()) result.insert(u"library"_s,pin);
    if(shape==u"resistor") result.insert(u"form"_s,u"axial"_s);
    if(text(recipe,u"layout"_s)==u"header") result.insert(u"form"_s,u"header"_s);
    return result;
}

inline Object catalogPlacementTemplate(const Object &request) {
    const auto recipe=request.value(u"recipe"_s).toObject();
    const auto layout=text(recipe,u"layout"_s);
    if(!QStringList{u"axial"_s,u"radial"_s,u"single_th"_s,u"explicit_th"_s,u"dip"_s,u"header"_s}.contains(layout))
        fail(u"Choose a through-hole or adapter package."_s);
    const auto model=GXPackage::generate(recipe,{});
    const auto dimensions=model.value(u"parameters_mm"_s).toObject();
    Object mount{{u"component_type"_s,u"generic"_s},{u"mode"_s,u"fixed"_s},{u"reference_prefix"_s,u"U"_s}};
    // Stock library components already supply their lead forming limits.
    // A plain axial definition permits bending the exposed horizontal
    // leads outwards, within the supplied nominal lead length.
    if(layout==u"axial" && packagePins(model).size()==2) {
        const auto pins=packagePins(model);
        const auto a=vector(pins.front().value(u"position_mm"_s)), b=vector(pins.back().value(u"position_mm"_s));
        const double span=std::hypot(b[0]-a[0],b[1]-a[1]);
        const double lead=number(dimensions,u"lead_length"_s,.01,40.);
        mount.insert(u"mode"_s,u"pair"_s);
        mount.insert(u"minimum_span_mm"_s,span);
        mount.insert(u"maximum_span_mm"_s,std::min(80.,span+2.*lead));
    }
    const auto label=text(request,u"label"_s);
    return placementTemplate(Object{{u"label"_s,label},{u"fields"_s,Object{
        {u"perfboard_mount"_s,mount},{u"package_model"_s,model}}}},{});
}

inline Object mappedPart(Object base, const QList<Object> &pins, const Model &model,
                         int board, const QList<int> &cells) {
    Array terminals;
    for(qsizetype i=0;i<cells.size();++i)
        terminals.append(Object{{u"pin"_s,text(pins[i],u"number"_s)},{u"hole"_s,model.key(board,cells[i])},
            {u"position_mm"_s,pins[i].value(u"position_mm"_s)}});
    base.insert(u"terminals"_s,terminals);
    return base;
}

// Calculate complete layouts for an accepted anchor and discard those whose
// pin sequence cannot match the holes the user has selected so far.
inline Object placementPlan(const Model &model,const Object &request) {
    const auto base=request.value(u"part"_s).toObject();
    const auto recipe=base.value(u"package_recipe"_s).toObject();
    const auto pins=packagePins(recipe);
    const auto mount=base.value(u"mount"_s).toObject();
    const auto mode=text(mount,u"mode"_s);
    const double mirror=text(base,u"side"_s)==u"bottom"?-1.:1.;
    auto selected=array(request,u"holes"_s);
    if(selected.isEmpty()||selected.size()>pins.size()) fail(u"Click the hole for terminal 1."_s);
    QSet<int> occupied;
    for(const auto &part:array(model.data,u"parts"_s))
        for(const auto &hole:model.terminals(part.toObject())) occupied.insert(hole.node);
    const auto anchor=model.hole(selected[0].toString());
    const auto &board=model.boards[anchor.board];
    const int origin=anchor.index;
    const double lead=number(base,u"lead_mm"_s,.12,2.4);
    const auto layout=text(recipe,u"layout"_s);
    const auto dimensions=recipe.value(u"parameters_mm"_s).toObject();
    const double diameter=layout==u"axial"||layout==u"radial"?lead:
        std::hypot(lead,number(dimensions,u"lead_width"_s,.12,2.4));
    if(diameter>board.hole+.001) fail(u"These component leads do not fit the selected board's holes."_s);
    QList<int> chosen;
    for(const auto &raw:selected) {
        const auto h=model.hole(raw.toString());
        if(h.board!=anchor.board || occupied.contains(h.node) || chosen.contains(h.index))
            fail(u"Choose distinct, unoccupied holes on the same board."_s);
        chosen.append(h.index);
    }
    QSet<int> next, guide;
    QList<int> ghost;
    auto accept=[&](const QList<int> &cells) {
        if(cells.size()!=pins.size()) return;
        for(const auto index:cells) guide.insert(index);
        for(qsizetype i=0;i<chosen.size();++i) if(chosen[i]!=cells[i]) return;
        if(ghost.isEmpty()) ghost=cells;
        if(chosen.size()<pins.size()) next.insert(cells[chosen.size()]);
    };
    auto available=[&](int row,int col) {
        if(row<0||row>=board.rows||col<0||col>=board.columns) return -1;
        const int index=board.cell(row,col);
        return (board.mount.contains(index)||occupied.contains(model.offset[anchor.board]+index))?-1:index;
    };
    const int row=origin/board.columns,col=origin%board.columns;
    const auto local0=vector(pins.front().value(u"position_mm"_s));
    const double spread=mode==u"formed"?number(mount,u"lead_spread_mm"_s,0.,6.):0.;
    if(mode==u"pair" || (mode==u"formed" && pins.size()==2)) {
        const auto other=GXCable::sub(vector(pins.back().value(u"position_mm"_s)),local0);
        const double nominal=std::hypot(other[0],other[1]);
        const double minimum=mode==u"pair"?number(mount,u"minimum_span_mm"_s,0.,80.):std::max(lead,nominal-2*spread);
        const double maximum=mode==u"pair"?number(mount,u"maximum_span_mm"_s,minimum,80.):nominal+2*spread;
        const int range=int(std::ceil(maximum/board.pitch));
        // Prefer a straight run at the shortest available span for the ghost.
        QList<QPair<double,int>> destinations;
        for(int dy=-range;dy<=range;++dy) for(int dx=-range;dx<=range;++dx) {
            if(dx==0&&dy==0) continue;
            const double span=std::hypot(dx,dy)*board.pitch;
            if(span<minimum-1e-6||span>maximum+1e-6) continue;
            const auto hole=available(row+dy,col+dx);
            if(hole>=0) destinations.append({span+(dx&&dy?.35:0.)+(dx<0?.02:0.),hole});
        }
        std::sort(destinations.begin(),destinations.end());
        for(const auto &pair:destinations) accept({origin,pair.second});
    } else {
        for(int rot=0;rot<4;++rot) {
            QList<int> cells;
            QList<Vec> errors;
            for(const auto &pin:pins) {
                auto p=GXCable::sub(vector(pin.value(u"position_mm"_s)),local0);
                p[1]*=mirror;
                double x=p[0], y=p[1];
                if(mode==u"formed" && pin!=pins.front()) {
                    // For a formed TO-92 row, maintain monotone numbered
                    // pins when its native lead pitch is half the board pitch.
                    const auto previous=vector(pins[1].value(u"position_mm"_s));
                    const double nativePitch=std::abs(previous[0]-local0[0]);
                    if(nativePitch>0 && nativePitch<board.pitch && std::abs(y)<.001) x*=board.pitch/nativePitch;
                }
                for(int r=0;r<rot;++r) {const auto t=x;x=-y;y=t;}
                const int dx=int(std::round(x/board.pitch)),dy=int(std::round(y/board.pitch));
                const auto index=available(row+dy,col+dx);
                if(index<0||cells.contains(index)) break;
                cells.append(index);
                auto nominal=p;
                for(int r=0;r<rot;++r) {const auto t=nominal[0];nominal[0]=-nominal[1];nominal[1]=t;}
                errors.append({dx*board.pitch-nominal[0],dy*board.pitch-nominal[1],0});
            }
            if(cells.size()!=pins.size()) continue;
            Vec average{};
            if(mode==u"formed") {
                for(const auto &error:errors) average=GXCable::add(average,error);
                average=GXCable::mul(average,1./errors.size());
            }
            const double tolerance=mode==u"formed"?spread:.11;
            if(std::all_of(errors.begin(),errors.end(),[&](const auto &e){
                return std::hypot(e[0]-average[0],e[1]-average[1])<=tolerance;
            })) accept(cells);
        }
    }
    if(ghost.isEmpty()) fail(u"No compatible terminal arrangement fits here. Choose a highlighted hole or another orientation."_s);
    Array eligible;
    auto targets=next.values();
    std::sort(targets.begin(),targets.end());
    for(const auto index:targets) eligible.append(model.key(anchor.board,index));
    Array markers;
    auto cells=guide.values();
    std::sort(cells.begin(),cells.end());
    for(const auto index:cells) markers.append(model.key(anchor.board,index));
    const bool complete=chosen.size()==pins.size();
    return {{u"guide"_s,markers},{u"complete"_s,complete},{u"next_pin"_s,complete?QString():text(pins[chosen.size()],u"number"_s)},
        {u"eligible"_s,eligible},{u"part"_s,mappedPart(base,pins,model,anchor.board,ghost)}};
}

inline Object associateComponent(Object part,const Object &fields,const Object &reference) {
    const auto generic=part.value(u"package_recipe"_s).toObject(), specific=fields.value(u"package_model"_s).toObject();
    const auto wanted=text(part.value(u"mount"_s).toObject(),u"component_type"_s);
    if(wanted.isEmpty()||componentType(fields,specific)!=wanted)
        fail(u"The Dataset's component type does not match the placed generic component."_s);
    if(packageFamily(generic)!=packageFamily(specific) || text(generic,u"layout"_s)!=text(specific,u"layout"_s))
        fail(u"The Dataset's package family or mounting layout is incompatible."_s);
    const auto before=packagePins(generic),after=packagePins(specific);
    if(before.size()!=after.size()) fail(u"The Dataset exposes a different terminal count."_s);
    const auto dp=generic.value(u"parameters_mm"_s).toObject(),ds=specific.value(u"parameters_mm"_s).toObject();
    for(const auto &axis:{u"body_length"_s,u"body_width"_s,u"body_height"_s}) {
        const double p=number(dp,axis,.1,100.),s=number(ds,axis,.1,100.);
        if(std::abs(p-s)>std::max(.7,p*.22)) fail(u"The Dataset's nominal package envelope differs from the placed package."_s);
    }
    for(qsizetype i=0;i<before.size();++i) {
        if(text(before[i],u"number"_s)!=text(after[i],u"number"_s)) fail(u"The Dataset uses different terminal identifiers."_s);
        const auto p=vector(before[i].value(u"position_mm"_s)),q=vector(after[i].value(u"position_mm"_s));
        if(std::hypot(p[0]-q[0],p[1]-q[1])>.18) fail(u"The terminals are arranged differently in the selected Dataset."_s);
    }
    part.insert(u"component_dataset"_s,reference);
    return part;
}
}
