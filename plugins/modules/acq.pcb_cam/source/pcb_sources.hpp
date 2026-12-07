// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "eagle.hpp"

inline std::optional<double> ipcScale(QString units) {
    units=units.simplified().toUpper();
    if (units=="CUST" || units=="CUST 0" || units=="CUST 2") return .00254;
    if (units=="SI" || units=="CUST 1") return .001;
    return {};
}

inline Object ipc(Source &source) {
    auto lines=QString::fromLatin1(source.bytes).split('\n');
    Object params,aliases;
    bool end=false, primary=true;
    for (const auto &raw : lines) {
        const auto line=raw.trimmed();
        if (!line.startsWith('P')) continue;
        const auto m=QRegularExpression(R"(^P\s+(\S+)(?:\s+(.*))?$)").match(line);
        if (!m.hasMatch()) continue;
        auto name=m.captured(1).toUpper(),argument=m.captured(2).trimmed();
        if (name=="IMAGE") {primary=argument.compare("PRIMARY",Qt::CaseInsensitive)==0;continue;}
        if (!primary) continue;
        if (name=="NNAME") {
            auto record=QRegularExpression(R"(^(\S+)\s+(.+)$)").match(argument);
            if (record.hasMatch()) {
                const auto alias=record.captured(1), net=record.captured(2);
                if (aliases.contains(alias) && aliases[alias]!=net)
                    source.warn(0,"Conflicting IPC net name alias",alias);
                else aliases[alias]=net;
            } else source.warn(0,"Invalid IPC net name alias",line);
        } else if (params.contains(name) && params[name]!=argument) {
            if (name=="UNITS") throw std::runtime_error("Conflicting IPC unit declarations");
        } else params[name]=argument;
    }
    const auto units=text(params,"UNITS");
    const auto factor=ipcScale(units);
    if (!factor) source.warn(0,"IPC measurement units are absent or unsupported; raw coordinates were retained",units);
    source.units=factor ? (*factor==.001 ? "mm" : "in") : QString();
    source.attributes["ipc_parameters"]=params;
    source.attributes["net_aliases"]=aliases;
    Array contacts;
    int ordinal=0;
    primary=true;
    for (auto line : lines) {
        ++ordinal;
        if (line.endsWith('\r')) line.chop(1);
        if (line.trimmed().isEmpty() || line.startsWith('C')) continue;
        if (line.startsWith('P')) {
            auto image=capture(line,QRegularExpression(R"(^P\s+IMAGE\s+(\S+))",QRegularExpression::CaseInsensitiveOption));
            if (!image.isEmpty()) {
                primary=image.compare("PRIMARY",Qt::CaseInsensitive)==0;
                if (!primary) source.warn(ordinal,"Non-primary IPC image preserved without a board coordinate transform",line);
            }
            continue;
        }
        const auto code=line.left(3);
        if (code=="999") {end=true;break;}
        ++source.instructions;
        if (!primary) continue;
        const bool continuation=QStringList{"007","017","027","067"}.contains(code);
        if ((!continuation && !QStringList{"307","317","327","367"}.contains(code)) || line.size()<40) {
            source.warn(ordinal,"Uninterpreted IPC record",line); continue;
        }
        auto net=line.mid(3,14).trimmed();
        auto component=line.mid(20,6).trimmed(), pin=line.mid(27,4).trimmed();
        const auto plating=line.mid(37,1);
        auto access=line.mid(38,1)=="A" ? line.mid(39,2).trimmed() : QString();
        auto measure=[&](int column,int width,QString label)->Value {
            if (line.mid(column,1)!=label) return {};
            auto field=line.mid(column+1,width).trimmed();
            const auto sign=field.startsWith('-') ? -1 : 1;
            if (field.startsWith('-') || field.startsWith('+')) {field.remove(0,1);field=field.trimmed();}
            bool ok;
            const auto digits=field.toUInt(&ok);
            if (!ok) return {};
            return factor ? Value(sign*double(digits)*(*factor)) : Value();
        };
        auto x=measure(41,7,"X"),y=measure(49,7,"Y");
        auto wx=measure(57,4,"X"),wy=measure(62,4,"Y"),d=measure(32,4,"D");

        Value deg;
        if (line.mid(67,1)=="R") {
            bool ok;
            const auto n=line.mid(68,3).trimmed().toDouble(&ok);
            if (ok && units.simplified().toUpper()!="CUST 2") deg=n;
        }
        Object record{{"source_id",source.id},{"ordinal",ordinal},{"record_code",code},{"net_alias",net},
            {"net",aliases.value(net).toString(net)},{"component_reference",component},{"terminal",pin},
            {"source_x",line.mid(42,7).trimmed()},{"source_y",line.mid(50,7).trimmed()},
            {"position_mm",x.isDouble() && y.isDouble() ? Value(Array{x,y}) : Value()},
            {"drill_diameter_mm",d},{"width_mm",wx},{"height_mm",wy},{"rotation_deg",deg},
            {"source_rotation",line.mid(68,3).trimmed()},{"access_code",access},
            {"plating",plating=="P" ? Value("plated") : plating=="U" || code=="367" ? Value("non_plated") : Value()},
            {"mid_net",line.mid(31,1)=="M"},{"layer_and_mask_fields",line.mid(72)},{"original",line}};
        auto layerList=QRegularExpression(R"(L(\d{2})L(\d{2,3}))").match(line.mid(72));
        if (layerList.hasMatch()) {
            record["source_layer_codes"]=Array{layerList.captured(1),layerList.captured(2)};
            if (layerList.captured(2).size()==2)
                record["layer_span"]=Array{layerList.captured(1).toInt(),layerList.captured(2).toInt()};
        }
        if (line.mid(72,1)=="S") record["solder_mask_code"]=line.mid(73,1);
        if (continuation) {
            if (contacts.isEmpty()) { source.warn(ordinal,"IPC continuation without a contact",line);continue; }
            auto parent=contacts.last().toObject();
            if ((!component.isEmpty() && component!=text(parent,"component_reference")) ||
                (record["position_mm"].isArray() && parent["position_mm"].isArray() && record["position_mm"]!=parent["position_mm"])) {
                source.warn(ordinal,"IPC continuation differs from preceding contact identity",line);continue;
            }
            auto additions=parent["continuations"].toArray(); additions.append(record); parent["continuations"]=additions;
            for (const auto &key : {"width_mm","height_mm","rotation_deg"}) if (parent[key].isNull() && !record[key].isNull())
                parent[key]=record[key];
            contacts.last()=parent;
            continue;
        }
        const bool namedVia=component.compare("VIA",Qt::CaseInsensitive)==0 || (component.startsWith("VIA",Qt::CaseInsensitive) && pin.isEmpty());
        const auto kind=code=="367" ? "tooling_hole" : namedVia || (code=="307" && component.isEmpty()) ? "via" :
            code=="327" ? "smd" : code=="307" ? "blind_or_buried_contact" : "through_hole";
        record["kind"]=kind;record["id"]=source.id+":ipc:"+QString::number(ordinal);
        record["coordinate_precision_mm"]=factor ? Value(*factor) : Value();
        record["continuations"]=Array{};
        contacts.append(record);
    }
    if (!end) source.warn(ordinal,"IPC end-of-file record was not found");
    return {{"contacts",contacts},{"parameters",params},{"aliases",aliases}};
}

