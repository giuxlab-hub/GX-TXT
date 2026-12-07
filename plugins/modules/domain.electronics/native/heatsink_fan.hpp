// SPDX-License-Identifier: GPL-3.0-only
// In the HeatSink namespace. Blades join the hub through a shared root ring.
// Axes, dimensions and returned cell roles use the package's local frame.
struct AxialFan {
    double size, height, bottom, hub, air, spacing, bore, corner;
    int blades;
};
enum FanPart { fanMount=26, fanFrame=27, fanBlade=28, fanHub=29, fanCap=30, fanMotor=31, fanBrace=32 };

inline AxialFan axialFanSpec(double size,double height,double bottom,const Object &p) {
    const auto fraction=[&](const char *key,double fallback) {
        return p.value(QLatin1String(key)).toDouble(fallback)/2;
    };
    AxialFan d{size,height,bottom,fraction("hub_diameter_mm",size*.38),
               fraction("air_bore_mm",size*.895),fraction("mounting_pitch_mm",size*.829),
               fraction("mounting_hole_mm",size*.047),fraction("corner_diameter_mm",size*.12),
               p.value("blade_count").toInt(9)};
    if(d.size<8 || d.height<2 || d.hub<d.size*.08 || d.air<=d.hub*1.35 || d.air>=d.size/2 ||
        d.bore<=0 || d.corner<0 || d.corner>=d.size/4 || d.spacing<=0 ||
        d.spacing+d.bore>=d.size/2 || std::hypot(d.spacing,d.spacing)-d.bore<=d.air ||
        d.blades<3 || d.blades>16)
        throw std::runtime_error("Fan envelope, hub, blade count or mounting pattern is inconsistent");
    return d;
}

inline void fanRotor(Mesh &mesh,const AxialFan &d) {
    constexpr int perBlade=36, root=6, chord=13, radial=22;
    const int count=perBlade*d.blades;
    const double tip=d.air-std::max(.25,d.size*.012);
    const double center=d.bottom+d.height*.52;
    const double rise=d.height*.13;
    const double top=d.bottom+d.height*.86;
    const double label=d.bottom+d.height*.90;
    const auto around=[&](double radius,int i,double z) {
        const double a=tau*(i%count)/count;
        return Point{radius*std::cos(a),radius*std::sin(a),z};
    };
    const auto rootCenter=[&](int side,int index) {
        const double v=std::clamp((index-root)/double(chord),0.,1.);
        const auto z=center+rise*(.5-v)+d.height*.045*std::sin(std::numbers::pi*v);
        return z+side*d.height*.14;
    };
    for(int i=0;i<count;++i) {
        const int next=(i+1)%count, j=i%perBlade, j1=next%perBlade;
        const auto up=around(d.hub,i,rootCenter(1,j)), up1=around(d.hub,next,rootCenter(1,j1));
        const auto down=around(d.hub,i,rootCenter(-1,j)), down1=around(d.hub,next,rootCenter(-1,j1));
        const auto rim=around(d.hub*.98,i,top), rim1=around(d.hub*.98,next,top);
        const auto cap=around(d.hub*.76,i,label), cap1=around(d.hub*.76,next,label);
        mesh.face({up1,rim1,rim,up},fanHub);
        mesh.face({rim1,cap1,cap,rim},fanHub);
        mesh.face({{0,0,label},cap,cap1},fanCap);
        mesh.face({{0,0,d.bottom+d.height*.21},down1,down},fanHub);
        if(j<root || j>=root+chord) mesh.face({up,down,down1,up1},fanHub);
    }
    for(int blade=0;blade<d.blades;++blade) {
        const auto vertex=[&](int station,int j,int side) {
            if(station==0) return around(d.hub,blade*perBlade+root+j,rootCenter(side,root+j));
            const double t=station/double(radial), v=j/double(chord);
            const double phi=tau/d.blades*(blade+double(root+j)/perBlade+.24*t*t+.06*t*std::sin(std::numbers::pi*v));
            const double radius=d.hub+(tip-d.hub)*t-
                (tip-d.hub)*.12*std::pow(t,6)*(1-std::sin(std::numbers::pi*v));
            const double camber=d.height*(.038+.055*t)*std::sin(std::numbers::pi*v);
            const double twist=rise*(.5-v)*(1+1.15*t);
            const double halfThickness=d.height*(.14*(1-t)*(1-t)+.028*t+.035*t*std::sin(std::numbers::pi*v));
            return Point{radius*std::cos(phi),radius*std::sin(phi),center+twist+camber+side*halfThickness};
        };
        for(int i=0;i<radial;++i) {
            const auto upper=[&](int r,int j){return vertex(r,j,1);};
            const auto lower=[&](int r,int j){return vertex(r,j,-1);};
            mesh.face({upper(i,0),lower(i,0),lower(i+1,0),upper(i+1,0)},fanBlade);
            mesh.face({upper(i,chord),upper(i+1,chord),lower(i+1,chord),lower(i,chord)},fanBlade);
            for(int j=0;j<chord;++j) {
                mesh.face({upper(i,j),upper(i+1,j),upper(i+1,j+1),upper(i,j+1)},fanBlade);
                mesh.face({lower(i,j),lower(i,j+1),lower(i+1,j+1),lower(i+1,j)},fanBlade);
                if(i==radial-1)
                    mesh.face({upper(radial,j),lower(radial,j),lower(radial,j+1),upper(radial,j+1)},fanBlade);
            }
        }
    }
}

