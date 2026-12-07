// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QJsonArray>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QStringList>
#include <array>
#include <algorithm>
#include <cmath>
#include <limits>
#include <numbers>
#include <stdexcept>

namespace GXCable {
using Object=QJsonObject;
using Array=QJsonArray;
using Vec=std::array<double,3>;
using namespace Qt::StringLiterals;

inline void check(bool valid,const QString &message) {
    if(!valid) throw std::invalid_argument(message.toStdString());
}
inline double real(const QJsonValue &value,const QString &label,double low,double high) {
    const auto n=value.toDouble(std::numeric_limits<double>::quiet_NaN());
    check(std::isfinite(n)&&n>=low&&n<=high,u"Invalid "_s+label);
    return n;
}
inline QString text(const Object &record,const QString &key) {
    const auto value=record.value(key).toString().trimmed();
    check(!value.isEmpty()&&value.size()<=256,u"Enter "_s+key);
    return value;
}
inline Vec add(Vec a,Vec b){return {a[0]+b[0],a[1]+b[1],a[2]+b[2]};}
inline Vec sub(Vec a,Vec b){return {a[0]-b[0],a[1]-b[1],a[2]-b[2]};}
inline Vec mul(Vec a,double b){return {a[0]*b,a[1]*b,a[2]*b};}
inline double dot(Vec a,Vec b){return a[0]*b[0]+a[1]*b[1]+a[2]*b[2];}
inline Vec cross(Vec a,Vec b){return {a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]};}
inline double norm(Vec a){return std::hypot(a[0],a[1],a[2]);}
inline Vec unit(Vec a){const double n=norm(a);check(n>1e-8,u"Coincident route points"_s);return mul(a,1/n);}
inline Vec point(const QJsonValue &value) {
    const auto a=value.toArray();
    check(a.size()==3,u"Each route point requires X, Y and Z in millimetres"_s);
    return {real(a[0],u"X"_s,-1e6,1e6),real(a[1],u"Y"_s,-1e6,1e6),real(a[2],u"Z"_s,-1e6,1e6)};
}
inline Array xyzw(Vec p){return {p[0],p[1],p[2]};}