inline QStringList bomColumns() {return {"Qty","Value","Device","Package","Parts","Description"};}

inline bool fusionBom(const QString &header) {
    static const QRegularExpression headings(R"((?mi)^\s*Qty\s+Value\s+Device\s+Package\s+Parts\s+Description\b)");
    return headings.match(header).hasMatch();
}

inline Array bom(Source &source) {
    auto rows=QString::fromLatin1(source.bytes).split('\n');
    const auto columns=bomColumns();
    QList<qsizetype> offsets;
    Array result;
    int lineNumber=0;
    for (auto raw : rows) {
        ++lineNumber;
        if (raw.endsWith('\r')) raw.chop(1);
        if (raw.trimmed().isEmpty()) continue;
        if (offsets.isEmpty()) {
            if (fusionBom(raw)) for (auto name : columns) offsets.append(raw.indexOf(name,0,Qt::CaseInsensitive));
            continue;
        }
        QStringList cells;
        for (int i=0;i<offsets.size();++i)
            cells.append(raw.mid(offsets[i],i+1<offsets.size()?offsets[i+1]-offsets[i]:-1).trimmed());
        bool ok=false;
        const auto qty=cells.value(0).toInt(&ok);
        if (!ok || qty<1 || cells.value(4).isEmpty()) {
            source.warn(lineNumber,"Uninterpreted bill-of-materials row",raw);continue;
        }
        auto refs=cells.value(4).split(QRegularExpression("\\s*,\\s*"),Qt::SkipEmptyParts);
        if (refs.size()!=qty) source.warn(lineNumber,"BOM quantity and listed references differ",raw);
        for (auto reference : refs) result.append(Object{{"reference",reference.trimmed()},
            {"source_id",source.id},{"source_kind","bom"},{"ordinal",lineNumber},{"value",cells[1]},
            {"designation",cells[2]},{"footprint",cells[3]},{"description",cells[5]},{"row_quantity",qty}});
        ++source.instructions;
    }
    if (result.isEmpty()) source.warn(0,"No component rows could be read from the bill of materials");
    return result;
}

inline void extend(Array &output,const Value &values) {
    for (const auto &entry : values.toArray()) output.append(entry);
}
inline bool missing(const Value &value) {return value.isUndefined() || value.isNull() || (value.isString() && value.toString().isEmpty());}

inline bool isDesign(const Object &record) {
    return text(record,"source_kind")=="brd" || text(record,"source_kind")=="kicad_board";
}