using FanLoop=QList<QPointF>;
inline FanLoop fanCircle(double x,double y,double radius,int sides) {
    FanLoop loop;
    for(int i=0;i<sides;++i) {
        const double a=-tau*i/sides;
        loop.append({x+radius*std::cos(a),y+radius*std::sin(a)});
    }
    return loop;
}

inline void fanFrameMesh(Mesh &mesh,const AxialFan &d) {
    FanLoop outside;
    for(int quadrant=0;quadrant<4;++quadrant) {
        const double q=quadrant*tau/4;
        const double center=d.size/2-d.corner;
        const double x=std::cos(q+tau/8)>0?center:-center, y=std::sin(q+tau/8)>0?center:-center;
        for(int i=0;i<=12;++i) {
            const auto a=q+i*tau/48;
            outside.append({x+d.corner*std::cos(a),y+d.corner*std::sin(a)});
        }
    }
    QList<FanLoop> loops{outside,fanCircle(0,0,d.air,144)};
    for(double x:{-d.spacing,d.spacing}) for(double y:{-d.spacing,d.spacing})
        loops.append(fanCircle(x,y,d.bore,48));
    QList<double> cuts;
    QList<std::pair<QPointF,QPointF>> edges;
    for(const auto &loop:loops) for(qsizetype i=0;i<loop.size();++i) {
        const auto a=loop[i],b=loop[(i+1)%loop.size()];
        cuts.append(a.x());
        edges.append({a,b});
    }
    std::sort(cuts.begin(),cuts.end());
    const double epsilon=1e-8;
    const auto equal=[&](double a,double b){return std::abs(a-b)<epsilon;};
    cuts.erase(std::unique(cuts.begin(),cuts.end(),equal),cuts.end());
    const auto on=[](QPointF a,QPointF b,double x) {
        return a.y()+(b.y()-a.y())*(x-a.x())/(b.x()-a.x());
    };
    QList<QList<double>> boundary;
    for(double x:cuts) {
        QList<double> y;
        for(const auto &[a,b]:edges) {
            if(x<std::min(a.x(),b.x())-epsilon || x>std::max(a.x(),b.x())+epsilon) continue;
            if(equal(a.x(),b.x())) y.append({a.y(),b.y()});
            else y.append(on(a,b,x));
        }
        std::sort(y.begin(),y.end());
        y.erase(std::unique(y.begin(),y.end(),equal),y.end());
        boundary.append(y);
    }
    const auto face=[&](const FanLoop &polygon) {
        QPointF center;
        for(auto p:polygon) center+=p;
        center/=polygon.size();
        for(qsizetype i=0;i<polygon.size();++i) {
            const auto a=polygon[i],b=polygon[(i+1)%polygon.size()];
            if(std::hypot(a.x()-b.x(),a.y()-b.y())<epsilon) continue;
            mesh.face({{center.x(),center.y(),d.bottom+d.height},{a.x(),a.y(),d.bottom+d.height},
                       {b.x(),b.y(),d.bottom+d.height}},fanFrame);
            mesh.face({{center.x(),center.y(),d.bottom},{b.x(),b.y(),d.bottom},{a.x(),a.y(),d.bottom}},fanFrame);
        }
    };
    // Sweep vertical strips through the outer perimeter and the five holes.
    // Include each neighboring strip's edge vertices in the caps to avoid T junctions.
    for(qsizetype i=1;i<cuts.size();++i) {
        const auto x=cuts[i-1],next=cuts[i],mid=(x+next)/2;
        QList<std::array<double,3>> bands;
        for(const auto &[a,b]:edges)
            if(std::min(a.x(),b.x())<mid && mid<std::max(a.x(),b.x()))
                bands.append({on(a,b,mid),on(a,b,x),on(a,b,next)});
        std::sort(bands.begin(),bands.end());
        if(bands.size()%2) throw std::runtime_error("Invalid fan frame outline");
        for(qsizetype j=0;j<bands.size();j+=2) {
            const auto lower=bands[j], upper=bands[j+1];
            FanLoop polygon{{x,lower[1]},{next,lower[2]}};
            for(double y:boundary[i]) if(y>lower[2]+epsilon && y<upper[2]-epsilon) polygon.append({next,y});
            polygon.append({next,upper[2]});polygon.append({x,upper[1]});
            for(auto it=boundary[i-1].crbegin();it!=boundary[i-1].crend();++it)
                if(*it>lower[1]+epsilon && *it<upper[1]-epsilon) polygon.append({x,*it});
            face(polygon);
        }
    }
    for(const auto &[a,b]:edges) {
        FanLoop points{a};
        if(equal(a.x(),b.x())) {
            auto i=std::find_if(cuts.cbegin(),cuts.cend(),[&](double x){return equal(x,a.x());});
            for(double y:boundary[i-cuts.cbegin()])
                if(y>std::min(a.y(),b.y())+epsilon && y<std::max(a.y(),b.y())-epsilon) points.append({a.x(),y});
            std::sort(points.begin(),points.end(),[&](auto x,auto y){return a.y()<b.y()?x.y()<y.y():x.y()>y.y();});
        } else {
            for(double x:cuts)
                if(x>std::min(a.x(),b.x())+epsilon && x<std::max(a.x(),b.x())-epsilon) points.append({x,on(a,b,x)});
            std::sort(points.begin(),points.end(),[&](auto x,auto y){return a.x()<b.x()?x.x()<y.x():x.x()>y.x();});
        }
        points.append(b);
        for(qsizetype i=1;i<points.size();++i) {
            const auto x=points[i-1],y=points[i];
            if(std::hypot(x.x()-y.x(),x.y()-y.y())<epsilon) continue;
            mesh.face({{x.x(),x.y(),d.bottom},{y.x(),y.y(),d.bottom},
                       {y.x(),y.y(),d.bottom+d.height},{x.x(),x.y(),d.bottom+d.height}},fanFrame);
        }
    }
}

