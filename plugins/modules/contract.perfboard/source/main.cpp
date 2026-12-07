// SPDX-License-Identifier: GPL-3.0-only
#include "geometry.hpp"
#include "placement.hpp"
#include "movement.hpp"
#include "planar.hpp"
#include "netlist_connections.hpp"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QSaveFile>
#include <iostream>

namespace perf {
inline QByteArray json(const Object &object) {return QJsonDocument(object).toJson(QJsonDocument::Compact);}
inline QByteArray read(const QString &path) {
    QFile file(path);
    if(!file.open(QIODevice::ReadOnly)) fail(u"Cannot open Perfboard input."_s);
    const auto bytes=file.read(32*1024*1024+1);
    if(bytes.size()>32*1024*1024 || file.error()!=QFileDevice::NoError) fail(u"Unable to read complete Perfboard input."_s);
    return bytes;
}
inline Object parse(const QByteArray &bytes) {
    const auto doc=QJsonDocument::fromJson(bytes);
    if(!doc.isObject()) fail(u"Expected a Perfboard JSON object."_s);
    return doc.object();
}
inline QString hash(const QByteArray &bytes) {return QString::fromLatin1(QCryptographicHash::hash(bytes,QCryptographicHash::Sha256).toHex());}
inline void write(const QString &path,const QByteArray &bytes) {
    QSaveFile file(path);
    if(!file.open(QIODevice::WriteOnly)||file.write(bytes)!=bytes.size()||!file.commit()) fail(u"Cannot write Perfboard output."_s);
}
inline Object catalog() {
    return {{u"boards"_s,Array{
        Object{{u"label"_s,u"Compact isolated pads · 11 × 16"_s},{u"board"_s,board(u"B1"_s,u"isolated"_s,11,16,0.)}},
        Object{{u"label"_s,u"Stripboard · 18 × 24"_s},{u"board"_s,board(u"B1"_s,u"strip"_s,18,24,0.)}},
        Object{{u"label"_s,u"Mixed rows · 11 × 16"_s},{u"board"_s,board(u"B1"_s,u"mixed"_s,11,16,0.)}}
    }},{u"standoffs"_s,Array{Object{{u"id"_s,u"M2-brass-40"_s},{u"height_mm"_s,40},{u"material"_s,u"brass"_s}},
        Object{{u"id"_s,u"M2-brass-60"_s},{u"height_mm"_s,60},{u"material"_s,u"brass"_s}},
        Object{{u"id"_s,u"M2-nylon-40"_s},{u"height_mm"_s,40},{u"material"_s,u"nylon"_s}},
        Object{{u"id"_s,u"M2-nylon-60"_s},{u"height_mm"_s,60},{u"material"_s,u"nylon"_s}}}},
        {u"mounting_hardware"_s,Object{{u"thread"_s,u"M2"_s},{u"screw"_s,u"nominal steel M2 socket head"_s},
            {u"nut"_s,u"nominal steel M2 hex"_s},{u"washer"_s,u"nominal steel M2 plain washer"_s}}},
        {u"materials"_s,materials()}};
}
inline Object edit(const Object &req) {
    const auto op=text(req,u"operation"_s);
    const auto data=req.value(u"fields"_s).toObject();
    if(op==u"new") return Model(empty(identity(data,u"id"_s),text(data,u"title"_s))).data;
    if(op==u"demo") return Model(demo(identity(data,u"id"_s))).data;
    auto model=Model(req.value(u"model"_s).toObject());
    if(op==u"move_component") return ComponentMove(model,data).apply(text(data,u"target"_s));
    auto graph=model.data;
    const auto id=text(data,u"id"_s);
    auto update=[&](QString key,Object row,bool remove=false) {
        auto list=array(graph,key);
        for(qsizetype i=0;i<list.size();++i) if(text(list[i].toObject(),u"id"_s)==text(row,u"id"_s)) {
            if(remove) list.removeAt(i);else list.replace(i,row);
            graph.insert(key,list);return;
        }
        if(remove) fail(u"No item with that identifier."_s);
        list.append(row);graph.insert(key,list);
    };
    if(op==u"board") {
        auto entry=board(identity(data,u"id"_s),text(data,u"pattern"_s),11,16,0.);
        for(auto it=data.begin();it!=data.end();++it) entry.insert(it.key(),it.value());
        update(u"boards"_s,entry);
    } else if(op==u"part") {
        update(u"parts"_s,data);
    } else if(op==u"associate_component") {
        const auto parts=array(graph,u"parts"_s);
        const auto match=std::find_if(parts.begin(),parts.end(),[&](const auto &row){return text(row.toObject(),u"id"_s)==id;});
        if(match==parts.end()) fail(u"Select a placed generic component."_s);
        const auto reference=data.value(u"reference"_s).toObject();
        identity(reference,u"dataset_id"_s);
        if(!QRegularExpression(u"^[0-9a-f]{64}$"_s).match(text(reference,u"sha256"_s)).hasMatch())
            fail(u"The component Dataset reference must pin a verified payload."_s);
        update(u"parts"_s,associateComponent(match->toObject(),data.value(u"component_fields"_s).toObject(),reference));
    } else if(op==u"wire") {
        update(u"links"_s,data);
    } else if(op==u"remove_part"||op==u"remove_wire"||op==u"remove_board") {
        update(op==u"remove_part"?u"parts"_s:op==u"remove_wire"?u"links"_s:u"boards"_s,Object{{u"id"_s,id}},true);
    } else if(op==u"stack") {
        const double separation=number(data,u"spacing_mm"_s,4.,125.);
        auto boards=array(graph,u"boards"_s);
        double z=boards.first().toObject().value(u"z_mm"_s).toDouble();
        for(qsizetype i=1;i<boards.size();++i) {
            auto row=boards[i].toObject();z+=separation+row.value(u"thickness_mm"_s).toDouble();
            row.insert(u"z_mm"_s,z);boards.replace(i,row);
        }
        graph.insert(u"boards"_s,boards);graph.insert(u"standoffs"_s,text(data,u"standoffs"_s));
    } else if(op==u"cut") {
        auto cuts=array(graph,u"cuts"_s);const auto key=model.canonical(model.hole(text(data,u"hole"_s)));
        bool removed=false;
        for(qsizetype i=0;i<cuts.size();++i) if(model.canonical(model.hole(cuts[i].toString()))==key) {cuts.removeAt(i);removed=true;break;}
        if(!removed) cuts.append(key);
        graph.insert(u"cuts"_s,cuts);
    } else if(op==u"net") {
        const auto key=model.canonical(model.hole(text(data,u"hole"_s)));
        Array next;
        for(const auto &row:array(graph,u"assignments"_s))
            if(model.canonical(model.hole(text(row.toObject(),u"hole"_s)))!=key) next.append(row);
        if(!text(data,u"net"_s).isEmpty()) next.append(Object{{u"hole"_s,key},{u"net"_s,identity(data,u"net"_s)}});
        graph.insert(u"assignments"_s,next);
    } else fail(u"Unsupported Perfboard edit."_s);
    return Model(graph).data;
}
inline Object extract(const Object &request) {
    const auto model=Model(request.value(u"model"_s).toObject());
    const auto id=identity(request,u"board"_s);
    if(!model.board_by_id.contains(id)) fail(u"Unknown board."_s);
    auto result=model.data;Array boards,parts,links,cuts,labels;
    auto belongs=[&](const QString &key){return model.boards[model.hole(key).board].id==id;};
    for(const auto &row:array(result,u"boards"_s))
        if(text(row.toObject(),u"id"_s)==id) boards.append(row);
    for(const auto &row:array(result,u"parts"_s))
        if(belongs(text(array(row.toObject(),u"terminals"_s).first().toObject(),u"hole"_s))) parts.append(row);
    for(const auto &row:array(result,u"links"_s))
        if(belongs(text(row.toObject(),u"a"_s)) && belongs(text(row.toObject(),u"b"_s))) links.append(row);
    for(const auto &row:array(result,u"cuts"_s)) if(belongs(row.toString())) cuts.append(row);
    for(const auto &row:array(result,u"assignments"_s)) if(belongs(text(row.toObject(),u"hole"_s))) labels.append(row);
    result.insert(u"boards"_s,boards);result.insert(u"parts"_s,parts);result.insert(u"links"_s,links);
    result.insert(u"cuts"_s,cuts);result.insert(u"assignments"_s,labels);result.insert(u"standoffs"_s,u"none"_s);
    return Model(result).data;
}
inline Object render(const Model &model,const QString &directory) {
    Array layers;Object geometry;
    auto layer=[&](QString id,const Mesh &mesh,double opacity=1.) {
        if(mesh.faces.isEmpty()) return;
        const auto bytes=mesh.vtp();
        const auto name=id+u".vtp"_s;
        write(QDir(directory).filePath(name),bytes);
        Object row{{u"id"_s,id},{u"artifact"_s,name},{u"sha256"_s,hash(bytes)},{u"format"_s,u"vtp"_s},
            {u"color_array"_s,u"perfboard_rgb"_s},{u"color"_s,u"0.66;0.66;0.66"_s},{u"opacity"_s,opacity},{u"line_width"_s,1.}};
        layers.append(row);
    };
    const auto recipe=model.data.value(u"library_preview"_s).toObject();
    if(!recipe.isEmpty()) {
        GXPackage::Mesh package;
        GXPackage::generate(recipe,{},&package);
        Mesh mesh;
        package.visit([&](const auto &points,int group,int){
            QList<Vec> vertices;
            for(const auto &point:points) vertices.append({point.x,point.y,point.z});
            const auto rgb=package.colorForPart(group);
            mesh.face(vertices,0,QColor::fromRgbF(rgb[0],rgb[1],rgb[2]));
        });
        layer(u"package-preview"_s,mesh);
        return {{u"schema"_s,u"gxtxt.perfboard.scene.v1"_s},{u"layers"_s,layers},{u"holes"_s,Array{}}};
    }
    for(int i=0;i<model.boards.size();++i) {
        Mesh mesh;substrate(mesh,model.boards[i],model.offset[i]);
        layer(u"board-"_s+model.boards[i].id,mesh);
    }
    Mesh parts,wires,mounts;
    Array partRefs;
    for(const auto &raw:array(model.data,u"parts"_s)) {
        const auto part=raw.toObject();
        partRefs.append(text(part,u"id"_s));
        physicalPart(parts,model,part,model.total+partRefs.size());
    }
    const auto draft=model.data.value(u"placement_preview"_s).toObject();
    if(!draft.isEmpty()) {
        Mesh ghost;
        physicalPart(ghost,model,draft,0,true);
        layer(u"placement-preview"_s,ghost,.52);
    }
    if(model.data.contains(u"placement_guide"_s)) {
        Mesh marks;
        const QColor guide(80,119,107);
        for(const auto &candidate:model.data.value(u"placement_guide"_s).toArray()) {
            const auto hole=model.hole(candidate.toString());
            const auto &b=model.boards[hole.board];
            const auto center=b.center(hole.index);
            const auto inner=b.hole/2+.065,outer=std::min(b.pitch*.47,inner+.16);
            marks.ring(center,inner,outer,b.z+.014,b.z+.032,hole.node+1,guide,false,12);
            const auto z=b.z-b.thickness-b.copper;
            marks.ring(center,inner,outer,z-.032,z-.014,hole.node+1,guide,false,12);
        }
        layer(u"placement-guides"_s,marks);
    }
    conductors(wires,model);hardware(mounts,model);
    layer(u"components"_s,parts);layer(u"conductors"_s,wires);layer(u"mounting"_s,mounts);
    Array holes;
    for(int i=0;i<model.boards.size();++i) {
        const auto &b=model.boards[i];
        for(int p=0;p<b.rows*b.columns;++p) holes.append(b.mount.contains(p)?QString():model.key(i,p));
    }
    return {{u"schema"_s,u"gxtxt.perfboard.scene.v1"_s},{u"layers"_s,layers},{u"holes"_s,holes},{u"part_refs"_s,partRefs}};
}
inline Object summary(const Model &model) {
    auto result=model.connectivity();
    Array lengths;
    auto issues=result.value(u"issues"_s).toArray();
    for(const auto &raw:array(model.data,u"links"_s)) {
        const auto row=raw.toObject();const auto kind=text(row,u"kind"_s);
        const auto path=route(model,row);
        const double length=path.length;
        if(kind==u"cable" && path.tight) issues.append(Object{{u"kind"_s,u"bend"_s},
            {u"message"_s,text(row,u"id"_s)+u": route is tighter than the Cable Dataset bend radius."_s}});
        if(kind==u"cable" && length>row.value(u"nominal_length_mm"_s).toDouble())
            issues.append(Object{{u"kind"_s,u"length"_s},{u"message"_s,text(row,u"id"_s)+u": route exceeds nominal cable length."_s}});
        Object line{{u"id"_s,text(row,u"id"_s)},{u"kind"_s,kind},{u"a"_s,text(row,u"a"_s)},{u"b"_s,text(row,u"b"_s)},{u"length_mm"_s,length}};
        // Copper bulk resistance at 20 °C excludes contacts, joints and skin effect.
        if(kind!=u"solder" && kind!=u"cable" && text(row,u"material"_s)==u"copper")
            line.insert(u"estimated_dc_ohm"_s,1.724e-5*length/row.value(u"area_mm2"_s).toDouble());
        lengths.append(line);
    }
    result.insert(u"links"_s,lengths);
    result.insert(u"issues"_s,issues);
    return result;
}
inline Object netlist(const Model &model) {
    const auto report=model.connectivity();
    Array nodes,components,diagnostics;
    Object attachments;
    QHash<QString,QHash<QString,int>> positions;
    for(const auto &raw:array(model.data,u"parts"_s)) {
        const auto part=raw.toObject();
        int position=0;
        auto &partPositions=positions[text(part,u"id"_s)];
        for(const auto &pin:array(part,u"terminals"_s)) partPositions.insert(text(pin.toObject(),u"pin"_s),++position);
    }
    for(const auto &raw:array(report,u"nets"_s)) {
        const auto row=raw.toObject();Array contacts;
        for(const auto &rawTerminal:array(row,u"terminals"_s)) {
            const auto term=rawTerminal.toObject();const auto part=text(term,u"component"_s),pin=text(term,u"pin"_s);
            contacts.append(Object{{u"component_id"_s,part},{u"terminal_id"_s,part+u":terminal:"_s+pin},
                {u"position"_s,positions.value(part).value(pin)},{u"terminal"_s,pin},{u"pin"_s,pin},
                {u"role"_s,pin},{u"physical_pad"_s,text(term,u"hole"_s)}});
            auto ports=attachments.value(part).toObject();ports.insert(pin,Object{{u"id"_s,row.value(u"id"_s)},{u"name"_s,row.value(u"name"_s)}});attachments.insert(part,ports);
        }
        nodes.append(Object{{u"id"_s,row.value(u"id"_s)},{u"name"_s,row.value(u"name"_s)},{u"scope_id"_s,u"main"_s},{u"connections"_s,contacts}});
    }
    for(const auto &raw:array(model.data,u"parts"_s)) {
        const auto row=raw.toObject();const auto id=text(row,u"id"_s);
        Array pins,connected;
        for(const auto &rawPin:array(row,u"terminals"_s)) {
            const auto mapped=rawPin.toObject();const auto name=text(mapped,u"pin"_s);
            const auto node=attachments.value(id).toObject().value(name).toObject();
            pins.append(Object{{u"id"_s,id+u":terminal:"_s+name},{u"pin"_s,name},{u"position"_s,pins.size()+1},
                {u"role"_s,name},{u"node_id"_s,node.value(u"id"_s)},{u"node_name"_s,node.value(u"name"_s)},
                {u"footprint_pads"_s,Array{name}},{u"physical_pad"_s,mapped.value(u"hole"_s)},
                {u"unconnected"_s,node.isEmpty()}});
            connected.append(node.value(u"id"_s));
        }
        const auto library=row.value(u"library"_s).toObject();
        Object component{{u"id"_s,id},{u"identifier"_s,id},
            {u"value"_s,Object{{u"expression"_s,row.value(u"value"_s)},{u"evaluation"_s,u"opaque"_s}}},
            {u"type"_s,u"physical"_s},{u"type_label"_s,row.value(u"form"_s)},{u"classification"_s,u"physical"_s},
            {u"scope_id"_s,u"main"_s},{u"terminals"_s,pins},{u"nodes"_s,connected},{u"library"_s,library.value(u"library_id"_s)},
            {u"library_reference"_s,library}};
        if(row.contains(u"netlist_instance"_s)) component.insert(u"source_instance"_s,row.value(u"netlist_instance"_s));
        const auto recipe=row.value(u"package_recipe"_s).toObject();
        if(!recipe.isEmpty()) component.insert(u"footprint"_s,recipe.value(u"definition"_s));
        components.append(component);

    }
    for(const auto &raw:array(report,u"issues"_s)) {
        const auto row=raw.toObject();
        diagnostics.append(Object{{u"severity"_s,u"warning"_s},{u"code"_s,row.value(u"kind"_s)},{u"message"_s,row.value(u"message"_s)}});
    }
    const auto src=json(model.data);
    return {{u"schema"_s,u"gxtxt.electrical_netlist.v1"_s},{u"version"_s,1},{u"title"_s,model.data.value(u"title"_s)},
        {u"source_kind"_s,u"schematic_connectivity"_s},{u"components"_s,components},{u"nodes"_s,nodes},
        {u"source"_s,Object{{u"format"_s,u"perfboard_connectivity"_s},{u"dialect"_s,u"GX-TXT perfboard"_s},
            {u"original_base64"_s,QString::fromLatin1(src.toBase64())},{u"filename"_s,text(model.data,u"id"_s)+u".perfboard.json"_s},
            {u"encoding"_s,u"UTF-8"_s},{u"sha256"_s,hash(src)}}},
        {u"scopes"_s,Array{Object{{u"id"_s,u"main"_s},{u"name"_s,u"Perfboard"_s},{u"kind"_s,u"circuit"_s},{u"ports"_s,Array{}}}}},
        {u"parameters"_s,Array{}},{u"commands"_s,Array{}},{u"models"_s,Array{}},{u"dependencies"_s,Array{}},{u"statements"_s,Array{}},{u"dataset_references"_s,Array{Object{{u"dataset_id"_s,model.data.value(u"id"_s)},{u"role"_s,u"related_perfboard"_s}}}},
        {u"diagnostics"_s,diagnostics},{u"summary"_s,Object{{u"state"_s,diagnostics.empty()?u"complete"_s:u"partial"_s},
            {u"warnings"_s,diagnostics.size()},{u"errors"_s,0},{u"components"_s,components.size()},{u"nodes"_s,nodes.size()},
            {u"parameters"_s,0},{u"subcircuits"_s,0},{u"sheets"_s,0},{u"physical_components"_s,components.size()},{u"schematic_symbols"_s,0}}}};
}
}
int main(int argc,char **argv) {
    QCoreApplication app(argc,argv);
    using namespace perf;
    try {
        const auto args=app.arguments();
        if(args.size()!=4) fail(u"Usage: perfboard OP INPUT OUTPUT"_s);
        const auto action=args[1];const auto data=parse(read(args[2]));
        if(action==u"edit") write(args[3],json(edit(data)));
        else if(action==u"netlist_branches") write(args[3],json(planNetlistBranches(data)));
        else if(action==u"placement_template") write(args[3],json(placementTemplate(
            data.value(u"entry"_s).toObject(),data.value(u"reference"_s).toObject())));
        else if(action==u"catalog_placement_template") write(args[3],json(catalogPlacementTemplate(data)));
        else if(action==u"placement") {
            const Model model(data.value(u"model"_s).toObject());
            auto result=placementPlan(model,data);
            result.insert(u"projection"_s,planarPart(model,result.value(u"part"_s).toObject()));
            write(args[3],json(result));
        }
        else if(action==u"planar") write(args[3],json(planarBoard(data)));
        else if(action==u"move_options") {
            const Model model(data.value(u"model"_s).toObject());
            write(args[3],json(ComponentMove(model,data).options()));
        }
        else if(action==u"extract") write(args[3],json(extract(data)));
        else if(action==u"catalog") write(args[3],json(catalog()));
        else if(action==u"board_validate") write(args[3],json(boardDefinition(data)));
        else if(action==u"board_model") write(args[3],json(boardModel(data)));
        else if(action==u"board_mesh") {
            const Model single(boardModel(data));
            Mesh mesh;
            substrate(mesh,single.boards.front(),0);
            conductors(mesh,single);
            write(args[3],mesh.vtp());
            std::cout << "ok 1\n";
        }
        else if(action==u"board_library") {
            if(text(data,u"schema"_s)!=u"gxtxt.perfboard.board_library.v1" ||
               !data.value(u"boards"_s).isArray()) fail(u"Unsupported Perfboard Library format."_s);
            const auto boards=array(data,u"boards"_s);
            if(boards.empty()||boards.size()>256) fail(u"Supply one to 256 definitions per library."_s);
            QSet<QString> ids;
            Array canonical;
            for(const auto &item:boards) {
                const auto row=boardDefinition(item.toObject());
                const auto id=identity(row,u"id"_s);
                if(ids.contains(id)) fail(u"Duplicate standalone board ID: "_s+id);
                ids.insert(id);canonical.append(row);
            }
            write(args[3],json(Object{{u"schema"_s,u"gxtxt.perfboard.board_library.v1"_s},{u"boards"_s,canonical}}));
        }
        else {
            const Model model(data);
            if(action==u"validate") write(args[3],json(model.data));
            else if(action==u"report") write(args[3],json(summary(model)));
            else if(action==u"netlist") write(args[3],json(netlist(model)));
            else if(action==u"scene") {
                const QDir output(args[3]);
                write(output.filePath(u"scene.json"_s),json(render(model,output.absolutePath())));
                std::cout << "ok 1\n";
            } else fail(u"Unknown native Perfboard operation."_s);
        }
        return 0;
    } catch(const std::exception &error) {std::cerr<<error.what()<<'\n';return 1;}
}