inline Object normalize(const Object &request,const Object &catalog) {
    const QString id=text(request,u"id"_s),label=text(request,u"label"_s),type=text(request,u"type"_s);
    check(QRegularExpression(u"^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$"_s).match(id).hasMatch(),u"Invalid Cable Dataset identifier"_s);
    auto spec=request.value(u"specification"_s).toObject();
    if(spec.isEmpty()) spec=catalog.value(u"cables"_s).toObject().value(type).toObject();
    check(!spec.isEmpty()&&spec.value(u"id"_s).toString()==type,u"Unknown cable definition "_s+type);
    const auto construction=text(spec,u"construction"_s);
    check(QStringList{u"wire"_s,u"bundle"_s,u"ribbon"_s,u"coax"_s,u"twisted_pair"_s,u"parallel_pair"_s}.contains(construction),u"Invalid cable construction"_s);
    const auto count=real(spec.value(u"conductor_count"_s),u"conductor count"_s,1,128);
    check(count==std::floor(count),u"Conductor count must be an integer"_s);
    if(construction==u"wire") check(count==1,u"An individual wire has one conductor"_s);
    if(construction==u"coax"||construction==u"twisted_pair"||construction==u"parallel_pair")
        check(count==2,u"This construction has two primary contacts"_s);
    const int contacts=int(count)+(spec.value(u"shield_contact"_s).toBool()&&construction!=u"coax");
    const double outside=real(spec.value(u"outside_mm"_s),u"outside size"_s,.01,500.);
    for (const auto &key:{u"rated_voltage_v"_s,u"relative_permeability"_s,u"jacket_thickness_mm"_s,u"twist_pitch_mm"_s})
        if(spec.contains(key))real(spec.value(key),key,0.,1e8);
    if(spec.contains(u"jacket_thickness_mm"_s))
        check(spec.value(u"jacket_thickness_mm"_s).toDouble()<outside/2,u"Jacket thickness exceeds the cable radius"_s);
    for (const auto &key:{u"minimum_temperature_c"_s,u"maximum_temperature_c"_s})
        if(spec.contains(key))real(spec.value(key),key,-273.15,5000.);
    if(spec.contains(u"minimum_temperature_c"_s)&&spec.contains(u"maximum_temperature_c"_s))
        check(spec.value(u"minimum_temperature_c"_s).toDouble()<=spec.value(u"maximum_temperature_c"_s).toDouble(),
            u"Cable temperature limits are reversed"_s);
    if(construction==u"ribbon") real(spec.value(u"pitch_mm"_s),u"ribbon pitch (mm)"_s,.01,500.);
    const auto materialLibrary=catalog.value(u"materials"_s).toObject();
    Object materials=request.value(u"materials"_s).toObject();
    for (const auto &material:{u"core"_s,u"jacket"_s,u"insulation"_s,u"dielectric"_s,u"shield"_s,u"secondary_shield"_s}) {
        const auto id=spec.value(material).toString();
        if(id.isEmpty()) continue;
        if(type==u"custom") check(materialLibrary.contains(id),u"Unknown "_s+material+u" material"_s);
        const auto pinned=materials.value(material).toObject();
        if(materialLibrary.contains(id)&&pinned.value(u"id"_s).toString()!=id)
            materials.insert(material,materialLibrary.value(id));
    }
    QString color=request.value(u"color"_s).toString(spec.value(u"color"_s).toString(u"#365a79"_s));
    check(QRegularExpression(u"^#[0-9a-fA-F]{6}$"_s).match(color).hasMatch(),u"Jacket color must be a #RRGGBB value"_s);
    const auto length=real(request.value(u"nominal_length_mm"_s),u"nominal length (mm)"_s,.01,1e6);
    auto bending=request.value(u"bend_radius_mm"_s);
    if(bending.isUndefined()) bending=spec.value(u"bend_radius_mm"_s);
    const auto bend=real(bending.isUndefined()?QJsonValue(0.):bending,u"bend radius (mm)"_s,0.,1e5);

    Array connectors,points;
    for(const auto &side:{u"a"_s,u"b"_s}) {
        const auto key=u"connector_"_s+side;
        Object connector;
        const auto choice=request.value(key).toString();
        if (choice.isEmpty()||choice==u"bare") {
            connector={{u"id"_s,u"bare"_s},{u"label"_s,u"Bare conductor end"_s},{u"contacts"_s,contacts}};
        } else {
            connector=catalog.value(u"connectors"_s).toObject().value(choice).toObject();
            for(auto old:request.value(u"connectors"_s).toArray()) {
                const auto row=old.toObject();
                if(row.value(u"id"_s).toString()==choice&&row.value(u"end"_s).toString()==side) connector=row;
            }
            check(!connector.isEmpty(),u"Unknown library connector "_s+choice);
            check(connector.value(u"contacts"_s).toInt()==contacts,u"Connector contact count does not match the cable"_s);
            const auto construction=spec.value(u"construction"_s).toString();
            const auto interface=connector.value(u"interface"_s).toString();
            check((construction==u"coax")== (interface==u"coax"),u"Coaxial connectors require coaxial cable"_s);
            if(interface==u"coax") {
                for(const auto &property:{u"series"_s,u"impedance_ohm"_s})
                    if(spec.contains(property)&&connector.contains(property))
                        check(spec.value(property)==connector.value(property),u"Connector and cable differ in "_s+property);
            }
            if(interface==u"idc") {
                check(construction==u"ribbon",u"This IDC connector requires ribbon cable"_s);
                check(spec.value(u"pitch_mm"_s)==connector.value(u"ribbon_pitch_mm"_s),u"IDC ribbon pitch does not match"_s);
            }
        }
        connector.insert(u"end"_s,side);
        connectors.append(connector);
        for(int i=1;i<=contacts;++i) {
            const auto role=(i>count||(construction==u"coax"&&i==2))?u"shield"_s:
                i==spec.value(u"protective_conductor"_s).toInt()?u"protective earth"_s:
                construction==u"coax"?u"signal"_s:u"conductor"_s;
            points.append(Object{{u"id"_s,side+u"."_s+QString::number(i)},{u"end"_s,side},{u"conductor"_s,i},
                {u"contact"_s,i},{u"role"_s,role}});
        }
    }
    Object totals{{u"length_mm"_s,length}};
    if(spec.contains(u"dc_ohm_per_m"_s)) totals.insert(u"dc_resistance_ohm"_s,
        real(spec.value(u"dc_ohm_per_m"_s),u"DC resistance per metre"_s,0,1e6)*length/1000.);
    if(spec.contains(u"capacitance_pf_per_m"_s)) totals.insert(u"capacitance_pf"_s,
        real(spec.value(u"capacitance_pf_per_m"_s),u"capacitance per metre"_s,0,1e9)*length/1000.);
    if(spec.contains(u"inductance_nh_per_m"_s)) totals.insert(u"inductance_nh"_s,
        real(spec.value(u"inductance_nh_per_m"_s),u"inductance per metre"_s,0,1e9)*length/1000.);
    Object result{{u"schema"_s,u"gxtxt.cable.v1"_s},{u"version"_s,1},{u"id"_s,id},{u"label"_s,label},{u"type"_s,type},
        {u"specification"_s,spec},{u"connector_a"_s,connectors.at(0).toObject().value(u"id"_s)},
        {u"connector_b"_s,connectors.at(1).toObject().value(u"id"_s)},
        {u"nominal_length_mm"_s,length},{u"bend_radius_mm"_s,bend},{u"outside_mm"_s,outside},
        {u"color"_s,color},{u"connection_points"_s,points},{u"connectors"_s,connectors},{u"nominal_totals"_s,totals},
        {u"catalog_version"_s,request.value(u"catalog_version"_s).toInt(catalog.value(u"version"_s).toInt(1))}};
    result.insert(u"note"_s,request.value(u"note"_s).toString().left(4096));
    const auto pitch=spec.value(u"pitch_mm"_s).toDouble(outside);
    const auto flat=construction==u"ribbon"||construction==u"parallel_pair";
    Object section{{u"construction"_s,construction},{u"outer_profile"_s,flat?u"flat"_s:u"circular"_s},
        {u"width_mm"_s,flat?outside+(count-1)*pitch:outside},{u"height_mm"_s,outside},
        {u"conductor_count"_s,count},{u"shielded"_s,spec.contains(u"shield"_s)}};
    for(const auto &key:{u"pitch_mm"_s,u"area_mm2"_s,u"core_diameter_mm"_s,u"conductor_diameter_mm"_s,
                         u"dielectric_diameter_mm"_s,u"twist_pitch_mm"_s,u"jacket_thickness_mm"_s})
        if(spec.contains(key)) section.insert(key,spec.value(key));
    if(construction==u"coax")section.insert(u"concentric"_s,true);
    if(flat) {
        Array positions;
        for(int i=0;i<count;++i) positions.append(Array{(i-(count-1)/2.)*pitch,0});
        section.insert(u"conductor_centres_mm"_s,positions);
    }
    result.insert(u"cross_section"_s,section);
    result.insert(u"materials"_s,materials);
    auto properties=[&](const QStringList &names) {
        Object entries;
        for(const auto &name:names) if(spec.contains(name))entries.insert(name,spec.value(name));
        return entries;
    };
    result.insert(u"electrical"_s,properties({u"dc_ohm_per_m"_s,u"capacitance_pf_per_m"_s,u"impedance_ohm"_s,
        u"rated_voltage_v"_s,u"shield_dc_ohm_per_m"_s,u"secondary_capacitance_pf_per_m"_s,u"capacitance_basis"_s}));
    auto magnetic=properties({u"inductance_nh_per_m"_s,u"shield_coverage_percent"_s,u"relative_permeability"_s});
    const auto permeability=materials.value(u"core"_s).toObject().value(u"relative_permeability"_s);
    if(!permeability.isUndefined()) magnetic.insert(u"conductor_relative_permeability"_s,permeability);
    result.insert(u"magnetic"_s,magnetic);
    const QStringList moduli{u"sheath_modulus_mpa"_s,u"sheath_area_mm2"_s,u"insulation_modulus_mpa"_s,
        u"insulation_area_mm2"_s,u"bending_n_mm2"_s,u"max_moment_nmm"_s};
    for(const auto &key:moduli)if(spec.contains(key))real(spec.value(key),key,0.,1e10);
    if(spec.contains(u"max_bend_strain"_s))real(spec.value(u"max_bend_strain"_s),u"maximum bending strain"_s,0.,1.);
    if(spec.contains(u"max_pull_strain"_s))real(spec.value(u"max_pull_strain"_s),u"maximum pulling strain"_s,0.,1.);
    auto mechanical=properties(moduli+QStringList{u"minimum_temperature_c"_s,u"maximum_temperature_c"_s,u"twist_pitch_mm"_s,
        u"max_bend_strain"_s,u"max_pull_strain"_s});
    mechanical.insert(u"min_bend_radius_mm"_s,bend);
    mechanical.insert(u"nominal_length_mm"_s,length);
    result.insert(u"mechanical"_s,mechanical);
    result.insert(u"geometry_model"_s,Object{{u"kind"_s,u"parametric"_s},{u"version"_s,1},
        {u"construction"_s,construction},{u"unit"_s,u"mm"_s},
        {u"scope"_s,u"Construction sample and assembly sweep; internal dimensions are nominal where unavailable."_s}});
    return result;
}