// Retain each document's coordinates and register independent views only when
// the declared origin agrees with identifiable geometry in both documents.
inline void registerKiCadFrames(Object &pcb,Array &diagnostics) {
    auto board=pcb["board"].toObject();
    const auto design=pcb["board_designs"].toArray().at(0).toObject();
    if (text(design,"source_cad")!="KiCad") return;
    const auto designBounds=design["profile_bounds_mm"].toArray();
    const auto aux=point(board["auxiliary_origin_mm"]);
    QList<QPointF> offsets{QPointF()};
    if (!aux.isNull()) offsets.append(aux);
    auto layers=pcb["layers"].toArray();
    QList<QPointF> camOffsets;
    bool sawOutline=false;
    for (const auto &entry : layers) {
        const auto layer=entry.toObject();
        if (layer["representation"].toString("manufacturing")!="manufacturing" ||
            text(layer["function"].toObject(),"role")!="outline") continue;
        sawOutline=true;
        const auto raw=layer["centerline_bounds_mm"].toArray();
        if (raw.size()!=4 || designBounds.size()!=4) continue;
        for (auto offset : offsets) {
            bool same=true;
            for (int j=0;j<4;++j)
                same=same && std::abs(raw.at(j).toDouble()+(j%2 ? offset.y() : offset.x())-designBounds.at(j).toDouble())<=.02;
            if (same && !camOffsets.contains(offset)) camOffsets.append(offset);
        }
    }
    Array registrations;
    if (camOffsets.size()==1) {
        const auto offset=camOffsets.front();
        for (qsizetype i=0;i<layers.size();++i) {
            auto layer=layers.at(i).toObject();
            if (layer["representation"].toString("manufacturing")!="manufacturing") continue;
            layer["view_offset_mm"]=point(offset);
            layers[i]=layer;
        }
        registrations.append(Object{{"representation","manufacturing"},{"offset_to_design_mm",point(offset)},
            {"basis","Board outline extents match in the declared coordinate frame"}});
    } else if (sawOutline) {
        diagnostics.append(Object{{"source_id",design["source_id"]},{"ordinal",0},{"generated_from","coordinate_comparison"},
            {"message","CAM and KiCad board outlines lack a unique match in the declared coordinate frames."}});
    }
    if (!designBounds.isEmpty()) board["display_bounds_mm"]=designBounds;
    pcb["board"]=board;
    pcb["layers"]=layers;

    QHash<QString,Object> components,pads;
    auto claims=pcb["component_claims"].toArray();
    for (const auto &entry : claims) {
        const auto row=entry.toObject();
        if (isDesign(row)) components.insert(text(row,"reference"),row);
    }
    for (const auto &entry : pcb["pads"].toArray()) {
        const auto row=entry.toObject();
        const auto key=text(row,"component_reference")+QChar(0x1f)+text(row,"terminal");
        if (pads.contains(key)) pads[key]={};
        else pads.insert(key,row);
    }
    auto registerRows=[&](Array records,bool placement) {
        QMap<QString,QList<qsizetype>> groups;
        for (qsizetype i=0;i<records.size();++i) {
            const auto row=records.at(i).toObject();
            if ((placement && text(row,"source_kind")!="placement") || !row["position_mm"].isArray()) continue;
            groups[text(row,"source_id")].append(i);
        }
        for (auto group=groups.cbegin();group!=groups.cend();++group) {
            struct Candidate { QPointF offset; bool mirror=false; int score=0; };
            QList<Candidate> candidates;
            for (auto offset : offsets) {
                candidates.append(Candidate{offset});
                if (placement) candidates.append(Candidate{offset,true});
            }
            auto transformed=[](const Object &row,const Candidate &candidate,const Object &target) {
                auto p=point(row["position_mm"]);
                if (candidate.mirror && text(target,"side")=="bottom") p.setX(-p.x());
                return p+candidate.offset;
            };
            auto targetFor=[&](const Object &row) {
                return placement ? components.value(text(row,"reference")) :
                    pads.value(text(row,"component_reference")+QChar(0x1f)+text(row,"terminal"));
            };
            int evidence=0;
            for (auto i : group.value()) {
                const auto row=records.at(i).toObject();
                const auto target=targetFor(row);
                if (!target["position_mm"].isArray()) continue;
                ++evidence;
                for (auto &candidate : candidates)
                    if (QLineF(transformed(row,candidate,target),point(target["position_mm"])).length()<=.02)
                        ++candidate.score;
            }
            if (!evidence) continue;
            std::stable_sort(candidates.begin(),candidates.end(),[](auto a,auto b) {return a.score>b.score;});
            const auto best=candidates.front();
            QList<Candidate> alternatives;
            for (const auto &candidate : candidates)
                if (candidate.score==best.score && candidate.offset!=best.offset) alternatives.append(candidate);
            if (!alternatives.isEmpty() || best.score*2<=evidence) {
                diagnostics.append(Object{{"source_id",group.key()},{"ordinal",0},{"generated_from","coordinate_comparison"},
                    {"message","Source contact or placement coordinates did not identify a unique native board origin."}});
                continue;
            }
            const bool mirrorConfirmed=std::none_of(candidates.begin(),candidates.end(),[&](const auto &other) {
                return other.score==best.score && other.offset==best.offset && other.mirror!=best.mirror;
            }) && best.mirror;
            registrations.append(Object{{"source_id",group.key()},{"offset_to_design_mm",point(best.offset)},
                {"bottom_x_reflected",mirrorConfirmed},{"matching_locations",best.score},
                {"basis",placement?"Matching native component references":"Matching native component pads"}});
            for (auto i : group.value()) {
                auto row=records.at(i).toObject();
                const auto target=targetFor(row);
                row["aligned_position_mm"]=point(transformed(row,Candidate{best.offset,mirrorConfirmed},target));
                row["view_offset_mm"]=point(best.offset);
                records[i]=row;
            }
        }
        return records;
    };
    pcb["component_claims"]=registerRows(claims,true);
    pcb["ipc_contacts"]=registerRows(pcb["ipc_contacts"].toArray(),false);
    pcb["coordinate_registrations"]=registrations;
}

