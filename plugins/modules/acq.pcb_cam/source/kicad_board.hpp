// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "eagle.hpp"
#include "sexpr.hpp"

namespace kicad {
using sexpr::Node;
inline QPointF rawXY(const Node &item) {return {item.number(0),item.number(1)};}
inline QPointF boardXY(QPointF p) {return {p.x(),-p.y()};}
inline QPointF coordinates(const Node &item) {return boardXY(rawXY(item));}
inline QString sourceId(const Node &item) {return sexpr::uuid(item);}
inline Object documentLocation(const Node &node) {return {{"first_line",node.line},{"last_line",node.line}};}

struct Layers {
    QMap<int,Object> functions;
    QHash<QString,int> codes;
    QList<int> copper;
    const int plated=-1,nonplated=-2;
    Array definitions;
    int ensure(const QString &name) {
        if (codes.contains(name)) return codes.value(name);
        int id=10000+codes.size();
        codes.insert(name,id);
        functions.insert(id,describe(name,"user",id));
        definitions.append(functions.value(id));
        if (name.endsWith(".Cu")) copper.append(id);
        return id;
    }
    static Object describe(const QString &name,const QString &kicadType,int id,QString display={}) {
        QString side=name.startsWith("F.") ? "top" : name.startsWith("B.") ? "bottom" : QString();
        QString role;
        if (name.endsWith(".Cu")) {role="copper";if (side.isEmpty()) side="inner";}
        else if (name=="Edge.Cuts") role="outline";
        else if (name.endsWith(".Mask")) role="solder_mask";
        else if (name.endsWith(".SilkS")) role="silkscreen";
        else if (name.endsWith(".Paste")) role="solder_paste";
        else if (name.endsWith(".Fab")) role="fabrication";
        else if (name.endsWith(".CrtYd")) role="assembly";
        else if (id<0) role="drill";
        else role="mechanical";
        return {{"role",role},{"side",side},{"declared_layer_number",id},{"origin","kicad_layer"},
            {"original_name",name},{"display_name",display.isEmpty() ? name : display},{"kicad_type",kicadType}};
    }
    explicit Layers(const Node &board) {
        const auto &list=board.child(u"layers");
        for (const auto &entry : list.children) {
            if (!entry.list || entry.value().isEmpty()) continue;
            bool ok;
            const int id=entry.token.toInt(&ok);
            if (!ok) continue;
            const auto name=entry.value();
            const auto function=describe(name,entry.value(1),id,entry.value(2));
            codes.insert(name,id);
            functions.insert(id,function);
            definitions.append(function);
            if (name.endsWith(".Cu")) copper.append(id);
        }
        std::stable_sort(copper.begin(),copper.end(),[&](int a,int b) {
            const auto depth=[&](int id) {
                const auto n=text(functions.value(id),"original_name");
                if (n=="F.Cu") return 0;
                if (n=="B.Cu") return 100;
                return n.mid(2).section('.',0,0).toInt();
            };
            return depth(a)<depth(b);
        });
        for (int position=0;position<copper.size();++position) {
            const auto code=copper.at(position);
            auto &layer=functions[code];
            layer["source_layer_id"]=code;
            layer["declared_layer_number"]=position+1;
        }
        functions.insert(plated,describe("Plated drills","machining",plated));
        functions.insert(nonplated,describe("Non-plated drills","machining",nonplated));
    }
    QList<int> expand(const Node &node) {
        QList<int> result;
        for (const auto &item : node.children) {
            if (item.list) continue;
            const auto key=item.token;
            if (key=="F&B.Cu") {
                for (const auto &side : {"F.Cu","B.Cu"}) if (codes.contains(side)) result.append(codes.value(side));
            } else if (key.contains('*')) {
                const auto pattern=QRegularExpression(QRegularExpression::wildcardToRegularExpression(key));
                for (auto it=codes.cbegin();it!=codes.cend();++it) if (pattern.match(it.key()).hasMatch()) result.append(it.value());
            } else result.append(ensure(key));
        }
        std::sort(result.begin(),result.end());
        result.erase(std::unique(result.begin(),result.end()),result.end());
        return result;
    }
};

inline Object arc(QPointF a,QPointF middle,QPointF b) {
    const QPointF u=middle-a,v=b-a;
    const double d=2*(u.x()*v.y()-u.y()*v.x());
    if (std::abs(d)<1e-14)
        return {{"kind","line"},{"start",point(a)},{"end",point(b)},{"source_mid",point(middle)},{"degenerate_arc",true}};
    const double u2=QPointF::dotProduct(u,u),v2=QPointF::dotProduct(v,v);
    const auto center=a+QPointF((v.y()*u2-u.y()*v2)/d,(u.x()*v2-v.x()*u2)/d);
    return {{"kind","arc"},{"start",point(a)},{"end",point(b)},{"center",point(center)},
        {"clockwise",d<0},{"source_mid",point(middle)}};
}

inline Object line(QPointF a,QPointF b) {return {{"kind","line"},{"start",point(a)},{"end",point(b)}};}

struct Frame {
    QTransform placement;
    double degrees=0;
    QPointF map(QPointF p) const {return placement.map(boardXY(p));}
    static Frame footprint(const Node &node) {
        const auto &at=node.child(u"at");
        const auto p=coordinates(at);
        const auto turn=at.number(2);
        // Board serialization already flips bottom-side local coordinates and
        // changes their layer names. Apply the saved footprint rotation once.
        return {QTransform().translate(p.x(),p.y()).rotate(turn),turn};
    }
    static Frame pad(QPointF p,double turn) {return {QTransform().translate(p.x(),p.y()).rotate(turn),turn};}
};

inline Object descriptor(const Node &node,Object operation) {
    operation["source_line"]=node.line;
    operation["source_uuid"]=sourceId(node);
    operation["source_primitive"]=node.token;
    return operation;
}

inline Object addWire(eagle::Artwork &art,int layer,const Node &node,Object wire,double width,QString style={}) {
    Bounds center,area;
    includeSegment(center,wire,0);includeSegment(area,wire,width/2);
    wire["aperture_id"]=art.aperture(layer,"C",{width});
    if (!style.isEmpty()) wire["source_stroke_style"]=style;
    return art.add(layer,descriptor(node,wire),area,center);
}

inline Array poly(const Node &pts,const Frame &frame) {
    Array edges;
    QPointF first,previous;
    bool known=false,closedArc=false;
    for (const auto &item : pts.children) {
        if (item.token=="xy") {
            const auto p=frame.map(rawXY(item));
            if (known && previous!=p) edges.append(line(previous,p));
            else if (!known) first=p;
            previous=p;known=true;
        } else if (item.token=="arc") {
            const auto a=frame.map(rawXY(item.child(u"start"))),m=frame.map(rawXY(item.child(u"mid"))),b=frame.map(rawXY(item.child(u"end")));
            if (known && previous!=a) edges.append(line(previous,a));
            else if (!known) first=a;
            edges.append(arc(a,m,b));previous=b;known=true;
            if (a==b && a!=m) closedArc=true;
        }
    }
    if (known && previous!=first) edges.append(line(previous,first));
    if (edges.size()<2 && !closedArc) return {};
    return edges;
}

inline Object area(eagle::Artwork &art,int layer,const Node &node,const Array &edges,bool border=false,QString purpose={},double stroke=0) {
    if (edges.isEmpty()) return {};
    Bounds bounds,centerlines;
    for (const auto &entry : edges) {
        includeSegment(bounds,entry.toObject(),stroke/2);
        includeSegment(centerlines,entry.toObject(),0);
    }
    Object op{{"kind","region"},{"contours",Array{edges}},{"design_boundary_only",border}};
    if (!purpose.isEmpty()) op["design_geometry_kind"]=purpose;
    if (stroke>0) op["stroke_width_mm"]=stroke;
    return art.add(layer,descriptor(node,op),bounds,centerlines);
}

inline Array graphic(eagle::Artwork &art,int layer,const Node &node,const Frame &frame,Source &source,bool custom=false) {
    const auto g=node.token.section('_',1);
    const auto a=frame.map(rawXY(node.child(u"start"))),b=frame.map(rawXY(node.child(u"end")));
    const auto st=node.child(u"stroke");
    const double width=st.number()==0 ? st.child(u"width").number(0,node.child(u"width").number()) : st.number();
    const auto style=st.get(u"type");
    const auto fill=node.get(u"fill");
    const bool solid=(fill=="yes" || fill=="solid" || (custom && g=="poly" && fill.isEmpty())) && node.get(u"layer")!="Edge.Cuts";
    Array added;
    auto emitWire=[&](Object wire) {added.append(addWire(art,layer,node,std::move(wire),width,style));};
    if (g=="line") emitWire(line(a,b));
    else if (g=="arc" && node.has(u"mid")) emitWire(arc(a,frame.map(rawXY(node.child(u"mid"))),b));
    else if (g=="circle") {
        const auto center=frame.map(rawXY(node.child(u"center")));
        const auto path=Object{{"kind","arc"},{"start",point(b)},{"end",point(b)},{"center",point(center)},{"clockwise",false}};
        if (solid) added.append(area(art,layer,node,{path},false,{},width));
        else emitWire(path);
    } else if (g=="rect") {
        const auto p=rawXY(node.child(u"start")),q=rawXY(node.child(u"end"));
        const auto c=frame.map({q.x(),p.y()}),d=frame.map({p.x(),q.y()});
        const Array edges{line(a,c),line(c,b),line(b,d),line(d,a)};
        if (solid) added.append(area(art,layer,node,edges,false,{},width)); else for (const auto &edge : edges) emitWire(edge.toObject());
    } else if (g=="poly") {
        const auto edges=poly(node.child(u"pts"),frame);
        if (solid) added.append(area(art,layer,node,edges,false,{},width)); else for (const auto &edge : edges) emitWire(edge.toObject());
    } else if (g=="curve") {
        QList<QPointF> points;
        for (const auto &item : node.child(u"pts").children) if (item.token=="xy") points.append(frame.map(rawXY(item)));
        if (points.size()==4) {
            Bounds bounds;for (auto p : points) bounds.add(p,width/2);
            added.append(art.add(layer,descriptor(node,{{"kind","bezier"},{"start",point(points[0])},{"control1",point(points[1])},
                {"control2",point(points[2])},{"end",point(points[3])},{"aperture_id",art.aperture(layer,"C",{width})},
                {"source_stroke_style",style}}),bounds,bounds));
        } else source.warn(node.line,"Invalid cubic curve points",node.token);
    } else if (g=="text" || g=="text_box" || g=="text_box_knockout") {
        if (g=="text" && node.child(u"render_cache").list) source.attributes["text_render_cache_preserved"]=true;
    } else source.warn(node.line,"Technical artwork retained in source without vector interpretation",node.token);
    return added;
}

inline Object reference(const Object &operation) {return {{"layer_id",operation["layer_id"]},{"geometry_id",operation["id"]}};}
inline void appendReferences(Array &out,const Array &shapes) {for (const auto &entry : shapes) if (entry.isObject()) out.append(reference(entry.toObject()));}

inline Object flash(eagle::Artwork &art,int layer,const Node &pad,QPointF p,double turn,const QString &shape,double w,double h,bool padType=true) {
    const auto box=QTransform().rotate(turn).mapRect(QRectF(-w/2,-h/2,w,h)).translated(p);
    Bounds bounds;bounds.add(box.topLeft());bounds.add(box.bottomRight());
    QString primitive=shape=="circle" ? "C" : shape=="oval" ? "O" : "R";
    Object op{{"kind","flash"},{"position",point(p)},{"aperture_id",art.aperture(layer,primitive,{w,h})},
        {"transform",Object{{"rotation_deg",turn}}}};
    if (primitive=="C") op["aperture_id"]=art.aperture(layer,primitive,{w});
    if (shape=="roundrect" || shape=="chamfered_rect")
        op["rounded_radius_mm"]=std::min(w,h)*pad.child(u"roundrect_rratio").number();
    if (padType && pad.has(u"chamfer_ratio")) {
        op["chamfer_mm"]=std::min(w,h)*pad.child(u"chamfer_ratio").number();
        Array corners;
        for (const auto &entry : pad.child(u"chamfer").children)
            if (!entry.list) corners.append(entry.token);
        op["chamfer_corners"]=corners;
    }
    return art.add(layer,descriptor(pad,op),bounds);
}

inline Object machining(eagle::Artwork &art,int layer,const Node &native,QPointF p,double angle,double w,double h,bool plated,
                        Array span={},QString via={},QString net={}) {
    if (w<=0 || h<=0) return {};
    const auto radius=std::min(w,h)/2;
    const auto half=QPointF((w>h ? w-h : 0)/2,(h>w ? h-w : 0)/2);
    const auto delta=QTransform().rotate(angle).map(half);
    const auto a=p-delta,b=p+delta;
    Bounds bounds;bounds.add(a,radius);bounds.add(b,radius);
    Object op{{"kind",a==b ? "hole" : "slot"},{"start",point(a)},{"end",point(b)},{"position",point(p)},
        {"diameter_mm",2*radius},{"dimensions_mm",Array{w,h}},{"plating",plated?"plated":"non_plated"},
        {"layer_span",span},{"tool_id",QString("Design · %1 mm").arg(2*radius)},{"via_type",via},{"net",net}};
    if (!via.isEmpty()) op["usage"]="via";
    auto out=art.add(layer,descriptor(native,op),bounds);
    art.drillIndex.append(out);
    return out;
}

inline QString netName(const Node &node,const QMap<QString,QString> &names) {
    const auto &def=node.child(u"net");
    if (def.children.isEmpty()) return {};
    const auto declared=def.value(1);
    if (!declared.isEmpty()) return declared;
    const auto label=node.get(u"net_name");
    if (!label.isEmpty()) return label;
    const auto code=def.value();
    bool numeric=false;
    code.toInt(&numeric);
    return names.contains(code)?names.value(code):numeric ? QString() : code;
}

inline Object board(Source &source) {
    const auto board=sexpr::Reader(source.bytes).read("kicad_pcb");
    Layers layers(board);
    eagle::Artwork art(source.id);
    Array footprints,components,pads,viaRecords,zones,annotations,stackup,materials,nets;
    QMap<QString,Array> groups;
    QMap<QString,QString> netsByCode,codeByNet;
    QSet<QString> observedNets;
    for (const auto &entry : board.children) if (entry.token=="net") {
        auto code=entry.value(0),name=entry.value(1);
        netsByCode[code]=name;
        if (!name.isEmpty()) {codeByNet[name]=code;observedNets.insert(name);}
    }
    auto net=[&](const Node &entry) {
        const auto name=netName(entry,netsByCode);
        if (!name.isEmpty()) observedNets.insert(name);
        else if (entry.has(u"net") && entry.get(u"net")!="0" && !entry.get(u"net").isEmpty())
            source.warn(entry.line,"KiCad object references an undeclared net identifier",entry.get(u"net"));
        return name;
    };
    auto membership=[&](QString name,Object member) {
        if (name.isEmpty()) return;
        member["source_id"]=source.id;groups[name].append(member);
    };

    Object metadata{{"source_id",source.id},{"source_cad","KiCad"},{"format_version",board.get(u"version")},{"generator",board.get(u"generator")},
                    {"generator_version",board.get(u"generator_version")},{"layer_definitions",layers.definitions},
                    {"source_coordinate_system","KiCad millimetres, X right and Y down"},
                    {"project_name",QFileInfo(source.name).completeBaseName()}};
    source.attributes["format_version"]=board.get(u"version");
    source.attributes["generator_version"]=board.get(u"generator_version");
    const auto &setup=board.child(u"setup"), &stack=setup.child(u"stackup");
    const auto &origin=setup.child(u"aux_axis_origin");
    if (origin.list) metadata["auxiliary_origin_mm"]=point(coordinates(origin));
    if (board.has(u"title_block")) metadata["title_block"]=sexpr::encode(board.child(u"title_block"));
    Object properties;
    for (const auto &entry : board.children) if (entry.token=="property") properties[entry.value()]=entry.value(1);
    metadata["properties"]=properties;
    metadata["nominal_thickness_mm"]=board.child(u"general").child(u"thickness").numeric();
    metadata["nominal_layer_count"]=layers.copper.size();
    metadata["surface_finish"]=stack.get(u"copper_finish");
    if (stack.list) metadata["stackup_settings"]=sexpr::encode(stack);
    double z=0;
    bool zKnown=true;
    for (const auto &layer : stack.children) {
        if (layer.token!="layer") continue;
        const auto name=layer.value(),type=layer.get(u"type"), material=layer.get(u"material");
        const auto thickness=layer.child(u"thickness").numeric();
        Object physical;
        for (const auto &[from,to] : QList<QPair<QString,QString>>{{"epsilon_r","relative_permittivity"},{"loss_tangent","loss_tangent"}}) {
            const auto value=layer.child(from).numeric();
            if (value.isDouble()) physical[to]=Object{{"value",value},{"unit","1"},{"origin","nominal_design"},{"source_id",source.id}};
        }
        Value materialId;
        if (!material.isEmpty() || !physical.isEmpty()) {
            const auto key=material+QString::fromUtf8(QJsonDocument(physical).toJson(QJsonDocument::Compact));
            for (const auto &row : materials) if (text(row.toObject(),"key")==key) materialId=row.toObject()["id"];
            if (materialId.isNull()) {
                materialId=source.id+":material:"+QString::number(materials.size()+1);
                materials.append(Object{{"id",materialId},{"source_id",source.id},{"name",material},{"properties",physical},{"key",key}});
            }
        }
        auto function=layers.functions.value(layers.codes.value(name,-100));
        const auto role=text(function,"role");
        stackup.append(Object{{"id",source.id+":stack:"+QString::number(stackup.size()+1)},{"order",stackup.size()+1},
            {"name",name},{"function",role.isEmpty() ? "dielectric" : role},{"material_id",materialId},{"thickness_mm",thickness},
            {"depth_from_top_mm",zKnown?Value(z):Value()},{"source_id",source.id},{"origin","nominal_design"},
            {"layer_id",layers.codes.contains(name)?Value(art.layerId(layers.codes.value(name))):Value()},
            {"properties",physical},{"original",sexpr::encode(layer)}});
        const bool thicknessAffectsDepth=role!="solder_paste" && role!="silkscreen";
        if (thicknessAffectsDepth) {
            if (thickness.isDouble()) z+=thickness.toDouble(); else zKnown=false;
        }
    }

    auto zone=[&](const Node &item,const Frame &frame) {
        auto netLabel=net(item);
        const QString id=source.id+":zone:"+QString::number(zones.size()+1);
        const auto selection=item.has(u"layers") ? layers.expand(item.child(u"layers")) :
            QList<int>{layers.ensure(item.get(u"layer").isEmpty()?"Unassigned zone":item.get(u"layer"))};
        Array boundaries,fills,ids;
        const bool keepout=item.has(u"keepout") || item.has(u"rule_area");
        QSet<int> savedLayers;
        for (const auto &fill : item.children) {
            if (fill.token!="filled_polygon" || keepout) continue;
            const int layer=fill.has(u"layer") ? layers.ensure(fill.get(u"layer")) : selection.value(0);
            const auto edges=poly(fill.child(u"pts"),frame);
            const auto shape=area(art,layer,fill,edges,false,"zone_fill");
            if (!shape.isEmpty()) {fills.append(reference(shape));savedLayers.insert(layer);}
        }
        for (const auto &polygon : item.children) {
            if (polygon.token!="polygon") continue;
            const auto edges=poly(polygon.child(u"pts"),frame);
            for (int layer : selection) {
                const auto classification=keepout ? "keepout" : savedLayers.contains(layer) ? "zone_boundary" : "unfilled_zone";
                const auto shape=area(art,layer,polygon,edges,true,classification);
                if (!shape.isEmpty()) boundaries.append(reference(shape));
            }
        }
        for (int layer : selection) ids.append(art.layerId(layer));
        auto record=Object{{"id",id},{"source_id",source.id},{"source_uuid",sourceId(item)},{"source_line",item.line},
            {"name",item.get(u"name")},{"net",netLabel},{"layers",ids},{"boundaries",boundaries},{"fills",fills},
            {"fill_state",keepout?"keepout":fills.isEmpty()?"unfilled":savedLayers.size()<selection.size()?"partly_saved":"saved"},
            {"fill_parameters",sexpr::encode(item.child(u"fill"))},{"clearance_mm",item.child(u"connect_pads").child(u"clearance").numeric()},
            {"connect_pads",sexpr::encode(item.child(u"connect_pads"))},{"keepout_rules",sexpr::encode(item.child(u"keepout"))},
            {"priority",item.child(u"priority").numeric()},{"minimum_thickness_mm",item.child(u"min_thickness").numeric()}};
        zones.append(record);
        if (!keepout && (!netLabel.isEmpty() || !selection.isEmpty()) && (fills.isEmpty() || savedLayers.size()<selection.size()))
            source.warn(item.line,"KiCad zone has no saved copper fill on one or more declared layers",item.get(u"name"));
        if (!keepout) {
            Array geometry=boundaries;
            for (const auto &row : fills) geometry.append(row);
            membership(netLabel,{{"kind","design_polygon"},{"zone_id",id},{"geometry",geometry},{"source_uuid",sourceId(item)}});
        }
    };

    QHash<QString,QString> definitions;
    for (const auto &entry : board.children) {
        if (entry.token.startsWith("gr_")) {
            if (entry.token=="gr_text" || entry.token=="gr_text_box") annotations.append(sexpr::encode(entry));
            graphic(art,layers.ensure(entry.get(u"layer")),entry,{},source);
        } else if (entry.token=="segment" || entry.token=="arc") {
            const auto a=coordinates(entry.child(u"start")),b=coordinates(entry.child(u"end"));
            auto op=entry.has(u"mid") ? arc(a,coordinates(entry.child(u"mid")),b) : line(a,b);
            const auto layer=layers.ensure(entry.get(u"layer"));
            auto added=reference(addWire(art,layer,entry,op,entry.child(u"width").number()));
            added["kind"]="trace";added["source_uuid"]=sourceId(entry);
            membership(net(entry),added);
        } else if (entry.token=="zone") zone(entry,{});
        else if (entry.token=="via") {
            const auto at=coordinates(entry.child(u"at"));
            const auto outside=entry.child(u"size").number(),hole=entry.child(u"drill").number();
            const auto selection=layers.expand(entry.child(u"layers"));
            QList<int> spanList;
            if (selection.size()==2) {
                const int first=layers.copper.indexOf(selection.front()),last=layers.copper.indexOf(selection.back());
                if (first>=0 && last>=0) spanList=layers.copper.mid(std::min(first,last),std::abs(first-last)+1);
            }
            Array span,geometry;
            for (int id : spanList) {
                span.append(text(layers.functions.value(id),"original_name"));
                if (outside>0) geometry.append(reference(flash(art,id,entry,at,0,"circle",outside,outside,false)));
            }
            const auto label=net(entry);
            QString kind;
            if (entry.flag(u"micro")) kind="microvia";
            else if (entry.flag(u"blind") || entry.flag(u"buried")) {
                kind=spanList.isEmpty() ? "blind_or_buried" : spanList.contains(layers.copper.value(0,-100)) ||
                    spanList.contains(layers.copper.value(layers.copper.size()-1,-101)) ? "blind" : "buried";
            } else if (spanList.size()>=2 && spanList.size()==layers.copper.size()) kind="through";
            const auto drill=machining(art,layers.plated,entry,at,0,hole,hole,true,span,kind,label);
            if (drill.isEmpty()) source.warn(entry.line,"KiCad via drill dimension unavailable",sourceId(entry));
            Object member{{"id",source.id+":via:"+QString::number(viaRecords.size()+1)},
                {"kind","via"},{"position_mm",point(at)},{"diameter_mm",entry.child(u"drill").numeric()},
                {"outer_diameter_mm",entry.child(u"size").numeric()},{"layer_span",span},{"via_type",kind},{"source_uuid",sourceId(entry)},
                {"source_id",source.id},{"net",label},{"geometry",geometry},{"layer_id",drill["layer_id"]},{"geometry_id",drill["id"]}};
            viaRecords.append(member);membership(label,member);
        } else if (entry.token=="footprint" || entry.token=="module") {
            const auto fp=Frame::footprint(entry);
            const auto layer=entry.get(u"layer");
            const auto side=layer.startsWith("B.") ? "bottom" : "top";
            Object attrs;
            for (const auto &p : entry.children) {
                if (p.token=="property") attrs[p.value()]=p.value(1);
                else if (p.token=="fp_text" && (p.value()=="reference" || p.value()=="value")) {
                    const QString key=p.value()=="reference"?"Reference":"Value";
                    if (!attrs.contains(key)) attrs[key]=p.value(1);
                }
            }
            const auto ref=text(attrs,"Reference"), alias=entry.value(), sourceUuid=sourceId(entry);
            const auto id=source.id+":placement:"+QString::number(components.size()+1);
            const auto &attrsNode=entry.child(u"attr");
            const bool dnp=attrsNode.flag(u"dnp");
            Array originals,modelRefs;
            for (const auto &shape : entry.children) {
                if (shape.token=="model") modelRefs.append(shape.value());
                if ((shape.token.startsWith("fp_") && shape.token!="fp_text") || shape.token=="pad") {
                    Array shapeDef{shape.token};
                    // Embedded pads use absolute rotation but local position.
                    // Normalize only definition orientation for deduplication.
                    for (int index=0;index<shape.children.size();++index) {
                        auto field=shape.children[index];
                        if (QStringList{"net","uuid","tstamp","pinfunction","pintype"}.contains(field.token)) continue;
                        if (shape.token=="pad" && field.token=="at")
                            shapeDef.append(Array{"at",field.value(0),field.value(1),std::remainder(field.number(2)-fp.degrees,360.)});
                        else shapeDef.append(sexpr::encode(field,true));
                    }
                    originals.append(shapeDef);
                }
            }
            const auto fingerprint=QCryptographicHash::hash(QJsonDocument(originals).toJson(QJsonDocument::Compact),QCryptographicHash::Sha256).toHex();
            const auto defKey=alias+"|"+QString::fromLatin1(fingerprint);
            if (!definitions.contains(defKey)) {
                const auto defId=source.id+":footprint:"+QString::number(footprints.size()+1);
                definitions.insert(defKey,defId);
                footprints.append(Object{{"id",defId},{"name",alias},{"library",alias.section(':',0,0)},
                    {"source_id",source.id},{"original",originals},{"side_variant",side}});
            }
            Array terminals,padIds;
            for (const auto &shape : entry.children) {
                if (shape.token.startsWith("fp_")) {
                    if (shape.token=="fp_text") continue;
                    graphic(art,layers.ensure(shape.get(u"layer")),shape,fp,source);
                } else if (shape.token=="zone") zone(shape,fp);
                else if (shape.token=="pad") {
                    const auto pin=shape.value(0),type=shape.value(1),padShape=shape.value(2);
                    const bool smd=type=="smd",np=type=="np_thru_hole";
                    const auto p=fp.map(rawXY(shape.child(u"at")));
                    const auto rotation=shape.child(u"at").number(2);
                    const auto &drillNode=shape.child(u"drill");
                    const auto copper=Frame::pad(p,rotation).map(rawXY(drillNode.child(u"offset")));
                    const auto size=rawXY(shape.child(u"size"));
                    const auto label=net(shape);
                    const auto padId=id+":pad:"+QString::number(terminals.size()+1);
                    const auto padLayers=layers.expand(shape.child(u"layers"));
                    if (shape.has(u"padstack")) source.warn(shape.line,"Layer-specific KiCad padstack overrides are preserved in the source",pin);
                    if (shape.flag(u"remove_unused_layers"))
                        source.warn(shape.line,"Pad geometry shows the declared annuli. Unused-layer removal is preserved as a design rule.",pin);
                    Array geometry, layerNames;
                    for (int lid : padLayers) {
                        const auto role=text(layers.functions.value(lid),"role");
                        layerNames.append(text(layers.functions.value(lid),"original_name"));
                        if ((role!="copper" && role!="solder_mask" && role!="solder_paste") || (np && role=="copper")) continue;
                        if (role!="copper") continue; // Mask/paste geometry is governed by explicit CAM generation rules.
                        if (size.x()<=0 || size.y()<=0) continue;
                        if (padShape=="custom") {
                            auto anchor=shape.child(u"options").get(u"anchor");
                            if (anchor!="rect") anchor="circle";
                            geometry.append(reference(flash(art,lid,shape,copper,rotation,anchor,size.x(),size.y())));
                            for (const auto &primitive : shape.child(u"primitives").children)
                                appendReferences(geometry,graphic(art,lid,primitive,Frame::pad(copper,rotation),source,true));
                        } else if (padShape=="trapezoid") {
                            const auto delta=rawXY(shape.child(u"rect_delta"));
                            const auto w=size.x()/2,h=size.y()/2;
                            const auto dx=delta.y()/2,dy=delta.x()/2;
                            const auto frame=Frame::pad(copper,rotation);
                            QList<QPointF> corners{{-w+dx,-h-dy},{w-dx,-h+dy},{w+dx,h-dy},{-w-dx,h+dy}};
                            Array edges;
                            for (int i=0;i<4;i++) edges.append(line(frame.map(corners[i]),frame.map(corners[(i+1)%4])));
                            auto op=area(art,lid,shape,edges);
                            if (!op.isEmpty()) geometry.append(reference(op));
                        } else if (QStringList{"circle","oval","rect","roundrect","chamfered_rect"}.contains(padShape)) {
                            geometry.append(reference(flash(art,lid,shape,copper,rotation,padShape,size.x(),size.y())));
                        } else source.warn(shape.line,"Unsupported KiCad pad shape preserved",padShape);
                    }
                    Object drill;
                    if (drillNode.list) {
                        const bool oval=drillNode.value()=="oval";
                        const auto w=drillNode.number(oval?1:0), h=oval?drillNode.number(2,w):w;
                        // The file's position is the drill anchor. Drill offset describes the copper center relative to that anchor.
                        const auto drillPosition=p;
                        Array span;
                        for (int lid : layers.copper) span.append(text(layers.functions.value(lid),"original_name"));
                        drill=machining(art,np?layers.nonplated:layers.plated,shape,drillPosition,rotation,w,h,!np,span,{},label);
                    }
                    Object pad{{"id",padId},{"kind",smd?"smd":np?"non_plated_hole":type=="connect"?"edge_contact":"through_hole"},
                        {"component_id",id},{"component_reference",ref},{"terminal",pin},{"source_id",source.id},{"source_uuid",sourceId(shape)},
                        {"position_mm",point(p)},{"copper_center_mm",point(copper)},{"rotation_deg",rotation},{"net",label},{"layers",layerNames},{"geometry",geometry},
                        {"pin_function",shape.get(u"pinfunction")},{"pin_type",shape.get(u"pintype")},
                        {"drill_id",drill["id"]},{"terminal_attributes",sexpr::encode(shape)},{"source_line",shape.line}};
                    pads.append(pad);terminals.append(pad);padIds.append(padId);
                    if (!np) {
                        Object member{{"kind","pad"},{"pad_id",padId},{"component_id",id},{"component_reference",ref},{"terminal",pin},
                            {"geometry",geometry},{"position_mm",point(p)},{"source_uuid",sourceId(shape)}};
                        if (!geometry.isEmpty()) {
                            member["geometry_id"]=geometry.first().toObject()["geometry_id"];
                            member["layer_id"]=geometry.first().toObject()["layer_id"];
                        }
                        membership(label,member);
                    }
                }
            }
            components.append(Object{{"id",id},{"reference",ref},{"source_id",source.id},{"source_kind","kicad_board"},
                {"source_uuid",sourceUuid},{"source_line",entry.line},{"footprint_id",definitions.value(defKey)},
                {"footprint",alias},{"library",alias.section(':',0,0)},{"package",alias.section(':',1)},
                {"position_mm",point(coordinates(entry.child(u"at")))},{"source_rotation_deg",fp.degrees},{"side",side},
                {"value",attrs.value("Value")},{"manufacturer",attrs.value("Manufacturer")},{"part_number",attrs.value("MPN")},
                {"designation",attrs.value("Description")},{"unmounted",dnp},{"excluded_from_bom",attrsNode.flag(u"exclude_from_bom")},
                {"attributes",attrs},{"model_references",modelRefs},{"pad_ids",padIds},{"terminals",terminals},
                {"source_sheet_path",entry.get(u"path")}});
        } else if (entry.token=="dimension" || entry.token=="image" || entry.token=="table")
            source.warn(entry.line,"Technical artwork retained in source without vector interpretation",entry.token);
    }
    auto sorted=observedNets.values();sorted.sort();
    for (const auto &label : sorted)
        nets.append(Object{{"id",source.id+":net:"+QString::number(nets.size()+1)},{"name",label},{"source_net_id",codeByNet.value(label)},
            {"source_id",source.id},{"provenance","declared"},{"method","KiCad design connectivity"},{"members",groups.value(label)}});
    const auto &edge=art.centerlines.value(layers.codes.value("Edge.Cuts",-123));
    metadata["profile_bounds_mm"]=edge.json();
    if (edge.valid()) metadata["profile_size_mm"]=Array{edge.right-edge.left,edge.top-edge.bottom};
    Array outputLayers;
    for (auto it=layers.functions.cbegin();it!=layers.functions.cend();++it) {
        const int lid=it.key();const auto &f=it.value();
        if (lid<0 && !art.operations.contains(lid)) continue;
        outputLayers.append(Object{{"id",art.layerId(lid)},{"name",f["display_name"]},{"function",f},{"source_ids",Array{source.id}},
            {"representation","design"},{"operations",art.operations.value(lid)},{"apertures",art.apertures.value(lid)},
            {"bounds_mm",art.boxes.value(lid).json()},{"centerline_bounds_mm",art.centerlines.value(lid).json()},
            {"image_polarity","positive"}});
    }
    metadata["nominal_stackup_source_id"]=source.id;
    source.instructions=components.size()+viaRecords.size()+zones.size();
    for (const auto &row : outputLayers) source.instructions+=row.toObject()["operations"].toArray().size();
    return {{"layers",outputLayers},{"components",components},{"footprints",footprints},{"pads",pads},{"nets",nets},
        {"stackup",stackup},{"materials",materials},{"drills",art.drillIndex},{"design_vias",viaRecords},{"board",metadata},
        {"design_annotations",annotations},{"design_zones",zones}};
}
} // namespace kicad
