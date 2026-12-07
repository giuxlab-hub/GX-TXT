// SPDX-License-Identifier: GPL-3.0-only
#pragma once

namespace clearance {
using GXCable::add; using GXCable::sub; using GXCable::mul; using GXCable::dot;
using GXCable::cross; using GXCable::norm;

struct Bounds {
    Point low{INFINITY,INFINITY,INFINITY},high{-INFINITY,-INFINITY,-INFINITY};
    void include(Point p) {for(int i=0;i<3;++i){low[i]=std::min(low[i],p[i]); high[i]=std::max(high[i],p[i]);}}
    bool overlap(const Bounds &other,double tolerance=0) const {
        for(int i=0;i<3;++i)if(low[i]>other.high[i]+tolerance||other.low[i]>high[i]+tolerance)return false;
        return true;
    }
};
Bounds segmentBounds(Point a,Point b) {Bounds result; result.include(a);result.include(b);return result;}
bool segmentBox(Point a,Point b,const Bounds &box,double pad) {
    double first=0,last=1;
    for(int k=0;k<3;++k) {
        const double delta=b[k]-a[k],lo=box.low[k]-pad,hi=box.high[k]+pad;
        if(std::abs(delta)<1e-10) {if(a[k]<lo||a[k]>hi)return false;continue;}
        double u=(lo-a[k])/delta,v=(hi-a[k])/delta;
        if(u>v)std::swap(u,v);
        first=std::max(first,u);
        last=std::min(last,v);
        if(first>last)return false;
    }
    return true;
}

double segmentDistance(Point a,Point b,Point c,Point d) {
    const auto u=sub(b,a),v=sub(d,c),w=sub(a,c);
    const double uu=dot(u,u),uv=dot(u,v),vv=dot(v,v),uw=dot(u,w),vw=dot(v,w);
    const double determinant=uu*vv-uv*uv;
    const auto clamp=[](double x){return std::clamp(x,0.,1.);};
    double s=determinant>1e-16?clamp((uv*vw-vv*uw)/determinant):0.;
    const double t=vv>1e-16?clamp((uv*s+vw)/vv):0.;
    if(uu>1e-16)s=clamp((uv*t-uw)/uu);
    return norm(add(w,sub(mul(u,s),mul(v,t))));
}
struct Triangle {Point a,b,c;Bounds bbox;};
double triangleDistance(Point p,Point q,const Triangle &t) {
    const auto u=sub(t.b,t.a),v=sub(t.c,t.a),normal=cross(u,v);
    const double area=norm(normal);
    auto inside=[&](Point point) {
        // Test a point on the triangle plane against the oriented edges.
        return dot(cross(u,sub(point,t.a)),normal)>=-1e-10&&
            dot(cross(sub(t.c,t.b),sub(point,t.b)),normal)>=-1e-10&&
            dot(cross(mul(v,-1),sub(point,t.c)),normal)>=-1e-10;
    };
    double dist=std::min({segmentDistance(p,q,t.a,t.b),segmentDistance(p,q,t.b,t.c),segmentDistance(p,q,t.c,t.a)});
    if(area<1e-10)return dist;
    const auto n=mul(normal,1./area);
    const double a=dot(sub(p,t.a),n),b=dot(sub(q,t.a),n);
    if(std::abs(a-b)>1e-12&&a*b<=0&&inside(add(p,mul(sub(q,p),a/(a-b)))))return 0.;
    if(inside(sub(p,mul(n,a))))dist=std::min(dist,std::abs(a));
    if(inside(sub(q,mul(n,b))))dist=std::min(dist,std::abs(b));
    return dist;
}

struct Body {
    String object,kind; Bounds bbox;QVector<Triangle> triangles;
    std::function<bool(Point)> contains;
};
struct Segment {Point a,b;Bounds bbox;};
struct Wire {String id;QMultiHash<String,Point> ends;QHash<String,Point> guides;QList<Segment> segments;Bounds bbox;double radius;};

void gather(const Mesh &mesh,const Object &pick,const QHash<String,Object> &objects,QHash<String,Body> &bodies,bool exact) {
    for(qsizetype i=0;i<mesh.polygons.size();++i) {
        const auto id=pick.value(String::number(mesh.polygonIds[i])).toString();
        const auto kind=s(objects.value(id),u"kind"_s);
        if(!QStringList{u"board"_s,u"component"_s,u"panel"_s,u"accessory"_s,u"enclosure"_s,
                        u"transformer"_s,u"speaker"_s,u"heatsink"_s}.contains(kind))continue;
        auto &body=bodies[id];
        body.object=id;body.kind=kind;
        const auto &face=mesh.polygons[i];
        for(auto index:face)body.bbox.include(mesh.points[index]);
        if(!exact)continue;
        for(qsizetype j=1;j+1<face.size();++j) {
            Triangle triangle{mesh.points[face[0]],mesh.points[face[j]],mesh.points[face[j+1]],{}};
            triangle.bbox.include(triangle.a);
            triangle.bbox.include(triangle.b);
            triangle.bbox.include(triangle.c);
            body.triangles.append(triangle);
        }
    }
}

bool surfaceContact(const Body &a,const Body &b) {
    for(const auto &left:a.triangles) {
        if(!left.bbox.overlap(b.bbox,1e-8))continue;
        if(b.contains&&(b.contains(left.a)||b.contains(left.b)||b.contains(left.c)))return true;
        for(const auto &right:b.triangles) {
            if(!left.bbox.overlap(right.bbox,1e-8))continue;
            if(triangleDistance(left.a,left.b,right)<1e-8||triangleDistance(left.b,left.c,right)<1e-8||
                triangleDistance(left.c,left.a,right)<1e-8||triangleDistance(right.a,right.b,left)<1e-8||
                triangleDistance(right.b,right.c,left)<1e-8||triangleDistance(right.c,right.a,left)<1e-8)return true;
        }
    }
    return false;
}

Array compare(const QList<Wire> &wires,const QHash<String,Body> &bodies,const QHash<String,Object> &objects) {
    Array issues;
    auto hit=[&](String a,String b,String method,double distance) {
        Object issue{{u"first"_s,a},{u"second"_s,b},{u"method"_s,method}};
        if(std::isfinite(distance))issue.insert(u"clearance_mm"_s,distance);
        issues.append(issue);
    };
    for(const auto &wire:wires) for(const auto &body:bodies) {
        if(!wire.bbox.overlap(body.bbox,wire.radius))continue;
        const bool exact=!body.triangles.isEmpty();
        double nearest=INFINITY;
        bool overlap=false;
        const auto contacts=wire.ends.values(body.object);
        for(const auto &segment:wire.segments) {
            auto a=segment.a,b=segment.b;
            const auto trim=[&](Point &end,Point far) {
                if(!std::any_of(contacts.begin(),contacts.end(),[&](Point contact){return norm(sub(end,contact))<.00001;}))return;
                const auto delta=sub(far,end);
                const auto length=norm(delta);
                if(length>1e-8)end=add(end,mul(delta,std::min(wire.radius*3/length,1.)));
            };
            trim(a,b);trim(b,segment.a);
            if(norm(sub(a,b))<1e-8||!segmentBox(a,b,body.bbox,wire.radius))continue;
            if(!exact) {overlap=true;break;}
            if(body.contains&&(body.contains(a)||body.contains(b))) {nearest=0;break;}
            for(const auto &triangle:body.triangles) {
                if(!segment.bbox.overlap(triangle.bbox,wire.radius))continue;
                nearest=std::min(nearest,triangleDistance(a,b,triangle));
            }
        }
        if(overlap||nearest<wire.radius-1e-5)
            hit(wire.id,body.object,exact?u"cable-to-surface"_s:u"cable-to-envelope"_s,nearest-wire.radius);
    }
    for(qsizetype a=0;a<wires.size();++a)for(qsizetype b=a+1;b<wires.size();++b) {
        const auto &x=wires[a],&y=wires[b];
        const double distance=x.radius+y.radius;
        if(!x.bbox.overlap(y.bbox,distance))continue;
        QList<Point> common;
        for(auto entry=x.guides.cbegin();entry!=x.guides.cend();++entry)
            if(y.guides.contains(entry.key()))common.append(mul(add(entry.value(),y.guides.value(entry.key())),.5));
        double nearest=INFINITY;
        for(const auto &p:x.segments)for(const auto &q:y.segments) {
            if(!p.bbox.overlap(q.bbox,distance))continue;
            // Only the immediate envelope of a shared guide is intentional.
            if(std::any_of(common.begin(),common.end(),[&](Point anchor){
                return segmentDistance(p.a,p.b,anchor,anchor)<distance*3&&
                       segmentDistance(q.a,q.b,anchor,anchor)<distance*3;
            }))continue;
            nearest=std::min(nearest,segmentDistance(p.a,p.b,q.a,q.b));
        }
        if(nearest<distance-1e-5)hit(x.id,y.id,u"cable-to-cable"_s,nearest-distance);
    }
    for(const auto &part:bodies) for(const auto &other:bodies) {
        if(part.object==other.object||!part.bbox.overlap(other.bbox,-1e-5))continue;
        if(other.kind==u"panel"&&part.kind!=u"panel") {
            // Fixtures mounted on this panel deliberately touch it. Their
            // opening dimensions are checked by the mechanical fit pass.
            if(part.kind==u"accessory") {
                auto parent=s(objects.value(part.object),u"parent"_s);
                if(s(objects.value(parent),u"kind"_s)==u"opening")parent=s(objects.value(parent),u"parent"_s);
                if(parent==other.object)continue;
            }
            if(part.triangles.isEmpty())hit(part.object,other.object,u"body-to-panel envelope"_s,INFINITY);
            else if(surfaceContact(part,other))hit(part.object,other.object,u"body-to-panel surfaces"_s,0.);
        }
        if(part.kind==u"accessory"&&(other.kind==u"component"||(other.kind==u"accessory"&&part.object<other.object))) {
            if(surfaceContact(part,other))hit(part.object,other.object,u"accessory contact"_s,0.);
        }
    }
    return issues;
}
}