inline void alignContacts(Object &pcb,Array &diagnostics) {
    auto contacts=pcb["ipc_contacts"].toArray();
    const auto pads=pcb["pads"].toArray(),vias=pcb["design_vias"].toArray();
    QHash<QString,QList<Object>> padIndex,viaIndex,camPadIndex;
    QHash<QString,QString> declaredPadNets;
    QHash<QString,Object> flashes;
    QHash<QPair<qint64,qint64>,QList<Object>> camHoles;
    auto cell=[](QPointF p) {return qMakePair(qint64(std::floor(p.x()*100)),qint64(std::floor(p.y()*100)));};
    for (const auto &row : pcb["layers"].toArray()) {
        auto layer=row.toObject();
        if (text(layer,"representation")=="design" || text(layer,"representation")=="test_contacts") continue;
        for (const auto &feature : layer["operations"].toArray()) {
            auto operation=feature.toObject();
            const auto kind=text(operation,"kind");
            if (kind=="flash" && operation["attributes"].toObject().contains(".P")) {
                operation["position"]=point(point(operation["position"])+point(layer["view_offset_mm"]));
                flashes.insert(text(operation,"id"),operation);
            } else if (kind=="hole" && operation["start"].isArray()) {
                operation["layer_id"]=layer["id"];
                operation["source_id"]=layer["source_ids"].toArray().at(0);
                operation["start"]=point(point(operation["start"])+point(layer["view_offset_mm"]));
                camHoles[cell(point(operation["start"]))].append(operation);
            }
        }
    }
    for (const auto &net : pcb["net_declarations"].toArray()) {
        auto n=net.toObject();
        const bool design=text(n,"method").endsWith("design connectivity");
        for (const auto &member : n["members"].toArray()) {
            auto m=member.toObject();
            auto id=text(m,"pad_id");
            if (design && !id.isEmpty()) declaredPadNets.insert(id,text(n,"name"));
            if (!design && flashes.contains(text(m,"geometry_id")) && !text(m,"component_reference").isEmpty() && !text(m,"terminal").isEmpty()) {
                m["position_mm"]=flashes.value(text(m,"geometry_id"))["position"];
                m["net"]=n["name"];
                camPadIndex[text(m,"component_reference").toCaseFolded()+QChar(0x1f)+text(m,"terminal").toCaseFolded()].append(m);
            }
        }
    }
    for (const auto &entry : pads) {
        auto p=entry.toObject();
        padIndex[text(p,"component_reference").toCaseFolded()+QChar(0x1f)+text(p,"terminal").toCaseFolded()].append(p);
    }
    for (const auto &entry : vias) {
        auto v=entry.toObject();viaIndex[text(v,"net")].append(v);
    }
    Array links;
    const bool designAvailable=!pads.isEmpty() || !vias.isEmpty();
    QHash<QString,int> conflicts;
    for (qsizetype i=0;i<contacts.size();++i) {
        auto ipc=contacts.at(i).toObject();
        const bool via=text(ipc,"kind")=="via";
        const auto sourceId=text(ipc,"source_id"), net=text(ipc,"net");
        const auto component=text(ipc,"component_reference"),terminal=text(ipc,"terminal");
        const auto padKey=component.toCaseFolded()+QChar(0x1f)+terminal.toCaseFolded();
        auto candidates=via ? viaIndex.value(net) : padIndex.value(padKey);
        const bool camPad=!via && candidates.isEmpty();
        if (camPad) candidates=camPadIndex.value(padKey);
        const auto p=point(ipc["aligned_position_mm"].isArray()?ipc["aligned_position_mm"]:ipc["position_mm"]);
        // Account for per-axis rounding in the source contact coordinates.
        const auto precision=number(ipc,"coordinate_precision_mm");
        const double tolerance=std::max(.0008,.8*precision);
        QList<Object> plausible;
        if (ipc["position_mm"].isArray()) for (const auto &candidate : candidates) {
            if (!candidate["position_mm"].isArray() || QLineF(p,point(candidate["position_mm"])).length()>tolerance) continue;
            if (via && ipc["drill_diameter_mm"].isDouble() && candidate["diameter_mm"].isDouble() &&
                std::abs(number(ipc,"drill_diameter_mm")-number(candidate,"diameter_mm"))>tolerance) continue;
            plausible.append(candidate);
        }
        if (ipc["position_mm"].isArray() && ipc["drill_diameter_mm"].isDouble()) {
            const auto key=cell(p);
            QList<Object> holes;
            const double machiningTolerance=std::max(.003,tolerance);
            for (int x=-1;x<=1;++x) for (int y=-1;y<=1;++y) {
                for (const auto &hole : camHoles.value({key.first+x,key.second+y})) {
                    if (std::abs(number(hole,"diameter_mm")-number(ipc,"drill_diameter_mm"))<=machiningTolerance &&
                        QLineF(p,point(hole["start"])).length()<=machiningTolerance) holes.append(hole);
                }
            }
            if (holes.size()==1) {
                const auto hole=holes.front();
                ipc["cam_drill_association"]=Object{{"geometry_id",hole["id"]},{"layer_id",hole["layer_id"]},
                    {"source_id",hole["source_id"]},{"position_error_mm",QLineF(p,point(hole["start"])).length()},
                    {"method","unique coordinate and nominal diameter agreement"}};
            }
        }
        if (plausible.size()==1) {
            const auto match=plausible.front();
            const auto designNet=via || camPad ? text(match,"net") : declaredPadNets.value(text(match,"id"));
            const bool conflict=!net.isEmpty() && net!="N/C" && !designNet.isEmpty() && net!=designNet;
            ipc["binding_status"]=conflict ? "matched_contact_net_disagreement" : "matched";
            ipc["association"]=Object{{"kind",via ? "via" : camPad ? "cam_pad" : "pad"},{"target_id",via || camPad ? match["geometry_id"] : match["id"]},
                {"source_id",match["source_id"]},{"position_error_mm",QLineF(p,point(match["position_mm"])).length()},
                {"tolerance_mm",tolerance},{"design_net",designNet},{"ipc_net",net}};
            if (match["geometry"].isArray()) ipc["design_geometry"]=match["geometry"];
            if (via || camPad) {ipc["geometry_id"]=match["geometry_id"];ipc["layer_id"]=match["layer_id"];}
            if (conflict) diagnostics.append(Object{{"source_id",sourceId},{"ordinal",ipc["ordinal"]},
                 {"message","IPC and BRD give different net names for "+component+"."+terminal+" ("+net+" / "+designNet+")"},
                 {"generated_from","ipc_alignment"}});
            links.append(Object{{"contact_id",ipc["id"]},{"association",ipc["association"]}});
        } else {
            ipc["binding_status"]=!designAvailable ? "design_unavailable" : plausible.size()>1 ? "ambiguous" : "unresolved";
            if (designAvailable && text(ipc,"kind")!="tooling_hole") ++conflicts[sourceId];
        }
        contacts[i]=ipc;
    }
    for (auto it=conflicts.begin();it!=conflicts.end();++it)
        diagnostics.append(Object{{"source_id",it.key()},{"ordinal",0},
            {"message",QString::number(it.value())+" IPC contacts could not be tied uniquely to BRD geometry using identity and coordinate precision"},
            {"generated_from","ipc_alignment"}});
    pcb["ipc_contacts"]=contacts; pcb["contact_associations"]=links;
}

