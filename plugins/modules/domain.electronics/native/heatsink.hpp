// SPDX-License-Identifier: GPL-3.0-only
namespace HeatSink {

constexpr int body = 23, contact = 24, copper = 25, fastener = 26, housing = 27, rotor = 28;
constexpr double tau = 2 * std::numbers::pi;

struct Hole { double x, y, radius, halfSlot=0; };
struct Tile { double left, right, bottom, top; };

// A rectangular prism with a cylindrical bore. Include the corner angles so
// the outside faces retain exact square corners when triangulated.
inline void boredPlate(Mesh &mesh, const Tile &tile, const Hole &hole,
                       double z, double height, int part) {
    QList<double> angles;
    for (int i=0; i<48; ++i) angles.append(i*tau/48);
    if(hole.halfSlot>0) {
        const double a=std::atan2(hole.halfSlot,hole.radius);
        for(double direction:{a,-a,std::numbers::pi-a,std::numbers::pi+a}) angles.append(direction+tau);
    }
    for (double x : {tile.left,tile.right}) for (double y : {tile.bottom,tile.top})
        angles.append(std::atan2(y-hole.y,x-hole.x)+tau);
    for (auto &angle : angles) angle=std::fmod(angle,tau);
    std::sort(angles.begin(),angles.end());
    angles.erase(std::unique(angles.begin(),angles.end(),
        [](double a,double b){return std::abs(a-b)<1e-10;}),angles.end());
    const auto ring=[&](double angle,double level,bool outside) {
        const double x=std::cos(angle), y=std::sin(angle);
        double radius=hole.radius;
        if(!outside && hole.halfSlot>0) {
            if(std::abs(y)*hole.radius<=std::abs(x)*hole.halfSlot) radius=hole.radius/std::abs(x);
            else radius=hole.halfSlot*std::abs(y)+std::sqrt(std::max(0.,hole.radius*hole.radius-
                             hole.halfSlot*hole.halfSlot*x*x));
        }
        if (outside) {
            radius=std::min(x>0 ? (tile.right-hole.x)/x : (tile.left-hole.x)/x,
                            y==0 ? INFINITY :
                            (y>0 ? (tile.top-hole.y)/y : (tile.bottom-hole.y)/y));
        }
        return Point{hole.x+x*radius,hole.y+y*radius,level};
    };
    for (qsizetype i=0; i<angles.size(); ++i) {
        const double a=angles[i], b=angles[(i+1)%angles.size()], top=z+height;
        const auto ia=ring(a,z,false), ib=ring(b,z,false);
        const auto oa=ring(a,z,true), ob=ring(b,z,true);
        const auto ita=ring(a,top,false), itb=ring(b,top,false);
        const auto ota=ring(a,top,true), otb=ring(b,top,true);
        mesh.face({ita,ota,otb,itb},part);
        mesh.face({ib,ob,oa,ia},part);
        mesh.face({oa,ob,otb,ota},part);
        mesh.face({ia,ita,itb,ib},part);
    }
}

inline void base(Mesh &mesh,double width,double depth,double z,double height,
                 int part,const QList<Hole> &holes) {
    if (holes.isEmpty()) {
        mesh.box({0,0,z+height/2},{width,depth,height},part);
        return;
    }
    QList<double> xs, ys;
    for (auto hole : holes) {
        if (!xs.contains(hole.x)) xs.append(hole.x);
        if (!ys.contains(hole.y)) ys.append(hole.y);
    }
    std::sort(xs.begin(),xs.end());
    std::sort(ys.begin(),ys.end());
    const auto tileLimit=[](const QList<double> &points,qsizetype index,double edge) {
        return index>=0 && index+1<points.size() ? (points[index]+points[index+1])/2 : edge;
    };
    for (qsizetype i=0; i<xs.size(); ++i) for (qsizetype j=0; j<ys.size(); ++j) {
        Tile tile{tileLimit(xs,i-1,-width/2),tileLimit(xs,i,width/2),
                  tileLimit(ys,j-1,-depth/2),tileLimit(ys,j,depth/2)};
        const auto hole=std::find_if(holes.begin(),holes.end(),[&](Hole h){return h.x==xs[i]&&h.y==ys[j];});
        if (hole==holes.end()) {
            mesh.box({(tile.left+tile.right)/2,(tile.bottom+tile.top)/2,z+height/2},
                     {tile.right-tile.left,tile.top-tile.bottom,height},part);
            continue;
        }
        if (hole->radius>=std::min(hole->x-tile.left,tile.right-hole->x) ||
            hole->radius+hole->halfSlot>=std::min(hole->y-tile.bottom,tile.top-hole->y))
            throw std::runtime_error("Heat sink bores overlap or reach the base edge");
        boredPlate(mesh,tile,*hole,z,height,part);
    }
}

inline void pipe(Mesh &mesh,double y,double span,double radius,double bottom,double top) {
    const double bend=span/2;
    QList<std::array<double,4>> stations{{-bend,top,-1,0}};
    for (int i=0; i<=24; ++i) {
        const double a=std::numbers::pi+i*std::numbers::pi/24;
        stations.append({bend*std::cos(a),bottom+bend*(1+std::sin(a)),std::cos(a),std::sin(a)});
    }
    stations.append({bend,top,1,0});
    const auto ring=[&](qsizetype station,int i) {
        const auto [x,z,nx,nz]=stations[station];
        const double a=i*tau/24;
        return Point{x+radius*nx*std::cos(a),y+radius*std::sin(a),z+radius*nz*std::cos(a)};
    };
    QList<Point> first,last;
    for (int i=0; i<24; ++i) {
        first.append(ring(0,i));
        last.prepend(ring(stations.size()-1,i));
        for (qsizetype j=1; j<stations.size(); ++j)
            mesh.face({ring(j-1,i),ring(j,i),ring(j,i+1),ring(j-1,i+1)},copper);
    }
    mesh.face(first,copper);
    mesh.face(last,copper);
}

#include "heatsink_fan.hpp"

inline void fin(Mesh &mesh,double x,double y,double length,double thick,double baseHeight,double h) {
    // Bevel the extrusion fin tips at the free edge.
    const double ht=h-baseHeight,tip=std::min({thick*.2,.35,ht*.25});
    const double bottomZ=h-tip;
    mesh.box({x,y,baseHeight+(ht-tip)/2},{thick,length,ht-tip},body);
    mesh.face({{x-thick/2,y-length/2,bottomZ},{x+thick/2,y-length/2,bottomZ},
               {x+thick*.3,y-length/2,h},{x-thick*.3,y-length/2,h}},body);
    mesh.face({{x+thick/2,y+length/2,bottomZ},{x-thick/2,y+length/2,bottomZ},
               {x-thick*.3,y+length/2,h},{x+thick*.3,y+length/2,h}},body);
    mesh.face({{x-thick/2,y+length/2,bottomZ},{x-thick/2,y-length/2,bottomZ},
               {x-thick*.3,y-length/2,h},{x-thick*.3,y+length/2,h}},body);
    mesh.face({{x+thick/2,y-length/2,bottomZ},{x+thick/2,y+length/2,bottomZ},
               {x+thick*.3,y+length/2,h},{x+thick*.3,y-length/2,h}},body);
    mesh.face({{x-thick*.3,y-length/2,h},{x+thick*.3,y-length/2,h},
               {x+thick*.3,y+length/2,h},{x-thick*.3,y+length/2,h}},body);
}

#include "heatsink_construction.hpp"

inline Object build(const Object &recipe,Mesh &mesh) {
    const auto p=recipe.value("parameters_mm").toObject();
    const auto style=recipe.value("heatsink_style").toString();
    if(style=="construction")return buildConstruction(recipe,mesh);
    const auto l=dimension(p,"body_length"), w=dimension(p,"body_width"), h=dimension(p,"body_height");
    const auto baseHeight=dimension(p,"base_thickness"), thick=dimension(p,"fin_thickness");
    const auto count=dimension(p,"fin_count"), clearance=dimension(p,"mount_clearance",0);
    if (std::min({l,w,h,baseHeight,thick})<=0 || baseHeight>=h ||
        count<2 || count>120 || count!=std::floor(count) || clearance*2>=w)
        throw std::runtime_error("Invalid heat sink geometry dimensions");
    const auto tint=recipe.value("body_rgb").toArray();
    if (tint.size()!=3 || std::any_of(tint.begin(),tint.end(),[](auto n){return !n.isDouble() || n.toDouble()<0 || n.toDouble()>1;}))
        throw std::runtime_error("Heat sink body RGB channels must be between zero and one");
    mesh.setPartColor(body,{tint[0].toDouble(),tint[1].toDouble(),tint[2].toDouble()});
    const int basePart=recipe.value("copper_base").toBool()?copper:body;
    QList<Hole> holes;
    for (const auto fixing : recipe.value("fixing_points").toArray()) {
        const auto row=fixing.toObject();
        const auto kind=row.value("kind").toString();
        const auto pos=row.value("position_mm").toArray();
        const double d=row.value("diameter_mm").toDouble();
        if (kind=="pcb_pin" || kind=="stud") {
            const double x=pos[0].toDouble(), y=pos[1].toDouble(), length=row.value("length_mm").toDouble();
            if (pos.size()!=3 || d<=0 || length<=0 || pos[2].toDouble()!=0 ||
                std::abs(x)+d/2>=l/2 || std::abs(y)+d/2>=w/2)
                throw std::runtime_error("Invalid projecting heatsink fixing");
            mesh.cylinder({x,y,-length/2},d/2,length,false,fastener);
        }
        if (kind!="through_hole") continue;
        if (pos.size()!=3 || d<=0 || pos[2].toDouble()!=0)
            throw std::runtime_error("Heat sink bore must intersect the z=0 mounting plane");
        const auto x=pos[0].toDouble(),y=pos[1].toDouble();
        if (std::any_of(holes.begin(),holes.end(),[&](Hole a){return a.x==x&&a.y==y;}))
            throw std::runtime_error("Heat sink bores share a centre");
        holes.append({x,y,d/2});
    }
    const double shoe=std::min(.45,baseHeight*.18);
    base(mesh,l,w,0,shoe,recipe.value("copper_base").toBool()?copper:contact,holes);
    base(mesh,l,w,shoe,baseHeight-shoe,basePart,holes);
    if (style=="parallel_fins" || style=="crosscut_fins") {
        const auto pitch=(l-thick)/count;
        if (pitch<=thick) throw std::runtime_error("Heat sink fins overlap");
        for (int i=0; i<count; ++i) {
            const double x=(i-(count-1)/2)*pitch;
            const bool segmented=style=="crosscut_fins";
            const int segments=segmented?3:1;
            const double run=(w-2*clearance)/segments;
            for (int s=0; s<segments; ++s) {
                const double y=(s-(segments-1)/2.)*run;
                const double length=segmented?run*.9:run;
                QList<std::pair<double,double>> intervals{{y-length/2,y+length/2}};
                for (auto hole : holes) {
                    const double keepOut=hole.radius+.8;
                    if (std::abs(x-hole.x)>keepOut+thick/2) continue;
                    QList<std::pair<double,double>> remaining;
                    for (const auto &[start,end] : intervals) {
                        if (end<=hole.y-keepOut || start>=hole.y+keepOut) {
                            remaining.append({start,end});
                        } else {
                            if (start<hole.y-keepOut) remaining.append({start,hole.y-keepOut});
                            if (end>hole.y+keepOut) remaining.append({hole.y+keepOut,end});
                        }
                    }
                    intervals=std::move(remaining);
                }
                for (const auto &[start,end] : intervals)
                    fin(mesh,x,(start+end)/2,end-start,thick,baseHeight,h);
            }
        }
    } else if (style=="pin_fins") {
        const int rows=std::max(2,static_cast<int>(std::round(count*(w-2*clearance)/l)));
        if (thick>=std::min(l/count,(w-2*clearance)/rows) || rows*count>650)
            throw std::runtime_error("Invalid pin-fin pitch or array");
        for (int i=0; i<count; ++i) for (int j=0; j<rows; ++j) {
            const double x=(i-(count-1)/2)*l/count,y=(j-(rows-1)/2.)*(w-2*clearance)/rows;
            if (std::any_of(holes.begin(),holes.end(),[&](Hole hole) {
                    return std::hypot(hole.x-x,hole.y-y)<hole.radius+thick/2+.8;
                })) continue;
            mesh.cylinder({x,y,(baseHeight+h)/2},thick/2,h-baseHeight,false,body);
        }
    } else if (style=="heatpipe_stack") {
        const auto d=dimension(p,"pipe_diameter"), span=l*.57;
        const double finStart=baseHeight+span/2+d;
        const double pitch=(h-finStart-thick)/(count-1);
        if (d<=0 || w/4<=d || pitch<=thick)
            throw std::runtime_error("Invalid heat-pipe and fin-stack clearances");
        QList<Hole> penetrations;
        for (int i=-1; i<=1; ++i) {
            const double y=i*w/4;
            pipe(mesh,y,span,d/2,baseHeight+d/2,h);
            for (double x : {-span/2,span/2}) penetrations.append({x,y,d*.49});
        }
        for (int i=0; i<count; ++i) base(mesh,l,w,finStart+i*pitch,thick,body,penetrations);
    } else throw std::runtime_error("Unknown heat sink geometry style");
    const auto fanSize=dimension(p,"fan_width",0), fanHeight=dimension(p,"fan_thickness",0);
    if (fanSize>0 || fanHeight>0) {
        if (fanSize<8 || fanHeight<2 || fanSize>std::min(l,w))
            throw std::runtime_error("Fan envelope exceeds the supporting heat sink");
        fan(mesh,fanSize,fanHeight,h);
    }
    Object result=recipe;
    result.insert("terminals",Array{});
    result.insert("coordinate_system","Millimetres; right-handed; z=0 is the component contact plane; +z toward the fins.");
    result.insert("representation","Nominal visualization geometry. Mounting interfaces are explicit; thermal performance is separate.");
    result.insert("part_roles",Object{{"23","fin_body"},{"24","contact_surface"},{"25","copper"},
                 {"26","fan_fastener"},{"27","fan_frame"},{"28","fan_blades"},{"29","fan_hub"},
                 {"30","fan_cap"},{"31","fan_motor"},{"32","fan_supports"}});
    if(fanSize>0)
        result["fan_regions"]=Array{Object{{"id","fan"},{"impeller_id","fan.impeller"},{"stationary_id","fan.stationary"},{"axis",Array{0,0,1}},{"origin_mm",Array{0,0,h}},
            {"impeller",Array{fanBlade,fanHub,fanCap}},{"frame",Array{fanFrame}},
            {"motor",Array{fanMotor}},{"supports",Array{fanBrace}}}};
    return result;
}
}
