// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QColor>
#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QMap>
#include <QRegularExpression>
#include <QSet>
#include <QStringList>
#include <cmath>
#include <numeric>
#include <stdexcept>
#include <utility>
#include <vector>

namespace perf {
using Object=QJsonObject;
using Array=QJsonArray;
using Vec=std::array<double,3>;
using namespace Qt::StringLiterals;

[[noreturn]] inline void fail(const QString &message) {
    throw std::runtime_error(message.toStdString());
}
inline QString text(const Object &row,const QString &key) {return row.value(key).toString();}
inline double number(const Object &row,const QString &key,double low,double high) {
    const auto value=row.value(key);
    const double n=value.toDouble();
    if (!value.isDouble() || !std::isfinite(n) || n<low || n>high)
        fail(u"Invalid "_s+key+u" (expected %1 to %2)."_s.arg(low).arg(high));
    return n;
}
inline int integer(const Object &row,const QString &key,int low,int high) {
    const double n=number(row,key,low,high);
    if (std::floor(n)!=n) fail(u"Expected an integral "_s+key);
    return int(n);
}
inline QString identity(const Object &row,const QString &key) {
    const QString id=text(row,key);
    static const QRegularExpression good(u"^[A-Za-z0-9][A-Za-z0-9_.-]{0,95}$"_s);
    if (!good.match(id).hasMatch()) fail(u"Invalid "_s+key);
    return id;
}
inline Array array(const Object &row,const QString &key) {
    const auto value=row.value(key);
    if (!value.isArray()) fail(u"Expected list "_s+key);
    return value.toArray();
}
inline Vec vector(const QJsonValue &value) {
    const auto a=value.toArray();
    if (a.size()!=3) fail(u"Expected X, Y, Z in millimetres."_s);
    Vec result;
    for(int i=0;i<3;++i) {
        result[i]=a[i].toDouble();
        if (!a[i].isDouble()||!std::isfinite(result[i])||std::abs(result[i])>10000)
            fail(u"Invalid coordinate."_s);
    }
    return result;
}
struct Board {
    QString id, pattern, substrate;
    QColor color;
    int rows, columns;
    double pitch, thickness, hole, pad, copper, z;
    QSet<int> mount, insulated_rows;
    explicit Board(const Object &row):
        id(identity(row,u"id"_s)),pattern(text(row,u"pattern"_s)),
        substrate(text(row,u"substrate"_s)),rows(integer(row,u"rows"_s,4,80)),
        columns(integer(row,u"columns"_s,4,100)),pitch(number(row,u"pitch_mm"_s,1.27,10)),
        thickness(number(row,u"thickness_mm"_s,.35,5)),hole(number(row,u"hole_mm"_s,.35,pitch-.35)),
        pad(number(row,u"pad_mm"_s,hole+.18,pitch-.1)),copper(number(row,u"copper_mm"_s,.012,.14)),
        z(number(row,u"z_mm"_s,0,500)) {
        if (pattern!=u"isolated" && pattern!=u"strip" && pattern!=u"mixed")
            fail(u"Choose Isolated pads, Stripboard or Mixed."_s);
        if (substrate.trimmed().isEmpty() || substrate.size()>80 ||
            std::any_of(substrate.begin(),substrate.end(),[](QChar ch){return !ch.isPrint();}))
            fail(u"Enter a substrate material name (up to 80 characters)."_s);
        const auto tint=text(row,u"color"_s);
        if (!tint.isEmpty() && !QRegularExpression(u"^#[0-9A-Fa-f]{6}$"_s).match(tint).hasMatch())
            fail(u"Use a board color in #RRGGBB format."_s);
        color=tint.isEmpty()?(substrate==u"FR2"?QColor(121,85,49):QColor(57,106,69)):QColor(tint);
        // Keep the four mechanical apertures independent of the electrical grid.
        mount={0,columns-1,(rows-1)*columns,rows*columns-1};
        if (pattern==u"mixed" && row.contains(u"isolated_rows"_s)) {
            for (const auto &raw:array(row,u"isolated_rows"_s))
                insulated_rows.insert(integer(Object{{u"row"_s,raw}},u"row"_s,1,rows)-1);
        }
    }
    int cell(int r,int c) const {return r*columns+c;}
    bool strip(int r) const {return pattern==u"strip" || (pattern==u"mixed" && !insulated_rows.contains(r));}
    Vec center(int index,double height=0) const {
        return {(index%columns)*pitch,(index/columns)*pitch,z+height};
    }
};
struct Hole {
    int board, index, node;
};
struct Groups {
    std::vector<int> parent,rank;
    explicit Groups(int count):parent(count),rank(count) {std::iota(parent.begin(),parent.end(),0);}
    int find(int index) {
        while (parent[index]!=index) {parent[index]=parent[parent[index]];index=parent[index];}
        return index;
    }
    void join(int a,int b) {
        a=find(a);b=find(b);
        if(a==b) return;
        if(rank[a]<rank[b]) std::swap(a,b);
        parent[b]=a;
        if(rank[a]==rank[b]) ++rank[a];
    }
};
struct Model {
    Object data;
    QList<Board> boards;
    QHash<QString,int> board_by_id;
    std::vector<int> offset;
    int total=0;
    explicit Model(Object object):data(std::move(object)) {
        if (text(data,u"schema"_s)!=u"gxtxt.perfboard.v1" || data.value(u"version"_s).toInt()!=1 ||
            text(data,u"units"_s)!=u"mm") fail(u"Unsupported Perfboard Dataset version or units."_s);
        identity(data,u"id"_s);
        if (text(data,u"title"_s).trimmed().isEmpty()) fail(u"Enter a board assembly title."_s);
        const auto entries=array(data,u"boards"_s);
        if(entries.isEmpty()||entries.size()>12) fail(u"Use between one and twelve boards."_s);
        for(const auto &value:entries) {
            Board board(value.toObject());
            if(board_by_id.contains(board.id)) fail(u"Duplicate board identifier."_s);
            if(!boards.isEmpty() && board.z-board.thickness<=boards.back().z)
                fail(u"Boards must be ordered bottom to top without overlap."_s);
            board_by_id.insert(board.id,boards.size());offset.push_back(total);
            total+=board.rows*board.columns;boards.push_back(std::move(board));
        }
        validate();
    }
    Hole hole(const QString &key,bool mechanical=false) const {
        const auto fields=key.split(u':');
        if(fields.size()!=3||!board_by_id.contains(fields[0])) fail(u"Use board:row:column for each hole."_s);
        const int b=board_by_id.value(fields[0]);
        bool rOk=false,cOk=false;
        const int r=fields[1].toInt(&rOk)-1,c=fields[2].toInt(&cOk)-1;
        const auto &board=boards[b];
        if(!rOk||!cOk||r<0||c<0||r>=board.rows||c>=board.columns)
            fail(u"Hole outside board: "_s+key);
        const int index=board.cell(r,c);
        if(!mechanical && board.mount.contains(index)) fail(u"Mounting hole has no electrical pad: "_s+key);
        return {b,index,offset[b]+index};
    }
    QString key(int b,int index) const {
        const auto &board=boards[b];
        return u"%1:%2:%3"_s.arg(board.id).arg(index/board.columns+1).arg(index%board.columns+1);
    }
    QString canonical(const Hole &h) const {return key(h.board,h.index);}
    QList<Hole> terminals(const Object &component) const {
        QList<Hole> places;
        for(const auto &raw:array(component,u"terminals"_s)) places.append(hole(text(raw.toObject(),u"hole"_s)));
        return places;
    }
    void validate() const {
        QSet<QString> partIds, edgeIds, terminalHoles;
        for(const auto &raw:array(data,u"parts"_s)) {
            const auto part=raw.toObject();
            const auto id=identity(part,u"id"_s);
            if(partIds.contains(id)) fail(u"Duplicate component reference: "_s+id);
            partIds.insert(id);
            if(part.contains(u"side"_s)&&text(part,u"side"_s)!=u"top"&&text(part,u"side"_s)!=u"bottom")
                fail(u"Choose top or bottom component mounting."_s);
            const auto rows=array(part,u"terminals"_s);
            if(rows.isEmpty()||rows.size()>64) fail(u"Map each component terminal to a hole (maximum 64)."_s);
            QSet<QString> pins;
            int board=-1;
            for(const auto &rawPin:rows) {
                const auto pin=rawPin.toObject();
                const auto name=identity(pin,u"pin"_s);
                const auto h=hole(text(pin,u"hole"_s));
                if(pins.contains(name)||terminalHoles.contains(canonical(h)))
                    fail(u"Each component terminal needs an unoccupied hole."_s);
                if(board!=-1 && board!=h.board) fail(u"Mount a component on one board."_s);
                board=h.board;pins.insert(name);terminalHoles.insert(canonical(h));
                if(pin.contains(u"position_mm"_s)) vector(pin.value(u"position_mm"_s));
            }
            if(part.contains(u"body_mm"_s)) for(double size:vector(part.value(u"body_mm"_s)))
                if(size<=0||size>100) fail(u"Component dimensions must be positive and no larger than 100 mm."_s);
            if(part.contains(u"lead_mm"_s)) number(part,u"lead_mm"_s,.12,2.4);
            if(part.contains(u"library"_s)) {
                const auto library=part.value(u"library"_s).toObject();
                identity(library,u"library_id"_s);identity(library,u"entry_id"_s);
                if(text(library,u"revision"_s).isEmpty()||text(library,u"content_sha256"_s).size()!=64)
                    fail(u"Component definitions must use a pinned Library revision."_s);
            }
        }
        for(const auto &raw:array(data,u"links"_s)) {
            const auto edge=raw.toObject();
            const auto id=identity(edge,u"id"_s);
            if(edgeIds.contains(id)) fail(u"Duplicate connection identifier."_s);
            edgeIds.insert(id);
            const auto a=hole(text(edge,u"a"_s)), b=hole(text(edge,u"b"_s));
            if(a.node==b.node) fail(u"Choose two distinct connection holes."_s);
            const QString kind=text(edge,u"kind"_s);
            if(kind==u"solder") {
                const auto &board=boards[a.board];
                if(a.board!=b.board||std::abs(a.index/board.columns-b.index/board.columns)+
                   std::abs(a.index%board.columns-b.index%board.columns)!=1)
                    fail(u"Solder bridges require adjacent pads on one board."_s);
            } else if(kind==u"bare" || kind==u"insulated" || kind==u"cable") {
                number(edge,u"area_mm2"_s,.015,8.);
                if(kind==u"bare"&&a.board!=b.board) fail(u"Use insulated wiring or a Cable Dataset between boards."_s);
                if(kind!=u"bare") {
                    number(edge,u"jacket_mm"_s,0.015,6.);
                    if(!QColor(text(edge,u"color"_s)).isValid()) fail(u"Enter a valid insulation color, such as #B23835."_s);
                }
                if(kind==u"cable" && (text(edge,u"dataset_id"_s).isEmpty()||text(edge,u"sha256"_s).size()!=64))
                    fail(u"Cable routes must pin an existing Cable Dataset revision."_s);
            } else fail(u"Unknown connection technique."_s);
            if(edge.contains(u"path_mm"_s)) {
                const auto path=array(edge,u"path_mm"_s);
                if(path.size()>96 || (kind==u"solder"&&!path.empty())) fail(u"Unsupported waypoints for this connection."_s);
                for(const auto &point:path) vector(point);
            }
        }
        for(const auto &raw:array(data,u"cuts"_s)) {
            const auto h=hole(raw.toString());const auto &b=boards[h.board];
            if(h.index%b.columns==b.columns-1||!b.strip(h.index/b.columns)||b.mount.contains(h.index+1))
                fail(u"A strip cut must sit between two linked neighbouring pads."_s);
        }
        for(const auto &raw:array(data,u"assignments"_s)) {
            const auto row=raw.toObject();
            hole(text(row,u"hole"_s));identity(row,u"net"_s);
        }
        const auto supports=text(data,u"standoffs"_s);
        if(supports!=u"none"&&supports!=u"brass"&&supports!=u"nylon")
            fail(u"Choose brass, nylon or no standoffs."_s);
        if(supports!=u"none" && boards.size()>1) {
            const auto &low=boards.front();
            if(low.pitch<2.4) fail(u"The board pitch leaves insufficient edge clearance for standard M2 mounting holes."_s);
            for(int i=1;i<boards.size();++i) {
                const auto &high=boards[i];const auto &previous=boards[i-1];
                if(low.rows!=high.rows||low.columns!=high.columns||std::abs(low.pitch-high.pitch)>1e-6)
                    fail(u"Four-corner standoffs require aligned board mounting holes."_s);
                const auto separation=high.z-high.thickness-previous.z;
                if(separation<4||separation>125) fail(u"M2 standoffs support 4 to 125 mm clear spacing."_s);
            }
        }
    }
    Object connectivity() const {
        Groups groups(total);
        QSet<QString> cuts;
        for(const auto &raw:array(data,u"cuts"_s)) cuts.insert(canonical(hole(raw.toString())));
        // A strip contributes only actual adjacent conductive spans. A cut
        // removes one span. Mechanical apertures never conduct across a strip.
        for(int i=0;i<boards.size();++i) {
            const auto &b=boards[i];
            for(int r=0;r<b.rows;++r) if(b.strip(r))
                for(int c=0;c+1<b.columns;++c) {
                    const auto h=b.cell(r,c);
                    if(!b.mount.contains(h)&&!b.mount.contains(h+1)&&!cuts.contains(key(i,h)))
                        groups.join(offset[i]+h,offset[i]+h+1);
                }
        }
        QSet<int> used;
        for(const auto &raw:array(data,u"links"_s)) {
            const auto edge=raw.toObject();
            const auto a=hole(text(edge,u"a"_s)), b=hole(text(edge,u"b"_s));
            groups.join(a.node,b.node);used.insert(a.node);used.insert(b.node);
        }
        QMap<int,Array> terminals, contacts;
        for(const auto &raw:array(data,u"parts"_s)) {
            const auto part=raw.toObject();
            for(const auto &rawPin:array(part,u"terminals"_s)) {
                const auto pin=rawPin.toObject();const auto h=hole(text(pin,u"hole"_s));
                terminals[groups.find(h.node)].append(Object{{u"component"_s,text(part,u"id"_s)},{u"pin"_s,text(pin,u"pin"_s)},{u"hole"_s,canonical(h)}});
                used.insert(h.node);
            }
        }
        QMap<int,QSet<QString>> labels;
        QMap<QString,QSet<int>> targetGroups;
        for(const auto &raw:array(data,u"assignments"_s)) {
            const auto row=raw.toObject();const auto h=hole(text(row,u"hole"_s));const auto root=groups.find(h.node);
            const auto net=text(row,u"net"_s);
            labels[root].insert(net);targetGroups[net].insert(root);used.insert(h.node);
        }
        QSet<int> active;
        for(int node:used) active.insert(groups.find(node));
        for(int board=0;board<boards.size();++board) {
            const auto &b=boards[board];
            for(int index=0;index<b.rows*b.columns;++index) {
                const auto root=groups.find(offset[board]+index);
                if(!b.mount.contains(index)&&active.contains(root)) contacts[root].append(key(board,index));
            }
        }
        Array nets,issues;
        for(auto it=targetGroups.cbegin();it!=targetGroups.cend();++it) if(it.value().size()>1)
            issues.append(Object{{u"kind"_s,u"open"_s},{u"message"_s,u"Expected net %1 spans %2 disconnected groups."_s.arg(it.key()).arg(it.value().size())}});
        for(auto it=contacts.cbegin();it!=contacts.cend();++it) {
            const auto group=it.key();
            auto names=labels[group].values();names.sort();
            if(names.size()>1) issues.append(Object{{u"kind"_s,u"short"_s},{u"message"_s,u"Different intended nets share copper: "_s+names.join(u", "_s)}});
            if(terminals[group].size()==1)
                issues.append(Object{{u"kind"_s,u"unconnected"_s},{u"message"_s,u"Single-terminal group at "_s+text(terminals[group].at(0).toObject(),u"hole"_s)}});
            nets.append(Object{{u"id"_s,u"N%1"_s.arg(nets.size()+1)},
                {u"name"_s,names.isEmpty()?u"N%1"_s.arg(nets.size()+1):names.join(u"+"_s)},
                {u"holes"_s,it.value()},{u"terminals"_s,terminals[group]}});
        }
        return {{u"nets"_s,nets},{u"issues"_s,issues}};
    }
};
inline Object board(const QString &id,const QString &pattern,int rows,int columns,double z) {
    return {{u"id"_s,id},{u"pattern"_s,pattern},{u"rows"_s,rows},{u"columns"_s,columns},
        {u"pitch_mm"_s,2.54},{u"thickness_mm"_s,1.6},{u"hole_mm"_s,1.0},{u"pad_mm"_s,1.95},
        {u"copper_mm"_s,.035},{u"substrate"_s,u"FR4"_s},{u"z_mm"_s,z},{u"isolated_rows"_s,Array{1,3,5,7,9,11}}};
}
inline Object materials() {
    return {
        {u"FR4"_s,Object{{u"kind"_s,u"dielectric"_s},{u"reference"_s,u"Isola 370HR (representative FR-4)"_s},
            {u"thermal_conductivity_w_m_k"_s,.4},{u"applicability"_s,u"reference_only"_s},
            {u"source"_s,u"https://www.isola-group.com/wp-content/uploads/data-sheets/370hr.pdf"_s}}},
        {u"FR2"_s,Object{{u"kind"_s,u"paper phenolic dielectric"_s},{u"applicability"_s,u"grade_unknown"_s}}},
        {u"copper"_s,Object{{u"kind"_s,u"conductor"_s},{u"reference"_s,u"Cu-ETP nominal"_s},
            {u"reference_temperature_c"_s,20},{u"electrical_conductivity_s_m"_s,58000000.},
            {u"thermal_conductivity_w_m_k"_s,385.},{u"source"_s,u"https://www.kemper-group.com/en-en/rolled-products/alloys/cu-etp/"_s}}},
        {u"SAC305"_s,Object{{u"kind"_s,u"solder alloy"_s},{u"composition"_s,u"Sn96.5Ag3Cu0.5"_s},
            {u"solidus_c"_s,217.},{u"liquidus_c"_s,220.},{u"thermal_conductivity_w_m_k"_s,58.},
            {u"electrical_resistivity_ohm_m"_s,1.32e-7},{u"applicability"_s,u"bulk_reference"_s},
            {u"source"_s,u"https://www.aimsolder.com/wp-content/uploads/legacy-files/rel22_lead_free_solder_alloy_tds.pdf"_s}}},
        {u"brass"_s,Object{{u"kind"_s,u"conductive mechanical hardware"_s},{u"applicability"_s,u"alloy_unknown"_s}}},
        {u"nylon"_s,Object{{u"kind"_s,u"insulating mechanical hardware"_s},{u"applicability"_s,u"grade_unknown"_s}}},
        {u"PVC"_s,Object{{u"kind"_s,u"insulation"_s}}},{u"PTFE"_s,Object{{u"kind"_s,u"insulation"_s}}},
        {u"silicone"_s,Object{{u"kind"_s,u"insulation"_s}}},{u"lead offcut"_s,Object{{u"kind"_s,u"conductor of unknown composition"_s}}}
    };
}
inline Object empty(const QString &id,const QString &title) {
    return {{u"schema"_s,u"gxtxt.perfboard.v1"_s},{u"version"_s,1},{u"units"_s,u"mm"_s},
        {u"id"_s,id},{u"title"_s,title},{u"materials"_s,materials()},{u"boards"_s,Array{board(u"B1"_s,u"isolated"_s,11,16,0.)}},
        {u"parts"_s,Array{}},{u"links"_s,Array{}},{u"cuts"_s,Array{}},{u"assignments"_s,Array{}},{u"standoffs"_s,u"none"_s}};
}
inline Object boardDefinition(Object object) {
    if(text(object,u"schema"_s)!=u"gxtxt.perfboard.board.v1" ||
       object.value(u"version"_s).toDouble()!=1 || text(object,u"units"_s)!=u"mm")
        fail(u"Unsupported standalone Perfboard Dataset version or units."_s);
    const auto id=identity(object,u"id"_s);
    const auto title=text(object,u"title"_s);
    if(title.trimmed().isEmpty() || title.size()>200)
        fail(u"Enter the bare board title (up to 200 characters)."_s);
    for(auto at=object.constBegin();at!=object.constEnd();++at)
        if(!QSet<QString>{u"schema"_s,u"version"_s,u"units"_s,u"id"_s,u"title"_s,
                        u"board"_s,u"source"_s,u"material_properties"_s}.contains(at.key()))
            fail(u"Unsupported standalone board field: "_s+at.key());
    if(!object.value(u"board"_s).isObject()) fail(u"Choose the single board geometry."_s);
    for(const auto &key:{u"source"_s,u"material_properties"_s})
        if(object.contains(key) && !object.value(key).isObject())
            fail(u"Board provenance and material properties must be records."_s);
    auto row=object.value(u"board"_s).toObject();
    for(auto at=row.constBegin();at!=row.constEnd();++at)
        if(!QSet<QString>{u"id"_s,u"pattern"_s,u"substrate"_s,u"rows"_s,u"columns"_s,u"pitch_mm"_s,
                         u"thickness_mm"_s,u"hole_mm"_s,u"pad_mm"_s,u"copper_mm"_s,u"z_mm"_s,
                         u"isolated_rows"_s,u"color"_s}.contains(at.key()))
            fail(u"Unsupported board geometry field: "_s+at.key());
    row.insert(u"id"_s,u"B1"_s);
    row.insert(u"z_mm"_s,0.);
    if(!row.contains(u"isolated_rows"_s)) row.insert(u"isolated_rows"_s,Array{});
    const Board checked(row);
    row.insert(u"color"_s,checked.color.name());
    object.insert(u"board"_s,row);
    return object;
}
inline Object boardModel(const Object &object) {
    const auto def=boardDefinition(object);
    auto result=empty(identity(def,u"id"_s),text(def,u"title"_s));
    const auto row=def.value(u"board"_s).toObject();
    result.insert(u"boards"_s,Array{row});
    if(def.contains(u"material_properties"_s)) {
        auto props=result.value(u"materials"_s).toObject();
        props.insert(text(row,u"substrate"_s),def.value(u"material_properties"_s));
        result.insert(u"materials"_s,props);
    }
    return result;
}
inline Object demo(const QString &id) {
    auto o=empty(id,u"Two-board LED circuit"_s);
    auto upper=board(u"B2"_s,u"mixed"_s,11,16,41.6);
    upper.insert(u"isolated_rows"_s,Array{1,3,4,5,7,9,11});
    o.insert(u"boards"_s,Array{board(u"B1"_s,u"isolated"_s,11,16,0.),upper});
    o.insert(u"standoffs"_s,u"brass"_s);
    auto part=[](QString id,QString value,QString form,Array size,QString a,QString b) {
        return Object{{u"id"_s,id},{u"value"_s,value},{u"form"_s,form},{u"body_mm"_s,size},
            {u"terminals"_s,Array{Object{{u"pin"_s,u"1"_s},{u"hole"_s,a}},Object{{u"pin"_s,u"2"_s},{u"hole"_s,b}}}}};
    };
    o.insert(u"parts"_s,Array{
        part(u"J1"_s,u"5 V supply connector"_s,u"header"_s,{5.08,2.54,8.},u"B1:4:3"_s,u"B1:5:3"_s),
        part(u"R1"_s,u"330 Ω"_s,u"axial"_s,{6.3,2.5,2.5},u"B1:4:7"_s,u"B1:4:11"_s),
        part(u"D1"_s,u"Red LED"_s,u"led"_s,{5.,5.,8.5},u"B2:4:11"_s,u"B2:5:11"_s)});
    auto edge=[](QString id,QString kind,QString a,QString b,QString color,Array path={}) {
        return Object{{u"id"_s,id},{u"kind"_s,kind},{u"a"_s,a},{u"b"_s,b},{u"area_mm2"_s,.205},
            {u"jacket_mm"_s,.36},{u"color"_s,color},{u"path_mm"_s,path},{u"material"_s,kind==u"solder"?u"SAC305"_s:u"copper"_s}};
    };
    o.insert(u"links"_s,Array{
        edge(u"W1"_s,u"bare"_s,u"B1:4:3"_s,u"B1:4:7"_s,u"#b96f3c"_s),
        edge(u"W2"_s,u"insulated"_s,u"B1:4:11"_s,u"B2:4:10"_s,u"#dc5042"_s,{Array{28,8,-4},Array{43,8,-4},Array{43,8,36},Array{24,8,36}}),
        edge(u"W3"_s,u"insulated"_s,u"B1:5:3"_s,u"B2:5:11"_s,u"#456ebd"_s,{Array{5,10,-4},Array{-5,10,-4},Array{-5,10,37},Array{26,10,37}}),
        edge(u"SB1"_s,u"solder"_s,u"B2:4:10"_s,u"B2:4:11"_s,u"#b4bac2"_s)});
    return o;
}
}
