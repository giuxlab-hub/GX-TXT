// SPDX-License-Identifier: GPL-3.0-only
#include "../../contract.cable/source/cable.hpp"
#include "matching.hpp"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QHash>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <future>
#include <stdexcept>
#include <utility>
#include <vector>
#include "../../acq.pcb_cam/source/gerber.hpp"
#include "../../acq.pcb_cam/source/render.hpp"
#define GXTXT_PACKAGE_EMBEDDED
#include "../../domain.electronics/native/package.cpp"
#undef GXTXT_PACKAGE_EMBEDDED

using Object = QJsonObject;
using Array = QJsonArray;
using Value = QJsonValue;
using String = QString;
using namespace Qt::StringLiterals;

namespace {
[[noreturn]] void fail(const String &message) { throw std::runtime_error(message.toStdString()); }
String digest(const QByteArray &bytes) {
    return QString::fromLatin1(QCryptographicHash::hash(bytes, QCryptographicHash::Sha256).toHex());
}
String stable(const String &prefix, const Array &parts) {
    return prefix + u"-"_s + digest(QJsonDocument(parts).toJson(QJsonDocument::Compact)).left(32);
}
String s(const Object &o, const String &key) { return o.value(key).toString(); }
String require(const Object &item, const String &field) {
    const auto text = s(item, field);
    if (text.trimmed().isEmpty() || text.contains(QChar(0))) fail(u"Missing or invalid "_s + field);
    return text;
}
bool hash(const String &text) {
    static const QRegularExpression pattern(u"^[0-9a-f]{64}$"_s);
    return pattern.match(text).hasMatch();
}
Object parse(const QByteArray &bytes) {
    QJsonParseError error;
    const auto document = QJsonDocument::fromJson(bytes, &error);
    if (error.error != QJsonParseError::NoError || !document.isObject()) fail(u"Invalid JSON object: "_s + error.errorString());
    return document.object();
}
QByteArray read(const String &path, const String &expected = {}) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) fail(u"Unable to read "_s + path);
    QByteArray bytes = file.readAll();
    if (file.error() != QFileDevice::NoError) fail(u"Read failed for "_s + path);
    if (!expected.isEmpty() && digest(bytes) != expected) fail(u"Source changed while reading "_s + path);
    return bytes;
}
void write(const String &path, const QByteArray &bytes) {
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit()) {
        fail(u"Unable to store "_s + path);
    }
}
void write(const String &path, const Object &value) { write(path, QJsonDocument(value).toJson(QJsonDocument::Compact)); }
bool eq(const String &a, const String &b) { return assembly::matches(a.toStdString(), b.toStdString()); }
String role(const Object &row) { return s(row, u"role"_s); }

void validateTransform(const Value &value) {
    if (!value.isArray() || value.toArray().size() != 16) fail(u"Placement requires sixteen affine matrix entries."_s);
    const auto matrix = value.toArray();
    for (const auto &entry : matrix) if (!entry.isDouble() || !std::isfinite(entry.toDouble())) fail(u"Placement must be finite."_s);
    for (int i : {3,7,11,15}) if (matrix[i].toDouble() != (i == 15 ? 1 : 0)) fail(u"Placement must use homogeneous affine coordinates."_s);
    const double a = matrix[0].toDouble(), b = matrix[4].toDouble(), c = matrix[8].toDouble();
    const double d = matrix[1].toDouble(), e = matrix[5].toDouble(), f = matrix[9].toDouble();
    const double g = matrix[2].toDouble(), h = matrix[6].toDouble(), k = matrix[10].toDouble();
    const double determinant = a*(e*k-f*h)-b*(d*k-f*g)+c*(d*h-e*g);
    if (!std::isfinite(determinant) || std::abs(determinant) < 1e-12) fail(u"Placement matrix must be invertible."_s);
}
QHash<String,Object> index(const Array &rows) {
    QHash<String,Object> result;
    for (auto v : rows) {
        auto row = v.toObject();
        auto id = require(row, u"id"_s);
        static const QRegularExpression token(u"^[a-z][a-z0-9-]{0,80}$"_s);
        if (!token.match(id).hasMatch() || result.contains(id)) fail(u"Invalid or duplicate persistent ID: "_s + id);
        result.insert(id,row);
    }
    return result;
}
#include "mechanical_contract.hpp"

