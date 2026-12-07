// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "eagle.hpp"

namespace eagle {
inline QString schematicType(const QString &name) {
    const auto key=name.toLower();
    if (key.startsWith("resistor") || key.startsWith("r-eu") || key.startsWith("r-us")) return "Resistor";
    if (key.startsWith("capacitor") || key.startsWith("c-eu") || key.startsWith("c-us") || key.startsWith("cap_")) return "Capacitor";
    if (key.contains("mosfet")) return "MOSFET";
    if (key.contains("npn") || key.contains("pnp") || key.contains("bjt")) return "Bipolar transistor";
    if (key.contains("connector") || key.startsWith("conn_")) return "Connector";
    return name.isEmpty() ? "Schematic device" : name;
}

struct SchematicPart {
    Object instance;
    Array terminals;
    QHash<QString,int> terminalKeys;
    QMap<QString,Array> pads;
    Array gates;
};
inline Object schematic(Source &source,const QString &pcbId={}) {
    if (source.bytes.size()>8*1024*1024)
        throw std::runtime_error("EAGLE schematic exceeds the Netlist original-source limit");
    const auto root=read(source,"schematic");
    const auto &sch=root.child("drawing").child("schematic");
    QMap<QString,SchematicPart> parts;
    QHash<QString,QString> deviceIds;
    Array definitions, sheets, schematicObjects, diagnostics, statements;
    int warningCount=0, physical=0, virtualCount=0;
    auto warn=[&](const Element &item,QString message) {
        ++warningCount;
        diagnostics.append(Object{{"severity","warning"},{"code","eagle_schematic"},{"message",message},{"source",span(item)}});
    };
    for (const auto &part : sch.child("parts").children) {
        if (part.name!="part") continue;
        const auto id="part"+QString::number(parts.size()+1);
        const auto name=part["name"],libName=part["library"], setName=part["deviceset"], deviceName=part["device"];
        const auto *lib=library(sch,libName,part["library_urn"]);
        const Element *deviceSet=nullptr, *device=nullptr;
        if (lib) {
            deviceSet=lib->child("devicesets").named("deviceset").value(setName);
            if (deviceSet) device=deviceSet->child("devices").named("device").value(deviceName);
        }
        if (!device) warn(part,"Device definition is unavailable for "+name);
        SchematicPart model;
        QString footprint=device ? (*device)["package"] : QString();
        QString classification=footprint.isEmpty() ? "unresolved_physical_status" : "physical";
        Array gates;
        bool supply=false,anyPins=false;
        if (deviceSet && lib) {
            const auto symbols=lib->child("symbols").named("symbol");
            for (const auto &gate : deviceSet->child("gates").children) {
                if (gate.name!="gate") continue;
                Array pins;
                if (const auto *symbol=symbols.value(gate["symbol"])) {
                    for (const auto &pin : symbol->children) {
                        if (pin.name!="pin") continue;
                        const auto direction=pin["direction"];
                        anyPins=true;
                        if (direction=="sup") supply=true;
                        pins.append(Object{{"pin",pin["name"]},{"direction",direction},
                            {"function",pin["function"]},{"visible",pin["visible"]}});
                    }
                }
                gates.append(Object{{"name",gate["name"]},{"symbol",gate["symbol"]},{"pins",pins},{"add_level",gate["addlevel"]}});
            }
        }
        if (device && footprint.isEmpty()) classification=supply ? "supply_symbol" : anyPins ? "virtual_symbol" : "graphic_symbol";
        if (classification=="physical") ++physical;
        if (classification.endsWith("_symbol")) ++virtualCount;
        Array mappings;
        if (device) {
            for (const auto &connect : device->child("connects").children) {
                if (connect.name!="connect") continue;
                auto names=Array::fromStringList(connect["pad"].split(QRegularExpression("\\s+"),Qt::SkipEmptyParts));
                model.pads[connect["gate"]+QChar(0x1f)+connect["pin"]]=names;
                mappings.append(Object{{"gate",connect["gate"]},{"pin",connect["pin"]},{"pads",names},{"route",connect["route"]}});
            }
        }
        const auto deviceKey=libName+QChar(0x1f)+(lib ? (*lib)["urn"] : QString())+QChar(0x1f)+setName+QChar(0x1f)+deviceName;
        QString definitionId;
        if (device) {
            if (!deviceIds.contains(deviceKey)) {
                definitionId="device"+QString::number(definitions.size()+1);
                deviceIds.insert(deviceKey,definitionId);
                Array technologies;
                for (const auto &technology : device->child("technologies").children)
                    technologies.append(Object{{"name",technology["name"]},{"attributes",attributes(technology)}});
                definitions.append(Object{{"id",definitionId},{"library",libName},{"deviceset",setName},{"name",deviceName},
                    {"footprint",footprint},{"gates",gates},{"pin_to_pad",mappings},{"technologies",technologies},
                    {"source",span(*device)},{"description",deviceSet->child("description").content},
                    {"model_provenance",declaration(device->child("spice"))}});
            } else definitionId=deviceIds.value(deviceKey);
        }
        auto attrs=attributes(part);
        if (device) for (const auto &tech : device->child("technologies").children) {
            if (tech["name"]!=part["technology"]) continue;
            const auto defaults=attributes(tech);
            for (auto it=defaults.begin();it!=defaults.end();++it) if (!attrs.contains(it.key())) attrs[it.key()]=it.value();
        }
        auto expression=part["value"];
        Value value;
        if (!expression.isEmpty()) value=Object{{"expression",expression},{"scalar_expression",Value()},
            {"number",Value()},{"unit",Value()},{"evaluation","opaque"}};
        const auto label=classification=="supply_symbol" ? QString("Supply symbol") :
            classification=="graphic_symbol" ? QString("Schematic graphic") : schematicType(setName);
        model.instance={{"id",id},{"identifier",name},{"type",classification},{"type_label",label},{"scope_id","main"},
            {"library",libName},{"library_urn",part["library_urn"]},{"deviceset",setName},{"device",deviceName},
            {"technology",part["technology"]},{"footprint",footprint},{"device_definition_id",definitionId},
            {"classification",classification},{"value",value},{"reference",Value()},{"parameters",Array{}},
            {"control_references",Array{}},{"attributes",attrs},{"source",span(part)},{"sheet_instances",Array{}}};
        model.gates=gates;
        parts.insert(name,model);
    }
    QMap<QString,int> netNumbers;
    Array nodes;
    for (const auto &sheet : sch.child("sheets").children) {
        if (sheet.name!="sheet") continue;
        const int page=sheets.size()+1;
        sheets.append(Object{{"number",page},{"source",span(sheet)},
            {"description",sheet.child("description").content}});
        for (const auto &instance : sheet.child("instances").children) {
            const auto component=parts.find(instance["part"]);
            if (component==parts.end()) {warn(instance,"Unknown schematic part on sheet "+QString::number(page));continue;}
            auto provenance=component->instance["sheet_instances"].toArray();
            provenance.append(Object{{"sheet",page},{"gate",instance["gate"]},{"source",span(instance)}});
            component->instance["sheet_instances"]=provenance;
        }
        for (const auto &net : sheet.child("nets").children) {
            if (net.name!="net") continue;
            const auto name=net["name"];
            if (name.isEmpty()) {warn(net,"Unnamed schematic net retained in XML");continue;}
            // Root schematic nets share names across sheets. Pages are provenance,
            // not separate electrical scopes.
            const auto key=name;
            if (!netNumbers.contains(key)) {
                netNumbers[key]=nodes.size();
                nodes.append(Object{{"id","node"+QString::number(nodes.size()+1)},{"name",name},{"scope_id","main"},
                    {"connections",Array{}},{"sheets",Array{}},{"supply_symbols",Array{}},{"source",span(net)}});
            }
            const auto index=netNumbers.value(key);
            auto node=nodes.at(index).toObject();
            auto connections=node["connections"].toArray(), sources=node["sheets"].toArray(), supply=node["supply_symbols"].toArray();
            sources.append(Object{{"sheet",page},{"source",span(net)},{"class",net["class"]}});
            for (const auto &fragment : net.children) for (const auto &reference : fragment.children) {
                if (reference.name=="portref") {warn(reference,"Hierarchical module port is preserved in the original schematic");continue;}
                if (reference.name!="pinref") continue;
                auto item=parts.find(reference["part"]);
                if (item==parts.end()) {warn(reference,"Electrical pin references an unknown schematic part: "+reference["part"]);continue;}
                const auto gate=reference["gate"],pin=reference["pin"],partId=text(item->instance,"id");
                const auto label=gate+QChar(0x1f)+pin;
                const auto classification=text(item->instance,"classification");
                if (classification=="supply_symbol") {
                    supply.append(Object{{"reference",reference["part"]},{"gate",gate},{"pin",pin},{"sheet",page},{"source",span(reference)}});
                    continue;
                }
                if (item->terminalKeys.contains(label)) {
                    const auto previous=item->terminals.at(item->terminalKeys.value(label)).toObject();
                    if (text(previous,"node_name")!=name)
                        warn(reference,"The same schematic terminal is declared on different nets: "+reference["part"]+" "+pin);
                    continue;
                }
                const int position=item->terminals.size()+1;
                const auto terminalId=partId+":terminal:"+QString::number(position);
                item->terminalKeys.insert(label,position-1);
                item->terminals.append(Object{{"id",terminalId},{"position",position},{"role",pin},{"gate",gate},{"pin",pin},
                    {"node_name",name},{"node_id",node["id"]},{"definition_port_id",Value()},
                    {"footprint_pads",item->pads.value(label)},{"sheet",page},{"source",span(reference)}});
                connections.append(Object{{"component_id",partId},{"terminal_id",terminalId},{"position",position},
                    {"gate",gate},{"pin",pin},{"sheet",page}});
            }
            node["connections"]=connections;node["sheets"]=sources;node["supply_symbols"]=supply;
            nodes[index]=node;
        }
    }
    if (!sch.child("modules").children.isEmpty())
        warn(sch.child("modules"),"Hierarchical schematic module definitions are preserved in XML without expansion");
    Array components;
    for (auto it=parts.begin();it!=parts.end();++it) {
        auto object=it->instance;
        QSet<QString> instantiated;
        for (const auto &row : object["sheet_instances"].toArray()) instantiated.insert(text(row.toObject(),"gate"));
        for (const auto &gate : it->gates) {
            const auto group=gate.toObject();
            const auto name=text(group,"name");
            if (!instantiated.contains(name)) continue;
            for (const auto &row : group["pins"].toArray()) {
                auto declaration=row.toObject();
                auto pin=text(declaration,"pin"), key=name+QChar(0x1f)+pin;
                if (it->terminalKeys.contains(key)) continue;
                auto position=it->terminals.size()+1;
                it->terminals.append(Object{{"id",text(object,"id")+":terminal:"+QString::number(position)},
                    {"position",position},{"role",pin},{"gate",name},{"pin",pin},{"node_name",Value()},{"node_id",Value()},
                    {"definition_port_id",Value()},{"footprint_pads",it->pads.value(key)}});
            }
        }
        object["terminals"]=it->terminals;
        const auto classification=text(object,"classification");
        if (classification=="supply_symbol" || classification=="graphic_symbol") schematicObjects.append(object);
        else components.append(object);
    }
    Array references;
    if (!pcbId.isEmpty()) references.append(Object{{"dataset_id",pcbId},{"role","related_pcb"}});
    Object origin{{"filename",QFileInfo(source.name).fileName()},{"format","eagle_schematic"},{"dialect","EAGLE XML"},
        {"encoding","UTF-8"},{"sha256",QString::fromLatin1(QCryptographicHash::hash(source.bytes,QCryptographicHash::Sha256).toHex())},
        {"original_base64",QString::fromLatin1(source.bytes.toBase64())},
        {"generator",Object{{"name","EAGLE / Fusion Electronics"},{"version",root["version"]}}},
        {"electrical_intent","schematic_connectivity"}};
    return {{"schema","gxtxt.electrical_netlist.v1"},{"version",1},{"source",origin},
        {"title",QFileInfo(source.name).completeBaseName()},{"source_kind","schematic_connectivity"},{"sheets",sheets},
        {"device_definitions",definitions},{"schematic_symbols",schematicObjects},{"scopes",Array{
            Object{{"id","main"},{"name","Schematic"},{"kind","circuit"},{"parent_scope_id",Value()},{"ports",Array{}},{"source",span(sch)}}}},
        {"nodes",nodes},{"components",components},{"parameters",Array{}},{"models",Array{}},{"commands",Array{}},
        {"dependencies",Array{}},{"dataset_references",references},{"statements",statements},{"diagnostics",diagnostics},
        {"summary",Object{{"state",warningCount ? "partial" : "complete"},{"recognized",source.instructions},
            {"preserved",warningCount},{"unresolved_parameters",0},{"unresolved_values",0},{"missing_dependencies",0},
            {"warnings",warningCount},{"errors",0},{"components",components.size()},{"physical_components",physical},
            {"schematic_symbols",virtualCount},{"sheets",sheets.size()},{"nodes",nodes.size()},{"parameters",0},{"subcircuits",0}}}};
}
} // namespace eagle