struct Path {
    QList<Vec> points;
    double length=0;
    double minRadius=0;
    bool tight=false;
};

inline Path route(const QList<Vec> &source,double radius) {
    check(source.size()>=2&&source.size()<=1024,u"A route needs two to 1024 points"_s);
    check(std::isfinite(radius)&&radius>=0,u"Invalid cable bend radius"_s);
    for(qsizetype i=1;i<source.size();++i) check(norm(sub(source[i],source[i-1]))>1e-6,u"Coincident route control points"_s);
    Path result;
    result.points.append(source.first());
    auto line=[&](Vec p) {
        const auto d=norm(sub(p,result.points.last()));
        result.length+=d;
        if(d>1e-7)result.points.append(p);
    };
    for(qsizetype i=1;i+1<source.size();++i) {
        const Vec a=sub(source[i],source[i-1]),b=sub(source[i+1],source[i]);
        const Vec incoming=unit(a),outgoing=unit(b),turn=cross(incoming,outgoing);
        const double turnSize=norm(turn),cosine=std::clamp(dot(incoming,outgoing),-1.,1.);
        if(turnSize<1e-7&&cosine>0){line(source[i]);continue;}
        check(cosine>-.99999,u"A cable route cannot reverse direction in place"_s);
        if(radius==0){line(source[i]);continue;}
        // Reserve half the adjacent segments for their other corner. A
        // shortened arc keeps the original routing and reports the tighter bend.
        const double angle=std::atan2(turnSize,cosine), tangent=std::tan(angle/2);
        const double trim=std::min(radius*tangent,.49*std::min(norm(a),norm(b)));
        const double actual=trim/tangent;
        result.tight|=actual<radius-1e-7;
        result.minRadius=result.minRadius==0?actual:std::min(result.minRadius,actual);
        const Vec first=sub(source[i],mul(incoming,trim)), last=add(source[i],mul(outgoing,trim));
        line(first);
        const Vec normal=unit(turn),centre=add(first,mul(cross(normal,incoming),actual));
        const Vec start=sub(first,centre),sweep=cross(normal,start);
        const int steps=std::max(2,int(std::ceil(angle/(std::numbers::pi/24))));
        for(int j=1;j<steps;++j) {
            const double t=angle*j/steps;
            result.points.append(add(centre,add(mul(start,std::cos(t)),mul(sweep,std::sin(t)))));
        }
        result.points.append(last);
        result.length+=actual*angle;
    }
    line(source.last());
    return result;
}

