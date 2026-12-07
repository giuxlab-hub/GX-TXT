// SPDX-License-Identifier: GPL-3.0-only
// Nominal package surfaces shared by the library preview and Perfboard Workbench.
inline void annulus(Mesh &mesh, Point center, double inner, double outer, double height, int part,
                    bool vertical=false) {
    auto point=[&](double r,int n,double offset) {
        const double a=n*2*std::numbers::pi/32;
        return vertical ? Point{center.x+r*std::cos(a),center.y+offset,center.z+r*std::sin(a)}
                        : Point{center.x+r*std::cos(a),center.y+r*std::sin(a),center.z+offset};
    };
    for(int i=0;i<32;++i) {
        const auto [low,high]=std::pair{-height/2,height/2};
        mesh.face({point(inner,i,high),point(outer,i,high),point(outer,i+1,high),point(inner,i+1,high)},part);
        mesh.face({point(inner,i+1,low),point(outer,i+1,low),point(outer,i,low),point(inner,i,low)},part);
        mesh.face({point(outer,i,low),point(outer,i+1,low),point(outer,i+1,high),point(outer,i,high)},part);
        mesh.face({point(inner,i+1,low),point(inner,i,low),point(inner,i,high),point(inner,i+1,high)},part);
    }
}

inline bool perfboardBody(Mesh &mesh, const QString &style, const Object &p, double base,
                         double l, double w, double h, int pins) {
    if(style.isEmpty()) return false;
    mesh.setPartColor(0,{.13,.14,.16});
    mesh.setPartColor(1,{.76,.79,.82});
    mesh.setPartColor(2,{.86,.87,.82});
    mesh.setPartColor(3,{.68,.7,.73});
    mesh.setPartColor(4,{.74,.56,.27});
    if(style=="resistor" || style=="diode" || style=="inductor") {
        if(style=="resistor") mesh.setPartColor(0,{.71,.56,.37});
        if(style=="inductor") mesh.setPartColor(0,{.20,.31,.29});
        if(style=="diode" && w<2.1) mesh.setPartColor(0,{.75,.28,.13});
        const Point c{0,0,base+w/2};
        mesh.cylinder(c,w/2,l,true,0);
        if(style=="diode") {
            mesh.cylinder({-.33*l,0,c.z},w/2+.012,.11*l,true,2);
        } else if(style=="resistor") {
            mesh.setPartColor(5,{.26,.105,.05});
            mesh.setPartColor(6,{.65,.24,.055});
            mesh.setPartColor(7,{.17,.145,.12});
            mesh.cylinder({-.31*l,0,c.z},w/2+.012,.065*l,true,5);
            mesh.cylinder({-.18*l,0,c.z},w/2+.012,.065*l,true,6);
            mesh.cylinder({-.05*l,0,c.z},w/2+.012,.065*l,true,7);
            mesh.cylinder({.31*l,0,c.z},w/2+.012,.065*l,true,4);
        }
    } else if(style=="electrolytic" || style=="choke" || style=="radial_diode") {
        if(style=="electrolytic") mesh.setPartColor(0,{.12,.22,.33});
        if(style=="choke") mesh.setPartColor(0,{.21,.23,.25});
        mesh.cylinder({0,0,base+h/2},w/2,h,false,0);
        mesh.cylinder({0,0,base+h-.08},w*.455,.16,false,3);
        if(style=="electrolytic") {
            mesh.box({-w*.47,0,base+h*.48},{w*.055,w*.21,h*.9},2);
            mesh.box({0,0,base+h+.008},{w*.55,.14,.018},0);
            mesh.box({0,0,base+h+.009},{.14,w*.55,.019},0);
        } else if(style=="radial_diode") {
            mesh.cylinder({0,0,base+h*.78},w/2+.012,.11*h,false,2);
        }
    } else if(style=="film" || style=="ceramic" || style=="radial_resistor") {
        mesh.setPartColor(0,style=="film"?std::array<double,3>{.23,.43,.58}:style=="ceramic"?
                         std::array<double,3>{.75,.45,.20}:std::array<double,3>{.38,.43,.43});
        mesh.box({0,0,base+h/2},{l,w,h},0);
    } else if(style=="to92") {
        QList<Point> low,high;
        // The flat face is at the front of the molded D-section.
        for(int i=0;i<=24;++i) {
            const double a=-.18*std::numbers::pi+i*1.36*std::numbers::pi/24;
            const double x=std::cos(a)*l/2;
            const double y=std::sin(a)*w*.56+w*.06;
            low.append({x,y,base}); high.append({x,y,base+h});
        }
        mesh.face(high,0);
        auto bottom=low; std::reverse(bottom.begin(),bottom.end()); mesh.face(bottom,0);
        for(qsizetype i=0;i<low.size();++i) {
            const auto next=(i+1)%low.size();
            mesh.face({low[i],low[next],high[next],high[i]},0);
        }
    } else if(style=="power") {
        const double rise=dimension(p,"tab_rise"), bore=dimension(p,"tab_bore");
        mesh.box({0,0,base+(h-rise)/2},{l,w,h-rise},0);
        const double y=(w-.65)/2,z=base+h-rise/2;
        annulus(mesh,{0,y,z},bore/2,rise*.46,.65,3,true);
        const double section=(l-rise*.9)/2;
        if(section>0) for(int side:{-1,1})
            mesh.box({side*(l-section)/2,y,z},{section,.65,rise},3);
        mesh.box({0,y,base+(h-rise)/2},{l,.65,h-rise},3);
    } else if(style=="to3") {
        const double spacing=dimension(p,"fixing_pitch");
        const double bore=dimension(p,"tab_bore");
        mesh.cylinder({0,0,base+.9},w/2,1.8,false,3);
        mesh.cylinder({0,0,base+(h+1.8)/2},w*.41,h-1.8,false,3);
        mesh.cylinder({0,0,base+h-.12},w*.385,.24,false,0);
        for(int side:{-1,1}) {
            annulus(mesh,{side*spacing/2,0,base+.9},bore/2,(l-spacing)/2,1.8,3);
            mesh.box({side*(spacing*.5-(l-spacing)*.27),0,base+.9},{(l-spacing)*.54,w*.50,1.8},3);
        }
    } else if(style=="adapter") {
        mesh.setPartColor(0,{.12,.37,.28});
        mesh.box({0,0,base+h/2},{l,w,h},0);
        const double top=base+h, span=dimension(p,"lead_span"), pitch=dimension(p,"pitch");
        const double landPitch=dimension(p,"smd_pitch"), footprint=dimension(p,"smd_span");
        const int sides=p.value("smd_sides").toInt(2);
        for(int i=0;i<pins/2;++i) {
            const auto x=(i-(pins/2-1)/2.)*pitch;
            for(int side:{-1,1})
                annulus(mesh,{x,side*span/2,top+.018},.36,.74,.036,4);
        }
        for(int side=0;side<sides;++side) for(int i=0;i<pins/sides;++i) {
            const auto offset=(i-(pins/sides-1)/2.)*landPitch;
            const auto edge=(side<2?-1:1)*footprint/2;
            const auto width=std::min(.55,landPitch*.60);
            const bool xwise=sides==4 && side%2==1;
            const auto at= sides==4 ? (side==0||side==3?-footprint/2:footprint/2) : (side==0?-footprint/2:footprint/2);
            Q_UNUSED(edge);
            mesh.box({xwise?at:offset,xwise?offset:at,top+.027},xwise?Point{1.05,width,.054}:Point{width,1.05,.054},4);
        }
    } else if(style=="dip") {
        mesh.setPartColor(0,{.13,.14,.17});
        mesh.setPartColor(5,{.19,.20,.23});
        mesh.box({0,0,base+h*.41},{l,w,h*.82},0);
        // Emboss the standard pin-one end with a molded semicircular recess.
        const double x=l*.4825, y=w*.47, z=base+h*.82, top=base+h;
        const double r=std::min(w*.22,l*.16);
        QList<Point> outline{{-x,-y,top},{x,-y,top},{x,y,top},{-x,y,top}};
        for(int i=0;i<=12;++i) {
            const double a=std::numbers::pi*(.5-double(i)/12.);
            outline.append({-x+r*std::cos(a),r*std::sin(a),top});
        }
        for(qsizetype i=0;i<outline.size();++i) {
            const auto a=outline[i], b=outline[(i+1)%outline.size()];
            mesh.face({{0,0,top},a,b},5);
            mesh.face({{0,0,z},{b.x,b.y,z},{a.x,a.y,z}},5);
            mesh.face({{a.x,a.y,z},{b.x,b.y,z},b,a},5);
        }
    } else throw std::runtime_error("Unknown nominal perfboard package style");
    return true;
}
