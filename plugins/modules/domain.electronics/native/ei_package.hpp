// SPDX-License-Identifier: GPL-3.0-only
// This header is included by package.cpp inside GXPackage.

inline Object generateEITransformer(const Object &recipe,Mesh &mesh) {
    const auto p=recipe.value("parameters_mm").toObject();
    auto mm=[&](const char *key,double fallback=-1) {return dimension(p,QString::fromLatin1(key),fallback);};
    const GXEI::Geometry shape{mm("center_limb"),mm("outer_limb"),mm("window_width"),mm("window_length"),
        mm("yoke"),mm("stack"),mm("mating_gap",0),mm("primary_length"),mm("secondary_length"),
        mm("coil_separation"),mm("clearance"),mm("bobbin_wall"),mm("primary_build"),mm("secondary_build")};
    const double bodyLength=mm("body_length"),bodyWidth=mm("body_width"),height=mm("body_height");
    const double base=mm("base_height"), cover=mm("cover_wall"), sheet=mm("lamination_pitch");
    const double row=mm("terminal_row_spacing"),pitch=mm("pitch"),pin=mm("lead_width"),tail=mm("lead_length");
    const double mount=mm("mount_spacing"), socket=mm("mount_diameter");
    const double partition=mm("secondary_partition",0);
    const auto pinCount=recipe.value("pin_count").toDouble();
    if (partition>=shape.secondaryLength||(pinCount==4&&partition>0))
        throw std::invalid_argument("The secondary partition must fit within the secondary winding envelope.");
    const double windingWidth=shape.coilY()+std::max(shape.primaryBuild,shape.secondaryBuild);
    const double windingDepth=shape.coilZ()+std::max(shape.primaryBuild,shape.secondaryBuild);
    if (std::min({shape.center,shape.outer,shape.window,shape.length,shape.yoke,shape.stack,
                  shape.primaryLength,shape.secondaryLength,shape.clearance,shape.bobbin,
                  shape.primaryBuild,shape.secondaryBuild,cover,base,sheet,row,pitch,pin,tail,mount,socket})<=0 ||
        (pinCount!=4&&pinCount!=6) || pin>=pitch || socket>=pitch ||
        mount+socket>bodyWidth || row+pin>bodyLength || 7*pitch+pin>bodyWidth ||
        shape.coreLength()+2*cover>bodyLength || std::max(shape.halfWidth(),windingWidth)+cover>bodyWidth/2 ||
        2*windingDepth+base+cover>height || shape.stack/sheet>256)
        throw std::invalid_argument("EI geometry, terminal rows, laminations and cover must fit inside the package envelope.");
    shape.validate();
    const double centreZ=base+windingDepth;
    const double origin=-shape.coreLength()/2;
    const double half=shape.halfWidth();
    auto box=[&](double x0,double x1,double y0,double y1,double z0,double z1,int part) {
        mesh.box({(x0+x1)/2,(y0+y1)/2,(z0+z1)/2},{x1-x0,y1-y0,z1-z0},part);
    };
    // Interleaving is a representative construction. A gapped core retains
    // the same E orientation so the specified gap stays on a single plane.
    const int layers=std::max(1,int(std::lround(shape.stack/sheet)));
    const double pitchZ=shape.stack/layers;
    const double baseZ=centreZ-shape.stack/2;
    for (int i=0;i<layers;++i) {
        const double z=baseZ+i*pitchZ;
        const double top=z+pitchZ*.95;
        const bool flip=!shape.gap&&i%2;
        const int e=i%2?5:4;
        auto plate=[&](double a,double b,double y0,double y1,int part) {
            if (flip) {a=shape.coreLength()-a;b=shape.coreLength()-b;std::swap(a,b);}
            box(a+origin,b+origin,y0,y1,z,top,part);
        };
        plate(0,shape.yoke,-half,half,e);
        for (auto band : {std::pair{-half,-shape.windowEnd()},
                          std::pair{-shape.inner(),shape.inner()},
                          std::pair{shape.windowEnd(),half}})
            plate(shape.yoke,shape.openEnd(),band.first,band.second,e);
        plate(shape.openEnd()+shape.gap,shape.coreLength(),-half,half,6);
    }
    auto sleeve=[&](double x0,double x1,double y,double z,double thickness,int role) {
        // Four non-overlapping bars leave the real central-limb aperture open.
        box(x0,x1,-y-thickness,-y,centreZ-z,centreZ+z,role);
        box(x0,x1,y,y+thickness,centreZ-z,centreZ+z,role);
        box(x0,x1,-y-thickness,y+thickness,centreZ-z-thickness,centreZ-z,role);
        box(x0,x1,-y-thickness,y+thickness,centreZ+z,centreZ+z+thickness,role);
    };
    const double start=origin+shape.windingStart();
    const double end=start+shape.primaryLength+shape.secondaryLength+shape.separation;
    const double innerY=shape.coilY()-shape.bobbin,innerZ=shape.coilZ()-shape.bobbin;
    sleeve(start,end,innerY,innerZ,shape.bobbin,7);
    auto winding=[&](double x0,double x1,double build,int role) {
        const double innerWidth=shape.coilY(),innerDepth=shape.coilZ();
        // The circular corner fillet stays inside the same validated
        // winding envelope used by the scientific region model.
        auto section=[&](int i,double x,bool exterior) {
            const double a=2*std::numbers::pi*i/64;
            const double c=std::cos(a),s=std::sin(a);
            const double u=std::abs(c),v=std::abs(s);
            const double halfY=innerWidth+(exterior?build:0);
            const double halfZ=innerDepth+(exterior?build:0);
            double distance=std::min(u>1e-12?halfY/u:1e30,v>1e-12?halfZ/v:1e30);
            const double radius=std::min(build*.42,2.5);
            if(exterior&&distance*u>halfY-radius&&distance*v>halfZ-radius) {
                const double y=halfY-radius,z=halfZ-radius,dot=y*u+z*v;
                distance=dot+std::sqrt(std::max(0.,dot*dot-y*y-z*z+radius*radius));
            }
            return Point{x,distance*c,centreZ+distance*s};
        };
        for(int i=0;i<64;++i) {
            const auto inner0=section(i,x0,false), inner1=section(i+1,x0,false);
            const auto inner2=section(i,x1,false), inner3=section(i+1,x1,false);
            const auto outer0=section(i,x0,true), outer1=section(i+1,x0,true);
            const auto outer2=section(i,x1,true), outer3=section(i+1,x1,true);
            mesh.face({outer0,outer1,outer3,outer2},role);
            mesh.face({inner0,inner2,inner3,inner1},role);
            mesh.face({inner0,inner1,outer1,outer0},role);
            mesh.face({inner2,outer2,outer3,inner3},role);
        }
    };
    winding(start,start+shape.primaryLength,shape.primaryBuild,8);
    const double secondaryStart=end-shape.secondaryLength, secondaryMid=(end+secondaryStart)/2;
    if (partition>0) {
        winding(secondaryStart,secondaryMid-partition/2,shape.secondaryBuild,9);
        sleeve(secondaryMid-partition/2,secondaryMid+partition/2,innerY,innerZ,shape.bobbin+shape.secondaryBuild,7);
        winding(secondaryMid+partition/2,end,shape.secondaryBuild,20);
    } else winding(secondaryStart,end,shape.secondaryBuild,9);
    const double flange=std::min(shape.clearance,shape.bobbin);
    const double rim=shape.bobbin+std::min(shape.primaryBuild,shape.secondaryBuild);
    sleeve(start-flange,start,innerY,innerZ,rim,7);
    sleeve(end,end+flange,innerY,innerZ,rim,7);
    if (shape.separation>0) {
        const auto mid=start+shape.primaryLength+shape.separation/2;
        const auto width=std::min(shape.separation/2,shape.bobbin);
        sleeve(mid-width/2,mid+width/2,innerY,innerZ,rim,7);
    }
    // A mounting tray and thin case side strips leave the top open for
    // inspection. The lid and potting volume can be added in a separate study.
    for (double y : {-1.,1.}) {
        const double centre=y*(bodyWidth-cover)/2;
        mesh.box({0,centre,base/2},{bodyLength,cover,base},19);
        mesh.box({0,centre,(base+height)/2},{bodyLength,cover,height-base},19);
    }
    for (double x : {-1.,1.}) {
        mesh.box({x*(bodyLength-cover)/2,0,base/2},{cover,bodyWidth-2*cover,base},19);
        mesh.box({x*row/2,0,base/2},{2*pin,7*pitch+2*pin,base},7);
    }
    Array terminals;
    const std::pair<int,int> contacts[]={{1,0},{8,7},{9,7},{10,6},{15,1},{16,0}};
    for (auto [number,slot]:contacts) {
        if (pinCount==4&&(number==9||number==16))continue;
        const double x=number<=8?-row/2:row/2;
        const double y=(slot-3.5)*pitch;
        mesh.cylinder({x,y,(base-tail)/2},pin/2,base+tail,false,1,number);
        terminals.append(Object{{"number",QString::number(number)},{"position_mm",Array{x,y,0}},
            {"geometry_part",1},{"provenance","declared_package_layout"}});
    }
    // Hollow locating bosses on the supplied mounting pitch. Keep the
    // specified bores open instead of depicting them as solid cylinders.
    for (double y : {-mount/2,mount/2}) {
        const double inner=socket/2,outer=inner+cover;
        for (int i=0;i<32;++i) {
            auto vertex=[&](int angle,double radius,double z) {
                const double a=2*std::numbers::pi*angle/32;
                return Point{radius*std::cos(a),y+radius*std::sin(a),z};
            };
            const auto o=vertex(i,outer,0),n=vertex(i+1,outer,0);
            const auto O=vertex(i,outer,base),N=vertex(i+1,outer,base);
            const auto a=vertex(i,inner,0),b=vertex(i+1,inner,0);
            const auto A=vertex(i,inner,base),B=vertex(i+1,inner,base);
            for (const QList<Point> &face : QList<QList<Point>>{{o,n,N,O},{a,A,B,b},{O,N,B,A},{o,a,b,n}})
                mesh.face(face,19);
        }
    }
    auto output=recipe;
    output["terminals"]=terminals;
    output["terminal_count"]=terminals.size();
    output["working_unit"]="mm";
    output["coordinate_system"]="Core centered in XY, center limb along X, mounting plane Z=0.";
    output["model_type"]="nominal_parametric";
    output["representation"]="Sectioned EI package. Published core and mounting envelope and pinout. Internal bobbin, winding envelopes, sheet pitch and case details are nominal.";
    output["parts"]=Object{{"1","Terminals"},{"4","E laminations"},{"5","E laminations"},
        {"6","I laminations"},{"7","Bobbin and pin carrier"},{"8","Primary winding envelope"},
        {"9","Secondary 1 winding envelope"},{"19","Sectioned enclosure and mounting"},
        {"20","Secondary 2 winding envelope"}};
    return output;
}
