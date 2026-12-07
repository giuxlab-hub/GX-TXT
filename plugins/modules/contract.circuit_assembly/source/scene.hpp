// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "../../contract.mechanical_component/source/model.hpp"
#include <QDir>
#include <QFileInfo>
#include <QStringList>
#include <QTextStream>
#include <array>
#include <functional>

namespace {
constexpr QRgb solderMaskGreen = qRgb(34, 88, 73);
constexpr QRgb laminateColor = qRgb(69, 78, 64);
using Point = std::array<double,3>;
using Matrix = std::array<double,16>;
Matrix matrix(const Value &value) {
    if(value.isUndefined() || value.isNull()) return {1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1};
    validateTransform(value);
    Matrix result{};
    for(int i=0;i<16;++i) result[i]=value.toArray()[i].toDouble();
    return result;
}
Matrix compose(const Matrix &left,const Matrix &right) {
    Matrix result{};
    for(int i=0;i<4;++i) for(int j=0;j<4;++j) for(int k=0;k<4;++k) result[4*i+j]+=left[4*k+j]*right[4*i+k];
    return result;
}
Point apply(const Matrix &m,Point p) {
    return {m[0]*p[0]+m[4]*p[1]+m[8]*p[2]+m[12],m[1]*p[0]+m[5]*p[1]+m[9]*p[2]+m[13],
            m[2]*p[0]+m[6]*p[1]+m[10]*p[2]+m[14]};
}
bool numbers(const Array &row,int n) {
    if(row.size()<n) return false;
    for(int i=0;i<n;++i) if(!row[i].isDouble()||!std::isfinite(row[i].toDouble())) return false;
    return true;
}
#include "package_scene.hpp"
struct Mesh {
    QVector<Point> points;
    QVector<QVector<qsizetype>> lines,polygons;
    QVector<int> lineIds,polygonIds;
    QVector<QRgb> lineColors,polygonColors;
    QVector<bool> lineMask,polygonMask;
    void cell(const QVector<Point> &vertices,const Matrix &transform,int logical,bool solid,QRgb color=qRgb(204,179,128),bool coated=false) {
        if(vertices.size()<(solid?3:2)) return;
        QVector<qsizetype> indices;
        for(auto p:vertices) {indices.append(points.size());points.append(apply(transform,p));}
        (solid?polygons:lines).append(indices);(solid?polygonIds:lineIds).append(logical);
        (solid?polygonColors:lineColors).append(color);
        (solid?polygonMask:lineMask).append(coated);
    }
    void box(Point low,Point high,const Matrix &t,int logical,QRgb color=qRgb(223,180,90)) {
        double x=low[0],y=low[1],z=low[2],X=high[0],Y=high[1],Z=high[2];
        QVector<Point> p{{x,y,z},{X,y,z},{X,Y,z},{x,Y,z},{x,y,Z},{X,y,Z},{X,Y,Z},{x,Y,Z}};
        if(X<=x||Y<=y) return;
        if(Z==z) {cell({p[0],p[1],p[2],p[3]},t,logical,true,color);return;}
        for(auto face : {QVector<int>{3,2,1,0},{4,5,6,7},{0,1,5,4},{1,2,6,5},{2,3,7,6},{3,0,4,7}}) {
            cell({p[face[0]],p[face[1]],p[face[2]],p[face[3]]},t,logical,true,color);
        }
    }
    QByteArray vtp() const {
        QByteArray bytes; QTextStream out(&bytes);
        out << "<?xml version=\"1.0\"?><VTKFile type=\"PolyData\" version=\"0.1\" byte_order=\"LittleEndian\"><PolyData><Piece NumberOfPoints=\""
            << points.size() << "\" NumberOfVerts=\"0\" NumberOfLines=\"" << lines.size()
            << "\" NumberOfStrips=\"0\" NumberOfPolys=\"" << polygons.size() << "\"><Points><DataArray type=\"Float64\" NumberOfComponents=\"3\" format=\"ascii\">";
        out.setRealNumberPrecision(16);
        for(auto p:points) out << p[0] << " " << p[1] << " " << p[2] << " ";
        out << "</DataArray></Points>";
        auto cells=[&](const char *name,const QVector<QVector<qsizetype>> &rows) {
            out << "<" << name << "><DataArray type=\"Int64\" Name=\"connectivity\" format=\"ascii\">";
            for(const auto &row:rows) for(auto p:row) out << p << " ";
            out << "</DataArray><DataArray type=\"Int64\" Name=\"offsets\" format=\"ascii\">";
            qsizetype offset=0;
            for(const auto &row:rows) {offset+=row.size();out << offset << " ";}
            out << "</DataArray></" << name << ">";
        };
        cells("Lines",lines);cells("Polys",polygons);
        out << "<CellData><DataArray type=\"Int32\" Name=\"logical_cell_id\" format=\"ascii\">";
        for(int id:lineIds) out << id << " ";
        for(int id:polygonIds) out << id << " ";
        out << "</DataArray><DataArray type=\"Float32\" Name=\"assembly_rgb\" NumberOfComponents=\"3\" format=\"ascii\">";
        out.setRealNumberPrecision(5);
        for (const auto &colors:{lineColors,polygonColors}) for (auto rgb:colors)
            out << qRed(rgb)/255. << " " << qGreen(rgb)/255. << " " << qBlue(rgb)/255. << " ";
        out << "</DataArray><DataArray type=\"UInt8\" Name=\"assembly_mask\" format=\"ascii\">";
        for (const auto *masks : {&lineMask, &polygonMask}) {
            for (bool coated : *masks) out << (coated ? 1 : 0) << " ";
        }
        out << "</DataArray></CellData></Piece></PolyData></VTKFile>";
        out.flush();
        return bytes;
    }
};

bool boardArtwork(Mesh &mesh,const Object &pcb,const Matrix &t,int cell,double thickness) {
    const auto bounds=pcb.value(u"board"_s).toObject().value(u"bounds_mm"_s).toArray();
    if (!numbers(bounds,4)) return false;
    const double x0=bounds[0].toDouble(), y0=bounds[1].toDouble();
    const double dx=bounds[2].toDouble()-x0,dy=bounds[3].toDouble()-y0;
    if (dx<=0 || dy<=0) return false;
    const double scale=720/std::max(dx,dy);
    const int width=std::max(32,int(std::ceil(dx*scale))+4), height=std::max(32,int(std::ceil(dy*scale))+4);
    const double cx=x0+dx/2,cy=y0+dy/2;
    const auto outline=outlineMask(pcb,scale);
    QHash<QString,QPainterPath> apertures;
    for (const auto &side:{u"top"_s,u"bottom"_s}) {
        Object copperLayers, silkLayers, openingLayers, coatingLayers, colors;
        const auto bottom=side==u"bottom";
        for (auto entry:pcb.value(u"layers"_s).toArray()) {
            const auto layer=entry.toObject(), function=layer.value(u"function"_s).toObject();
            if (s(layer,u"representation"_s)!=u"manufacturing" || s(function,u"side"_s)!=side) continue;
            const auto role=s(function,u"role"_s), id=s(layer,u"id"_s);
            if (role==u"copper") {copperLayers.insert(id,1);colors.insert(id,u"#b58649"_s);}
            if (role==u"silkscreen") {silkLayers.insert(id,1);colors.insert(id,u"#edf1d8"_s);}
            if (role==u"solder_mask") {
                // Dark features normally describe openings in mask CAM files.
                // X2 positive FilePolarity explicitly describes deposited mask.
                bool deposited=false;
                const auto sourceIds=layer.value(u"source_ids"_s).toArray();
                for (auto document:pcb.value(u"documents"_s).toArray()) {
                    const auto source=document.toObject();
                    if (!sourceIds.contains(source.value(u"id"_s))) continue;
                    const auto polarity=source.value(u"attributes"_s).toObject().value(u".FilePolarity"_s).toArray();
                    if (!polarity.isEmpty()&&polarity.first().toString().compare(u"Positive"_s,Qt::CaseInsensitive)==0)
                        deposited=true;
                }
                (deposited?coatingLayers:openingLayers).insert(id,1);
                colors.insert(id,u"#ffffff"_s);
            }
        }
        if (copperLayers.isEmpty() && silkLayers.isEmpty() && outline.isEmpty()) continue;
        // Keep the silk, exposed copper and coated regions independent. The
        // same CAM compositor resolves apertures, image polarity and clears.
        auto renderLayers=[&](const Object &visible) {
            if (visible.isEmpty()) return QImage{};
            return renderImage(pcb,Object{{u"width"_s,width},{u"height"_s,height},
                {u"pixels_per_mm"_s,scale},{u"center_mm"_s,Array{cx,cy}},{u"bottom"_s,bottom},
                {u"layers"_s,visible},{u"colors"_s,colors}},apertures);
        };
        const auto copper=renderLayers(copperLayers), silk=renderLayers(silkLayers);
        const auto openings=renderLayers(openingLayers), coating=renderLayers(coatingLayers);
        const double z=bottom?-thickness-.006:.006;
        const auto background=qRgb(24,33,42);
        QImage laminate(width,height,QImage::Format_ARGB32_Premultiplied);
        laminate.fill(Qt::transparent);
        if (!outline.isEmpty()) {
            QPainter paint(&laminate);
            paint.translate(width/2.,height/2.);
            paint.scale(bottom?-scale:scale,-scale);
            paint.translate(-cx,-cy);
            paint.fillPath(outline,QColor(laminateColor));
            paint.setCompositionMode(QPainter::CompositionMode_Clear);
            // Coincident drill records clear the same pixels. They cannot
            // restore laminate where native design and CAM agree on a hole.
            for (auto v:pcb.value(u"drills"_s).toArray()) {
                const auto row=v.toObject();
                const auto center=row.value(u"position_mm"_s).toArray();
                const auto diameter=row.value(u"diameter_mm"_s).toDouble();
                if (numbers(center,2)&&diameter>0) paint.fillPath(disk(point(center),diameter),Qt::black);
            }
        }
        auto colorAt=[&](const QImage &image,int x,int y) {return image.isNull()?background:image.pixel(x,y);};
        auto pixel=[&](int x,int y) -> std::pair<QRgb,bool> {
            const auto metal=colorAt(copper,x,y);
            const auto legend=colorAt(silk,x,y);
            if (outline.isEmpty()) return {legend!=background?legend:metal,false};
            if (!qAlpha(laminate.pixel(x,y))) return {background,false};
            if (legend!=background) return {legend,false};
            if (openings.isNull()&&coating.isNull()) {
                // A nominal surface color is available where CAM provides no mask geometry.
                return metal!=background?std::pair{metal,false}:std::pair{solderMaskGreen,true};
            }
            const auto covered=coating.isNull()?qRed(colorAt(openings,x,y))<140:qRed(colorAt(coating,x,y))>=140;
            return covered?std::pair{solderMaskGreen,true}:std::pair{metal!=background?metal:laminateColor,false};
        };
        for (int y=0;y<height;++y) for (int x=0;x<width;) {
            const auto display=pixel(x,y);
            const int start=x;
            while (++x<width && pixel(x,y)==display) {}
            if (display.first==background) continue;
            const auto a=cx+(start-width/2.)/scale*(bottom?-1:1);
            const auto b=cx+(x-width/2.)/scale*(bottom?-1:1);
            const auto v=cy+(height/2.-y)/scale, w=v-1/scale;
            mesh.cell({{a,w,z},{b,w,z},{b,v,z},{a,v,z}},t,cell,true,display.first,display.second);
        }
    }
    return !outline.isEmpty();
}

bool testLoopPair(Mesh &mesh,const Object &part,const QHash<String,Object> &pads,
                  const Matrix &board,int cell,double z,bool bottom) {
    if (s(part,u"footprint"_s)!=u"TESTPOINT_LOOP_PAIR_THT") return false;
    QHash<String,QPointF> terminals;
    for (auto v:part.value(u"pad_ids"_s).toArray()) {
        const auto row=pads.value(v.toString());
        const auto xy=row.value(u"position_mm"_s).toArray();
        const auto drill=s(row.value(u"terminal_attributes"_s).toObject(),u"drill"_s).toDouble();
        if (numbers(xy,2) && std::abs(drill-1.02)<.06) terminals.insert(s(row,u"terminal"_s),point(xy));
    }
    if (!terminals.contains(u"SIG"_s) || !terminals.contains(u"GND"_s)) return false;
    const auto axis=terminals.value(u"GND"_s)-terminals.value(u"SIG"_s);
    const auto length=std::hypot(axis.x(),axis.y());
    if (std::abs(length-5.08)>.1) return false;
    const auto c=axis.x()/length,sn=axis.y()/length,sign=bottom?-1.:1.;
    // Two separate single-hole test loops. A representative Keystone
    // 5000–5004 outline supplies the visible height and eyelet dimensions.
    for (const auto &name:{u"SIG"_s,u"GND"_s}) {
        const auto p=terminals.value(name);
        const auto t=compose(board,Matrix{c,sn,0,0,-sn*sign,c*sign,0,0,0,0,sign,0,p.x(),p.y(),z,1});
        mesh.box({-.63,-.45,0},{.63,.45,2.1},t,cell,name==u"SIG"?qRgb(179,58,51):qRgb(50,53,60));
        mesh.box({-.38,-.2,2.0},{.38,.2,3.35},t,cell,qRgb(189,197,208));
        auto ring=[](int i,double radius,double depth) {
            double a=2*std::numbers::pi*i/24;
            return Point{radius*std::cos(a),depth,3.30+radius*std::sin(a)};
        };
        for (int i=0;i<24;++i) {
            const auto o0=ring(i,1.27,-.23),o1=ring(i+1,1.27,-.23),i0=ring(i,.635,-.23),i1=ring(i+1,.635,-.23);
            const auto O0=ring(i,1.27,.23),O1=ring(i+1,1.27,.23),I0=ring(i,.635,.23),I1=ring(i+1,.635,.23);
            for (const auto &face:QVector<QVector<Point>>{{o0,o1,i1,i0},{O0,I0,I1,O1},{o0,O0,O1,o1},{i0,i1,I1,I0}})
                mesh.cell(face,t,cell,true,qRgb(189,197,208));
        }
    }
    return true;
}

#include "mechanical_scene.hpp"
#include "routed_mechanics.hpp"
#include "interference.hpp"

Object scene(const Object &request,const String &directory) {
    auto graph=request.value(u"graph"_s).toObject();validate(graph);
    const auto sources=loadSources(request.value(u"resources"_s).toArray());
    const auto objects=index(graph.value(u"objects"_s).toArray()), refs=index(graph.value(u"resources"_s).toArray());
    QHash<String,Object> locations;
    QHash<String,QHash<String,Object>> pcbPads;
    QHash<String,Matrix> transforms;
    QHash<String,Object> approvedDefs;
    QHash<String,QStringList> approvedGeometry;
    QSet<String> attachedGeometry;
    const auto catalog=request.value(u"package_definitions"_s).toObject();
    for(auto raw:graph.value(u"associations"_s).toArray()) {
        auto a=raw.toObject(); auto from=s(a,u"from"_s),to=s(a,u"to"_s);
        if(s(a,u"state"_s)!=u"confirmed")continue;
        if(s(a,u"kind"_s)==u"component_definition") {
            if(approvedDefs.contains(from)) approvedDefs[from]=Object{};
            else approvedDefs[from]=sources.data.value(to);
        }
        if (s(a,u"kind"_s)==u"replaces_geometry" &&
            (catalog.value(s(objects.value(from),u"standard_package"_s)).isObject() ||
             s(objects.value(from),u"kind"_s)==u"cable"||s(objects.value(from),u"kind"_s)==u"panel")) {
            attachedGeometry.insert(to);
        }
        if(s(a,u"kind"_s)==u"uses_geometry" && s(objects.value(from),u"resource"_s)!=to) {
            approvedGeometry[from].append(to);
            attachedGeometry.insert(to);
        }
    }
    for (auto it=sources.data.cbegin();it!=sources.data.cend();++it) {
        for(auto value:it.value().value(u"components"_s).toArray()) {
            auto o=value.toObject();auto id=s(o,u"source_uuid"_s);if(id.isEmpty()) id=s(o,u"id"_s);
            locations.insert(it.key()+":"+id,o);
        }
        for(auto value:it.value().value(u"pads"_s).toArray()) {
            auto p=value.toObject();pcbPads[it.key()].insert(s(p,u"id"_s),p);
        }
    }
    auto footprintFrame=[&](const Object &object) {
        const auto res=s(object,u"resource"_s);
        const auto part=locations.value(res+":"+s(object,u"entity"_s));
        const auto xy=part.value(u"position_mm"_s).toArray();
        if(!numbers(xy,2) || part.value(u"unmounted"_s).toBool()) return matrix({});
        const auto board=sources.data.value(res).value(u"board"_s).toObject();
        const auto depth=board.value(u"nominal_thickness_mm"_s).toDouble(board.value(u"thickness_mm"_s).toDouble());
        const auto rad=part.value(u"rotation_deg"_s).toDouble(part.value(u"source_rotation_deg"_s).toDouble())*std::numbers::pi/180.;
        const auto c=std::cos(rad),q=std::sin(rad);
        const bool bottom=s(part,u"side"_s)==u"bottom";
        const double sign=bottom?-1.:1.;
        return Matrix{c,q,0,0,-q*sign,c*sign,0,0,0,0,sign,0,xy[0].toDouble(),xy[1].toDouble(),
                      bottom?-depth-.01:.01,1};
    };
    auto placement=[&](auto &&self,const String &id)->Matrix {
        if(transforms.contains(id)) return transforms.value(id);
        auto o=objects.value(id);
        auto parent=s(o,u"parent"_s);
        auto t=mechanicalPose(o,objects.value(parent));
        if(!parent.isEmpty()) {
            const auto owner=objects.value(parent);
            if(s(o,u"kind"_s)==u"accessory" && s(owner,u"kind"_s)==u"component")
                t=compose(footprintFrame(owner),t);
            t=compose(self(self,parent),t);
        }
        transforms.insert(id,t); return t;
    };
    Array layers, notes=sources.issues,uncheckedGeometry;
    Object pick,items,anchors,routeReports,mechanicalItems;
    Mesh boards, parts, wires, artwork,cables,panels,hardware,apertures,standardSolids;
    QList<clearance::Wire> cableBodies;
    QHash<String,QList<QPolygonF>> panelHoles;
    QHash<String,Matrix> objectFrames;
    QHash<String,clearance::Body> collisionBodies;
    for(const auto &o:objects)if(s(o,u"kind"_s)==u"opening")
        panelHoles[s(o,u"parent"_s)].append(openingOutline(o.value(u"mechanical"_s).toObject()));
    auto anchor=[&](const String &id,const String &pin,Point pos,const Matrix &frame,const String &label,const String &net=String{}) {
        if(id.isEmpty()||pin.isEmpty())return;
        Array axes;
        for(int i=0;i<12;++i)axes.append(frame[i]);
        anchors[id]=[&] {
            auto row=anchors.value(id).toObject();
            row.insert(pin,Object{{u"position_mm"_s,GXCable::xyzw(apply(frame,pos))},{u"frame"_s,axes},{u"label"_s,label},{u"net"_s,net}});
            return row;
        }();
    };
    QHash<String,String> padObjects;
    for(const auto &value:objects) if(s(value,u"kind"_s)==u"pad")
        padObjects.insert(s(value,u"resource"_s)+u":"_s+s(value,u"entity"_s),s(value,u"id"_s));
    int logical=0;
    QSet<String> missingGeometry;
    int padOnly=0, nominalBodies=0, nativeBodies=0;
    QMap<String,int> missingPackages;
    auto layerDataset=[&](const String &objectId,const String &res,Matrix transform) {
        const auto info=refs.value(res), observed=sources.records.value(res);
        if (info.isEmpty() || s(info,u"sha256"_s)!=s(observed,u"sha256"_s)) {
            if (!missingGeometry.contains(res)) {
                missingGeometry.insert(res);
                const auto source=s(info,u"dataset_id"_s);
                notes.append(Object{{u"resource"_s,source.isEmpty()?res:source},
                    {u"message"_s,u"The pinned geometry source is missing or has a different revision."_s}});
            }
            return;
        }
        auto format=s(observed,u"format"_s);
        if(format==u"stp") format=u"step"_s;
        if (!QStringList{u"vtp"_s,u"vtu"_s,u"stl"_s,u"obj"_s,u"step"_s}.contains(format)) return;
        Array values;for(auto v:transform) values.append(v);
        auto layerId=stable(u"g"_s,{objectId,res});
        Object layer{{u"id"_s,layerId},{u"format"_s,format},{u"dataset_id"_s,s(info,u"dataset_id"_s)},
            {u"sha256"_s,s(info,u"sha256"_s)},{u"transform"_s,values},{u"role"_s,role(info)},
            {u"color"_s,role(info)==u"enclosure"?u"0.46;0.53;0.63"_s:u"0.75;0.59;0.40"_s},
            {u"opacity"_s,role(info)==u"enclosure"?0.24:1.0}};
        if(s(info,u"kind"_s)==u"experiment_dataset") layer.insert(u"experiment_id"_s,s(info,u"experiment_id"_s));
        const auto colors=s(observed,u"color_array"_s);
        if (!colors.isEmpty() && (format==u"vtp" || format==u"vtu")) layer.insert(u"color_array"_s,colors);
        layers.append(layer);
        pick.insert(layerId,objectId);
        uncheckedGeometry.append(Object{{u"object"_s,objectId},{u"source"_s,s(info,u"dataset_id"_s)}});
    };
    QHash<String,Object> packageAssets,packageModels;
    QHash<String,GXPackage::Mesh> packageSolids;
    auto layerPackage=[&](const String &id,const String &name,const Matrix &transform,Object recipe=Object{}) {
        if (!packageAssets.contains(name)) {
            if(recipe.isEmpty()) recipe=catalog.value(name).toObject();
            if (recipe.isEmpty()) return false;
            recipe.insert(u"version"_s,1);
            const auto filename=stable(u"standard"_s,{name})+u".vtp"_s;
            const auto path=QDir(directory).filePath(filename);
            try {
                GXPackage::Mesh shape;
                const auto model=GXPackage::generate(recipe,path,&shape);
                packageAssets.insert(name,Object{{u"artifact"_s,filename},{u"format"_s,u"vtp"_s},
                    {u"sha256"_s,digest(read(path))},{u"color_array"_s,u"ComponentColor"_s},
                    {u"color"_s,u"0.3;0.4;0.5"_s},{u"opacity"_s,1.0}});
                packageModels.insert(name,model);
                packageSolids.insert(name,std::move(shape));
            } catch(const std::exception &) {return false;}
        }
        const auto layerId=stable(u"package"_s,{id,name});
        auto layer=packageAssets.value(name);
        Array values;for(auto v:transform)values.append(v);
        layer.insert(u"id"_s,layerId);
        layer.insert(u"transform"_s,values);
        layers.append(layer);
        pick.insert(layerId,id);
        for(auto raw:packageModels.value(name).value(u"terminals"_s).toArray()) {
            const auto pin=raw.toObject();
            const auto number=s(pin,u"number"_s);
            if(numbers(pin.value(u"position_mm"_s).toArray(),3))
                anchor(id,number,GXCable::point(pin.value(u"position_mm"_s)),transform,s(objects.value(id),u"label"_s)+u" · "_s+number);
        }
        items.insert(id,Object{{u"model_type"_s,u"Standard parametric package"_s},{u"variant"_s,name}});
        return true;
    };
    for(auto raw:graph.value(u"objects"_s).toArray()) {
        auto o=raw.toObject(); auto id=s(o,u"id"_s),kind=s(o,u"kind"_s),res=s(o,u"resource"_s);
        auto data=sources.data.value(res), info=refs.value(res);
        auto t=placement(placement,id);
        if(kind==u"board"||kind==u"component"||kind==u"panel"||kind==u"opening"||kind==u"accessory"||kind==u"connection_point")
            objectFrames.insert(id,t);
        if(kind==u"cable")continue;
        if(kind==u"connection_point") {
            anchor(id,u"1"_s,{0,0,0},t,s(o,u"label"_s));
        }
        int cell=++logical;
        pick.insert(String::number(cell),id);
        const auto mech=o.value(u"mechanical"_s).toObject();
        if(kind==u"panel") {
            panelMesh(panels,t,cell,mech,panelHoles.value(id));
            const auto loops=panelHoles.value(id);
            collisionBodies[id].contains=[t,mech,loops](Point position) {
                const auto p=localPoint(t,position);
                if(p[0]<=0||p[1]<=0||p[2]<=0||
                    p[0]>=mech.value(u"width_mm"_s).toDouble()||p[1]>=mech.value(u"height_mm"_s).toDouble()||
                    p[2]>=mech.value(u"thickness_mm"_s).toDouble())return false;
                return std::none_of(loops.begin(),loops.end(),[&](const QPolygonF &hole) {
                    return hole.containsPoint({p[0],p[1]},Qt::OddEvenFill);
                });
            };
            mechanicalItems.insert(id,Object{{u"material"_s,mechanicalMaterial(mech)},{u"frame"_s,xyzMatrix(t)}});
            continue;
        }
        if(kind==u"opening") {
            const auto panel=objects.value(s(o,u"parent"_s));
            const auto depth=panel.value(u"mechanical"_s).toObject().value(u"thickness_mm"_s).toDouble();
            const auto sheet=placement(placement,s(o,u"parent"_s));
            QVector<Point> outline;
            for(const auto &point:openingOutline(mech))outline.append({point.x(),point.y(),depth+.04});
            outline.append(outline.first());
            apertures.cell(outline,sheet,cell,false,qRgb(199,159,92));
            anchor(id,u"center"_s,{0,0,0},t,s(o,u"label"_s)+u" · center"_s);
            anchor(id,u"inside"_s,{0,0,-depth/2},t,s(o,u"label"_s)+u" · inside"_s);
            anchor(id,u"outside"_s,{0,0,depth/2},t,s(o,u"label"_s)+u" · outside"_s);
            mechanicalItems.insert(id,Object{{u"frame"_s,xyzMatrix(t)}});
            continue;
        }
        if(kind==u"accessory") {
            if (!res.isEmpty()) {
                const auto label=s(o,u"label"_s);
                if (s(info,u"contract"_s)==u"electronics.heatsink") {
                    const auto fields=data.value(u"fields"_s).toObject();
                    const auto sink=fields.value(u"heatsink"_s).toObject();
                    const auto spec=sink.value(u"geometry"_s).toObject();
                    const auto type=s(spec,u"kind"_s);
                    bool rendered=false;
                    if(type==u"parametric") {
                        const auto recipe=fields.value(u"package_model"_s).toObject();
                        if(!recipe.isEmpty())
                            rendered=layerPackage(id,u"heatsink-"_s+s(info,u"sha256"_s),t,recipe);
                    } else if(type==u"step") {
                        for(const auto &raw:data.value(u"resources"_s).toArray()) {
                            const auto attachment=raw.toObject();
                            if(s(attachment,u"role"_s)!=u"step_model") continue;
                            auto layer=stepAttachmentAsset(attachment,directory);
                            if(layer.isEmpty()) continue;
                            const auto key=stable(u"sink"_s,{id,s(layer,u"sha256"_s)});
                            layer.insert(u"id"_s,key);
                            layer.insert(u"transform"_s,xyzMatrix(t));
                            layers.append(layer);pick.insert(key,id);rendered=true;
                            break;
                        }
                    } else if(type==u"dataset") {
                        const auto pin=spec.value(u"reference"_s).toObject();
                        const auto geometry=sources.datasetIds.value(s(pin,u"dataset_id"_s));
                        if(!geometry.isEmpty() && !s(pin,u"sha256"_s).isEmpty() &&
                           s(refs.value(geometry),u"sha256"_s)==s(pin,u"sha256"_s)) {
                            const auto before=layers.size();
                            layerDataset(id,geometry,t);
                            rendered=layers.size()>before;
                        }
                    }
                    if(!rendered) notes.append(Object{{u"resource"_s,id},
                        {u"message"_s,u"Pinned heatsink geometry is unavailable. Check the definition and source resource revisions."_s}});
                    const auto mounting=sink.value(u"mounting"_s).toObject();
                    const auto contact=s(mech,u"contact_surface"_s);
                    bool contactFound=contact.isEmpty();
                    for(const auto &key:{u"surfaces"_s,u"fixing_points"_s}) {
                        for(const auto &raw:mounting.value(key).toArray()) {
                            const auto datum=raw.toObject();
                            const auto name=s(datum,u"id"_s);
                            const auto point=datum.value(u"position_mm"_s);
                            if(numbers(point.toArray(),3)) anchor(id,name,GXCable::point(point),t,label+u" · "_s+name);
                            if(key==u"surfaces" && name==contact) contactFound=true;
                        }
                    }
                    if(!contactFound) notes.append(Object{{u"resource"_s,id},
                        {u"message"_s,u"The thermal contact refers to a surface missing from the pinned heatsink revision."_s}});
                    items.insert(id,Object{{u"model_type"_s,u"Heatsink"_s},{u"model_source"_s,type},
                        {u"thermal_contact_surface"_s,contact},{u"mounted_on"_s,s(o,u"parent"_s)}});
                    mechanicalItems.insert(id,Object{{u"frame"_s,xyzMatrix(t)}});
                    continue;
                }
                if (s(data,u"schema"_s)!=u"gxtxt.mechanical.component.v1") {
                    notes.append(Object{{u"resource"_s,id},{u"message"_s,u"The pinned mechanical definition is unavailable or changed."_s}});
                    continue;
                }
                MechanicalComponent::mesh(data,[&](const auto &face,const QColor &color,int) {
                    QVector<Point> points;
                    points.reserve(face.size());
                    for (const auto &point : face) points.append({point.x(),point.y(),point.z()});
                    hardware.cell(points,t,cell,true,color.rgb());
                });
                const auto datums=data.value(u"mounting"_s).toObject();
                for (const auto &value : data.value(u"attachments"_s).toArray()) {
                    const auto datum=value.toObject();
                    const auto key=s(datum,u"id"_s);
                    const auto point=datum.value(u"position_mm"_s);
                    if (numbers(point.toArray(),3)) anchor(id,key,GXCable::point(point),t,label+u" · "_s+key);
                }
                for (const auto &value : datums.value(u"fixings"_s).toArray()) {
                    const auto datum=value.toObject();
                    const auto key=u"mount."_s+s(datum,u"id"_s);
                    const auto point=datum.value(u"position_mm"_s);
                    if (numbers(point.toArray(),3)) anchor(id,key,GXCable::point(point),t,label+u" · "_s+key);
                }
                const auto parent=objects.value(s(o,u"parent"_s));
                const auto parentKind=s(parent,u"kind"_s);
                const auto panel=parentKind==u"opening"?s(parent,u"parent"_s):
                    parentKind==u"panel"?s(parent,u"id"_s):String{};
                const auto categories=data.value(u"materials"_s).toObject();
                Object material{{u"label"_s,QStringList(categories.keys()).join(u", "_s)}};
                Object profile{{u"label"_s,s(data,u"name"_s)}};
                double bore=0;
                for (const auto &value : data.value(u"passages"_s).toArray()) {
                    const auto diameter=value.toObject().value(u"diameter_mm"_s).toDouble();
                    if (diameter>0 && (bore==0 || diameter<bore)) bore=diameter;
                }
                if (bore>0) profile.insert(u"bore_mm"_s,bore);
                for (const auto &key : {u"conductivity_s_m"_s,u"relative_permeability"_s})
                    if (mech.contains(key)) material.insert(key,mech.value(key));
                if (mech.contains(u"conductivity_s_m"_s))
                    material.insert(u"conductive"_s,mech.value(u"conductivity_s_m"_s).toDouble()>0);
                mechanicalItems.insert(id,Object{{u"material"_s,material},{u"profile"_s,profile},
                    {u"panel"_s,panel},{u"frame"_s,xyzMatrix(t)}});
                continue;
            }
            const auto profile=mechanicalCatalog().value(u"accessories"_s).toObject().value(s(mech,u"profile"_s)).toObject();
            const auto material=mechanicalMaterial(mech,profile);
            const auto parent=objects.value(s(o,u"parent"_s));
            const auto parentKind=s(parent,u"kind"_s);
            const auto style=s(profile,u"style"_s);
            const auto depth=profile.value(u"depth_mm"_s).toDouble();
            const bool pass=style==u"ring"||style==u"gland"||style==u"binding";
            const auto enclosureId=parentKind==u"opening"?s(parent,u"parent"_s):
                parentKind==u"panel"?s(parent,u"id"_s):String{};
            const auto panel=objects.value(enclosureId);
            const double sheet=panel.value(u"mechanical"_s).toObject().value(u"thickness_mm"_s).toDouble();
            accessoryMesh(hardware,t,cell,profile,material,sheet);
            const auto label=s(o,u"label"_s);
            if(pass) {
                anchor(id,u"guide"_s,{0,0,0},t,label+u" · bore"_s);
                anchor(id,u"inside"_s,{0,0,-std::max(sheet/2,style==u"gland"?3.:depth/2)},t,label+u" · inside"_s);
                anchor(id,u"outside"_s,{0,0,style==u"gland"?depth:std::max(sheet,depth)/2},t,label+u" · outside"_s);
                const auto opening=parent.value(u"mechanical"_s).toObject();
                if(s(opening,u"shape"_s)!=u"round"||
                    std::abs(opening.value(u"width_mm"_s).toDouble()-profile.value(u"seat_mm"_s).toDouble())>.25||
                    std::abs(opening.value(u"height_mm"_s).toDouble()-profile.value(u"seat_mm"_s).toDouble())>.25)
                    notes.append(Object{{u"resource"_s,id},{u"message"_s,u"Accessory mounting seat differs from the opening dimensions."_s}});
            } else {
                const double z=profile.value(u"outside_mm"_s).toDouble()/2+1.5;
                anchor(id,u"guide"_s,{0,0,z},t,label+u" · guide"_s);
                anchor(id,u"entry"_s,{0,-depth/2,z},t,label+u" · entry"_s);
                anchor(id,u"exit"_s,{0,depth/2,z},t,label+u" · exit"_s);
                const double pitch=profile.value(u"mount_pitch_mm"_s).toDouble();
                anchor(id,u"mount.1"_s,{style==u"clip"?pitch:-pitch/2,0,0},t,label+u" · mounting point 1"_s);
                if(style!=u"clip")anchor(id,u"mount.2"_s,{pitch/2,0,0},t,label+u" · mounting point 2"_s);
            }
            mechanicalItems.insert(id,Object{{u"material"_s,material},{u"profile"_s,profile},{u"panel"_s,enclosureId},
                {u"frame"_s,xyzMatrix(t)}});
            continue;
        }
        if(kind==u"connection_point") {
            parts.box({-1.05,-1.05,-1.05},{1.05,1.05,1.05},t,cell,qRgb(211,179,110));
            items.insert(id,Object{{u"model_type"_s,u"Connection datum"_s}});
        }
        const auto package=s(o,u"standard_package"_s);
        if(!package.isEmpty()) {
            if(layerPackage(id,package,t)) {
                packageSolids[package].visit([&](const auto &face,int,int) {
                    QVector<Point> points;
                    for(auto p:face)points.append({p.x,p.y,p.z});
                    standardSolids.cell(points,t,cell,true);
                });
                ++nominalBodies;continue;
            }
            notes.append(Object{{u"resource"_s,id},{u"message"_s,u"Standard package is unavailable: "_s+package}});
        }
        if(kind==u"board" && s(data,u"schema"_s)==u"gxtxt.pcb.v1") {
            auto board=data.value(u"board"_s).toObject();
            auto depth=board.value(u"nominal_thickness_mm"_s).toDouble(board.value(u"thickness_mm"_s).toDouble());
            QHash<String,Object> operations;
            QSet<String> design;
            for(auto rawLayer:data.value(u"layers"_s).toArray()) {
                auto layer=rawLayer.toObject();
                if (s(layer,u"representation"_s)==u"design"||s(layer,u"id"_s).contains(u":design:")) design.insert(s(layer,u"id"_s));
                for(auto operation:layer.value(u"operations"_s).toArray()) {
                    auto segment=operation.toObject();operations.insert(s(segment,u"id"_s),segment);
                }
            }
            Array contours;
            for (auto rawOutline:data.value(u"outlines"_s).toArray()) {
                auto outline=rawOutline.toObject();
                if(!design.isEmpty()&&!design.contains(s(outline,u"layer_id"_s))) continue;
                contours.append(outline);
            }
            const bool camSkin=boardArtwork(artwork,data,t,cell,depth);
            for(auto rawOutline:contours) {
                auto contour=rawOutline.toObject(); QVector<Point> boundary; bool straight=true;
                for(auto member:contour.value(u"members"_s).toArray()) {
                    auto ref=member.toObject();
                    auto seg=operations.value(s(ref,u"geometry_id"_s));
                    auto start=seg.value(u"start"_s).toArray(), end=seg.value(u"end"_s).toArray();
                    if(ref.value(u"reversed"_s).toBool()) std::swap(start,end);
                    if(!numbers(start,2)||!numbers(end,2)) {straight=false;continue;}
                    Point a{start[0].toDouble(),start[1].toDouble(),0}, z{end[0].toDouble(),end[1].toDouble(),0};
                    if(s(seg,u"kind"_s).contains(u"arc")||seg.contains(u"center"_s)) straight=false;
                    if(!boundary.isEmpty()&&std::hypot(a[0]-boundary.last()[0],a[1]-boundary.last()[1])>1e-5) straight=false;
                    if(boundary.isEmpty()) boundary.append(a);
                    boundary.append(z);
                    boards.cell({a,z},t,cell,false,laminateColor);
                    if(depth>0) boards.cell({a,z,{z[0],z[1],-depth},{a[0],a[1],-depth}},t,cell,true,laminateColor);
                }
                if(camSkin) continue;
                if(boundary.size()>3 && straight && contours.size()==1 && s(contour,u"kind"_s)==u"external" &&
                    std::hypot(boundary.first()[0]-boundary.last()[0],boundary.first()[1]-boundary.last()[1])<1e-5) {
                    boundary.removeLast(); boards.cell(boundary,t,cell,true,laminateColor);
                    if(depth>0){for(auto &p:boundary)p[2]=-depth;std::reverse(boundary.begin(),boundary.end());boards.cell(boundary,t,cell,true,laminateColor);}
                } else notes.append(Object{{u"resource"_s,res},{u"message"_s,u"PCB display uses profile segments without a filled cap for curved, non-closed or multiple contours."_s}});
            }
            if(contours.isEmpty()) {
                auto bounds=board.value(u"bounds_mm"_s).toArray();
                if(numbers(bounds,4)) {
                    boards.cell({{bounds[0].toDouble(),bounds[1].toDouble(),0},{bounds[2].toDouble(),bounds[1].toDouble(),0},
                                 {bounds[2].toDouble(),bounds[3].toDouble(),0},{bounds[0].toDouble(),bounds[3].toDouble(),0},
                                 {bounds[0].toDouble(),bounds[1].toDouble(),0}},t,cell,false,laminateColor);
                    notes.append(Object{{u"resource"_s,res},{u"message"_s,u"Only the PCB bounds are available for this display."_s}});
                }
            }
        } else if(kind==u"component") {
            auto p=locations.value(res+":"+s(o,u"entity"_s)); auto pos=p.value(u"position_mm"_s).toArray();
            if(!numbers(pos,2)||p.value(u"unmounted"_s).toBool()) continue;
            auto board=data.value(u"board"_s).toObject();
            double depth=board.value(u"nominal_thickness_mm"_s).toDouble(board.value(u"thickness_mm"_s).toDouble());
            bool bottom=s(p,u"side"_s)==u"bottom";
            double x=pos[0].toDouble(), y=pos[1].toDouble(), z=bottom?-depth-0.01:0.01;
            const auto record=approvedDefs.value(id);
            const auto definition=record.value(u"fields"_s).toObject().value(u"package_model"_s).toObject();
            auto attachment=stepAttachment(p,record,directory);
            Object item{{u"value"_s,s(p,u"value"_s)},{u"footprint"_s,s(p,u"footprint"_s)},{u"side"_s,s(p,u"side"_s)}};
            if(!approvedGeometry.value(id).isEmpty() || !attachment.isEmpty()) {
                double radians=p.value(u"rotation_deg"_s).toDouble(p.value(u"source_rotation_deg"_s).toDouble())*std::acos(-1.0)/180.0;
                double c=std::cos(radians),q=std::sin(radians), sign=bottom?-1.0:1.0;
                Matrix mount{c,q,0,0,-q*sign,c*sign,0,0,0,0,sign,0,x,y,z,1};
                for(auto geometry:approvedGeometry.value(id)) layerDataset(id,geometry,compose(t,mount));
                if (!attachment.isEmpty() && approvedGeometry.value(id).isEmpty()) {
                    Array values;
                    for (auto v:compose(t,mount)) values.append(v);
                    const auto layerId=stable(u"package"_s,{id,s(attachment,u"sha256"_s)});
                    attachment.insert(u"id"_s,layerId);
                    attachment.insert(u"transform"_s,values);
                    layers.append(attachment);
                    pick.insert(layerId,id);
                    uncheckedGeometry.append(Object{{u"object"_s,id},{u"source"_s,s(attachment,u"artifact"_s)}});
                }
                item.insert(u"model_type"_s,u"Linked geometry"_s);
                ++nativeBodies;
            } else if(const auto nominal=mountPackage(p,definition,catalog,pcbPads.value(res),z,bottom)) {
                const auto transform=compose(t,nominal->transform);
                const auto family=s(nominal->recipe,u"family"_s);
                const QRgb body=family.contains(u"capacitor",Qt::CaseInsensitive)?qRgb(160,105,66):
                    (family==u"LED"?qRgb(214,49,41):(family==u"Screw terminal block"?qRgb(42,112,83):qRgb(51,55,66)));
                const QList<QRgb> finish{body,qRgb(189,197,208),qRgb(222,212,172),qRgb(163,169,179)};
                nominal->surface.visit([&](const auto &face,int material,int) {
                    QVector<Point> vertices;
                    for (auto point:face) vertices.append({point.x,point.y,point.z});
                    parts.cell(vertices,transform,cell,true,finish.at(material));
                });
                item.insert(u"model_type"_s,u"Nominal package"_s);
                item.insert(u"variant"_s,s(nominal->recipe,u"variant"_s));
                ++nominalBodies;
            } else if (testLoopPair(parts,p,pcbPads.value(res),t,cell,z,bottom)) {
                item.insert(u"model_type"_s,u"Nominal separate test loops"_s);
                item.insert(u"variant"_s,u"Test loops · representative Keystone 5000–5004"_s);
                ++nominalBodies;
            } else if(s(p,u"footprint"_s).startsWith(u"MountingHole:") ||
                      s(p,u"footprint"_s).startsWith(u"TestPoint:TestPoint_Pad") ||
                      s(p,u"footprint"_s).startsWith(u"TestPoint:TestPoint_THTPad")) {
                item.insert(u"model_type"_s,u"PCB land or hole"_s);
            } else {
                ++padOnly;
                ++missingPackages[s(p,u"footprint"_s)];
                item.insert(u"model_type"_s,u"Pads only"_s);
            }
            items.insert(id,item);
            const auto padIds=p.value(u"pad_ids"_s).toArray();
            QHash<String,int> terminalMultiplicity;
            for (auto pid:padIds) ++terminalMultiplicity[s(pcbPads.value(res).value(pid.toString()),u"terminal"_s)];
            for (auto pid:padIds) {
                auto pad=pcbPads.value(res).value(pid.toString());
                auto coordinates=pad.value(u"position_mm"_s).toArray();
                if(!numbers(coordinates,2))continue;
                const auto pin=s(pad,u"terminal"_s), net=s(pad,u"net"_s);
                auto source=s(pad,u"source_uuid"_s);
                if (source.isEmpty()) source=s(pad,u"id"_s);
                const auto padId=padObjects.value(res+u":"_s+source);
                const Point position{coordinates[0].toDouble(),coordinates[1].toDouble(),z};
                const auto description=s(info,u"dataset_id"_s)+u" · "_s+s(o,u"label"_s)+u"."_s+pin;
                anchor(padId,u"1"_s,position,t,description,net);
                if(terminalMultiplicity.value(pin)==1) anchor(id,pin,position,t,description,net);
                const auto attributes=pad.value(u"terminal_attributes"_s).toObject();
                if (!attributes.isEmpty()) {
                    const auto diameter=s(attributes,u"diameter"_s).toDouble();
                    const auto a=s(attributes,u"dx"_s).toDouble(), b=s(attributes,u"dy"_s).toDouble();
                    const auto px=coordinates[0].toDouble(),py=coordinates[1].toDouble();
                    if (diameter>0 && s(attributes,u"shape"_s)!=u"square") {
                        QVector<Point> disk;
                        for (int i=0;i<24;++i) {
                            const auto angle=2*std::numbers::pi*i/24;
                            disk.append({px+diameter/2*std::cos(angle),py+diameter/2*std::sin(angle),z});
                        }
                        parts.cell(disk,t,cell,true,qRgb(223,180,90));
                    } else if (diameter>0 || (a>0 && b>0)) {
                        const auto halfX=diameter>0?diameter/2:a/2, halfY=diameter>0?diameter/2:b/2;
                        const auto angle=pad.value(u"rotation_deg"_s).toDouble()*std::numbers::pi/180.;
                        const auto c=std::cos(angle), sn=std::sin(angle);
                        Matrix padFrame{c,sn,0,0,-sn,c,0,0,0,0,1,0,px,py,z,1};
                        parts.box({-halfX,-halfY,0},{halfX,halfY,0},compose(t,padFrame),cell);
                    }
                }
                for(auto clause:pad.value(u"terminal_attributes"_s).toArray()) {
                    auto size=clause.toArray();
                    if(size.size()!=3||size[0].toString()!=u"size")continue;
                    bool okw=false,okl=false;
                    double a=size[1].toString().toDouble(&okw), b=size[2].toString().toDouble(&okl);
                    if(!okw||!okl||a<=0||b<=0)continue;
                    auto px=coordinates[0].toDouble(),py=coordinates[1].toDouble();
                    double angle=pad.value(u"rotation_deg"_s).toDouble()*std::acos(-1.0)/180.0;
                    Matrix orientation{std::cos(angle),std::sin(angle),0,0,-std::sin(angle),std::cos(angle),0,0,0,0,1,0,px,py,z,1};
                    parts.box({-a/2,-b/2,0},{a/2,b/2,0},compose(t,orientation),cell);
                }
            }
        } else if(data.contains(u"csv"_s) && kind==u"wiring" && !attachedGeometry.contains(res)) {
            const auto rows=csvRows(s(data,u"csv"_s));if(rows.isEmpty()) continue;
            const auto headers=rows.first();
            auto column=[&](String a,String b){int i=headers.indexOf(a);return i>=0?i:headers.indexOf(b);};
            int cable=column(u"cable"_s,u"Cable"_s), conductor=column(u"conductor"_s,u"Conductor"_s), order=column(u"order"_s,u"Point"_s);
            int x=column(u"x_mm"_s,u"X (mm)"_s),y=column(u"y_mm"_s,u"Y (mm)"_s),z=column(u"z_mm"_s,u"Z (mm)"_s);
            int last=std::max({cable,conductor,order,x,y,z});
            if(std::min({cable,conductor,order,x,y,z})<0)continue;
            QMap<String,QMap<int,Point>> paths;
            for(qsizetype row=1;row<rows.size();++row) {
                const auto &r=rows[row];if(r.size()<=last)continue;
                bool a,b,c,d; Point p{r[x].toDouble(&a),r[y].toDouble(&b),r[z].toDouble(&c)};
                int n=r[order].toInt(&d);
                if(a&&b&&c&&d && std::isfinite(p[0])&&std::isfinite(p[1])&&std::isfinite(p[2])) paths[r[cable]+QChar('|')+r[conductor]].insert(n,p);
            }
            for(auto path=paths.cbegin();path!=paths.cend();++path) {
                QVector<Point> points;
                for(auto p:path.value())points.append(p);
                const auto conductor=stable(u"o"_s,{u"conductor"_s,res,path.key(),id});
                int cableCell=cell;
                if (objects.contains(conductor)) {
                    cableCell=++logical;
                    pick.insert(String::number(cableCell),conductor);
                }
                wires.cell(points,t,cableCell,false);
            }
        } else if(s(o,u"collection"_s)==u"dataset" && !res.isEmpty() && !attachedGeometry.contains(res)) {
            layerDataset(id,res,t);
        }
        if(kind!=u"component") for(auto geometry:approvedGeometry.value(id)) layerDataset(id,geometry,t);
    }
    const auto identity=matrix({});
    QMap<String,QMap<String,double>> guideLoads;
    for(const auto &o:objects)if(s(o,u"kind"_s)==u"cable") {
        const auto model=sources.data.value(s(o,u"resource"_s));
        const auto diameter=model.value(u"cross_section"_s).toObject().value(u"width_mm"_s).toDouble(model.value(u"outside_mm"_s).toDouble());
        for(const auto &raw:o.value(u"route"_s).toObject().value(u"waypoints"_s).toArray()) {
            const auto waypoint=raw.toObject();
            if(s(objects.value(s(waypoint,u"object"_s)),u"kind"_s)!=u"accessory")continue;
            guideLoads[s(waypoint,u"object"_s)+u"/"_s+s(waypoint,u"terminal"_s)].insert(s(o,u"id"_s),diameter);
        }
    }
    QHash<String,QHash<String,double>> laneOffsets;
    for(auto guide=guideLoads.cbegin();guide!=guideLoads.cend();++guide) {
        if(guide.value().size()<2)continue;
        double width=0;
        for(double diameter:guide.value())width+=diameter;
        const auto id=guide.key().section(QChar('/'),0,0);
        double next=-width/2;
        for(auto entry=guide.value().cbegin();entry!=guide.value().cend();++entry) {
            laneOffsets[guide.key()].insert(entry.key(),next+entry.value()/2);
            next+=entry.value();
        }
        const auto profile=mechanicalItems.value(id).toObject().value(u"profile"_s).toObject();
        const double bore=profile.value(u"bore_mm"_s).toDouble();
        if(bore>0 && width>bore)
            notes.append(Object{{u"resource"_s,id},{u"message"_s,u"The shared cable bundle exceeds the nominal guide bore."_s}});
    }
    for(auto raw:graph.value(u"objects"_s).toArray()) {
        const auto o=raw.toObject();
        if(s(o,u"kind"_s)!=u"cable")continue;
        const auto id=s(o,u"id"_s),res=s(o,u"resource"_s);
        const auto model=sources.data.value(res),routing=o.value(u"route"_s).toObject();
        try {
            if(s(model,u"schema"_s)!=u"gxtxt.cable.v1")fail(u"Cable definition revision is unavailable."_s);
            Object contactReports;
            bool completeContacts=true;
            auto end=[&](const String &key) {
                const auto location=anchors.value(s(routing,key+u"_object"_s)).toObject().value(s(routing,key+u"_terminal"_s)).toObject();
                if(location.isEmpty())fail(u"Cable endpoint has no current connection point."_s);
                auto p=GXCable::point(location.value(u"position_mm"_s));
                if(routing.contains(key+u"_offset"_s)) {
                    const auto v=GXCable::point(routing.value(key+u"_offset"_s));
                    const auto f=location.value(u"frame"_s).toArray();
                    for(int i=0;i<3;++i)for(int j=0;j<3;++j)p[i]+=f[4*j+i].toDouble()*v[j];
                }
                auto contactRow=[&](String object,String terminal,Point contactPoint) {
                    return Object{{u"object"_s,object},{u"terminal"_s,terminal},{u"position_mm"_s,GXCable::xyzw(contactPoint)}};
                };
                Object contacts{{u"1"_s,contactRow(s(routing,key+u"_object"_s),s(routing,key+u"_terminal"_s),p)}};
                QSet<String> expected;
                for(const auto &point:model.value(u"connection_points"_s).toArray()) {
                    const auto entry=point.toObject();
                    if(s(entry,u"end"_s)==key) expected.insert(String::number(entry.value(u"contact"_s).toInt()));
                }
                for(const auto &entry:routing.value(key+u"_contacts"_s).toArray()) {
                    const auto mapping=entry.toObject();
                    const auto number=s(mapping,u"contact"_s),object=s(mapping,u"object"_s),terminal=s(mapping,u"terminal"_s);
                    if(!expected.contains(number))fail(u"Cable pin number is unavailable in its definition."_s);
                    const auto pin=anchors.value(object).toObject().value(terminal).toObject();
                    if(pin.isEmpty())fail(u"Additional cable contact has no current connection point."_s);
                    contacts.insert(number,contactRow(object,terminal,GXCable::point(pin.value(u"position_mm"_s))));
                }
                if(contacts.size()!=expected.size())completeContacts=false;
                contactReports.insert(key,contacts);
                return p;
            };
            QList<Point> vertices{end(u"a"_s)};
            clearance::Wire wired;wired.id=id;
            for(auto vertex:routing.value(u"via"_s).toArray())vertices.append(GXCable::point(vertex));
            for(auto raw:routing.value(u"waypoints"_s).toArray()) {
                const auto waypoint=raw.toObject();
                if(waypoint.contains(u"xyz"_s)){vertices.append(GXCable::point(waypoint.value(u"xyz"_s)));continue;}
                const auto obj=s(waypoint,u"object"_s),pin=s(waypoint,u"terminal"_s);
                const auto match=anchors.value(obj).toObject().value(pin).toObject();
                if(match.isEmpty())fail(u"A waypoint attachment has no current mounting point."_s);
                auto point=GXCable::point(match.value(u"position_mm"_s));
                const auto key=obj+u"/"_s+pin;
                const auto offset=waypoint.contains(u"offset"_s)?GXCable::point(waypoint.value(u"offset"_s)):
                    Point{laneOffsets.value(key).value(id),0,0};
                const auto f=match.value(u"frame"_s).toArray();
                for(int i=0;i<3;++i)for(int j=0;j<3;++j)point[i]+=f[4*j+i].toDouble()*offset[j];
                vertices.append(point);
                wired.guides.insert(key,point);
            }
            vertices.append(end(u"b"_s));
            for(const auto &side:{u"a"_s,u"b"_s}) {
                const auto target=s(routing,side+u"_object"_s);
                const auto p=side==u"a"?vertices.first():vertices.last();
                wired.ends.insert(target,p);
                const auto parent=s(objects.value(target),u"parent"_s);
                if(s(objects.value(parent),u"kind"_s)==u"component"||s(objects.value(parent),u"kind"_s)==u"accessory")
                    wired.ends.insert(parent,p);
            }
            const auto mechanics=deformCable(vertices,model,routing);
            const auto &path=mechanics.path;
            auto color=QColor(s(model,u"color"_s));
            const double radius=model.value(u"outside_mm"_s).toDouble()/2;
            if(radius<=0||!color.isValid())fail(u"Invalid cable surface properties."_s);
            // Improve dark-jacket contrast on the Native3D workbench. The
            // source cable's material and color remain unchanged.
            if(color.lightnessF()<.34f) {
                float h=0,st=0,l=0;
                color.getHslF(&h,&st,&l);
                color.setHslF(h,st,.34f);
            }
            wired.radius=std::max(radius,model.value(u"cross_section"_s).toObject().value(u"width_mm"_s).toDouble()/2);
            for(auto point:path.points)wired.bbox.include(point);
            for(qsizetype i=1;i<path.points.size();++i)
                wired.segments.append({path.points[i-1],path.points[i],clearance::segmentBounds(path.points[i-1],path.points[i])});
            cableBodies.append(wired);
            const int cell=++logical;
            pick.insert(String::number(cell),id);
            auto face=[&](const QList<Point> &vertices) {cables.cell(vertices,identity,cell,true,color.rgb());};
            const auto spec=model.value(u"specification"_s).toObject();
            const auto count=spec.value(u"conductor_count"_s).toInt(1);
            const auto construction=s(spec,u"construction"_s);
            if(construction==u"ribbon"||construction==u"parallel_pair") {
                const auto pitch=spec.value(u"pitch_mm"_s).toDouble(1.27);
                for(int i=0;i<count;++i)GXCable::tube(path.points,radius,face,{(i-(count-1)/2.)*pitch,0,0});
            } else GXCable::tube(path.points,radius,face);
            for(const auto &raw:model.value(u"connectors"_s).toArray()) {
                const auto connector=raw.toObject(),geometry=connector.value(u"geometry"_s).toObject();
                if(geometry.isEmpty()) continue;
                const auto release=s(connector,u"end"_s)==u"b";
                const auto tip=release?path.points.last():path.points.first();
                const auto neighbour=release?path.points[path.points.size()-2]:path.points[1];
                const auto axis=GXCable::unit(GXCable::sub(tip,neighbour));
                const auto origin=GXCable::sub(tip,GXCable::mul(axis,geometry.value(u"length_mm"_s).toDouble()));
                GXCable::connectorMesh(geometry,origin,axis,[&](const QList<Point> &points,Point rgb){
                    cables.cell(points,identity,cell,true,QColor::fromRgbF(rgb[0],rgb[1],rgb[2]).rgb());
                });
            }
            Array sequence,controls,bonds;
            for(const auto &point:path.points)sequence.append(GXCable::xyzw(point));
            for(const auto &point:vertices)controls.append(GXCable::xyzw(point));
            for(const auto &end:{u"a"_s,u"b"_s}) {
                const auto target=s(routing,u"bond_"_s+end);
                if(target.isEmpty())continue;
                const auto fixture=mechanicalItems.value(target).toObject();
                const auto enclosure=s(fixture,u"panel"_s);
                const bool routedContact=wired.ends.contains(target)||std::any_of(wired.guides.keyBegin(),wired.guides.keyEnd(),
                    [&](const String &key){return key.startsWith(target+u"/"_s);});
                const bool valid=routedContact&&spec.contains(u"shield"_s)&&fixture.value(u"material"_s).toObject().value(u"conductive"_s).toBool()&&
                    mechanicalItems.value(enclosure).toObject().value(u"material"_s).toObject().value(u"conductive"_s).toBool();
                bonds.append(Object{{u"end"_s,end},{u"accessory"_s,target},{u"panel"_s,enclosure},{u"valid"_s,valid}});
                if(!valid)notes.append(Object{{u"resource"_s,id},{u"message"_s,u"Shield bond needs a shield and a routed contact with conductive hardware and panel."_s}});
            }
            Object receipt{{u"length_mm"_s,path.length},{u"nominal_length_mm"_s,model.value(u"nominal_length_mm"_s)},
                {u"minimum_bend_mm"_s,path.minRadius},{u"effective_minimum_mm"_s,mechanics.effectiveRadius},
                {u"tight_bend"_s,path.tight},{u"points_mm"_s,sequence},{u"controls_mm"_s,controls},{u"shield_bonds"_s,bonds},
                {u"length_mode"_s,s(routing,u"length_mode"_s)==u"fixed"?u"fixed"_s:u"variable"_s},
                {u"required_length_mm"_s,mechanics.required},{u"available_length_mm"_s,mechanics.restLength},
                {u"slack_mm"_s,mechanics.slack},{u"unplaced_slack_mm"_s,mechanics.remainingSlack},
                {u"shortfall_mm"_s,mechanics.shortfall},{u"elastic_extension_mm"_s,mechanics.stretch},
                {u"a_mm"_s,GXCable::xyzw(vertices.first())},{u"b_mm"_s,GXCable::xyzw(vertices.last())},
                {u"contacts"_s,contactReports},{u"all_contacts_registered"_s,completeContacts},
                {u"net"_s,s(routing,u"net"_s)},{u"bundle"_s,s(routing,u"bundle"_s)},{u"status"_s,u"registered"_s}};
            if(spec.contains(u"dc_ohm_per_m"_s))receipt.insert(u"dc_resistance_ohm"_s,path.length*spec.value(u"dc_ohm_per_m"_s).toDouble()/1000);
            routeReports.insert(id,receipt);
            if(mechanics.shortfall>.01)notes.append(Object{{u"resource"_s,id},{u"message"_s,u"Fixed-length cable is too short for the selected route."_s}});
            if(mechanics.remainingSlack>.01)notes.append(Object{{u"resource"_s,id},{u"message"_s,u"Some fixed-length cable slack still needs routing space."_s}});
            if(!completeContacts)notes.append(Object{{u"resource"_s,id},{u"message"_s,u"Some cable contacts are unassigned. The route shows the cable envelope."_s}});
            if(path.tight)notes.append(Object{{u"resource"_s,id},{u"message"_s,u"Cable bend is tighter than its declared routing radius."_s}});
        } catch(const std::exception &error) {
            const auto reason=QString::fromUtf8(error.what());
            routeReports.insert(id,Object{{u"status"_s,u"unresolved"_s},{u"reason"_s,reason}});
            notes.append(Object{{u"resource"_s,id},{u"message"_s,reason}});
        }
    }
    clearance::gather(panels,pick,objects,collisionBodies,true);
    clearance::gather(hardware,pick,objects,collisionBodies,true);
    clearance::gather(boards,pick,objects,collisionBodies,false);
    clearance::gather(parts,pick,objects,collisionBodies,true);
    clearance::gather(standardSolids,pick,objects,collisionBodies,true);
    const auto overlaps=clearance::compare(cableBodies,collisionBodies,objects);
    auto publish=[&](String name, const Mesh &mesh,String color,bool direct=false) {
        if(mesh.points.isEmpty()) return;
        auto filename=name+u".vtp"_s;
        QByteArray bytes=mesh.vtp();
        write(QDir(directory).filePath(filename),bytes);
        Object layer{{u"id"_s,name},{u"artifact"_s,filename},{u"format"_s,u"vtp"_s},{u"sha256"_s,digest(bytes)},
                     {u"color"_s,color},{u"opacity"_s,1.0},{u"line_width"_s,name==u"wiring"?2.0:1.0}};
        if (direct) layer.insert(u"color_array"_s,u"assembly_rgb"_s);
        if(name==u"editable-panels"||name==u"opening-edges") {
            layer.insert(u"role"_s,u"enclosure"_s);
            layer.insert(u"line_width"_s,2.0);
            if(name==u"editable-panels")layer.insert(u"opacity"_s,.35);
        }
        QSet<int> logicalCells(mesh.lineIds.begin(),mesh.lineIds.end());
        for(auto id:mesh.polygonIds)logicalCells.insert(id);
        auto orderedCells=logicalCells.values();
        std::sort(orderedCells.begin(),orderedCells.end());
        Array cells;
        for(auto id:orderedCells)cells.append(id);
        layer.insert(u"cells"_s,cells);
        if (mesh.polygonMask.contains(true)) layer.insert(u"mask_available"_s,true);
        layers.append(layer);
    };
    publish(u"boards"_s,boards,u"0.13;0.35;0.29"_s,true);
    publish(u"board-artwork"_s,artwork,u"0.72;0.58;0.34"_s,true);
    publish(u"components"_s,parts,u"0.87;0.66;0.32"_s,true);
    publish(u"wiring"_s,wires,u"0.36;0.74;0.95"_s);
    publish(u"cable-routes"_s,cables,u"0.32;0.6;0.8"_s,true);
    publish(u"editable-panels"_s,panels,u"0.55;0.60;0.66"_s,true);
    publish(u"opening-edges"_s,apertures,u"0.74;0.57;0.30"_s,true);
    publish(u"cable-hardware"_s,hardware,u"0.65;0.59;0.48"_s,true);
    if(padOnly) for(auto p=missingPackages.begin();p!=missingPackages.end();++p) {
        notes.append(Object{{u"resource"_s,p.key().isEmpty()?u"Unspecified footprint"_s:p.key()},
            {u"message"_s,u"%1 placements show pads only. Package geometry or terminal registration is unavailable."_s.arg(p.value())}});
    }
    Object frames; for(auto i=objectFrames.cbegin();i!=objectFrames.cend();++i)frames.insert(i.key(),xyzMatrix(i.value()));
    return {{u"schema"_s,u"gxtxt.assembly_scene.v1"_s},{u"layers"_s,layers},{u"pick"_s,pick},{u"items"_s,items},{u"diagnostics"_s,notes},
        {u"connection_points"_s,anchors},{u"cable_routes"_s,routeReports},
        {u"mechanical_items"_s,mechanicalItems},{u"interferences"_s,overlaps},{u"unchecked_geometry"_s,uncheckedGeometry},
        {u"object_frames"_s,frames},
        {u"models"_s,Object{{u"nominal"_s,nominalBodies},{u"linked"_s,nativeBodies},{u"pads_only"_s,padOnly}}}};
}
}