inline Array combinedComponents(const Array &claims,const Array &contacts,Array &diagnostics) {
    Array result;
    QMap<QString,Array> byReference;
    for (const auto &entry : claims) {
        auto name=text(entry.toObject(),"reference");
        if (!name.isEmpty()) byReference[name].append(entry);
    }
    QMap<QString,Array> testPins;
    for (const auto &entry : contacts) {
        auto item=entry.toObject();
        const auto name=text(item,"component_reference");
        if (name.isEmpty() || text(item,"kind")=="via" || text(item,"kind")=="tooling_hole") continue;
        testPins[name].append(Object{{"contact_id",item["id"]},{"terminal",item["terminal"]},
            {"net",item["net"]},{"source_id",item["source_id"]}});
        if (!byReference.contains(name)) byReference[name]={};
    }
    for (auto it=byReference.cbegin();it!=byReference.cend();++it) {
        const auto reference=it.key();
        const auto evidence=it.value();
        Object design,placement,assembly,fabrication;
        for (const auto &entry : evidence) {
            auto row=entry.toObject();
            const auto kind=text(row,"source_kind");
            if (isDesign(row) && design.isEmpty()) design=row;
            else if (kind=="placement" && placement.isEmpty()) placement=row;
            else if (kind=="bom" && assembly.isEmpty()) assembly=row;
            else if (fabrication.isEmpty()) fabrication=row;
        }
        // Select presentation defaults by field. Every declaration remains
        // available on the merged component with its source and original value.
        Object merged=!design.isEmpty() ? design : !placement.isEmpty() ? placement : !fabrication.isEmpty() ? fabrication : assembly;
        const auto first=merged;
        for (const auto &claim : evidence) {
            const auto prior=claim.toObject();
            if (!missing(prior["id"])) {merged["id"]=prior["id"];break;}
        }
        if (missing(merged["id"])) merged["id"]="component:"+reference;
        merged["reference"]=reference;
        Object sources;
        for (const auto &key : {"position_mm","source_rotation_deg","side","value","footprint","designation","part_number","manufacturer","description","unmounted"}) {
            const bool bomAssemblyStatus=key==QString("unmounted");
            const bool assemblyField=QStringList{"designation","part_number","manufacturer","description"}.contains(key);
            for (const auto &candidate : bomAssemblyStatus ? QList<Object>{assembly,design,placement,fabrication} :
                 assemblyField ? QList<Object>{design,assembly,placement,fabrication} :
                 QList<Object>{design,placement,assembly,fabrication}) {
                if (missing(candidate[key])) continue;
                merged[key]=candidate[key]; sources[key]=candidate["source_id"];break;
            }
        }
        if (!design.isEmpty() && !placement.isEmpty() && design["position_mm"].isArray() && placement["position_mm"].isArray() &&
            QLineF(point(design["position_mm"]),point(placement["aligned_position_mm"].isArray()?placement["aligned_position_mm"]:placement["position_mm"])).length()>.02)
            diagnostics.append(Object{{"source_id",placement["source_id"]},{"ordinal",placement["ordinal"]},
                {"message","Native design and placement positions differ for "+reference},{"generated_from","component_comparison"}});
        if (!text(design,"side").isEmpty() && !text(placement,"side").isEmpty() && text(design,"side")!=text(placement,"side"))
            diagnostics.append(Object{{"source_id",placement["source_id"]},{"ordinal",placement["ordinal"]},
                {"message","Native design and placement side declarations differ for "+reference},{"generated_from","component_comparison"}});
        const bool sameRotationConvention=text(design,"source_kind")=="kicad_board" &&
            text(placement,"rotation_convention").startsWith("KiCad");
        if ((sameRotationConvention || (text(design,"side")=="top" && text(placement,"side")=="top")) &&
            design["source_rotation_deg"].isDouble() && placement["source_rotation_deg"].isDouble() &&
            std::abs(std::remainder(number(design,"source_rotation_deg")-number(placement,"source_rotation_deg"),360))>.11)
            diagnostics.append(Object{{"source_id",placement["source_id"]},{"ordinal",placement["ordinal"]},
                {"message","Native design and placement orientation differ for "+reference},{"generated_from","component_comparison"}});
        if (design["unmounted"].isBool() && assembly["unmounted"].isBool() &&
            design["unmounted"]!=assembly["unmounted"])
            diagnostics.append(Object{{"source_id",assembly["source_id"]},{"ordinal",assembly["ordinal"]},
                {"message","The BOM and native board declare different assembly status for "+reference},
                {"generated_from","component_comparison"}});
        merged["source_records"]=evidence;merged["field_sources"]=sources;
        merged["ipc_terminals"]=testPins.value(reference);
        if (missing(first["source_id"]) && !testPins.value(reference).isEmpty())
            merged["source_id"]=testPins.value(reference).first().toObject()["source_id"];
        result.append(merged);
    }
    return result;
}

