// SPDX-License-Identifier: GPL-3.0-only
// This header is included by package.cpp inside GXPackage.

inline Object generateAudioMonitor(const Object &recipe,Mesh &mesh) {
    const auto p=recipe.value("parameters_mm").toObject();
    auto mm=[&](const char *key) {return dimension(p,QString::fromLatin1(key));};
    const double width=mm("body_width"),depth=mm("body_length"),height=mm("body_height");
    const double axisHeight=mm("driver_height"),flange=mm("driver_diameter")/2;
    const double cutout=mm("baffle_cutout")/2,motorDepth=mm("driver_depth"),lip=mm("flange_thickness");
    const double bevel=mm("cabinet_bevel"),wall=mm("cabinet_wall"),bolt=mm("bolt_circle")/2;
    const double screw=mm("bolt_diameter")/2;
    if (std::min({width,depth,height,axisHeight,flange,cutout,motorDepth,lip,bevel,wall,bolt,screw})<=0 ||
        recipe.value("pin_count").toDouble()!=2 || cutout>=bolt-screw ||
        flange<=bolt+screw || flange+bevel>=std::min({width/2,axisHeight,height-axisHeight}) ||
        depth<=motorDepth+2*wall || bevel>=wall || lip>=motorDepth*.2 || cutout<lip*3)
        throw std::invalid_argument("The cabinet, driver and mounting screws must have compatible dimensions.");
    constexpr int steps=96;
    auto angle=[](int i) {return 2*std::numbers::pi*i/steps;};
    auto polar=[](double t,double radius,double position,double x,double z) {
        return Point{x+radius*std::cos(t),position,z+radius*std::sin(t)};
    };
    auto band=[&](double x,double z,double r0,double y0,double r1,double y1,int part,int terminal=0) {
        for (int i=0;i<steps;++i) {
            const double a=angle(i),b=angle(i+1);
            if (r1==0) mesh.face({polar(a,r0,y0,x,z),polar(b,r0,y0,x,z),{x,y1,z}},part,terminal);
            else mesh.face({polar(a,r0,y0,x,z),polar(b,r0,y0,x,z),polar(b,r1,y1,x,z),polar(a,r1,y1,x,z)},part,terminal);
        }
    };
    auto profile=[&](std::initializer_list<std::pair<double,double>> points,int part) {
        for (auto a=points.begin(),b=a+1;b!=points.end();++a,++b)
            band(0,0,a->first,a->second,b->first,b->second,part);
    };
    // Trace an eight-sided cabinet profile along rays from the actual
    // driver axis. Adjacent rays provide quads around the real cutout.
    auto rim=[&](double t,double y,double inset) {
        const double x=std::cos(t),z=std::sin(t);
        const double a=width/2-inset;
        const double b=(z>=0?height-axisHeight:axisHeight)-inset;
        double radius=(a+b-bevel)/(std::abs(x)+std::abs(z));
        if (std::abs(x)>1e-12) radius=std::min(radius,a/std::abs(x));
        if (std::abs(z)>1e-12) radius=std::min(radius,b/std::abs(z));
        return Point{radius*x,y,radius*z};
    };
    for (int i=0;i<steps;++i) {
        const double a=angle(i),b=angle(i+1);
        mesh.face({rim(a,0,bevel),rim(b,0,bevel),polar(b,cutout,0,0,0),polar(a,cutout,0,0,0)},11);
        mesh.face({rim(a,0,bevel),rim(a,bevel,0),rim(b,bevel,0),rim(b,0,bevel)},14);
        mesh.face({rim(a,bevel,0),rim(a,depth-bevel,0),rim(b,depth-bevel,0),rim(b,bevel,0)},10);
        mesh.face({rim(a,depth-bevel,0),rim(a,depth,bevel),rim(b,depth,bevel),rim(b,depth-bevel,0)},14);
        mesh.face({rim(a,depth,bevel),rim(b,depth,bevel),{0,depth,0}},11);
    }
    const double surroundRadius=cutout*.985,coneRadius=cutout*.89,neck=cutout*.28;
    profile({{cutout,0},{flange,0},{flange,-lip*.72},{flange-lip*.28,-lip},{surroundRadius,-lip}},14);
    profile({{surroundRadius,-lip},{surroundRadius*.972,-lip},{surroundRadius*.952,-lip*1.52},
        {surroundRadius*.926,-lip*1.72},{surroundRadius*.907,-lip*1.45},{coneRadius,-lip*.22}},13);
    profile({{coneRadius,-lip*.22},{coneRadius*.88,motorDepth*.04},{coneRadius*.73,motorDepth*.103},
        {coneRadius*.57,motorDepth*.181},{neck,motorDepth*.30}},12);
    profile({{neck,motorDepth*.30},{neck*.83,motorDepth*.29},{neck*.70,motorDepth*.23},
        {neck*.56,motorDepth*.12},{neck*.40,motorDepth*.035},{neck*.18,0},{0,-lip*.22}},15);
    // The open basket, magnet stack and lead tabs stay individually
    // identifiable by their face roles in the package dataset.
    const double motor=cutout*.63;
    profile({{motor, motorDepth*.66},{motor,motorDepth*.96},{motor*.94,motorDepth},{0,motorDepth}},15);
    profile({{motor*.97,motorDepth*.66},{motor*1.04,motorDepth*.68},{motor*1.04,motorDepth*.74}},14);
    for (int i=0;i<6;++i) {
        const double t=2*std::numbers::pi*i/6+std::numbers::pi/6;
        mesh.face({polar(t-.07,cutout,wall,0,0),polar(t+.07,cutout,wall,0,0),
            polar(t+.09,motor,motorDepth*.69,0,0),polar(t-.09,motor,motorDepth*.69,0,0)},14);
        const auto boltCenter=polar(t,bolt,-lip,0,0);
        const auto x=boltCenter.x,z=boltCenter.z;
        band(x,z,screw*1.25,-lip,screw*1.25,-lip-.8,15);
        band(x,z,screw*1.25,-lip-.8,0,-lip-.8,15);
        mesh.box({x,-lip-.83,z},{screw*1.34,.1,screw*.32},13);
    }
    for (double x : {-width*.32,width*.32}) for (double y : {depth*.18,depth*.82})
        mesh.cylinder({x,y,-axisHeight-1.6},8,3.2,false,13);
    mesh.box({0,depth+.7,-axisHeight*.70},{width*.31,1.4,height*.17},15);
    Array terminals;
    for (int number : {1,2}) {
        const double x=(number==1?-1:1)*width*.057,z=-axisHeight*.70;
        band(x,z,6,depth+1.4,6,depth+4.5,number==1?17:13,number);
        band(x,z,6,depth+4.5,3.3,depth+6.6,16,number);
        band(x,z,3.3,depth+6.6,0,depth+6.6,16,number);
        terminals.append(Object{{"number",QString::number(number)},{"position_mm",Array{x,depth+6.6,z}},
            {"geometry_part",16},{"provenance","nominal cabinet binding posts"}});
    }
    auto output=recipe;
    output["terminals"]=terminals;
    output["terminal_count"]=terminals.size();
    output["working_unit"]="mm";
    output["coordinate_system"]="Origin at woofer center on the baffle. Front faces -Y, +Z is up.";
    output["model_type"]="nominal_parametric";
    output["representation"]="Sealed monitor cabinet with Dayton driver envelope. Diaphragm, motor, enclosure and connections are approximate model geometry.";
    output["parts"]=Object{{"10","Wood cabinet"},{"11","Baffle and rear panel"},{"12","Anodized aluminum cone"},
        {"13","Surround, hardware and feet"},{"14","Driver basket and rim"},{"15","Phase plug, fasteners and magnet housing"},
        {"16","Binding posts"},{"17","Positive terminal insulation"}};
    return output;
}
