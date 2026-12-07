// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "gerber.hpp"

namespace eagle {
struct Element {
    QString name;
    Object attrs;
    QString content;
    int line=0;
    QList<Element> children;
    QString operator[](const QString &key) const { return text(attrs,key); }
    double get(const QString &key,double fallback=0) const {
        bool ok=false;
        auto value=(*this)[key].toDouble(&ok);
        return ok && std::isfinite(value) ? value : fallback;
    }
    QPointF xy(const QString &x="x", const QString &y="y") const {return {get(x),get(y)};}
    const Element &child(const QString &tag) const {
        for (const auto &item : children) if (item.name==tag) return item;
        static const Element missing;
        return missing;
    }
    QMap<QString,const Element *> named(const QString &tag) const {
        QMap<QString,const Element *> items;
        for (const auto &item : children) if (item.name==tag) items.insert(item["name"],&item);
        return items;
    }
};

inline Element xmlTree(Source &source,const QString &rootName) {
    QXmlStreamReader reader(source.bytes);
    reader.setEntityExpansionLimit(0);
    qsizetype count=0;
    auto descend=[&](auto &self,int depth)->Element {
        if (depth>80 || ++count>1000000) throw std::runtime_error("EAGLE XML exceeds the structural limit");
        Element value;
        value.name=reader.name().toString(); value.line=reader.lineNumber();
        for (const auto &field : reader.attributes()) value.attrs.insert(field.name().toString(),field.value().toString());
        while (!reader.atEnd()) {
            const auto token=reader.readNext();
            if (token==QXmlStreamReader::EndElement) return value;
            if (token==QXmlStreamReader::StartElement) value.children.append(self(self,depth+1));
            if (token==QXmlStreamReader::Characters) value.content+=reader.text().toString();
            if (token==QXmlStreamReader::EntityReference) throw std::runtime_error("Unsupported EAGLE XML entity");
        }
        throw std::runtime_error(reader.errorString().toUtf8().constData());
    };
    while (!reader.atEnd() && !reader.isStartElement()) {
        auto token=reader.readNext();
        if (token==QXmlStreamReader::DTD && !reader.entityDeclarations().isEmpty())
            throw std::runtime_error("Custom XML entity declarations are unsupported");
    }
    if (!reader.isStartElement() || reader.name()!=rootName)
        throw std::runtime_error("Unexpected electronic CAD XML document root");
    auto root=descend(descend,0);
    while (!reader.atEnd()) reader.readNext();
    if (reader.hasError()) throw std::runtime_error("Malformed electronic CAD XML document");
    source.instructions=count;
    return root;
}
inline Element read(Source &source,const QString &kind) {
    auto root=xmlTree(source,"eagle");
    if (root.child("drawing").child(kind).name!=kind)
        throw std::runtime_error("Unexpected EAGLE XML document kind");
    source.attributes["eagle_version"]=root["version"];
    return root;
}

inline const Element *library(const Element &parent,const QString &name,const QString &urn) {
    const Element *candidate=nullptr;
    int count=0;
    for (const auto &item : parent.child("libraries").children) {
        if (item.name!="library" || item["name"]!=name) continue;
        if (!urn.isEmpty() && item["urn"]==urn) return &item;
        candidate=&item;
        ++count;
    }
    return count==1 && (urn.isEmpty() || (*candidate)["urn"].isEmpty()) ? candidate : nullptr;
}

inline Object attributes(const Element &parent) {
    Object result;
    for (const auto &item : parent.children) if (item.name=="attribute") result[item["name"]]=item["value"];
    return result;
}
inline Object rules(const Element &board) {
    Object result;
    for (const auto &param : board.child("designrules").children)
        if (param.name=="param") result[param["name"]]=param["value"];
    return result;
}
inline std::optional<double> length(QString value) {
    static const QRegularExpression dimension(R"(^\s*([+-]?(?:\d+(?:\.\d*)?|\.\d+))\s*(mm|mil|in|inch|mic|um)?\s*$)",
                                               QRegularExpression::CaseInsensitiveOption);
    auto match=dimension.match(value);
    if (!match.hasMatch()) return {};
    const auto unit=match.captured(2).toLower();
    const double scale=unit=="mil" ? .0254 : unit=="in" || unit=="inch" ? 25.4 : unit=="mic" || unit=="um" ? .001 : 1;
    auto result=match.captured(1).toDouble()*scale;
    return std::isfinite(result) ? std::optional<double>(result) : std::nullopt;
}
inline QList<double> dimensions(const QString &values) {
    QList<double> result;
    for (const auto &value : values.split(QRegularExpression("\\s+"),Qt::SkipEmptyParts)) {
        auto parsed=length(value);
        result.append(parsed.value_or(NAN));
    }
    return result;
}
inline Object span(const Element &item) {return {{"first_line",item.line},{"last_line",item.line}};}
struct Placement {
    QPointF origin;
    double degrees=0;
    bool mirror=false;
    explicit Placement(const Element &item) : origin(item.xy()) {
        const auto rotation=item["rot"];
        mirror=rotation.contains('M');
        degrees=rotation.section('R',1).toDouble();
    }
    QPointF map(QPointF p) const {
        // Eagle flips the placed package across the world's Y axis after rotation.
        p=QTransform().rotate(degrees).map(p);
        if (mirror) p.setX(-p.x());
        return p+origin;
    }
    int layer(int layer) const {
        if (!mirror) return layer;
        if (layer>=1 && layer<=16) return 17-layer;
        if ((layer>=21 && layer<=42) || layer==51 || layer==52) return layer%2 ? layer+1 : layer-1;
        return layer;
    }
    double angle(double local) const {return mirror ? -(degrees+local) : degrees+local;}
};
inline Object segment(QPointF a,QPointF b,double angle) {
    Object result{{"kind","line"},{"start",point(a)},{"end",point(b)}};
    if (std::abs(angle)>1e-8 && std::abs(angle)<360 && a!=b) {
        const auto end=b-a;
        const double halfAngle=angle*std::numbers::pi/360;
        const auto center=(a+b)/2+QPointF(-end.y(),end.x())/(2*std::tan(halfAngle));
        result["kind"]="arc"; result["center"]=point(center); result["clockwise"]=angle<0;
    }
    return result;
}
inline Object layerRole(int index) {
    QString role,side;
    if (index>=1 && index<=16) {role="copper";side=index==1 ? "top" : index==16 ? "bottom" : "inner";}
    else if (index==20) role="outline";
    else if (index==46) role="milling";
    else if (index==21 || index==22 || index==25 || index==26 || index==27 || index==28) role="silkscreen";
    else if (index==29 || index==30) role="solder_mask";
    else if (index==31 || index==32) role="solder_paste";
    else if (index==44 || index==45) role="drill";
    else role="mechanical";
    if (side.isEmpty() && index>=21 && index<=32) side=index%2 ? "top" : "bottom";
    return {{"role",role},{"side",side},{"declared_layer_number",index},{"origin","eagle_layer"}};
}

struct Artwork {
    QMap<int,Array> operations;
    QMap<int,Object> apertures;
    QMap<int,Bounds> boxes, centerlines;
    QMap<int,QString> names;
    Array drillIndex;
    QMap<QString,Array> pads;
    const QString id;
    int serial=0;
    explicit Artwork(QString document) : id(std::move(document)) {}
    QString layerId(int n) const {return id+":design:"+QString::number(n);}
    QString aperture(int layer,QString shape,Array args) {
        const auto signature=shape+QString::fromLatin1(QJsonDocument(args).toJson(QJsonDocument::Compact));
        auto &definitions=apertures[layer];
        if (!definitions.contains(signature))
            definitions[signature]=Object{{"id",signature},{"shape",shape},{"parameters",args},{"unit_scale_mm",1}};
        return signature;
    }
    Object add(int layer,Object op,const Bounds &area,const Bounds &center={}) {
        op["id"]=id+":geometry:"+QString::number(++serial);
        op["polarity"]="dark"; op["layer_id"]=layerId(layer); op["source_id"]=id;
        op["bounds_mm"]=area.json();
        operations[layer].append(op);
        boxes[layer].merge(area); centerlines[layer].merge(center);
        return op;
    }
    Object wire(int layer,Object arc,double width,const Element &original) {
        Bounds area,center;
        includeSegment(center,arc,0); includeSegment(area,arc,width/2);
        arc["aperture_id"]=aperture(layer,"C",{width});
        arc["source_line"]=original.line;
        arc["eagle_attributes"]=original.attrs;
        if (layer==46) arc["machining_path"]=true;
        auto emitted=add(layer,arc,area,center);
        if (layer==46) {
            auto record=emitted;
            record["kind"]="milling_path";record["source_width_mm"]=width;
            record["plating"]=Value();record["diameter_mm"]=Value();
            drillIndex.append(record);
        }
        return emitted;
    }
    Object flash(int layer,QPointF pointMm,QString shape,Array args,double turn,const Element &original,double rounded=0) {
        double w=args.at(0).toDouble(),h=w;
        if (shape=="R" || shape=="O") h=args.at(1).toDouble();
        QRectF box=QTransform().rotate(turn).mapRect(QRectF(-w/2,-h/2,w,h)).translated(pointMm);
        Bounds area; area.add(box.topLeft()); area.add(box.bottomRight());
        Object operation{{"kind","flash"},{"position",point(pointMm)},{"aperture_id",aperture(layer,shape,args)},
                         {"transform",Object{{"rotation_deg",turn}}},{"source_line",original.line},{"eagle_attributes",original.attrs}};
        if (rounded>0 && shape=="R") operation["rounded_radius_mm"]=rounded;
        return add(layer,operation,area);
    }
    Object region(int layer,Array edges,const Element &original,bool pour) {
        Bounds box;
        for (const auto &edge : edges) includeSegment(box,edge.toObject(),0);
        return add(layer,{{"kind","region"},{"contours",Array{edges}},{"source_line",original.line},
            {"design_boundary_only",pour},{"eagle_attributes",original.attrs}},box,box);
    }
    Object drill(QPointF p,double diameter,const Element &original,QString plating,Array traversed={},QString via={}) {
        Bounds area; area.add(p,diameter/2);
        int layer=plating=="plated" ? 44 : 45;
        auto record=add(layer,{{"kind","hole"},{"start",point(p)},{"end",point(p)},{"diameter_mm",diameter},
            {"tool_id","Design · "+QString::number(diameter)+" mm"},{"source_line",original.line},
            {"source_id",id},{"layer_span",traversed},{"plating",plating},{"via_type",via},{"eagle_attributes",original.attrs}},area);
        if (!via.isEmpty()) {
            record["usage"]="via";
            operations[layer].last()=record;
        }
        drillIndex.append(record);
        return record;
    }
    Array layers() const {
        Array result;
        for (auto it=operations.cbegin();it!=operations.cend();++it) {
            const auto n=it.key();
            result.append(Object{{"id",layerId(n)},{"name",names.value(n,"EAGLE "+QString::number(n))},
                {"representation","design"},{"source_ids",Array{id}},{"function",layerRole(n)},
                {"operations",it.value()},{"apertures",apertures.value(n)},{"bounds_mm",boxes.value(n).json()},
                {"centerline_bounds_mm",centerlines.value(n).json()},{"image_polarity","positive"}});
        }
        return result;
    }
};

inline void geometry(Artwork &art,const Element &item,const Placement &placement,Source &source,bool local=false) {
    const auto layer=placement.layer(item["layer"].toInt());
    const auto shape=item.name;
    if (shape=="wire") {
        const double angle=item.get("curve")*(placement.mirror ? -1 : 1);
        auto arc=segment(placement.map(item.xy("x1","y1")),placement.map(item.xy("x2","y2")),angle);
        art.wire(layer,arc,item.get("width"),item);
    } else if (shape=="circle") {
        const auto center=placement.map(item.xy());
        const auto p=center+QPointF(item.get("radius"),0);
        art.wire(layer,{{"kind","arc"},{"center",point(center)},{"start",point(p)},{"end",point(p)},{"clockwise",false}},
                 item.get("width"),item);
    } else if (shape=="rectangle") {
        const auto a=item.xy("x1","y1"),b=item.xy("x2","y2"),center=(a+b)/2;
        const auto turn=QTransform().rotate(Placement(item).degrees);
        const QList<QPointF> corners{a,{b.x(),a.y()},b,{a.x(),b.y()}};
        Array edges;
        for (int i=0;i<4;++i)
            edges.append(segment(placement.map(center+turn.map(corners[i]-center)),
                                 placement.map(center+turn.map(corners[(i+1)%4]-center)),0));
        art.region(layer,edges,item,false);
    } else if (shape=="polygon") {
        QList<Element> vertices;
        for (const auto &vertex : item.children) if (vertex.name=="vertex") vertices.append(vertex);
        Array edges;
        for (int i=0;i<vertices.size();++i) {
            const auto &v=vertices[i], &next=vertices[(i+1)%vertices.size()];
            edges.append(segment(placement.map(v.xy()),placement.map(next.xy()),v.get("curve")*(placement.mirror ? -1 : 1)));
        }
        if (edges.size()>2) art.region(layer,edges,item,false);
    } else if (shape=="hole") art.drill(placement.map(item.xy()),item.get("drill"),item,"non_plated");
    else if (shape=="text") {
        if (!local) source.attributes["board_text_preserved"]=true;
    } else if (shape!="description" && shape!="pad" && shape!="smd" && shape!="vertex") {
        source.warn(item.line,"Unsupported EAGLE board geometry element",shape);
    }
}

inline Object declaration(const Element &item) {
    Object original=item.attrs;
    original["kind"]=item.name;
    if (!item.content.trimmed().isEmpty()) original["text"]=item.content.trimmed();
    if (!item.children.isEmpty()) {
        Array children;
        for (const auto &child : item.children) children.append(declaration(child));
        original["children"]=children;
    }
    return original;
}
inline double annulus(const Object &rules,QString key,double drill) {
    bool ok;
    auto factor=text(rules,"rv"+key).toDouble(&ok);
    auto min=length(text(rules,"rlMin"+key)), max=length(text(rules,"rlMax"+key));
    if (!ok || !min || !max || *min>*max || drill<=0) return 0;
    return drill+2*std::clamp(drill*factor,*min,*max);
}
inline Array nominalStackup(Source &source,const Object &rules,Artwork &art,QList<int> &signalLayers,Object &board) {
    const auto layout=text(rules,"layerSetup");
    const auto copper=dimensions(text(rules,"mtCopper")), isolation=dimensions(text(rules,"mtIsolate"));
    auto matches=QRegularExpression(R"((\d+))").globalMatch(layout);
    while (matches.hasNext()) {
        int n=matches.next().captured(1).toInt();
        if (n<1 || n>16 || (!signalLayers.isEmpty() && n<=signalLayers.last())) {
            source.warn(0,"Ambiguous active conductive layer setup",layout);
            signalLayers.clear(); break;
        }
        signalLayers.append(n);
    }
    Array rows;
    if (signalLayers.isEmpty()) return rows;
    bool known=true;
    double depth=0;
    auto add=[&](QString label,QString kind,double thickness,Value layer=Value()) {
        rows.append(Object{{"id",source.id+":stack:"+QString::number(rows.size()+1)},
            {"order",rows.size()+1},{"name",label},{"function",kind},{"source_id",source.id},
            {"origin","nominal_design"},{"layer_id",layer},{"thickness_mm",std::isfinite(thickness)?Value(thickness):Value()},
            {"depth_from_top_mm",known ? Value(depth) : Value()},{"material_id",Value()}});
        if (std::isfinite(thickness)) depth+=thickness; else known=false;
    };
    for (int i=0;i<signalLayers.size();++i) {
        const int duct=signalLayers[i];
        if (i) {
            const int prior=signalLayers[i-1];
            // Eagle lists dielectric intervals in layerSetup order, copper by layer number.
            add(QString("Dielectric %1–%2").arg(prior).arg(duct),"dielectric",isolation.value(i-1,NAN));
        }
        add(art.names.value(duct,QString::number(duct)),"copper",copper.value(duct-1,NAN),art.layerId(duct));
    }
    board["nominal_conductive_layers"]=Array::fromVariantList([&]{
        QVariantList result; for (int n : signalLayers) result.append(n); return result;
    }());
    board["nominal_layer_count"]=signalLayers.size();
    board["nominal_thickness_mm"]=known ? Value(depth) : Value();
    board["nominal_stackup_source_id"]=source.id;
    board["design_rules"]=rules;
    return rows;
}

inline Object board(Source &source) {
    auto root=read(source,"board");
    const auto &drawing=root.child("drawing"), &board=drawing.child("board");
    Artwork art(source.id);
    for (const auto &layer : drawing.child("layers").children) art.names[layer["number"].toInt()]=layer["name"];
    const auto settings=rules(board);
    Object meta{{"source_id",source.id},{"eagle_version",root["version"]}};
    QList<int> active;
    const auto stackup=nominalStackup(source,settings,art,active,meta);
    QSet<int> observed;
    const auto plain=Placement(Element{});
    for (const auto &item : board.child("plain").children) geometry(art,item,plain,source);

    QHash<QString,const Element *> packages;
    QHash<QString,QString> footprintIds;
    Array footprints, components, nets, pads, viaRecords, annotations;
    for (const auto &library : board.child("libraries").children) {
        if (library.name!="library") continue;
        for (const auto &package : library.child("packages").children) {
            if (package.name!="package") continue;
            const auto key=library["name"]+QChar(0x1f)+library["urn"]+QChar(0x1f)+package["name"];
            const auto id=source.id+":footprint:"+QString::number(footprints.size()+1);
            packages.insert(key,&package); footprintIds.insert(key,id);
            footprints.append(Object{{"id",id},{"name",package["name"]},{"library",library["name"]},{"library_urn",library["urn"]},{"source_id",source.id},
                {"original",declaration(package)}});
        }
    }
    QHash<QString,Object> padByKey;
    QHash<QString,QString> componentIds;
    for (const auto &item : board.child("elements").children) {
        if (item.name!="element") continue;
        const auto name=item["name"];
        const auto id=source.id+":placement:"+QString::number(components.size()+1);
        const auto *lib=library(board,item["library"],item["library_urn"]);
        const auto key=item["library"]+QChar(0x1f)+(lib ? (*lib)["urn"] : QString())+QChar(0x1f)+item["package"];
        const auto *package=lib ? packages.value(key) : nullptr;
        const Placement placement(item);
        auto attrs=attributes(item);
        Object component{{"id",id},{"reference",name},{"source_id",source.id},{"source_kind","brd"},
            {"library",item["library"]},{"library_urn",item["library_urn"]},{"footprint",item["package"]},
            {"footprint_id",footprintIds.value(key)},{"value",item["value"]},{"position_mm",point(placement.origin)},
            {"source_rotation_deg",placement.degrees},{"rotation_code",item["rot"]},{"mirrored",placement.mirror},
            {"side",placement.mirror ? "bottom" : "top"},{"attributes",attrs},
            {"manufacturer",attrs.value("MANUFACTURER")},{"part_number",attrs.value("MPN")},
            {"designation",attrs.value("DEVICE")},{"model_reference",item["package3d_urn"]},{"source_line",item.line}};
        componentIds.insert(name,id);
        Array pinList, ids;
        if (!package) source.warn(item.line,"Footprint definition is unavailable",item["package"]);
        else for (const auto &shape : package->children) {
            if (shape.name!="pad" && shape.name!="smd") {geometry(art,shape,placement,source,true);continue;}
            const bool smd=shape.name=="smd";
            const auto pin=shape["name"];
            const auto padId=id+":pad:"+QString::number(pinList.size()+1);
            const auto p=placement.map(shape.xy());
            const double diameter=shape.get("drill");
            Array references;
            QList<int> layers=smd ? QList<int>{placement.layer(shape["layer"].toInt())} : active;
            if (!smd && diameter>0) art.drill(p,diameter,shape,"plated",active.isEmpty()?Array{}:Array{active.front(),active.back()});
            for (int layer : layers) {
                observed.insert(layer);
                auto size=shape.get("diameter");
                bool estimated=false;
                double x=shape.get("dx"),y=shape.get("dy");
                QString apertureShapeCode="R";
                Array args;
                if (smd) args={x,y};
                else {
                    if (size<=0) {
                        size=annulus(settings,layer==1 ? "PadTop" : layer==16 ? "PadBottom" : "PadInner",diameter);
                        estimated=true;
                    }
                    const auto form=shape["shape"];
                    if (form=="square") {apertureShapeCode="R";args={size,size};}
                    else if (form=="octagon") {apertureShapeCode="P";args={size,8,22.5};}
                    else if (form=="long" || form=="offset") {
                        apertureShapeCode="O";args={2*size,size};
                    } else {apertureShapeCode="C";args={size};}
                }
                if (args.at(0).toDouble()<=0) continue;
                auto location=p;
                if (!smd && shape["shape"]=="offset") {
                    auto offset=QTransform().rotate(Placement(shape).degrees).map(QPointF(size/2,0));
                    location=placement.map(shape.xy()+offset);
                }
                const auto op=art.flash(layer,location,apertureShapeCode,args,placement.angle(Placement(shape).degrees),shape,
                    smd ? std::min(x,y)*shape.get("roundness")/200 : 0);
                references.append(Object{{"geometry_id",op["id"]},{"layer_id",op["layer_id"]},{"derived_size",estimated}});
            }
            Object pad{{"id",padId},{"kind",smd ? "smd" : "through_hole"},{"component_id",id},
                {"component_reference",name},{"terminal",pin},{"source_id",source.id},{"position_mm",point(p)},
                {"geometry",references},{"terminal_attributes",shape.attrs},{"source_line",shape.line}};
            padByKey.insert(name+QChar(0x1f)+pin,pad);
            pads.append(pad); pinList.append(pad);ids.append(padId);
        }
        component["pad_ids"]=ids;
        component["terminals"]=pinList;
        components.append(component);
    }
    for (const auto &signal : board.child("signals").children) {
        if (signal.name!="signal") continue;
        const auto net=signal["name"];
        const auto netId=source.id+":net:"+QString::number(nets.size()+1);
        Array members;
        for (const auto &item : signal.children) {
            const auto kind=item.name;
            if (kind=="contactref") {
                const auto reference=item["element"], terminal=item["pad"];
                const auto pad=padByKey.value(reference+QChar(0x1f)+terminal);
                if (pad.isEmpty()) source.warn(item.line,"Unresolved EAGLE signal pad reference",reference+"."+terminal);
                const auto geometries=pad.value("geometry").toArray();
                Object member{{"kind","pad"},{"pad_id",pad.value("id")},{"source_id",source.id},
                    {"component_reference",reference},{"component_id",componentIds.value(reference)},{"terminal",terminal},
                    {"position_mm",pad.value("position_mm")},{"geometry",geometries}};
                if (!geometries.isEmpty()) {
                    auto first=geometries.first().toObject();
                    member["geometry_id"]=first["geometry_id"]; member["layer_id"]=first["layer_id"];
                }
                members.append(member);
            } else if (kind=="wire" || kind=="polygon") {
                int layer=item["layer"].toInt(); observed.insert(layer);
                Object op;
                if (kind=="wire") op=art.wire(layer,segment(item.xy("x1","y1"),item.xy("x2","y2"),item.get("curve")),item.get("width"),item);
                else {
                    QList<Element> vertices;
                    for (const auto &vertex : item.children) if (vertex.name=="vertex") vertices.append(vertex);
                    Array edges;
                    for (int i=0;i<vertices.size();++i) {
                        const auto &v=vertices[i],&next=vertices[(i+1)%vertices.size()];
                        edges.append(segment(v.xy(),next.xy(),v.get("curve")));
                    }
                    if (edges.size()<3) {source.warn(item.line,"Incomplete design polygon",net);continue;}
                    op=art.region(layer,edges,item,true);
                }
                members.append(Object{{"kind",kind=="wire" ? "trace" : "design_polygon"},{"geometry_id",op["id"]},
                    {"layer_id",op["layer_id"]},{"source_id",source.id},{"source_line",item.line}});
            } else if (kind=="via") {
                const auto limits=item["extent"].split('-');
                int a=limits.value(0).toInt(),b=limits.value(1).toInt();
                const bool valid=a>=1 && b<=16 && a<b;
                Array traversed=valid ? Array{a,b} : Array{};
                const auto via=valid ? a==1 && b==16 ? "through" : a==1 || b==16 ? "blind" : "buried" : "";
                const auto drill=art.drill(item.xy(),item.get("drill"),item,"plated",traversed,via);
                Array copperShapes;
                if (valid) for (int n : active) {
                    if (n<a || n>b) continue;
                    observed.insert(n);
                    const auto size=item.get("diameter");
                    const auto resolved=size>0 ? size : annulus(settings,n==1 || n==16 ? "ViaOuter" : "ViaInner",item.get("drill"));
                    if (resolved<=0) continue;
                    auto shape=item["shape"];
                    auto op=art.flash(n,item.xy(),shape=="square" ? "R" : shape=="octagon" ? "P" : "C",
                        shape=="square" ? Array{resolved,resolved} : shape=="octagon" ? Array{resolved,8,22.5} : Array{resolved},0,item);
                    copperShapes.append(Object{{"geometry_id",op["id"]},{"layer_id",op["layer_id"]},{"derived_size",size<=0}});
                }
                Object row{{"kind","via"},{"geometry_id",drill["id"]},{"layer_id",drill["layer_id"]},{"position_mm",point(item.xy())},
                    {"diameter_mm",drill["diameter_mm"]},{"layer_span",traversed},{"source_id",source.id},{"net",net},{"geometry",copperShapes}};
                viaRecords.append(row); members.append(row);
            } else source.warn(item.line,"Uninterpreted EAGLE signal element",kind);
        }
        nets.append(Object{{"id",netId},{"name",net},{"source_id",source.id},{"provenance","declared"},
            {"method","EAGLE design connectivity"},{"members",members}});
    }
    QList<int> used=observed.values();
    std::sort(used.begin(),used.end());
    Array usedLayers;
    for (int layer : used) if (layer>=1 && layer<=16) usedLayers.append(layer);
    meta["used_copper_layers"]=usedLayers;
    const auto bounds=art.centerlines.value(20);
    meta["profile_bounds_mm"]=bounds.json();
    if (bounds.valid()) meta["profile_size_mm"]=Array{bounds.right-bounds.left,bounds.top-bounds.bottom};
    // Text is source-preserved. Its font outlines are not required for electrical geometry.
    for (const auto &item : board.child("plain").children)
        if (item.name=="text") annotations.append(declaration(item));
    return {{"layers",art.layers()},{"components",components},{"footprints",footprints},{"pads",pads},{"nets",nets},
        {"stackup",stackup},{"drills",art.drillIndex},{"design_vias",viaRecords},{"board",meta},{"design_annotations",annotations}};
}
} // namespace eagle