void validateCableRoute(const Object &route,const QHash<String,Object> &objects) {
    const auto mode=s(route,u"length_mode"_s);
    if(!mode.isEmpty()&&mode!=u"variable"&&mode!=u"fixed")fail(u"Choose variable or fixed cable length."_s);
    if(mode==u"fixed")GXCable::real(route.value(u"length_mm"_s),u"Fixed cable length in mm"_s,.01,1e6);
    mechanicalNumber(route,u"pull_n"_s,0,1e5,0);
    for(const auto &id:{u"min_bend_radius_mm"_s,u"sheath_modulus_mpa"_s,u"sheath_area_mm2"_s,
        u"insulation_modulus_mpa"_s,u"insulation_area_mm2"_s,u"bending_n_mm2"_s,u"max_moment_nmm"_s})
        mechanicalNumber(route,id,0,1e10,0);
    mechanicalNumber(route,u"max_bend_strain"_s,0,1,0);
    mechanicalNumber(route,u"max_pull_strain"_s,0,1,0);
    for(const auto &end:{u"a"_s,u"b"_s}) {
        const auto instance=require(route,end+u"_object"_s);
        if(!objects.contains(instance)) fail(u"A cable endpoint refers to an unknown assembly object."_s);
        require(route,end+u"_terminal"_s);
        const auto bond=s(route,u"bond_"_s+end);
        if(!bond.isEmpty()&&s(objects.value(bond),u"kind"_s)!=u"accessory")
            fail(u"A shield bond must refer to a cable accessory."_s);
        if(route.contains(end+u"_offset"_s)) GXCable::point(route.value(end+u"_offset"_s));
        QSet<String> assigned,terminals{instance+u"/"_s+s(route,end+u"_terminal"_s)};
        const auto contactKey=end+u"_contacts"_s;
        if(route.contains(contactKey)&&!route.value(contactKey).isArray()) fail(u"Cable contact assignments must be a list."_s);
        const auto contacts=route.value(contactKey).toArray();
        if(contacts.size()>128) fail(u"Too many cable contact assignments."_s);
        for(const auto &entry:contacts) {
            const auto mapping=entry.toObject();
            const auto contact=require(mapping,u"contact"_s),target=require(mapping,u"object"_s);
            const auto terminal=target+u"/"_s+require(mapping,u"terminal"_s);
            if(contact==u"1"||assigned.contains(contact)||!objects.contains(target)||terminals.contains(terminal))
                fail(u"Cable contact assignments must be distinct and refer to assembly objects."_s);
            assigned.insert(contact);
            terminals.insert(terminal);
        }
    }
    if(route.contains(u"via"_s)&&!route.value(u"via"_s).isArray()) fail(u"Cable waypoints must be a list."_s);
    const auto via=route.value(u"via"_s).toArray();
    if(via.size()>1022) fail(u"Too many cable route waypoints."_s);
    for(const auto &point:via) GXCable::point(point);
    if(route.contains(u"waypoints"_s)&&(!route.value(u"waypoints"_s).isArray()||!via.isEmpty()))
        fail(u"Use either legacy positions or ordered waypoints."_s);
    const auto waypoints=route.value(u"waypoints"_s).toArray();
    if(waypoints.size()>1022)fail(u"Too many cable route waypoints."_s);
    for(const auto &raw:waypoints) {
        const auto point=raw.toObject();
        if(point.contains(u"xyz"_s)) {
            if(point.contains(u"object"_s))fail(u"A waypoint uses coordinates or an anchor."_s);
            GXCable::point(point.value(u"xyz"_s));
        } else {
            if(!objects.contains(require(point,u"object"_s)))fail(u"A waypoint references an unknown mounting point."_s);
            require(point,u"terminal"_s);
            if(point.contains(u"offset"_s))GXCable::point(point.value(u"offset"_s));
        }
    }
}
void validate(const Object &graph) {
    if (s(graph,u"schema"_s) != u"gxtxt.circuit_assembly.v1" || graph.value(u"version"_s) != 1) fail(u"Unsupported Circuit Assembly schema."_s);
    require(graph,u"id"_s); require(graph,u"title"_s);
    if (graph.value(u"frame"_s).toObject().value(u"length_unit"_s).toString() != u"mm") fail(u"Assembly coordinates must use millimetres."_s);
    for (const auto &key : {u"resources"_s,u"objects"_s,u"associations"_s}) {
        if (!graph.value(key).isArray()) fail(u"Missing assembly collection "_s + key);
    }
    auto resources = index(graph.value(u"resources"_s).toArray());
    auto objects = index(graph.value(u"objects"_s).toArray());
    auto edges = index(graph.value(u"associations"_s).toArray());
    QSet<String> addresses;
    for (const auto &r : resources) {
        auto kind = require(r,u"kind"_s);
        require(r,u"role"_s); require(r,u"contract"_s);
        if (!hash(require(r,u"sha256"_s))) fail(u"Resource requires a pinned SHA-256 revision."_s);
        String address;
        if (kind == u"dataset") address = require(r,u"dataset_id"_s);
        else if (kind == u"experiment_dataset") address = require(r,u"experiment_id"_s) + QChar('/') + require(r,u"dataset_id"_s);
        else if (kind == u"library") address = require(r,u"library_id"_s) + QChar('/') + require(r,u"entry_id"_s);
        else fail(u"Resource kind must be dataset, experiment_dataset or library."_s);
        if (addresses.contains(address)) fail(u"Duplicate resource reference: "_s + address);
        addresses.insert(address);
        if (r.contains(u"path"_s)) fail(u"Resource references cannot persist file paths."_s);
    }
    QHash<String,QPainterPath> cutouts;
    for (const auto &o : objects) {
        require(o,u"kind"_s); require(o,u"label"_s);
        auto resource = s(o,u"resource"_s);
        if (!resource.isEmpty() && !resources.contains(resource)) fail(u"Unknown object resource."_s);
        if (o.contains(u"transform_mm"_s)) validateTransform(o.value(u"transform_mm"_s));
        if(o.contains(u"mechanical"_s)) {
            const auto contract=s(resources.value(resource),u"contract"_s);
            if (s(o,u"kind"_s)==u"accessory" && !resource.isEmpty() &&
                contract!=u"mechanical.component" && contract!=u"electronics.heatsink")
                fail(u"A Dataset-backed accessory requires a Mechanical Component or Heatsink definition."_s);
            const auto properties=o.value(u"mechanical"_s).toObject();
            const auto surface=s(properties,u"contact_surface"_s);
            const auto parentKind=s(objects.value(s(o,u"parent"_s)),u"kind"_s);
            if (!surface.isEmpty() && (contract!=u"electronics.heatsink" ||
                (parentKind!=u"component" && parentKind!=u"external_component")))
                fail(u"A heatsink thermal contact must identify its mounted electronic component."_s);
            if (surface.isEmpty() && (properties.contains(u"contact_resistance_k_w"_s) ||
                !s(properties,u"interface_material"_s).isEmpty()))
                fail(u"Select a heatsink contact surface before specifying the interface."_s);
            validateMechanical(o,objects);
            if(s(o,u"kind"_s)==u"opening") {
                QPainterPath hole;
                hole.addPolygon(openingOutline(o.value(u"mechanical"_s).toObject()));
                hole.closeSubpath();
                auto &panel=cutouts[s(o,u"parent"_s)];
                if(panel.intersects(hole))fail(u"Panel openings must have separated boundaries."_s);
                panel.addPath(hole);
            }
        }
        if (o.contains(u"route"_s)) {
            if(s(o,u"kind"_s)!=u"cable" || s(resources.value(resource),u"contract"_s)!=u"electronics.cable")
                fail(u"A cable route requires a Cable Dataset."_s);
            validateCableRoute(o.value(u"route"_s).toObject(),objects);
        }
        if (o.contains(u"standard_package"_s) &&
            (!o.value(u"standard_package"_s).isString() || require(o,u"standard_package"_s).size()>256))
            fail(u"Invalid standard package reference."_s);
        QSet<String> seen{require(o,u"id"_s)};
        for (auto parent = s(o,u"parent"_s); !parent.isEmpty(); parent = s(objects.value(parent),u"parent"_s)) {
            if (!objects.contains(parent) || seen.contains(parent)) fail(u"Invalid or cyclic assembly containment."_s);
            seen.insert(parent);
        }
    }
    QSet<String> triples;
    for (const auto &a : edges) {
        auto from=require(a,u"from"_s), to=require(a,u"to"_s), kind=require(a,u"kind"_s), state=require(a,u"state"_s);
        auto endpoint = [&](const String &id){ return resources.contains(id) || objects.contains(id); };
        if (from==to || !endpoint(from) || !endpoint(to)) fail(u"Association endpoints must identify different assembly resources or instances."_s);
        if (state!=u"proposed" && state!=u"confirmed" && state!=u"rejected") fail(u"Invalid association review state."_s);
        require(a,u"evidence"_s);
        if(kind==u"thermal_contact") {
            const auto mount=objects.value(from);
            const auto properties=mount.value(u"mechanical"_s).toObject();
            const auto targetKind=s(objects.value(to),u"kind"_s);
            // Earlier assemblies linked standalone heatsinks to components
            // without defining a mounting surface or thermal interface.
            const bool legacyRelationship=s(mount,u"kind"_s)==u"heatsink" &&
                (targetKind==u"component" || targetKind==u"external_component") &&
                !properties.contains(u"contact_surface"_s) &&
                !a.contains(u"heatsink_surface"_s) && !a.contains(u"contact_resistance_k_w"_s) &&
                !a.contains(u"interface_material"_s);
            if(!legacyRelationship && (s(mount,u"parent"_s)!=to || s(a,u"heatsink_surface"_s).isEmpty() ||
                s(properties,u"contact_surface"_s)!=s(a,u"heatsink_surface"_s) ||
                properties.value(u"contact_resistance_k_w"_s)!=a.value(u"contact_resistance_k_w"_s) ||
                properties.value(u"interface_material"_s)!=a.value(u"interface_material"_s)))
                fail(u"Edit the heatsink's mounting properties to change its thermal contact."_s);
        }
        const auto triple=stable(u"a"_s,{kind,from,to});
        if (triples.contains(triple) || triple != s(a,u"id"_s)) fail(u"Invalid or repeated association identity."_s);
        triples.insert(triple);
    }
}
Object resource(Object item) {
    item.remove(u"path"_s); item.remove(u"source_ids"_s); item.remove(u"read_kind"_s);
    String kind = require(item,u"kind"_s);
    if (kind==u"dataset") item.insert(u"id"_s,stable(u"r"_s,{require(item,u"dataset_id"_s)}));
    else if (kind==u"experiment_dataset") item.insert(u"id"_s,stable(u"r"_s,{require(item,u"experiment_id"_s),require(item,u"dataset_id"_s)}));
    else item.insert(u"id"_s,stable(u"r"_s,{require(item,u"library_id"_s),require(item,u"entry_id"_s)}));
    return item;
}
#include "csv.hpp"

