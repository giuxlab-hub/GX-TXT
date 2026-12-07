// SPDX-License-Identifier: GPL-3.0-only
#pragma once

Array xyzMatrix(Matrix t) {Array data;for(double v:t)data.append(v);return data;}
Point localPoint(const Matrix &t,Point world) {
    const Point u{t[0],t[1],t[2]},v{t[4],t[5],t[6]},w{t[8],t[9],t[10]};
    const auto offset=GXCable::sub(world,{t[12],t[13],t[14]});
    const auto volume=GXCable::dot(u,GXCable::cross(v,w));
    return {GXCable::dot(offset,GXCable::cross(v,w))/volume,GXCable::dot(offset,GXCable::cross(w,u))/volume,
            GXCable::dot(offset,GXCable::cross(u,v))/volume};
}

Matrix mechanicalPose(const Object &o,const Object &parent) {
    auto t=matrix(o.value(u"transform_mm"_s));
    const auto kind=s(o,u"kind"_s);
    if(kind!=u"opening"&&kind!=u"accessory")return t;
    const auto p=o.value(u"mechanical"_s).toObject();
    const double a=p.value(u"angle_deg"_s).toDouble()*std::numbers::pi/180.;
    const double c=std::cos(a),sn=std::sin(a);
    double z=kind==u"opening"?parent.value(u"mechanical"_s).toObject().value(u"thickness_mm"_s).toDouble()/2:
        p.value(u"z_mm"_s).toDouble();
    if (kind==u"accessory" && !s(o,u"resource"_s).isEmpty() && s(parent,u"kind"_s)==u"panel")
        z += parent.value(u"mechanical"_s).toObject().value(u"thickness_mm"_s).toDouble();
    const Matrix azimuth{c,sn,0,0,-sn,c,0,0,0,0,1,0,p.value(u"x_mm"_s).toDouble(),p.value(u"y_mm"_s).toDouble(),z,1};
    const auto rx=p.value(u"tilt_x_deg"_s).toDouble()*std::numbers::pi/180.;
    const auto ry=p.value(u"tilt_y_deg"_s).toDouble()*std::numbers::pi/180.;
    if(rx==0 && ry==0) return azimuth;
    const auto cx=std::cos(rx),sx=std::sin(rx),cy=std::cos(ry),sy=std::sin(ry);
    return compose(azimuth,Matrix{cy,0,-sy,0,sx*sy,cx,sx*cy,0,cx*sy,-sx,cx*cy,0,0,0,0,1});
}

Object mechanicalMaterial(const Object &properties,const Object &profile={}) {
    const auto name=s(properties,u"material"_s).isEmpty()?s(profile,u"material"_s):s(properties,u"material"_s);
    auto result=mechanicalCatalog().value(u"materials"_s).toObject().value(name).toObject();
    result.insert(u"id"_s,name);
    for(const auto &key:{u"conductivity_s_m"_s,u"relative_permeability"_s})
        if(properties.contains(key))result.insert(key,properties.value(key));
    if(properties.contains(u"conductivity_s_m"_s))result.insert(u"conductive"_s,properties.value(u"conductivity_s_m"_s).toDouble()>0);
    if(properties.contains(u"conductivity_s_m"_s)||properties.contains(u"relative_permeability"_s))
        result.insert(u"override_source"_s,u"Assembly instance · user supplied"_s);
    return result;
}

void panelMesh(Mesh &mesh,const Matrix &t,int cell,const Object &p,const QList<QPolygonF> &holes) {
    const double width=p.value(u"width_mm"_s).toDouble(),height=p.value(u"height_mm"_s).toDouble();
    const double thick=p.value(u"thickness_mm"_s).toDouble();
    QList<QPolygonF> loops{QPolygonF{{0,0},{width,0},{width,height},{0,height}}};
    for(auto contour:holes) {std::reverse(contour.begin(),contour.end());loops.append(contour);}
    QList<double> cuts{0,width};
    const auto material=mechanicalMaterial(p);
    const auto color=QColor(s(material,u"color"_s)).rgb();
    QVector<QLineF> edges;
    for(const auto &polygon:loops)for(int i=0;i<polygon.size();++i) {
        const auto a=polygon[i],b=polygon[(i+1)%polygon.size()];
        cuts.append(a.x());
        if(std::abs(a.x()-b.x())>1e-10)edges.append(QLineF(a,b));
        mesh.cell({{a.x(),a.y(),0},{b.x(),b.y(),0},{b.x(),b.y(),thick},{a.x(),a.y(),thick}},t,cell,true,color);
    }
    std::sort(cuts.begin(),cuts.end());
    cuts.erase(std::unique(cuts.begin(),cuts.end(),[](double a,double b){return std::abs(a-b)<1e-9;}),cuts.end());
    // Each slab has linear edges and fixed ordering. Alternate crossings
    // fill solid intervals; the skipped intervals are through openings.
    auto edgeY=[](const QLineF &e,double x) {return e.y1()+(x-e.x1())*e.dy()/e.dx();};
    for(qsizetype i=1;i<cuts.size();++i) {
        const double left=cuts[i-1],right=cuts[i],mid=(left+right)/2;
        QVector<QLineF> cross;
        for(const auto &edge:edges)
            if(mid>std::min(edge.x1(),edge.x2())&&mid<std::max(edge.x1(),edge.x2()))cross.append(edge);
        std::sort(cross.begin(),cross.end(),[&](const QLineF &a,const QLineF &b){return edgeY(a,mid)<edgeY(b,mid);});
        for(qsizetype j=1;j<cross.size();j+=2) {
            const auto &lo=cross[j-1],&hi=cross[j];
            const double a=edgeY(lo,left),b=edgeY(lo,right),c=edgeY(hi,right),d=edgeY(hi,left);
            mesh.cell({{left,d,0},{right,c,0},{right,b,0},{left,a,0}},t,cell,true,color);
            mesh.cell({{left,a,thick},{right,b,thick},{right,c,thick},{left,d,thick}},t,cell,true,color);
        }
    }
}