inline void compareDrills(Object &pcb,Array &diagnostics) {
    Array design,manufacturing;
    for (const auto &row : pcb["layers"].toArray()) {
        auto layer=row.toObject();
        if (text(layer["function"].toObject(),"role")!="drill") continue;
        auto &target=text(layer,"representation")=="design" ? design : manufacturing;
        for (const auto &entry : layer["operations"].toArray()) {
            auto hole=entry.toObject();
            if (text(hole,"kind")!="hole") continue;
            hole["start"]=point(point(hole["start"])+point(layer["view_offset_mm"]));
            target.append(hole);
        }
    }
    if (design.isEmpty() || manufacturing.isEmpty()) return;
    if (design.size()*manufacturing.size()>4000000) {
        diagnostics.append(Object{{"ordinal",0},{"generated_from","drill_comparison"},
            {"message","Drill comparison deferred for this board size. Both source representations are retained."}});
        return;
    }
    int matched=0;
    for (const auto &row : manufacturing) {
        const auto m=row.toObject();
        if (std::any_of(design.begin(),design.end(),[&](const auto &item) {
            const auto d=item.toObject();
            return std::abs(number(m,"diameter_mm")-number(d,"diameter_mm"))<=.003 &&
                QLineF(point(m["start"]),point(d["start"])).length()<=.003;
        })) ++matched;
    }
    pcb["drill_comparison"]=Object{{"matching_manufacturing_locations",matched},
        {"manufacturing_locations",manufacturing.size()},{"design_locations",design.size()},{"position_tolerance_mm",.003}};
    if (matched!=manufacturing.size() || matched!=design.size())
        diagnostics.append(Object{{"source_id",manufacturing.first().toObject()["source_id"]},{"ordinal",0},
            {"generated_from","drill_comparison"},
            {"message",QString("CAM drill declares %1 locations and the native design declares %2. %3 CAM locations agree with a native design location in position and hole diameter.")
                .arg(manufacturing.size()).arg(design.size()).arg(matched)}});
}