struct Sources {
    Array resources;
    QHash<String,Object> records;
    QHash<String,Object> data;
    QHash<String,String> datasetIds;
    Array issues;
};
Sources loadSources(const Array &manifest) {
    Sources out;
    // Each parser uses a separate QFile and document. Limit concurrency to
    // four source reads to avoid holding many large PCB JSON buffers at once.
    for (qsizetype first=0; first<manifest.size(); first+=4) {
        struct Pending { Object input; Object ref; std::future<Object> content; };
        std::vector<Pending> batch;
        for (qsizetype j=first; j<std::min(first+4,manifest.size()); ++j) {
            Object input=manifest[j].toObject(), ref=resource(input);
            String path=s(input,u"path"_s), expected=s(ref,u"sha256"_s), type=s(input,u"read_kind"_s);
            std::future<Object> payload;
            if (!path.isEmpty() && (type==u"json" || type==u"cable")) {
                payload=std::async(std::launch::async,[path,expected,type] {
                    auto bytes=read(path,expected);
                    if (type==u"json") return parse(bytes);
                    return Object{{u"csv"_s,QString::fromUtf8(bytes)}};
                });
            }
            batch.push_back({input,ref,std::move(payload)});
        }
        for (auto &job : batch) {
            const auto key=require(job.ref,u"id"_s);
            if (out.records.contains(key)) fail(u"Duplicate input resource."_s);
            out.records.insert(key,job.input);
            try {
                auto document=job.content.valid()?job.content.get():Object{};
                if (s(document,u"source_kind"_s)==u"schematic_connectivity") job.ref.insert(u"role"_s,u"cad_netlist"_s);
                if (!document.isEmpty()) out.data.insert(key,document);
            } catch (const std::exception &error) {
                out.issues.append(Object{{u"resource"_s,key},{u"message"_s,QString::fromUtf8(error.what())}});
            }
            if (s(job.ref,u"kind"_s)==u"dataset") out.datasetIds.insert(s(job.ref,u"dataset_id"_s),key);
            out.resources.append(job.ref);
        }
    }
    return out;
}
struct Builder {
    Sources &sources;
    Array objects, edges;
    QHash<String,Object> entries;
    QSet<String> associations;
    String object(String kind, String label, String res, String collection, String entity, String parent={}) {
        const auto id=stable(u"o"_s,{kind,res,entity,parent});
        if (entries.contains(id)) return id;
        Object item{{u"id"_s,id},{u"kind"_s,kind},{u"label"_s,label},{u"resource"_s,res},
                    {u"collection"_s,collection},{u"entity"_s,entity},{u"parent"_s,parent}};
        objects.append(item);
        entries.insert(id,item);
        return id;
    }
    void edge(String kind,String from,String to,String evidence,String state=u"proposed"_s) {
        if (from.isEmpty()||to.isEmpty()||from==to) return;
        auto id=stable(u"a"_s,{kind,from,to});
        if (associations.contains(id)) return;
        associations.insert(id);
        edges.append(Object{{u"id"_s,id},{u"kind"_s,kind},{u"from"_s,from},{u"to"_s,to},
                            {u"state"_s,state},{u"evidence"_s,evidence}});
    }
};
struct Part {
    String object,reference,footprint,value,uid,mpn,manufacturer;
    Object data;
};
Part component(const Object &o,const String &id,bool pcb) {
    const auto attrs=o.value(u"attributes"_s).toObject();
    String uid=s(o,u"source_sheet_path"_s);
    if (uid.contains(QChar('/'))) uid=uid.section(QChar('/'),-1);
    return {id,s(o,pcb?u"reference"_s:u"identifier"_s),s(o,u"footprint"_s),
            pcb?s(o,u"value"_s):s(o.value(u"value"_s).toObject(),u"expression"_s),uid,
            pcb?s(o,u"part_number"_s):s(attrs,u"MPN"_s),pcb?s(o,u"manufacturer"_s):s(attrs,u"Manufacturer"_s),o};
}

