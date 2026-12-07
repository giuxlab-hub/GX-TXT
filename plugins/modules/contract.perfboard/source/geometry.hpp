// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "model.hpp"
#include "../../contract.cable/source/cable.hpp"
#include <QTextStream>
#define GXTXT_PACKAGE_EMBEDDED
#include "../../domain.electronics/native/package.cpp"
#undef GXTXT_PACKAGE_EMBEDDED

namespace perf {
constexpr double tau=2*std::numbers::pi;
inline const QColor Cu(186,106,65), solder(177,185,196), pinColor(196,164,101), brass(192,148,73), nylon(232,224,208);
struct Mesh {
    struct Face {QList<Vec> vertices;int cell;QColor color;};
    QList<Face> faces;
    void face(QList<Vec> points,int id,const QColor &color) {faces.append({std::move(points),id,color});}
    void tube(QList<Vec> points,double radius,int id,const QColor &color) {
        QList<Vec> clean;
        for(auto point:points) if(clean.empty()||GXCable::norm(GXCable::sub(clean.back(),point))>1.e-6) clean.append(point);
        if(clean.size()<2) return;
        GXCable::tube(clean,radius,[&](QList<Vec> p){face(std::move(p),id,color);});
    }
    void box(Vec a,Vec b,int id,const QColor &color,double radians=0.,Vec origin={}) {
        QList<Vec> p{{a[0],a[1],a[2]},{b[0],a[1],a[2]},{b[0],b[1],a[2]},{a[0],b[1],a[2]},
            {a[0],a[1],b[2]},{b[0],a[1],b[2]},{b[0],b[1],b[2]},{a[0],b[1],b[2]}};
        if(radians!=0.) for(auto &v:p) {
            double x=v[0]-origin[0],y=v[1]-origin[1];
            v[0]=origin[0]+x*std::cos(radians)-y*std::sin(radians);
            v[1]=origin[1]+x*std::sin(radians)+y*std::cos(radians);
        }
        for(const auto &side:{QList<int>{3,2,1,0},{4,5,6,7},{0,1,5,4},{1,2,6,5},{2,3,7,6},{3,0,4,7}}) {
            QList<Vec> vertices;
            for(int i:side) vertices.append(p[i]);
            face(vertices,id,color);
        }
    }
    void ring(Vec center,double inner,double outer,double bottom,double top,int id,const QColor &color,bool square=false,int sides=12) {
        auto at=[&](double r,int i,double z,bool rect) {
            const double a=tau*i/sides+tau/8.;
            const double dx=std::cos(a),dy=std::sin(a);
            const double d=rect?r/std::max(std::abs(dx),std::abs(dy)):r;
            return Vec{center[0]+d*dx,center[1]+d*dy,z};
        };
        for(int i=0;i<sides;++i) {
            const int j=(i+1)%sides;
            const auto o0=at(outer,i,bottom,square),o1=at(outer,j,bottom,square);
            const auto O0=at(outer,i,top,square),O1=at(outer,j,top,square);
            const auto i0=at(inner,i,bottom,false),i1=at(inner,j,bottom,false);
            const auto I0=at(inner,i,top,false),I1=at(inner,j,top,false);
            face({o0,i0,i1,o1},id,color);face({I0,O0,O1,I1},id,color);
            face({i0,I0,I1,i1},id,color);if(!square) face({o0,o1,O1,O0},id,color);
        }
    }
    QByteArray vtp() const {
        QByteArray bytes; QTextStream out(&bytes);
        qsizetype count=0;
        for(const auto &face:faces) count+=face.vertices.size();
        out << "<?xml version=\"1.0\"?><VTKFile type=\"PolyData\" version=\"0.1\" byte_order=\"LittleEndian\"><PolyData><Piece NumberOfPoints=\""
            << count << "\" NumberOfVerts=\"0\" NumberOfLines=\"0\" NumberOfStrips=\"0\" NumberOfPolys=\"" << faces.size()
            << "\"><Points><DataArray type=\"Float64\" NumberOfComponents=\"3\" format=\"ascii\">";
        out.setRealNumberPrecision(13);
        for(const auto &face:faces) for(auto p:face.vertices) out<<p[0]<<' '<<p[1]<<' '<<p[2]<<' ';
        out<<"</DataArray></Points><Polys><DataArray type=\"Int64\" Name=\"connectivity\" format=\"ascii\">";
        for(qsizetype i=0;i<count;++i) out<<i<<' ';
        out<<"</DataArray><DataArray type=\"Int64\" Name=\"offsets\" format=\"ascii\">";
        qsizetype offset=0;
        for(const auto &face:faces){offset+=face.vertices.size();out<<offset<<' ';}
        out<<"</DataArray></Polys><CellData><DataArray type=\"Int32\" Name=\"logical_cell_id\" format=\"ascii\">";
        for(const auto &face:faces) out<<face.cell<<' ';
        out<<"</DataArray><DataArray type=\"Float32\" Name=\"perfboard_rgb\" NumberOfComponents=\"3\" format=\"ascii\">";
        out.setRealNumberPrecision(6);
        for(const auto &face:faces) out<<face.color.redF()<<' '<<face.color.greenF()<<' '<<face.color.blueF()<<' ';
        out<<"</DataArray></CellData></Piece></PolyData></VTKFile>";out.flush();
        return bytes;
    }
};
inline Vec shifted(Vec p,double z){p[2]+=z;return p;}
inline void substrate(Mesh &mesh,const Board &b,int cellOffset) {
    const auto finish=b.color;
    const double half=b.pitch/2.;
    // Every pad cell shares the same square edges with its neighbours, with
    // real open bores through the substrate and copper annuli on the underside.
    for(int row=0;row<b.rows;++row) for(int col=0;col<b.columns;++col) {
        const int index=b.cell(row,col), logical=cellOffset+index+1;
        const Vec p=b.center(index);
        const bool mounting=b.mount.contains(index);
        const double drill=mounting?std::min(1.1,half-.1):b.hole/2.;
        mesh.ring(p,drill,half,b.z-b.thickness,b.z,logical,finish,true,12);
        if(!mounting) mesh.ring(p,drill,b.pad/2.,b.z-b.thickness-b.copper,b.z-b.thickness,logical,Cu);
    }
    // Outside walls only. Interior tiled faces have shared edges.
    const double x=(b.columns-.5)*b.pitch,y=(b.rows-.5)*b.pitch,z=b.z-b.thickness;
    const Vec aa{-half,-half,z},ab{x,-half,z},ac{x,y,z},ad{-half,y,z};
    for(auto line:{std::pair{aa,ab},std::pair{ab,ac},std::pair{ac,ad},std::pair{ad,aa}})
        mesh.face({line.first,line.second,shifted(line.second,b.thickness),shifted(line.first,b.thickness)},0,finish.darker(125));
}
inline void joint(Mesh &mesh,Vec p,double x,double height,int id) {
    mesh.ring(p,.12,x,p[2]-height*.2,p[2],id,solder, false,12);
    mesh.tube({shifted(p,-height),p},x*.53,id,solder);
}
struct PartPose {
    Vec midpoint, origin;
    double angle, side;
};
inline PartPose partPose(const Model &model,const Object &part) {
    const auto holes=model.terminals(part);
    const auto &b=model.boards[holes.front().board];
    const double side=text(part,u"side"_s)==u"bottom"?-1.:1.;
    const auto front=b.center(holes.front().index),back=b.center(holes.back().index);
    const Vec mid=GXCable::mul(GXCable::add(front,back),.5);
    double angle=holes.size()>1?std::atan2(back[1]-front[1],back[0]-front[0]):0.;
    const auto terminals=array(part,u"terminals"_s);
    Vec origin=mid;
    bool located=true;
    Vec a{},q{};
    for(qsizetype i=0;i<holes.size();++i) {
        const auto pin=terminals[i].toObject();
        if(!pin.contains(u"position_mm"_s)) {located=false;break;}
        auto local=vector(pin.value(u"position_mm"_s));local[1]*=side;
        a=GXCable::add(a,local);
        q=GXCable::add(q,b.center(holes[i].index));
    }
    // Fit a planar rigid body datum to the physical terminal pattern. Any
    // residual XY offsets are absorbed by the custom formed leads below.
    if(located) {
        a=GXCable::mul(a,1./holes.size());q=GXCable::mul(q,1./holes.size());
        double dot=0.,cross=0.;
        for(qsizetype i=0;i<holes.size();++i) {
            auto local=vector(terminals[i].toObject().value(u"position_mm"_s));local[1]*=side;
            const auto nominal=GXCable::sub(local,a);
            const auto actual=GXCable::sub(b.center(holes[i].index),q);
            dot+=nominal[0]*actual[0]+nominal[1]*actual[1];
            cross+=nominal[0]*actual[1]-nominal[1]*actual[0];
        }
        angle=std::atan2(cross,dot);
        origin={q[0]-std::cos(angle)*a[0]+std::sin(angle)*a[1],
                q[1]-std::sin(angle)*a[0]-std::cos(angle)*a[1],b.z};
    }

    return {mid,origin,angle,side};
}
inline void physicalPart(Mesh &mesh,const Model &model,const Object &part,int partId=0,bool ghost=false) {
    const auto holes=model.terminals(part);
    const auto &b=model.boards[holes.front().board];
    const auto [mid,origin,angle,side]=partPose(model,part);
    const double surface=b.z-(side<0?b.thickness:0.);
    const Vec size=part.contains(u"body_mm"_s)?vector(part.value(u"body_mm"_s)):Vec{};
    const auto form=text(part,u"form"_s);
    const double radius=part.value(u"lead_mm"_s).toDouble(.52)/2.;
    const auto terminals=array(part,u"terminals"_s);
    const double mount=surface+side*.7;
    const bool mounted=part.contains(u"mount"_s);
    const auto color=form==u"led"?QColor(186,45,43):form==u"axial"?QColor(213,183,120):QColor(41,49,60);
    if(part.value(u"package_recipe"_s).isObject()) {
        auto recipe=part.value(u"package_recipe"_s).toObject();
        const bool dip=recipe.value(u"layout"_s)==u"dip"_s &&
            recipe.value(u"body_style"_s).toString()!=u"adapter"_s;
        if(dip) recipe.insert(u"body_style"_s,u"dip"_s);
        GXPackage::Mesh body;
        GXPackage::generate(recipe,{},&body);
        const auto dimensions=recipe.value(u"parameters_mm"_s).toObject();
        const double leadBase=dimensions.value(u"standoff"_s).toDouble();
        const double leadThickness=dimensions.value(u"lead_thickness"_s).toDouble();
        body.visit([&](const auto &vertices,int group,int) {
            if(group==1) {
                // Keep the molded DIP's horizontal metal shoulders. Its
                // vertical legs are formed separately to meet the board.
                if(!dip) return;
                double left=vertices.first().y, right=left;
                for(const auto &point:vertices) {
                    if(point.z<leadBase-1.e-6) return;
                    left=std::min(left,point.y);right=std::max(right,point.y);
                }
                if(right-left<=leadThickness+.01) return;
            }
            QList<Vec> transformed;
            for(const auto &point:vertices)
                transformed.append({origin[0]+std::cos(angle)*point.x-side*std::sin(angle)*point.y,
                    origin[1]+std::sin(angle)*point.x+side*std::cos(angle)*point.y,mount+side*point.z});
            const auto rgb=body.colorForPart(group);
            const auto tint=ghost?QColor(91,204,182):mounted?QColor::fromRgbF(rgb[0],rgb[1],rgb[2]):
                group==2?QColor(109,120,143):group==3?pinColor:color;
            mesh.face(transformed,partId,tint);
        });
    } else if(size[2]>0 && form==u"led") {
        Vec point=mid;point[2]=mount;
        mesh.ring(point,.02,size[1]/2.,mount,mount+size[2]*.11,partId,color, false,20);
        mesh.tube({shifted(point,size[2]*.11),shifted(point,size[2]*.78),shifted(point,size[2]*.94)},size[1]*.43,partId,color);
        mesh.tube({shifted(point,size[2]*.92),shifted(point,size[2])},size[1]*.30,partId,color.lighter(115));
    } else if(size[2]>0 && form==u"axial") {
        const Vec dir{std::cos(angle),std::sin(angle),0};
        auto p=mid;p[2]=mount+size[2]/2.;
        const Vec end=GXCable::mul(dir,size[0]/2.);
        mesh.tube({GXCable::sub(p,end),GXCable::add(p,end)},size[1]/2.,partId,color);
        for(const auto &[shift,tint]:{std::pair{-.29,QColor(122,64,33)},std::pair{-.13,QColor(228,132,34)},
                 std::pair{.03,QColor(113,64,39)},std::pair{.34,QColor(182,140,56)}}) {
            const auto a=GXCable::add(p,GXCable::mul(dir,(shift-.035)*size[0]));
            const auto c=GXCable::add(p,GXCable::mul(dir,(shift+.035)*size[0]));
            mesh.tube({a,c},size[1]/2.+.012,partId,tint);
        }
    } else if(size[2]>0) {
        mesh.box({mid[0]-size[0]/2.,mid[1]-size[1]/2.,mount},
                 {mid[0]+size[0]/2.,mid[1]+size[1]/2.,mount+size[2]},partId,color,angle,mid);
    }
    for(qsizetype i=0;i<holes.size();++i) {
        const auto &h=holes[i];auto target=b.center(h.index);target[2]=surface;
        Vec source=shifted(target,side*1.3);
        if(mounted && form==u"axial") {
            const auto parameters=part.value(u"package_recipe"_s).toObject().value(u"parameters_mm"_s).toObject();
            const auto base=std::max(parameters.value(u"standoff"_s).toDouble(),radius*2);
            source={mid[0]+std::cos(angle)*size[0]*(i==0?-.5:.5),
                    mid[1]+std::sin(angle)*size[0]*(i==0?-.5:.5),mount+side*(base+size[1]/2.)};
        } else if(terminals[i].toObject().contains(u"position_mm"_s)) {
            auto local=vector(terminals[i].toObject().value(u"position_mm"_s));local[1]*=side;
            source={origin[0]+std::cos(angle)*local[0]-std::sin(angle)*local[1],
                    origin[1]+std::sin(angle)*local[0]+std::cos(angle)*local[1],mount+side*(std::max(0.,local[2])+.5)};
        } else if(form==u"axial") {
            source={mid[0]+std::cos(angle)*size[0]*(i==0?-.5:.5),mid[1]+std::sin(angle)*size[0]*(i==0?-.5:.5),mount+size[2]/2.};
        }
        const Vec bend=shifted(target,side*.55),tip=shifted(target,-side*(b.thickness+1.0));
        const int logical=ghost?0:h.node+1;
        if(mounted && form==u"axial") {
            // Keep the emerging lead horizontal before bending into the hole.
            const auto exit=Vec{(source[0]+target[0])/2,(source[1]+target[1])/2,source[2]};
            mesh.tube({source,exit,shifted(target,source[2]-target[2]-side*radius*2),bend,tip},radius,logical,pinColor);
        } else mesh.tube({source,bend,tip},radius,logical,pinColor);
        if(!ghost) {
            const auto face=shifted(target,-side*(b.thickness+b.copper+.025));
            if(side>0) joint(mesh,face,std::min(.82,b.pad/2.),.57,logical);
            else {
                Mesh fillet;
                joint(fillet,face,std::min(.82,b.pad/2.),.57,logical);
                for(auto &facet:fillet.faces) {
                    for(auto &point:facet.vertices) point[2]=2*face[2]-point[2];
                    std::reverse(facet.vertices.begin(),facet.vertices.end());
                    mesh.face(std::move(facet.vertices),facet.cell,facet.color);
                }
            }
        }
    }
}
inline QList<Vec> routeControls(const Model &model,const Object &edge) {
    const auto a=model.hole(text(edge,u"a"_s)),b=model.hole(text(edge,u"b"_s));
    const auto &low=model.boards[a.board],&high=model.boards[b.board];
    const auto kind=text(edge,u"kind"_s);
    const auto p=low.center(a.index,-low.thickness-low.copper-.18);
    const auto q=high.center(b.index,-high.thickness-high.copper-.18);
    QList<Vec> points{p};
    for(const auto &point:edge.value(u"path_mm"_s).toArray()) points.append(vector(point));
    if(points.size()==1 && (kind==u"insulated"||kind==u"cable")) {
        const double clearance=std::max(2.4,edge.value(u"jacket_mm"_s).toDouble()+1.3);
        points.append(shifted(p,-clearance));
        if(a.board!=b.board) {
            const double x=std::max(low.columns*low.pitch,high.columns*high.pitch)+clearance;
            points.append({x,p[1],p[2]-clearance});points.append({x,q[1],q[2]-clearance});
        }
        points.append(shifted(q,-clearance));
    }
    points.append(q);
    return points;
}
inline GXCable::Path route(const Model &model,const Object &edge) {
    auto points=routeControls(model,edge);
    QList<Vec> distinct;
    for(const auto &point:points)
        if(distinct.empty()||GXCable::norm(GXCable::sub(distinct.back(),point))>1.e-6) distinct.append(point);
    const auto kind=text(edge,u"kind"_s);
    const double radius=kind==u"cable"?edge.value(u"bend_mm"_s).toDouble():
        kind==u"insulated"?std::sqrt(edge.value(u"area_mm2"_s).toDouble()/std::numbers::pi)
             +edge.value(u"jacket_mm"_s).toDouble():0.;
    return GXCable::route(distinct,radius);
}
inline void conductors(Mesh &mesh,const Model &model) {
    QSet<QString> cuts;
    for(const auto &raw:array(model.data,u"cuts"_s)) cuts.insert(model.canonical(model.hole(raw.toString())));
    for(int i=0;i<model.boards.size();++i) {
        const auto &b=model.boards[i];const double z=b.z-b.thickness;
        for(int r=0;r<b.rows;++r) if(b.strip(r)) for(int c=0;c+1<b.columns;++c) {
            const int p=b.cell(r,c);
            if(b.mount.contains(p)||b.mount.contains(p+1)||cuts.contains(model.key(i,p))) continue;
            const auto a=b.center(p),d=b.center(p+1);
            mesh.box({a[0],a[1]-b.pad*.30,z-b.copper},{d[0],d[1]+b.pad*.30,z-.001},0,Cu);
        }
    }
    for(const auto &raw:array(model.data,u"links"_s)) {
        const auto edge=raw.toObject();const auto kind=text(edge,u"kind"_s);
        const auto points=route(model,edge).points;
        const auto a=model.hole(text(edge,u"a"_s)),b=model.hole(text(edge,u"b"_s));
        double radius=kind==u"solder"?.42:std::sqrt(edge.value(u"area_mm2"_s).toDouble()/std::numbers::pi);
        auto color=kind==u"solder"||text(edge,u"material"_s)==u"lead offcut"?solder:Cu;
        if(kind==u"insulated"||kind==u"cable") {
            const double core=radius;
            radius=kind==u"cable"?std::max(core,edge.value(u"outside_mm"_s).toDouble()/2.):core+edge.value(u"jacket_mm"_s).toDouble();
            color=QColor(text(edge,u"color"_s));
            QList<Vec> jacketed=points;
            if(jacketed.size()>2) {
                jacketed.front()=GXCable::add(points[0],GXCable::mul(GXCable::unit(GXCable::sub(points[1],points[0])),.85));
                jacketed.back()=GXCable::add(points.back(),GXCable::mul(GXCable::unit(GXCable::sub(points[points.size()-2],points.back())),.85));
            }
            mesh.tube(points,core,0,Cu);
            mesh.tube(jacketed,radius,0,color);
        } else mesh.tube(points,radius,0,color);
        joint(mesh,points.front(),.8,.54,a.node+1);joint(mesh,points.back(),.8,.54,b.node+1);
    }
}
inline void hardware(Mesh &mesh,const Model &model) {
    const auto metal=text(model.data,u"standoffs"_s);
    if(metal==u"none") return;
    const auto color=metal==u"brass"?brass:nylon;
    for(int i=1;i<model.boards.size();++i) {
        const auto &low=model.boards[i-1],&high=model.boards[i];
        auto corners=low.mount.values();
        std::sort(corners.begin(),corners.end());
        for(int index:corners) {
            const auto p=low.center(index);
            mesh.ring(p,1.02,2.4,low.z,high.z-high.thickness,0,color,false,6);
            mesh.ring(p,1.03,2.22,low.z-low.thickness-.38,low.z-low.thickness,0,solder,false,20);
            mesh.ring(p,1.03,2.22,high.z,high.z+.38,0,solder,false,20);
            mesh.ring(p,.52,1.82,low.z-low.thickness-1.6,low.z-low.thickness-.38,0,solder,false,6);
            mesh.ring(p,.58,1.79,high.z+.38,high.z+1.7,0,solder,false,18);
            mesh.tube({{p[0],p[1],low.z-low.thickness-1.85},{p[0],p[1],low.z+2.25}},.94,0,solder);
            mesh.tube({{p[0],p[1],high.z-high.thickness-2.2},{p[0],p[1],high.z+1.6}},.94,0,solder);
        }
    }
}
}
