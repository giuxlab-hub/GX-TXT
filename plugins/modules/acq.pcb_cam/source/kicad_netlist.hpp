// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "kicad_board.hpp"

namespace kicad {
inline Node xmlNode(const eagle::Element &element) {
    Node result{element.name,{},element.line,true};
    if (!element.content.trimmed().isEmpty()) result.children.append(Node{element.content,{},element.line,false});
    for (auto it=element.attrs.begin();it!=element.attrs.end();++it) {
        result.children.append(Node{it.key(),{Node{it.value().toString(),{},element.line,false}},element.line,true});
    }
    for (const auto &child : element.children) result.children.append(xmlNode(child));
    return result;
}

inline QStringList stamps(const Node &item) {
    QStringList result;
    for (const auto &child : item.children)
        if (!child.list) result.append(child.token.split(QRegularExpression("\\s+"),Qt::SkipEmptyParts));
    return result;
}
inline Object netAttributes(const Node &item) {
    Object attributes;
    for (const auto &field : item.child(u"fields").children)
        if (field.token=="field" && !field.get(u"name").isEmpty()) attributes[field.get(u"name")]=field.value();
    for (const auto &property : item.children)
        if (property.token=="property" && !property.get(u"name").isEmpty()) attributes[property.get(u"name")]=property.get(u"value");
    return attributes;
}

inline QString sheetPath(QString path) {
    if (!path.isEmpty() && !path.endsWith('/')) path.append('/');
    return path;
}

inline Object netlist(Source &source,bool xml) {
    if (source.bytes.size()>8*1024*1024) throw std::runtime_error("KiCad netlist exceeds the Netlist original-source limit");
    const auto root=xml ? xmlNode(eagle::xmlTree(source,"export")) : sexpr::Reader(source.bytes).read("export");
    if (!root.has(u"version") || !root.has(u"components") || !root.has(u"nets"))
        throw std::runtime_error("Expected a complete KiCad netlist export");
    const auto design=root.child(u"design");
    const QString tool=design.get(u"tool");
    const auto version=root.get(u"version");
    const auto format=xml ? "kicadxml" : "kicadsexpr";
    Array scopes{Object{{"id","main"},{"name","Schematic"},{"kind","circuit"},{"parent_scope_id",Value()},
        {"ports",Array{}},{"source",documentLocation(design)}}}, sheets, diagnostics, components,nodes, definitions, symbols;
    QHash<QString,QString> scopeByPath{{"/","main"}}, scopeByName{{"/","main"}}, definitionIds;
    QHash<QString,Object> devices;
    auto warn=[&](const Node &node,QString message) {
        diagnostics.append(Object{{"severity","warning"},{"code","kicad_netlist"},{"message",message},{"source",documentLocation(node)}});
    };
    for (const auto &sheet : design.children) {
        if (sheet.token!="sheet") continue;
        const auto label=sheet.get(u"name"),path=sheet.get(u"tstamps");
        sheets.append(Object{{"number",sheet.get(u"number")},{"name",label},{"path",path},
            {"source",documentLocation(sheet)},{"title",sheet.child(u"title_block").get(u"title")}});
    }
    // Sheet paths carry structural identity. Identical display labels can
    // belong to different hierarchical instances.
    QList<Object> sorted;
    for (const auto &entry : sheets) sorted.append(entry.toObject());
    std::stable_sort(sorted.begin(),sorted.end(),[](const auto &a,const auto &b) {
        return text(a,"path").count('/')<text(b,"path").count('/');
    });
    for (const auto &sheet : sorted) {
        auto path=sheetPath(text(sheet,"path")), name=sheetPath(text(sheet,"name"));
        if (path.isEmpty()) path=name;
        if (path.isEmpty() || path=="/" || scopeByPath.contains(path)) continue;
        const auto scope="sheet"+QString::number(scopes.size());
        QString parent=path;
        while (parent.endsWith('/') && parent.size()>1) parent.chop(1);
        parent=parent.left(parent.lastIndexOf('/')+1);
        QString owner=scopeByPath.value(parent,"main");
        auto label=name;
        if (label.endsWith('/')) label.chop(1);
        label=label.section('/',-1);
        if (label.isEmpty()) label=path;
        scopes.append(Object{{"id",scope},{"name",label},{"kind","schematic_sheet"},{"parent_scope_id",owner},{"ports",Array{}},
            {"source",sheet["source"]},{"sheet_path",path}});
        scopeByPath.insert(path,scope);
        if (!name.isEmpty() && !scopeByName.contains(name)) scopeByName.insert(name,scope);
        else if (!name.isEmpty()) scopeByName[name]="main";
    }
    for (const auto &device : root.child(u"libparts").children) {
        if (device.token!="libpart") continue;
        const auto library=device.get(u"lib"),name=device.get(u"part");
        const auto key=library+QChar(0x1f)+name;
        const auto id="device"+QString::number(definitions.size()+1);
        Array pins,aliases;
        for (const auto &pin : device.child(u"pins").children) {
            if (pin.token!="pin") continue;
            pins.append(Object{{"number",pin.get(u"num")},{"name",pin.get(u"name")},{"type",pin.get(u"type")}});
        }
        for (const auto &alias : device.child(u"aliases").children) if (alias.token=="alias") aliases.append(alias.value());
        Object metadata{{"id",id},{"library",library},{"name",name},{"pins",pins},{"aliases",aliases},
            {"description",device.get(u"description")},{"documentation",device.get(u"docs")},{"attributes",netAttributes(device)},
            {"source",documentLocation(device)}};
        definitions.append(metadata);devices.insert(key,metadata);definitionIds.insert(key,id);
        for (const auto &alias : aliases) {
            const auto aliasKey=library+QChar(0x1f)+alias.toString();
            if (!devices.contains(aliasKey)) {devices.insert(aliasKey,metadata);definitionIds.insert(aliasKey,id);}
        }
    }

    QHash<QString,QList<int>> refs;
    QList<QHash<QString,int>> terminals;
    QList<Object> deviceByInstance;
    int physical=0;
    for (const auto &component : root.child(u"components").children) {
        if (component.token!="comp") continue;
        const auto ref=component.get(u"ref"), val=component.get(u"value"), footprint=component.get(u"footprint");
        const auto lib=component.child(u"libsource").get(u"lib"),part=component.child(u"libsource").get(u"part"),
            key=lib+QChar(0x1f)+part;
        const auto paths=component.child(u"sheetpath");
        const auto path=paths.get(u"tstamps"),label=paths.get(u"names");
        const auto scope=scopeByPath.value(sheetPath(path),scopeByName.value(sheetPath(label),"main"));
        const auto id="part"+QString::number(components.size()+symbols.size()+1);
        Object attributes=netAttributes(component);
        QString classification=ref.startsWith('#') ? "schematic_symbol" : footprint.isEmpty() ? "unresolved_physical_status" : "physical";
        Value value;
        if (!val.isEmpty()) value=Object{{"expression",val},{"number",Value()},{"unit",Value()},{"evaluation","opaque"}};
        Object item{{"id",id},{"identifier",ref},{"type",classification},{"type_label",part.isEmpty()?"Schematic component":part},
            {"scope_id",scope},{"sheet_path",path},{"sheet_name",label},{"source_instance_ids",Array::fromStringList(stamps(component.child(u"tstamps")))},
            {"library",lib},{"deviceset",part},{"device_definition_id",definitionIds.value(key)},{"footprint",footprint},
            {"unmounted",attributes.contains("dnp")},{"attributes",attributes},{"value",value},{"reference",Value()},
            {"classification",classification},{"parameters",Array{}},{"control_references",Array{}},{"terminals",Array{}},
            {"source",documentLocation(component)}};
        if (classification=="schematic_symbol") {symbols.append(item);continue;}
        if (classification=="physical") ++physical;
        if (!devices.contains(key)) warn(component,"KiCad library pin definition is unavailable for "+ref);
        refs[ref].append(components.size());
        terminals.append(QHash<QString,int>{});deviceByInstance.append(devices.value(key));
        components.append(item);
    }
    QSet<QString> netCodes;
    for (const auto &net : root.child(u"nets").children) {
        if (net.token!="net") continue;
        const auto name=net.get(u"name"), code=net.get(u"code");
        if (!code.isEmpty() && netCodes.contains(code)) warn(net,"Duplicate KiCad net code retained as separate declarations: "+code);
        netCodes.insert(code);
        const auto id="node"+QString::number(nodes.size()+1);
        const auto delim=name.lastIndexOf('/');
        const auto scope=name.startsWith('/') && delim>=0 ? scopeByName.value(name.left(delim+1),"main") : QString("main");
        const bool unconnected=name.startsWith("unconnected-(");
        Array connections;
        for (const auto &branch : net.children) {
            if (branch.token!="node") continue;
            const auto ref=branch.get(u"ref"),pin=branch.get(u"pin");
            const auto matches=refs.value(ref);
            if (matches.size()!=1) {
                if (!ref.startsWith('#')) warn(branch,"KiCad net terminal has no unique component reference: "+ref+"."+pin);
                continue;
            }
            const auto index=matches.first();
            auto item=components.at(index).toObject();
            auto list=item["terminals"].toArray();
            if (terminals[index].contains(pin)) {
                if (list.at(terminals[index].value(pin)).toObject()["source_net_id"].toString()!=code)
                    warn(branch,"Terminal is declared in more than one KiCad net: "+ref+"."+pin);
                continue;
            }
            const auto terminal=text(item,"id")+":terminal:"+QString::number(list.size()+1);
            const auto role=branch.get(u"pinfunction");
            const auto position=list.size()+1;
            terminals[index].insert(pin,list.size());
            list.append(Object{{"id",terminal},{"position",position},{"role",role.isEmpty()?pin:role},{"pin",pin},
                {"pin_type",branch.get(u"pintype")},{"node_name",unconnected?Value():Value(name)},
                {"node_id",unconnected?Value():Value(id)},{"source_net_id",code},{"definition_port_id",Value()},
                {"footprint_pads",text(item,"footprint").isEmpty()?Array{}:Array{pin}},{"source",documentLocation(branch)},
                {"sheet",item["sheet_path"]},{"sheet_scope_id",item["scope_id"]},{"unconnected",unconnected}});
            if (!unconnected) connections.append(Object{{"component_id",item["id"]},{"terminal_id",terminal},
                {"position",position},{"pin",pin},{"sheet",item["sheet_path"]},{"sheet_scope_id",item["scope_id"]}});
            item["terminals"]=list;components[index]=item;
        }
        nodes.append(Object{{"id",id},{"source_net_id",code},{"name",name},{"scope_id",scope},{"unconnected_marker",unconnected},
            {"net_class",net.get(u"class")},{"connections",connections},{"source",documentLocation(net)}});
    }
    for (qsizetype i=0;i<components.size();++i) {
        auto item=components.at(i).toObject();
        auto list=item["terminals"].toArray();
        for (const auto &entry : deviceByInstance[i]["pins"].toArray()) {
            const auto pin=entry.toObject();
            const auto num=text(pin,"number");
            if (num.isEmpty() || terminals[i].contains(num)) continue;
            terminals[i].insert(num,list.size());
            const auto name=text(pin,"name");
            const auto position=list.size()+1;
            list.append(Object{{"id",text(item,"id")+":terminal:"+QString::number(position)},{"position",position},
                {"role",name.isEmpty()?num:name},{"pin",num},{"pin_type",pin["type"]},{"node_name",Value()},{"node_id",Value()},
                {"unconnected",true},{"footprint_pads",text(item,"footprint").isEmpty()?Array{}:Array{num}},{"definition_port_id",Value()}});
        }
        item["terminals"]=list;components[i]=item;
    }
    for (const auto &item : root.children) {
        if (item.list && !QStringList{"version","design","components","libparts","libraries","nets"}.contains(item.token))
            warn(item,"Uninterpreted KiCad netlist section: "+item.token);
    }
    Object origin{{"filename",QFileInfo(source.name).fileName()},{"format",format},{"dialect","KiCad"},
        {"encoding","UTF-8"},{"sha256",QString::fromLatin1(QCryptographicHash::hash(source.bytes,QCryptographicHash::Sha256).toHex())},
        {"original_base64",QString::fromLatin1(source.bytes.toBase64())},{"electrical_intent","schematic_connectivity"},
        {"netlist_version",version},{"generator",Object{{"name",tool},{"version",capture(tool,QRegularExpression(R"((\d+\.\d+(?:\.\d+)?))"))}}},
        {"schematic_source",design.get(u"source")}};
    const auto title=design.child(u"sheet").child(u"title_block").get(u"title");
    return {{"schema","gxtxt.electrical_netlist.v1"},{"version",1},{"source",origin},
        {"title",title.isEmpty()?QFileInfo(source.name).completeBaseName():title},{"source_kind","schematic_connectivity"},
        {"sheets",sheets},{"device_definitions",definitions},{"schematic_symbols",symbols},{"scopes",scopes},{"nodes",nodes},
        {"components",components},{"parameters",Array{}},{"models",Array{}},{"commands",Array{}},{"dependencies",Array{}},
        {"dataset_references",Array{}},{"statements",Array{}},{"diagnostics",diagnostics},
        {"summary",Object{{"state",diagnostics.isEmpty()?"complete":"partial"},{"recognized",components.size()+nodes.size()},
            {"preserved",diagnostics.size()},{"unresolved_parameters",0},{"unresolved_values",0},{"missing_dependencies",0},
            {"warnings",diagnostics.size()},{"errors",0},{"components",components.size()},{"physical_components",physical},
            {"schematic_symbols",symbols.size()},{"sheets",sheets.size()},{"nodes",nodes.size()},{"parameters",0},{"subcircuits",0}}}};
}

inline QByteArray electricalIdentity(const Object &netlist) {
    QStringList rows;
    QHash<QString,QString> refs,pins;
    for (const auto &entry : netlist["components"].toArray()) {
        auto c=entry.toObject();
        const auto ref=text(c,"identifier")+"|"+sheetPath(text(c,"sheet_path"));
        refs.insert(text(c,"id"),ref);
        rows.append("C|"+ref+"|"+text(c,"footprint")+"|"+text(c["value"].toObject(),"expression"));
        for (const auto &terminal : c["terminals"].toArray()) {
            auto t=terminal.toObject();
            pins.insert(text(t,"id"),text(t,"pin"));
            rows.append("P|"+ref+"|"+text(t,"pin")+"|"+(t["unconnected"].toBool()?"unconnected":"connected"));
        }
    }
    for (const auto &entry : netlist["nodes"].toArray()) {
        auto n=entry.toObject();
        QStringList members;
        for (const auto &item : n["connections"].toArray()) {
            const auto m=item.toObject();
            members.append(refs.value(text(m,"component_id"))+"|"+pins.value(text(m,"terminal_id")));
        }
        members.sort();
        rows.append("N|"+text(n,"name")+"|"+members.join(QChar(0x1e)));
    }
    rows.sort();
    return QCryptographicHash::hash(rows.join(QChar(0x1f)).toUtf8(),QCryptographicHash::Sha256).toHex();
}

inline void addAlternate(Object &primary,const Object &alternate) {
    const bool match=electricalIdentity(primary)==electricalIdentity(alternate);
    auto alternates=primary["alternate_sources"].toArray();
    alternates.append(Object{{"source",alternate["source"]},{"summary",alternate["summary"]},
        {"diagnostics",alternate["diagnostics"]},{"electrical_comparison",match?"same":"different"}});
    primary["alternate_sources"]=alternates;
    if (!match) {
        auto diagnostics=primary["diagnostics"].toArray();
        diagnostics.append(Object{{"severity","warning"},{"code","alternate_netlist_difference"},
            {"message","The KiCad exports differ in component, scoped net or terminal topology. The alternate original is preserved."},
            {"source",Object{{"first_line",1},{"last_line",1}}}});
        primary["diagnostics"]=diagnostics;
        auto summary=primary["summary"].toObject();
        summary["warnings"]=diagnostics.size();summary["state"]="partial";primary["summary"]=summary;
    }
}
} // namespace kicad