inline void contactLayers(Object &pcb) {
    Array layers;
    for (const auto &layer : pcb["layers"].toArray())
        if (text(layer.toObject(),"representation")!="test_contacts") layers.append(layer);
    QMap<QString,Array> bySource;
    QMap<QString,Bounds> bounds;
    QHash<QString,Value> offsets;
    for (const auto &row : pcb["ipc_contacts"].toArray()) {
        auto contact=row.toObject();
        if (!contact["position_mm"].isArray()) continue;
        const auto source=text(contact,"source_id");
        auto p=point(contact["position_mm"]);
        bounds[source].add(p);
        if (contact["view_offset_mm"].isArray()) offsets[source]=contact["view_offset_mm"];
        bySource[source].append(Object{{"id",contact["id"]},{"kind","test_contact"},{"position",contact["position_mm"]},
            {"source_id",source},{"bounds_mm",Array{p.x(),p.y(),p.x(),p.y()}},{"polarity","dark"}});
    }
    for (auto it=bySource.cbegin();it!=bySource.cend();++it) {
        layers.append(Object{{"id",it.key()+":contact_layer"},{"name","IPC test contact locations"},{"representation","test_contacts"},
            {"source_ids",Array{it.key()}},{"function",Object{{"role","test_contact"},{"origin","ipc"}}},
            {"operations",it.value()},{"apertures",Object{}},{"bounds_mm",bounds.value(it.key()).json()},{"view_offset_mm",offsets.value(it.key())}});
    }
    pcb["layers"]=layers;
}

inline void compareKiCadStackup(const Object &pcb,Array &diagnostics) {
    if (text(pcb["board_designs"].toArray().at(0).toObject(),"source_cad")!="KiCad") return;
    QList<Object> design,cam;
    for (const auto &entry : pcb["stackup"].toArray()) {
        auto layer=entry.toObject();
        if (text(layer,"origin")=="nominal_design") design.append(layer);
        else if (text(layer,"origin")=="cam_declared" && layer["original"].isObject()) cam.append(layer);
    }
    QHash<QString,Object> materials;
    for (const auto &entry : pcb["materials"].toArray()) {
        auto material=entry.toObject();
        materials.insert(text(material,"id"),material);
    }
    for (int i=0;i<design.size();++i) {
        const auto layer=design.at(i);
        auto label=text(layer,"name");
        if (text(layer,"function")=="dielectric" && i>0 && i+1<design.size() &&
            text(design.at(i-1),"function")=="copper" && text(design.at(i+1),"function")=="copper")
            label=text(design.at(i-1),"name")+"/"+text(design.at(i+1),"name");
        for (const auto &exported : cam) {
            if (text(exported,"name").compare(label,Qt::CaseInsensitive)!=0) continue;
            const auto nominal=materials.value(text(layer,"material_id"));
            const auto declared=materials.value(text(exported,"material_id"));
            QStringList differences;
            const auto same=[](const Value &a,const Value &b) {
                return !a.isDouble() || !b.isDouble() || std::abs(a.toDouble()-b.toDouble())<=.000001;
            };
            if (!same(layer["thickness_mm"],exported["thickness_mm"])) differences.append("thickness");
            if (!text(nominal,"name").isEmpty() && !text(declared,"name").isEmpty() &&
                text(nominal,"name").compare(text(declared,"name"),Qt::CaseInsensitive)!=0) differences.append("material");
            for (const auto &key : {"relative_permittivity","loss_tangent"}) {
                const Value a=nominal["properties"].toObject()[key].toObject()["value"];
                const Value b=declared["properties"].toObject()[key].toObject()["value"];
                if (!same(a,b)) differences.append(QString(key).replace('_',' '));
            }
            if (!differences.isEmpty())
                diagnostics.append(Object{{"source_id",exported["source_id"]},{"ordinal",0},
                    {"generated_from","physical_comparison"},
                    {"message","KiCad nominal and CAM stackup declarations differ for "+label+": "+differences.join(", ")}});
        }
    }
}