template<class Face>
void tube(const QList<Vec> &path,double radius,Face face,Vec offset={0,0,0}) {
    constexpr int sides=12;
    QList<std::array<Vec,sides>> rings;
    Vec across{},vertical{};
    for(qsizetype i=0;i<path.size();++i) {
        const Vec in=i?unit(sub(path[i],path[i-1])):unit(sub(path[1],path[0]));
        const Vec out=i+1<path.size()?unit(sub(path[i+1],path[i])):in;
        const Vec axis=unit(add(in,out));
        if(i) across=sub(across,mul(axis,dot(across,axis)));
        if(norm(across)<1e-7) across=cross(axis,std::abs(axis[2])>.94?Vec{1,0,0}:Vec{0,0,1});
        across=unit(across);
        vertical=cross(axis,across);
        std::array<Vec,sides> ring{};
        for(int j=0;j<sides;++j) {
            const double angle=2*std::numbers::pi*j/sides;
            const auto centre=add(path[i],add(mul(across,offset[0]),mul(vertical,offset[1])));
            ring[j]=add(centre,mul(add(mul(across,std::cos(angle)),mul(vertical,std::sin(angle))),radius));
        }
        rings.append(ring);
    }
    for(qsizetype i=1;i<rings.size();++i) for(int j=0;j<sides;++j) {
        const int k=(j+1)%sides;
        face(QList<Vec>{rings[i-1][j],rings[i-1][k],rings[i][k],rings[i][j]});
    }
    QList<Vec> first,last;
    for(int j=0;j<sides;++j){first.prepend(rings.first()[j]);last.append(rings.last()[j]);}
    face(first);face(last);
}