Object build(const Object &request) {
    auto sources=loadSources(request.value(u"resources"_s).toArray());
    Builder b{sources,{},{},{},{}};
    QHash<String, QList<Part>> boardParts;
    QHash<String, QList<Part>> schematicParts;
    QHash<String,QList<String>> pcbNets;
    QHash<String,QHash<String,QList<String>>> pads;
    QHash<String,QHash<String,String>> padNets;
    QHash<String,QList<String>> schematicByReference, schematicNets;
    QHash<String,String> componentDefinitions;
    QHash<String,QStringList> packageGeometry;
    QHash<String,QSet<String>> wiringEndpoints;
    const auto declared=sources.resources;
    for (auto row:declared) {
        auto r=row.toObject(); auto res=require(r,u"id"_s), category=role(r);
        auto data=sources.data.value(res);
        if (category==u"pcb" && s(data,u"schema"_s)==u"gxtxt.pcb.v1") {
            auto board=data.value(u"board"_s).toObject();
            String boardId=b.object(u"board"_s,s(board,u"name"_s).isEmpty()?s(r,u"dataset_id"_s):s(board,u"name"_s),res,u"board"_s,u"board"_s);
            QHash<String,String> partIds;
            for (auto value:data.value(u"components"_s).toArray()) {
                auto o=value.toObject(); auto source=require(o,u"id"_s), ref=require(o,u"reference"_s);
                String persistent=s(o,u"source_uuid"_s);
                if (persistent.isEmpty()) persistent=source;
                auto id=b.object(u"component"_s,ref,res,u"components"_s,persistent,boardId);
                partIds.insert(source,id); boardParts[res].append(component(o,id,true));
                if (!s(o,u"footprint_id"_s).isEmpty()) {
                    auto footprint=b.object(u"footprint"_s,s(o,u"footprint"_s),res,u"footprints"_s,s(o,u"footprint_id"_s));
                    b.edge(u"uses_footprint"_s,id,footprint,u"Declared PCB footprint identifier"_s,u"confirmed"_s);
                }
            }
            QHash<String,QList<String>> localNets;
            for (auto value:data.value(u"nets"_s).toArray()) {
                auto o=value.toObject(); auto name=require(o,u"name"_s);
                auto id=b.object(u"pcb_net"_s,name,res,u"nets"_s,require(o,u"id"_s),boardId);
                localNets[name].append(id); pcbNets[name].append(id);
            }
            for (auto value:data.value(u"pads"_s).toArray()) {
                auto p=value.toObject();
                auto parent=partIds.value(s(p,u"component_id"_s));
                if (parent.isEmpty()) continue;
                auto number=s(p,u"terminal"_s); auto source=s(p,u"source_uuid"_s);
                if (source.isEmpty()) source=require(p,u"id"_s);
                auto pad=b.object(u"pad"_s,s(p,u"component_reference"_s)+u"."_s+number,res,u"pads"_s,source,parent);
                pads[parent][number].append(pad);
                padNets[parent][pad]=s(p,u"net"_s);
                auto nets=localNets.value(s(p,u"net"_s));
                if (nets.size()==1) b.edge(u"pad_on_net"_s,pad,nets.first(),u"Declared PCB pad connectivity"_s,u"confirmed"_s);
            }
            for (const auto &collection : {u"materials"_s,u"stackup"_s}) {
                for (auto value:data.value(collection).toArray()) {
                    auto item=value.toObject(); auto entity=require(item,u"id"_s);
                    auto name=s(item,u"name"_s); if(name.isEmpty()) name=entity;
                    auto id=b.object(collection==u"materials"?u"material"_s:u"stackup_layer"_s,name,res,collection,entity,boardId);
                    if (collection==u"materials") b.edge(u"board_material"_s,boardId,id,u"Declared PCB material record"_s,u"confirmed"_s);
                }
            }
        } else if (category==u"cad_netlist"||category==u"spice_netlist") {
            QHash<String,String> nodes;
            for (auto v:data.value(u"nodes"_s).toArray()) {
                auto n=v.toObject(); auto eid=require(n,u"id"_s);
                nodes[eid]=b.object(category==u"cad_netlist"?u"cad_net"_s:u"spice_net"_s,require(n,u"name"_s),res,u"nodes"_s,eid);
                if(category==u"cad_netlist") schematicNets[s(n,u"name"_s).toCaseFolded()].append(nodes[eid]);
            }
            for (auto v:data.value(u"components"_s).toArray()) {
                auto o=v.toObject(); auto entity=require(o,u"id"_s), ref=require(o,u"identifier"_s);
                if (category==u"cad_netlist" && s(o,u"classification"_s)==u"schematic_only") continue;
                auto obj=b.object(category==u"cad_netlist"?u"schematic_instance"_s:u"spice_instance"_s,ref,res,u"components"_s,entity);
                if (category==u"cad_netlist") {
                    schematicParts[res].append(component(o,obj,false));
                    schematicByReference[ref.toCaseFolded()].append(obj);
                }
                for (auto term:o.value(u"terminals"_s).toArray()) {
                    auto t=term.toObject(); auto label=s(t,u"pin"_s);
                    if (label.isEmpty()) label=String::number(t.value(u"position"_s).toInt());
                    auto tid=b.object(u"terminal"_s,ref+u"."_s+label,res,u"terminals"_s,require(t,u"id"_s),obj);
                    b.edge(u"terminal_on_net"_s,tid,nodes.value(s(t,u"node_id"_s)),u"Declared netlist connectivity"_s,u"confirmed"_s);
                }
                auto association=o.value(u"reference"_s).toObject();
                auto definition=s(association,u"definition_id"_s);
                if (!definition.isEmpty()) {
                    auto model=b.object(u"physical_model"_s,s(association,u"name"_s).isEmpty()?definition:s(association,u"name"_s),res,u"models_or_subcircuits"_s,definition);
                    b.edge(u"uses_model"_s,obj,model,u"Netlist definition reference"_s,u"confirmed"_s);
                }
            }
        } else if (category==u"component_definition") {
            componentDefinitions.insert(res,s(r,u"label"_s));
            auto bindings=data.value(u"component_resources"_s).toArray();
            if (!bindings.isEmpty()) {
                auto link=bindings.first().toObject().value(u"reference"_s).toObject();
                if (hash(s(link,u"content_sha256"_s)) && !s(link,u"entry_id"_s).isEmpty() && !s(link,u"library_id"_s).isEmpty()) {
                    auto library=resource(Object{{u"kind"_s,u"library"_s},{u"role"_s,u"component_library"_s},{u"contract"_s,u"electronics.component.record"_s},
                        {u"library_id"_s,s(link,u"library_id"_s)},{u"entry_id"_s,s(link,u"entry_id"_s)},{u"sha256"_s,s(link,u"content_sha256"_s)},
                        {u"revision"_s,s(link,u"revision"_s)},{u"label"_s,s(r,u"label"_s)}});
                    String libraryId=s(library,u"id"_s);
                    if (!sources.records.contains(libraryId)) { sources.records.insert(libraryId,library); sources.resources.append(library); }
                    b.edge(u"catalogue_snapshot"_s,res,libraryId,u"Library revision declared by the component snapshot"_s,u"confirmed"_s);
                }
            }
        } else if(category==u"package_geometry") {
            packageGeometry[s(r,u"label"_s).toCaseFolded()].append(res);
        } else if (category==u"geometry" || category==u"wiring" || category==u"enclosure" || category==u"transformer" || category==u"thermal_geometry") {
            auto label=s(r,u"label"_s); if(label.isEmpty()) label=s(r,u"dataset_id"_s);
            auto id=b.object(category,label,res,u"dataset"_s,s(r,u"dataset_id"_s));
            b.edge(u"uses_geometry"_s,id,res,u"Selected source geometry or path dataset"_s,u"confirmed"_s);
            if (category==u"wiring" && data.contains(u"csv"_s)) {
                try {
                    const auto lines=csvRows(s(data,u"csv"_s));
                    if (!lines.isEmpty()) {
                        const auto headers=lines.first();
                        const auto c=std::max(headers.indexOf(u"cable"_s),headers.indexOf(u"Cable"_s));
                        const auto w=std::max(headers.indexOf(u"conductor"_s),headers.indexOf(u"Conductor"_s));
                        const auto from=headers.indexOf(u"source_terminal"_s), to=headers.indexOf(u"destination_terminal"_s);
                        if (c>=0 && w>=0) for (qsizetype i=1;i<lines.size();++i) {
                            const auto &line=lines[i];
                            if (line.size()<=std::max(c,w) || line[c].isEmpty() || line[w].isEmpty()) continue;
                            auto conductor=b.object(u"conductor"_s,line[c]+u" · "_s+line[w],res,u"conductors"_s,line[c]+u"|"_s+line[w],id);
                            for (auto column:{from,to}) {
                                if (column<0 || column>=line.size() || line[column].isEmpty()) continue;
                                auto end=b.object(u"wiring_end"_s,line[column],res,u"declared_endpoints"_s,
                                    column==from?u"source:"_s+line[column]:u"destination:"_s+line[column],conductor);
                                b.edge(u"wire_endpoint"_s,conductor,end,u"Endpoint label declared in the cable source"_s,u"confirmed"_s);
                                wiringEndpoints[line[column].toCaseFolded()].insert(end);
                            }
                        }
                    }
                } catch (const std::exception &error) {
                    sources.issues.append(Object{{u"resource"_s,res},{u"message"_s,QString::fromUtf8(error.what())}});
                }
            }
        }
        for (auto source:sources.records.value(res).value(u"source_ids"_s).toArray()) {
            auto parent=sources.datasetIds.value(source.toString());
            b.edge(category==u"result"?u"simulation_result"_s:u"source_provenance"_s,res,parent,
                   u"Declared GX-TXT source dataset relationship"_s,u"confirmed"_s);
        }
    }

    // Exact UUID inheritance or unique board reference with the same footprint
    // provides candidate evidence. Only declared source edges are auto-confirmed.
    for (auto board : boardParts) for (const auto &p : board) for (auto contents : schematicParts) {
        for (const auto &c : contents) {
            auto ids=c.data.value(u"source_instance_ids"_s).toArray();
            bool inherited=!p.uid.isEmpty() && ids.contains(p.uid);
            int strength=assembly::componentEvidence(eq(p.reference,c.reference),inherited,eq(p.footprint,c.footprint),
                !p.footprint.isEmpty()&&!c.footprint.isEmpty()&&!eq(p.footprint,c.footprint));
            if (!strength) continue;
            auto why=strength==3?u"PCB schematic path carries the original instance UUID"_s:
                strength==2?u"Reference designator and footprint agree"_s:u"Reference designator agrees; footprint evidence is missing"_s;
            b.edge(u"schematic_instance"_s,p.object,c.object,why);
            auto res=s(b.entries.value(c.object),u"resource"_s);
            for (auto t:c.data.value(u"terminals"_s).toArray()) {
                auto term=t.toObject();
                auto terminal=stable(u"o"_s,{u"terminal"_s,res,require(term,u"id"_s),c.object});
                for (const auto &number:term.value(u"footprint_pads"_s).toArray()) {
                    for (const auto &pad:pads.value(p.object).value(number.toString())) {
                        auto net=padNets.value(p.object).value(pad);
                        auto cadName=s(term,u"node_name"_s);
                        const bool agree=net==cadName || (!net.isEmpty() && cadName==u"/"_s+net);
                        b.edge(u"terminal_pad"_s,terminal,pad,agree?u"Declared footprint pad and connected net agree"_s:
                               u"Declared footprint pad number; verify electrical correspondence"_s);
                        const auto netId=s(term,u"node_id"_s);
                        if (!agree||netId.isEmpty()) continue;
                        const auto cadNet=stable(u"o"_s,{u"cad_net"_s,res,netId,String{}});
                        for (const auto &pcbNet:pcbNets.value(net)) {
                            if (s(b.entries.value(pcbNet),u"parent"_s)==s(b.entries.value(p.object),u"parent"_s)) {
                                b.edge(u"net_correspondence"_s,pcbNet,cadNet,u"Named net and declared terminal-to-pad evidence"_s);
                            }
                        }
                    }
                }
            }
        }
        for (auto definition=componentDefinitions.cbegin();definition!=componentDefinitions.cend();++definition) {
            auto fields=sources.data.value(definition.key()).value(u"fields"_s).toObject();
            auto mpn=s(fields,u"mpn"_s);
            if (!mpn.isEmpty() && (eq(mpn,p.mpn) || eq(mpn,p.value) || eq(mpn,s(p.data,u"designation"_s)))) {
                auto mfr=s(fields,u"manufacturer"_s);
                if (!p.manufacturer.isEmpty()&&!mfr.isEmpty()&&!eq(p.manufacturer,mfr)) continue;
                b.edge(u"component_definition"_s,p.object,definition.key(),u"Manufacturer part number matches PCB designation or BOM"_s);
            }
        }
    }
    for (auto board:boardParts) for (const auto &part:board) {
        for (auto reference:part.data.value(u"model_references"_s).toArray()) {
            auto assets=packageGeometry.value(QFileInfo(reference.toString()).fileName().toCaseFolded());
            if (assets.size()==1) b.edge(u"uses_geometry"_s,part.object,assets.first(),
                u"The selected package asset matches the PCB footprint's declared STEP file."_s,u"confirmed"_s);
        }
    }
    for (auto item:b.objects) {
        auto o=item.toObject();
        auto kind=s(o,u"kind"_s);
        auto source=sources.data.value(s(o,u"resource"_s));
        if (kind==u"pad" || (kind==u"terminal" && s(b.entries.value(s(o,u"parent"_s)),u"kind"_s)==u"schematic_instance")) {
            for (const auto &end:wiringEndpoints.value(s(o,u"label"_s).toCaseFolded())) {
                b.edge(u"terminal_correspondence"_s,end,s(o,u"id"_s),u"Declared cable endpoint matches the terminal or pad label. Verify physical routing."_s);
            }
        }
        if (kind==u"spice_net") {
            for (auto value:source.value(u"nodes"_s).toArray()) {
                auto n=value.toObject();
                if(s(n,u"id"_s)!=s(o,u"entity"_s) || s(n,u"scope_id"_s)!=u"main") continue;
                auto name=s(n,u"name"_s).toCaseFolded();
                for(auto cad:schematicNets.value(name)) b.edge(u"simulation_net"_s,cad,s(o,u"id"_s),u"Same net name in the SPICE top-level scope"_s);
            }
            continue;
        }
        if (kind!=u"spice_instance") continue;
        bool topLevel=false;
        for(auto value:source.value(u"components"_s).toArray()) {
            auto c=value.toObject();
            if(s(c,u"id"_s)==s(o,u"entity"_s)) {topLevel=s(c,u"scope_id"_s)==u"main";break;}
        }
        if(!topLevel) continue;
        auto label=s(o,u"label"_s);
        if (label.startsWith(u"X§"_s)) label.remove(0,2);
        for (auto cad:schematicByReference.value(label.toCaseFolded())) {
            b.edge(u"simulation_instance"_s,cad,s(o,u"id"_s),u"Reference designator, including the LTspice instance marker when present"_s);
        }
    }
    Object graph{{u"schema"_s,u"gxtxt.circuit_assembly.v1"_s},{u"version"_s,1},
        {u"id"_s,require(request,u"id"_s)},{u"title"_s,require(request,u"title"_s)},
        {u"frame"_s,Object{{u"length_unit"_s,u"mm"_s},{u"handedness"_s,u"right"_s},{u"board_top_normal"_s,u"+Z"_s}}},
        {u"resources"_s,sources.resources},{u"objects"_s,b.objects},{u"associations"_s,b.edges},{u"diagnostics"_s,sources.issues}};
    validate(graph);
    return graph;
}