template<class Emit>
void hollowSolid(const Matrix &t,Mesh &mesh,int cell,double z0,double z1,double outside,double inner,int sides,
                 QRgb color,Emit position) {
    auto vertex=[&](int i,double r,double z){const double a=2*std::numbers::pi*i/sides;return position(r*std::cos(a),r*std::sin(a),z);};
    for(int i=0;i<sides;++i) {
        auto A=vertex(i,outside,z0),B=vertex(i+1,outside,z0),C=vertex(i+1,inner,z0),D=vertex(i,inner,z0);
        auto a=vertex(i,outside,z1),b=vertex(i+1,outside,z1),c=vertex(i+1,inner,z1),d=vertex(i,inner,z1);
        for(const auto &f:{QVector<Point>{A,B,b,a},{D,d,c,C},{B,A,D,C},{a,b,c,d}})mesh.cell(f,t,cell,true,color);
    }
}
void accessoryMesh(Mesh &mesh,const Matrix &t,int cell,const Object &profile,const Object &material,double panelThickness) {
    const auto style=s(profile,u"style"_s);
    const double bore=profile.value(u"bore_mm"_s).toDouble()/2,outer=profile.value(u"outside_mm"_s).toDouble()/2;
    const double depth=profile.value(u"depth_mm"_s).toDouble(),pitch=profile.value(u"mount_pitch_mm"_s).toDouble();
    const auto color=QColor(s(material,u"color"_s)).rgb();
    const auto identity=[](double x,double y,double z){return Point{x,y,z};};
    const auto alongY=[](double x,double y,double z){return Point{x,z,y};};
    if(style==u"binding") {
        const double half=panelThickness/2,seat=profile.value(u"seat_mm"_s).toDouble()/2;
        hollowSolid(t,mesh,cell,-half,half,seat,bore,32,color,identity);
        hollowSolid(t,mesh,cell,-2.8,-half,outer,bore,32,color,identity);
        hollowSolid(t,mesh,cell,half,2.8,outer,bore,32,color,identity);
        hollowSolid(t,mesh,cell,-depth/2,depth/2,bore,.7,32,qRgb(189,156,82),identity);
    } else if(style==u"gland"||style==u"ring") {
        const double seat=profile.value(u"seat_mm"_s).toDouble()/2;
        const double half=panelThickness/2;
        if(style==u"gland") {
            hollowSolid(t,mesh,cell,-3,half,seat,bore,32,color,identity);
            hollowSolid(t,mesh,cell,half,half+3,outer,bore,6,color,identity);
            hollowSolid(t,mesh,cell,half+3,depth-4,outer*.77,bore,32,color,identity);
            hollowSolid(t,mesh,cell,depth-4,depth,outer*.85,bore,10,qRgb(56,63,69),identity);
        } else {
            const double lip=std::max(1.,(depth-panelThickness)/2);
            hollowSolid(t,mesh,cell,-half-lip,-half,outer,bore,40,color,identity);
            hollowSolid(t,mesh,cell,-half,half,seat,bore,40,color,identity);
            hollowSolid(t,mesh,cell,half,half+lip,outer,bore,40,color,identity);
        }
    } else {
        const double z=outer+1.5;
        auto around=[&](double x,double y,double depthPoint) {
            const auto p=alongY(x,y,depthPoint);
            return Point{p[0],p[1],p[2]+z};
        };
        hollowSolid(t,mesh,cell,-depth/2,depth/2,outer,bore,32,color,around);
        const double mount=profile.value(u"mount_diameter_mm"_s).toDouble()/2;
        if(style==u"tie") {
            mesh.box({-outer,-depth,0},{outer,depth,2},t,cell,color);
            mesh.box({outer*.55,-depth/2,z+outer*.45},{outer*1.08,depth/2,z+outer*.95},t,cell,color);
        }
        for(const double x:style==u"clip"?QList<double>{pitch}:QList<double>{-pitch/2,pitch/2}) {
            if(style!=u"tie")mesh.box({std::min(0.,x),-depth/2,0},{std::max(0.,x),depth/2,1.6},t,cell,color);
            hollowSolid(t,mesh,cell,0,2.1,mount+1.15,mount,24,color,[=](double a,double b,double z){return Point{a+x,b,z};});
        }
    }
}