template<class Face>
void connectorMesh(const Object &geometry,Vec origin,Vec along,Face face) {
    if(geometry.isEmpty())return;
    const auto shape=geometry.value(u"shape"_s).toString();
    const auto length=real(geometry.value(u"length_mm"_s),u"connector length"_s,.1,150.);
    const Vec axis=unit(along),across=unit(cross(axis,std::abs(axis[2])>.94?Vec{1,0,0}:Vec{0,0,1}));
    const Vec normal=cross(axis,across);
    auto place=[&](double x,double y,double z){return add(origin,add(mul(axis,x),add(mul(across,y),mul(normal,z))));};
    auto round=[&](double start,double end,double radius,Vec tint){
        tube({place(start,0,0),place(end,0,0)},radius,[&](const QList<Vec> &p){face(p,tint);});
    };
    const Vec metal{.76,.75,.70},body{.19,.23,.27};
    auto hollow=[&](auto position,double outer,double inner,Vec tint) {
        constexpr int sides=24;
        auto ring=[&](int side,double radius,double depth) {
            const auto theta=2*std::numbers::pi*side/sides;
            return position(radius*std::cos(theta),radius*std::sin(theta),depth);
        };
        for(int i=0;i<sides;++i) {
            const int j=(i+1)%sides;
            face({ring(i,outer,0),ring(j,outer,0),ring(j,outer,1),ring(i,outer,1)},tint);
            face({ring(j,inner,0),ring(i,inner,0),ring(i,inner,1),ring(j,inner,1)},tint);
            face({ring(i,outer,1),ring(j,outer,1),ring(j,inner,1),ring(i,inner,1)},tint);
            face({ring(j,outer,0),ring(i,outer,0),ring(i,inner,0),ring(j,inner,0)},tint);
        }
    };
    if(shape==u"plug"||shape==u"coax_plug"||shape==u"jack") {
        const auto radius=real(geometry.value(u"diameter_mm"_s),u"connector diameter"_s,.1,100.)/2;
        const auto pin=real(geometry.value(u"pin_diameter_mm"_s),u"connector pin diameter"_s,.1,100.)/2;
        round(0,length*.24,radius*.65,body);
        round(length*.24,length*.78,radius,shape==u"plug"?body:metal);
        if(shape==u"jack") {
            check(pin<radius,u"Jack opening must fit inside the connector body"_s);
            hollow([&](double y,double z,double depth){return place(length*(.78+.22*depth),y,z);},
                   radius*.97,pin,metal);
        } else {
            round(length*.78,length*.85,radius*.83,metal);
            round(length*.85,length,pin,metal);
        }
        return;
    }
    const auto width=real(geometry.value(u"width_mm"_s),u"connector width"_s,.1,150.);
    const auto height=real(geometry.value(u"height_mm"_s),u"connector height"_s,.1,100.);
    auto box=[&](double start,double end,double yc,double w,double h,Vec tint) {
        QList<Vec> points;
        for(double x:{start,end})for(double y:{yc-w/2,yc+w/2})for(double z:{-h/2,h/2})points.append(place(x,y,z));
        for(const auto &q:{std::array{0,1,3,2},std::array{4,6,7,5},std::array{0,4,5,1},
                          std::array{2,3,7,6},std::array{0,2,6,4},std::array{1,5,7,3}})
            face({points[q[0]],points[q[1]],points[q[2]],points[q[3]]},tint);
    };
    if(shape==u"block") {
        box(0,length*.80,0,width,height,body);
        const auto pitch=geometry.value(u"pitch_mm"_s).toDouble(2.54);
        const auto count=std::min(40,std::max(1,int(width/std::max(pitch,.1))));
        for(int i=0;i<count;++i)box(length*.8,length,(i-(count-1)/2.)*pitch,std::min(pitch*.6,1.25),height*.35,metal);
    } else if(shape==u"eyelet") {
        const auto opening=geometry.value(u"opening_mm"_s).toDouble(width*.51);
        check(opening>0&&opening<width&&width<length,u"Ring terminal opening must fit in the connector"_s);
        box(0,length-width*.84,0,width*.56,height,metal);
        hollow([&](double x,double y,double depth){return place(length-width/2+x,y,height*(depth-.5));},
               width/2,opening/2,metal);
    } else {
        box(0,length*.65,0,width*.75,height,metal);
        box(length*.65,length,0,width,height*.75,metal);
    }
}
}