inline AxialFan fan(Mesh &mesh,double size,double height,double bottom,const Object &parameters={}) {
    const auto d=axialFanSpec(size,height,bottom,parameters);
    fanFrameMesh(mesh,d);
    fanRotor(mesh,d);
    const double motorRadius=d.hub*.72, motorHeight=height*.19;
    mesh.cylinder({0,0,bottom+motorHeight/2},motorRadius,motorHeight,false,fanMotor);
    for(int spoke=0;spoke<4;++spoke) {
        const auto brace=[&](double fraction,int side,int level) {
            const double a=tau*spoke/4+.22*fraction*fraction;
            const double radius=motorRadius*.93+(d.air*1.015-motorRadius*.93)*fraction;
            const double offset=size*.018*(1+.18*fraction)*side;
            return Point{radius*std::cos(a)-offset*std::sin(a),radius*std::sin(a)+offset*std::cos(a),
                         bottom+height*(.01+.095*level)};
        };
        for(int step=0;step<12;++step) {
            const double a=step/12.,b=(step+1)/12.;
            auto p=brace(a,-1,0),q=brace(a,1,0),r=brace(b,1,0),s=brace(b,-1,0);
            auto P=brace(a,-1,1),Q=brace(a,1,1),R=brace(b,1,1),S=brace(b,-1,1);
            mesh.face({P,S,R,Q},fanBrace);mesh.face({p,q,r,s},fanBrace);
            mesh.face({p,s,S,P},fanBrace);mesh.face({q,Q,R,r},fanBrace);
            if(step==0)mesh.face({p,P,Q,q},fanBrace);
            if(step==11)mesh.face({s,r,R,S},fanBrace);
        }
    }
    return d;
}