Object edit(Object graph,const Object &request) {
    validate(graph);
    auto operation=require(request,u"operation"_s);
    auto objects=graph.value(u"objects"_s).toArray();
    auto edges=graph.value(u"associations"_s).toArray();
    auto resources=graph.value(u"resources"_s).toArray();
    if (operation==u"rename") {
        graph.insert(u"title"_s,require(request,u"title"_s));
    } else if (operation==u"review") {
        QSet<String> selected;
        for (auto choice:request.value(u"ids"_s).toArray()) selected.insert(choice.toString());
        if (selected.isEmpty()) fail(u"Select one or more associations to review."_s);
        for (qsizetype i=0;i<edges.size();++i) {
            auto edge=edges[i].toObject();
            if (!selected.remove(s(edge,u"id"_s))) continue;
            edge.insert(u"state"_s,require(request,u"state"_s)); edges[i]=edge;
        }
        if (!selected.isEmpty()) fail(u"An association changed while review was pending."_s);
    } else if (operation==u"associate") {
        auto type=require(request,u"kind"_s), from=require(request,u"from"_s), evidence=require(request,u"evidence"_s);
        auto targets=request.value(u"targets"_s).toArray();
        if (targets.isEmpty()) fail(u"Select at least one target."_s);
        for (auto target:targets) {
            auto to=target.toString(), id=stable(u"a"_s,{type,from,to});
            Object record{{u"id"_s,id},{u"from"_s,from},{u"to"_s,to},{u"kind"_s,type},{u"evidence"_s,evidence},{u"state"_s,u"confirmed"_s}};
            bool replaced=false;
            for (qsizetype i=0;i<edges.size();++i) if(s(edges[i].toObject(),u"id"_s)==id) {edges[i]=record;replaced=true;break;}
            if(!replaced) edges.append(record);
        }
    } else if (operation==u"remove_association") {
        const auto id=require(request,u"id"_s);
        bool removed=false;
        for (qsizetype i=0;i<edges.size();++i) if (s(edges[i].toObject(),u"id"_s)==id) {
            edges.removeAt(i);
            removed=true;
            break;
        }
        if (!removed) fail(u"Unknown assembly association."_s);
    } else if (operation==u"standard_package") {
        const auto id=require(request,u"id"_s);
        const auto package=s(request,u"standard_package"_s);
        bool applied=false;
        for (qsizetype i=0;i<objects.size();++i) {
            auto item=objects[i].toObject();
            if(s(item,u"id"_s)!=id)continue;
            if(package.isEmpty()) item.remove(u"standard_package"_s);
            else item.insert(u"standard_package"_s,package);
            objects[i]=item;
            applied=true;
            break;
        }
        if(!applied)fail(u"Unknown placed instance."_s);
    } else if (operation==u"placement") {
        auto id=require(request,u"id"_s);
        auto move=request.value(u"transform_mm"_s);
        validateTransform(move);
        bool applied=false;
        for (qsizetype i=0;i<objects.size();++i) {
            auto item=objects[i].toObject(); if(s(item,u"id"_s)!=id) continue;
            item.insert(u"transform_mm"_s,move);
            item.insert(u"placement_evidence"_s,require(request,u"evidence"_s));
            if (request.contains(u"parent"_s)) item.insert(u"parent"_s,s(request,u"parent"_s));
            objects[i]=item;applied=true;break;
        }
        if (!applied) fail(u"Unknown placed instance."_s);
    } else if (operation==u"add_resource") {
        auto source=resource(request.value(u"resource"_s).toObject());
        if (index(resources).contains(s(source,u"id"_s))) fail(u"Resource is already attached."_s);
        resources.append(source);
    } else if (operation==u"remove_unused_resource") {
        const auto id=require(request,u"id"_s);
        for (auto v:objects) if (s(v.toObject(),u"resource"_s)==id) fail(u"An assembly object still references this resource."_s);
        for (auto v:edges) {
            const auto link=v.toObject();
            if (s(link,u"from"_s)==id||s(link,u"to"_s)==id) fail(u"An association still references this resource."_s);
        }
        bool removed=false;
        for (qsizetype i=0;i<resources.size();++i) if (s(resources[i].toObject(),u"id"_s)==id) {
            resources.removeAt(i);
            removed=true;
            break;
        }
        if (!removed) fail(u"Unknown assembly resource."_s);
    } else if(operation==u"mechanical") {
        const auto kind=require(request,u"kind"_s);
        const auto existing=s(request,u"id"_s);
        const auto key=existing.isEmpty()?require(request,u"instance_key"_s):String{};
        const auto id=existing.isEmpty()?stable(u"o"_s,{s(graph,u"id"_s),key}):existing;
        Object item{{u"id"_s,id},{u"kind"_s,kind},{u"label"_s,require(request,u"label"_s)},{u"entity"_s,key},
            {u"resource"_s,s(request,u"resource_id"_s)},{u"collection"_s,u"mechanical"_s},{u"parent"_s,s(request,u"parent"_s)},
            {u"mechanical"_s,request.value(u"mechanical"_s)}};
        if(request.contains(u"transform_mm"_s))item.insert(u"transform_mm"_s,request.value(u"transform_mm"_s));
        bool updated=false;
        for(qsizetype i=0;i<objects.size();++i) if(s(objects[i].toObject(),u"id"_s)==id) {
            auto previous=objects[i].toObject();
            if(existing.isEmpty()||!previous.contains(u"mechanical"_s)||s(previous,u"kind"_s)!=kind)
                fail(u"The mechanical instance identity is already in use."_s);
            item.insert(u"entity"_s,previous.value(u"entity"_s));
            objects[i]=item;
            updated=true;
            break;
        }
        if(!updated) {
            if(!existing.isEmpty())fail(u"Unknown mechanical instance."_s);
            objects.append(item);
        }
        for(qsizetype i=edges.size();i>0;--i) {
            const auto edge=edges[i-1].toObject();
            if(s(edge,u"kind"_s)==u"thermal_contact" && s(edge,u"from"_s)==id) edges.removeAt(i-1);
        }
        const auto properties=item.value(u"mechanical"_s).toObject();
        const auto face=s(properties,u"contact_surface"_s);
        if(!face.isEmpty()) {
            const auto parent=require(item,u"parent"_s);
            const auto kind=u"thermal_contact"_s;
            Object edge{{u"id"_s,stable(u"a"_s,{kind,id,parent})},{u"kind"_s,kind},{u"from"_s,id},
                {u"to"_s,parent},{u"state"_s,u"confirmed"_s},{u"evidence"_s,u"User-specified mounting interface"_s},
                {u"heatsink_surface"_s,face}};
            for(const auto &key:{u"interface_material"_s,u"contact_resistance_k_w"_s})
                if(properties.contains(key)) edge.insert(key,properties.value(key));
            edges.append(edge);
        }
    } else if(operation==u"remove_mechanical") {
        const auto id=require(request,u"id"_s);
        bool removed=false;
        for(qsizetype i=0;i<objects.size();++i) if(s(objects[i].toObject(),u"id"_s)==id&&objects[i].toObject().contains(u"mechanical"_s)) {
            objects.removeAt(i);
            removed=true;
            break;
        }
        if(!removed)fail(u"Unknown mechanical instance."_s);
        for(const auto &raw:objects) {
            const auto o=raw.toObject();
            if(s(o,u"parent"_s)==id)fail(u"Move or remove the attached openings or accessories first."_s);
            const auto route=o.value(u"route"_s).toObject();
            for(const auto &end:{u"a"_s,u"b"_s}) {
                if(s(route,end+u"_object"_s)==id||s(route,u"bond_"_s+end)==id)
                    fail(u"Reassign the cable endpoint or shield bond before removing this part."_s);
                for(const auto &contact:route.value(end+u"_contacts"_s).toArray())
                    if(s(contact.toObject(),u"object"_s)==id)fail(u"Reassign the cable contact before removing this part."_s);
            }
            for(const auto &point:route.value(u"waypoints"_s).toArray())
                if(s(point.toObject(),u"object"_s)==id)fail(u"Remove or reassign this part in Cable Routing first."_s);
        }
        for(qsizetype i=edges.size();i>0;--i) {
            const auto link=edges[i-1].toObject();
            if(s(link,u"from"_s)==id||s(link,u"to"_s)==id)edges.removeAt(i-1);
        }
    } else if (operation==u"cable_route") {
        const auto label=require(request,u"label"_s),res=require(request,u"resource_id"_s);
        const auto prev=s(request,u"id"_s);
        const auto id=prev.isEmpty()?stable(u"o"_s,{s(graph,u"id"_s),require(request,u"instance_key"_s)}):prev;
        if(!prev.isEmpty()&&!index(objects).contains(id)) fail(u"Unknown cable instance."_s);
        auto route=request.value(u"route"_s).toObject();
        Object item{{u"id"_s,id},{u"label"_s,label},{u"kind"_s,u"cable"_s},{u"resource"_s,res},
            {u"collection"_s,u"cable_routes"_s},{u"entity"_s,s(request,u"instance_key"_s)},{u"parent"_s,u""_s},{u"route"_s,route}};
        bool replaced=false;
        for(qsizetype i=0;i<objects.size();++i) if(s(objects[i].toObject(),u"id"_s)==id) {
            if(s(objects[i].toObject(),u"kind"_s)!=u"cable") fail(u"Cannot replace another assembly object with a cable."_s);
            item.insert(u"entity"_s,objects[i].toObject().value(u"entity"_s));
            objects[i]=item;
            replaced=true;
            break;
        }
        if(!replaced) objects.append(item);
    } else if (operation==u"remove_cable_route") {
        const auto id=require(request,u"id"_s);
        bool removed=false;
        for(qsizetype i=0;i<objects.size();++i) if(s(objects[i].toObject(),u"id"_s)==id&&s(objects[i].toObject(),u"kind"_s)==u"cable") {
            objects.removeAt(i);
            removed=true;
            break;
        }
        if(!removed) fail(u"Unknown cable route."_s);
        for(qsizetype i=edges.size();i>0;--i) {
            const auto link=edges[i-1].toObject();
            if(s(link,u"from"_s)==id||s(link,u"to"_s)==id) edges.removeAt(i-1);
        }
    } else if (operation==u"add_instance") {
        auto label=require(request,u"label"_s), kind=require(request,u"kind"_s), key=require(request,u"instance_key"_s);
        auto res=s(request,u"resource"_s), parent=s(request,u"parent"_s);
        const auto id=stable(u"o"_s,{s(graph,u"id"_s),key});
        Object item{{u"id"_s,id},{u"label"_s,label},{u"kind"_s,kind},{u"resource"_s,res},{u"entity"_s,key},
                    {u"collection"_s,u"dataset"_s},{u"parent"_s,parent}};
        if (request.contains(u"transform_mm"_s)) {
            item.insert(u"transform_mm"_s,request.value(u"transform_mm"_s));
            item.insert(u"placement_evidence"_s,require(request,u"evidence"_s));
        }
        if (request.contains(u"standard_package"_s)) item.insert(u"standard_package"_s,require(request,u"standard_package"_s));
        objects.append(item);
        for (auto target : request.value(u"geometry"_s).toArray()) {
            auto to=target.toString();
            auto link=stable(u"a"_s,{u"uses_geometry"_s,id,to});
            edges.append(Object{{u"id"_s,link},{u"from"_s,id},{u"to"_s,to},{u"kind"_s,u"uses_geometry"_s},
                                {u"state"_s,u"confirmed"_s},{u"evidence"_s,u"Explicit assembly model reference"_s}});
        }
    } else if (operation==u"refresh") {
        auto fresh=build(request.value(u"request"_s).toObject());
        const auto resourceIndex=index(resources), objectIndex=index(objects), edgeIndex=index(edges);
        Array issues=fresh.value(u"diagnostics"_s).toArray();
        for (auto value:fresh.value(u"resources"_s).toArray()) {
            auto r=value.toObject(), previous=resourceIndex.value(s(r,u"id"_s));
            if (previous.isEmpty()) resources.append(r);
            else if (s(previous,u"sha256"_s)!=s(r,u"sha256"_s)) {
                issues.append(Object{{u"resource"_s,s(r,u"id"_s)},{u"message"_s,u"New source revision requires explicit acceptance; previous associations remain pinned."_s}});
            }
        }
        const auto retainedResources=index(resources), offered=index(fresh.value(u"resources"_s).toArray());
        QSet<String> safe;
        for (const auto &r:offered) {
            auto id=s(r,u"id"_s);
            if (s(r,u"sha256"_s)==s(retainedResources.value(id),u"sha256"_s)) safe.insert(id);
        }
        for (auto value:fresh.value(u"objects"_s).toArray()) {
            auto o=value.toObject();
            if (safe.contains(s(o,u"resource"_s))&&!objectIndex.contains(s(o,u"id"_s))) objects.append(o);
        }
        auto currentObjects=index(objects);
        auto ok=[&](const String &id) {
            return safe.contains(currentObjects.contains(id)?s(currentObjects.value(id),u"resource"_s):id);
        };
        for(auto value:fresh.value(u"associations"_s).toArray()) {
            auto a=value.toObject();
            if(!edgeIndex.contains(s(a,u"id"_s))&&ok(s(a,u"from"_s))&&ok(s(a,u"to"_s))) edges.append(a);
        }
        graph.insert(u"diagnostics"_s,issues);
    } else if (operation==u"repin") {
        auto current=resource(request.value(u"resource"_s).toObject());
        auto id=s(current,u"id"_s);
        bool replaced=false;
        QSet<String> affected{id};
        for(auto v:objects) if(s(v.toObject(),u"resource"_s)==id) affected.insert(s(v.toObject(),u"id"_s));
        for(qsizetype i=0;i<resources.size();++i) {
            if(s(resources[i].toObject(),u"id"_s)==id) {resources[i]=current; replaced=true;break;}
        }
        if(!replaced) fail(u"Resource is absent from the assembly."_s);
        for(qsizetype i=0;i<edges.size();++i) {
            auto a=edges[i].toObject();
            if(s(a,u"state"_s)==u"confirmed"&&(affected.contains(s(a,u"from"_s))||affected.contains(s(a,u"to"_s)))) {
                a.insert(u"state"_s,u"proposed"_s);
                a.insert(u"evidence"_s,s(a,u"evidence"_s)+u" · Source revision changed; review endpoints."_s);
                edges[i]=a;
            }
        }
    } else fail(u"Unknown assembly edit operation."_s);
    graph.insert(u"resources"_s,resources); graph.insert(u"objects"_s,objects); graph.insert(u"associations"_s,edges);
    validate(graph);
    return graph;
}
} // namespace

#include "scene.hpp"

int main(int argc,char **argv) {
    QCoreApplication app(argc,argv);
    try {
        const auto args=app.arguments();
        if(args.size()!=4) fail(u"Usage: circuit-assembly build|validate|edit|scene input.json output.json"_s);
        const auto command=args[1], output=args[3];
        auto request=parse(read(args[2]));
        Object result;
        if(command==u"build") result=build(request);
        else if(command==u"validate") {validate(request);result=request;}
        else if(command==u"edit") {
            result=request.value(u"graph"_s).toObject();
            if (request.value(u"edits"_s).isArray()) {
                for (auto change:request.value(u"edits"_s).toArray()) result=edit(result,change.toObject());
            } else result=edit(result,request.value(u"edit"_s).toObject());
        }
        else if(command==u"scene") result=scene(request,QFileInfo(output).absolutePath());
        else if(command==u"mechanical_catalog") result=mechanicalCatalog();
        else fail(u"Unknown Circuit Assembly command."_s);
        write(output,result);
        if (command==u"scene") std::puts("ok 1");
        return 0;
    } catch(const std::exception &error) {
        std::fprintf(stderr,"%s\n",error.what());
        return 1;
    }
}