inline void reconcile(Object &pcb) {
    Array diagnostics;
    for (const auto &entry : pcb["diagnostics"].toArray()) {
        if (text(entry.toObject(),"generated_from").isEmpty()) diagnostics.append(entry);
    }
    registerKiCadFrames(pcb,diagnostics);
    alignContacts(pcb,diagnostics);
    compareDrills(pcb,diagnostics);
    compareKiCadStackup(pcb,diagnostics);
    contactLayers(pcb);
    const auto contacts=pcb["ipc_contacts"].toArray();
    pcb["components"]=combinedComponents(pcb["component_claims"].toArray(),contacts,diagnostics);
    QMap<QString,Object> combined;
    auto netByName=[&](const QString &name)->Object & {
        if (!combined.contains(name)) combined[name]=Object{{"id","project-net:"+name},{"name",name},
            {"members",Array{}},{"declarations",Array{}},{"provenance","declared"}};
        return combined[name];
    };
    for (const auto &entry : pcb["net_declarations"].toArray()) {
        const auto n=entry.toObject();
        auto &target=netByName(text(n,"name"));
        auto members=target["members"].toArray(), declarations=target["declarations"].toArray();
        auto declaration=n;
        extend(members,declaration.take("members"));declarations.append(declaration);
        target["members"]=members;target["declarations"]=declarations;
    }
    QHash<QString,Array> testMembers;
    for (const auto &entry : contacts) {
        const auto item=entry.toObject();
        const auto net=text(item,"net");
        if (net.isEmpty() || net=="N/C") continue;
        auto member=Object{{"kind","ipc_"+text(item,"kind")},{"contact_id",item["id"]},{"source_id",item["source_id"]},
            {"component_reference",item["component_reference"]},{"terminal",item["terminal"]},{"position_mm",item["position_mm"]},
            {"binding_status",item["binding_status"]},{"geometry",item["design_geometry"]},
            {"test_geometry_id",item["id"]},{"test_layer_id",text(item,"source_id")+":contact_layer"}};
        if (item.contains("geometry_id")) {member["geometry_id"]=item["geometry_id"];member["layer_id"]=item["layer_id"];}
        else if (item["cam_drill_association"].isObject()) {
            auto drill=item["cam_drill_association"].toObject();
            member["geometry_id"]=drill["geometry_id"];member["layer_id"]=drill["layer_id"];
        }
        testMembers[net].append(member);
    }
    for (auto it=testMembers.cbegin();it!=testMembers.cend();++it) {
        auto &target=netByName(it.key());
        auto members=target["members"].toArray(), declarations=target["declarations"].toArray();
        extend(members,it.value());
        QSet<QString> sources;
        for (const auto &member : it.value()) sources.insert(text(member.toObject(),"source_id"));
        auto ordered=sources.values();ordered.sort();
        for (const auto &source : ordered) declarations.append(Object{{"source_id",source},{"method","IPC-D-356 test contacts"}});
        target["members"]=members;target["declarations"]=declarations;
    }
    Array nets;
    for (auto it=combined.begin();it!=combined.end();++it) {
        auto record=it.value();
        QSet<QString> methods,components;
        Object counts;
        for (const auto &declaration : record["declarations"].toArray()) methods.insert(text(declaration.toObject(),"method"));
        for (const auto &member : record["members"].toArray()) {
            auto m=member.toObject();
            const auto kind=text(m,"kind"),ref=text(m,"component_reference");
            counts[kind]=counts.value(kind).toInt()+1;
            if (!ref.isEmpty() && ref!="VIA") components.insert(ref);
        }
        auto labels=methods.values();labels.sort();record["method"]=labels.join(" + ");
        record["component_count"]=components.size();record["member_counts"]=counts;
        nets.append(record);
    }
    pcb["nets"]=nets;
    auto board=pcb["board"].toObject();
    auto thickness=board["physical_claims"].toArray();
    for (const auto &item : thickness) {
        const auto nom=item.toObject();
        if (text(nom,"origin")!="nominal_design" || !nom["thickness_mm"].isDouble()) continue;
        for (const auto &other : thickness) {
            auto cam=other.toObject();
            if (text(cam,"origin")!="cam_declared" || !cam["thickness_mm"].isDouble() ||
                std::abs(number(nom,"thickness_mm")-number(cam,"thickness_mm"))<=.001) continue;
            diagnostics.append(Object{{"source_id",cam["source_id"]},{"ordinal",0},{"generated_from","physical_comparison"},
                 {"message",QString("CAM declares %1 mm overall thickness. The native design declares %2 mm nominal thickness.")
                    .arg(number(cam,"thickness_mm")).arg(number(nom,"thickness_mm"))}});
        }
    }
    if (board["declared_size_mm"].isObject()) {
        auto size=board["declared_size_mm"].toObject();
        const auto design=board["design_geometry_size_mm"].toArray();
        if (design.size()==2 && (std::abs(size["X"].toDouble()-design.at(0).toDouble())>.1 ||
                                 std::abs(size["Y"].toDouble()-design.at(1).toDouble())>.1))
            diagnostics.append(Object{{"source_id",board["job_source_id"]},{"ordinal",0},{"generated_from","physical_comparison"},
                {"message","CAM-declared dimensions differ from the native design profile. Both values are retained."}});
    }
    pcb["diagnostics"]=diagnostics;
    auto summary=pcb["summary"].toObject();
    summary["diagnostics"]=diagnostics.size();summary["state"]=diagnostics.isEmpty() ? "interpreted" : "partial";
    summary["source_files"]=pcb["documents"].toArray().size();
    summary["design_vias"]=pcb["design_vias"].toArray().size();
    summary["stackup_layers"]=pcb["stackup"].toArray().size();
    summary["ipc_contacts"]=contacts.size();
    summary["ipc_matched"]=pcb["contact_associations"].toArray().size();
    pcb["summary"]=summary;
}
