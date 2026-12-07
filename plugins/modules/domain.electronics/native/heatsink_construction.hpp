// SPDX-License-Identifier: GPL-3.0-only
// In the HeatSink namespace after the general plate and fan tessellators.
inline double turn(const QPointF &a,const QPointF &b,const QPointF &c) {
    return (b.x()-a.x())*(c.y()-a.y())-(b.y()-a.y())*(c.x()-a.x());
}

inline void extrude(Mesh &mesh,QList<QPointF> section,double length,int region) {
    if(section.size()<3||section.size()>1024||length<=0)throw std::runtime_error("Invalid extruded cross-section");
    double signedArea=0;
    for(qsizetype i=0;i<section.size();++i) {
        const auto a=section[i],b=section[(i+1)%section.size()];
        signedArea+=a.x()*b.y()-a.y()*b.x();
    }
    if(signedArea<0)std::reverse(section.begin(),section.end());
    const auto at=[&](qsizetype i,double x){return Point{x,section[i].x(),section[i].y()};};
    QList<qsizetype> active;
    const double half=length/2;
    for(qsizetype i=0;i<section.size();++i) {
        const auto j=(i+1)%section.size();
        mesh.face({at(i,-half),at(j,-half),at(j,half),at(i,half)},region);
        active.append(i);
    }
    // Clip convex ears so the end caps exactly follow a concave fin profile.
    while(active.size()>=3) {
        bool clipped=false;
        for(qsizetype i=0;i<active.size();++i) {
            const auto a=active[(i+active.size()-1)%active.size()],b=active[i],c=active[(i+1)%active.size()];
            const double area=turn(section[a],section[b],section[c]);
            if(std::abs(area)<1e-10){active.removeAt(i);clipped=true;break;}
            if(area<0)continue;
            bool blocked=false;
            for(const auto point:active) {
                if(point==a||point==b||point==c)continue;
                if(turn(section[a],section[b],section[point])>=-1e-10&&
                   turn(section[b],section[c],section[point])>=-1e-10&&
                   turn(section[c],section[a],section[point])>=-1e-10){blocked=true;break;}
            }
            if(blocked)continue;
            mesh.face({at(c,-half),at(b,-half),at(a,-half)},region);
            mesh.face({at(a,half),at(b,half),at(c,half)},region);
            active.removeAt(i);clipped=true;break;
        }
        if(!clipped)throw std::runtime_error("Cross-section must be a simple closed profile");
    }
}

inline Point xyz(const QJsonValue &raw) {
    const auto a=raw.toArray();
    if(a.size()!=3)throw std::runtime_error("Heat sink construction requires a three-coordinate point");
    return {a[0].toDouble(),a[1].toDouble(),a[2].toDouble()};
}

inline void sweptPipe(Mesh &mesh,const Object &part,int region) {
    const auto path=part.value("path_mm").toArray();
    if(path.size()<2||path.size()>512)throw std::runtime_error("Invalid heat-pipe centreline");
    const auto width=part.value("width_mm").toDouble(), thickness=part.value("thickness_mm").toDouble();
    if(width<thickness||thickness<=0)throw std::runtime_error("Invalid heat-pipe cross-section");
    constexpr int sides=40;
    const auto subtract=[](Point a,Point b){return Point{a.x-b.x,a.y-b.y,a.z-b.z};};
    const auto times=[](Point a,double scale){return Point{a.x*scale,a.y*scale,a.z*scale};};
    const auto dot=[](Point a,Point b){return a.x*b.x+a.y*b.y+a.z*b.z;};
    const auto cross=[](Point a,Point b){return Point{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};};
    const auto unit=[&](Point a) {
        const auto length=std::hypot(a.x,a.y,a.z);
        if(length<1e-8) throw std::runtime_error("Degenerate heat-pipe sweep direction");
        return times(a,1/length);
    };
    QList<QList<Point>> rings;
    Point side{};
    for(qsizetype i=0;i<path.size();++i) {
        const auto p=xyz(path[i]),a=xyz(path[std::max<qsizetype>(0,i-1)]),b=xyz(path[std::min(i+1,path.size()-1)]);
        if(i>0 && dot(subtract(p,a),subtract(p,a))<1e-16)
            throw std::runtime_error("Heat-pipe centerline has consecutive identical stations");
        const auto tangent=unit(subtract(b,a));
        if(i==0) side=cross(std::abs(tangent.z)<.95?Point{0,0,1}:Point{0,1,0},tangent);
        side=unit(subtract(side,times(tangent,dot(side,tangent))));
        const auto top=cross(tangent,side);
        QList<Point> ring;
        for(int j=0;j<sides;++j) {
            const double angle=(j+.5)*tau/sides,c=std::cos(angle),t=std::sin(angle);
            const double offset=c*thickness/2+std::copysign((width-thickness)/2,c);
            ring.append({p.x+side.x*offset+top.x*t*thickness/2,
                         p.y+side.y*offset+top.y*t*thickness/2,
                         p.z+side.z*offset+top.z*t*thickness/2});
        }
        rings.append(ring);
    }
    auto first=rings.front();
    std::reverse(first.begin(),first.end());mesh.face(first,region);
    mesh.face(rings.back(),region);
    for(qsizetype i=1;i<rings.size();++i)for(int j=0;j<sides;++j) {
        const int next=(j+1)%sides;
        mesh.face({rings[i-1][j],rings[i-1][next],rings[i][next],rings[i][j]},region);
    }
}

inline Object buildConstruction(const Object &recipe,Mesh &mesh) {
    const auto parts=recipe.value("parts").toArray();
    if(parts.isEmpty()||parts.size()>96)throw std::runtime_error("Invalid number of heatsink construction regions");
    int region=30;
    Object labels;
    Array fanRegions;
    for(const auto &value:parts) {
        const auto part=value.toObject();
        const auto shape=part.value("shape").toString();
        const auto origin=part.contains("origin_mm")?xyz(part.value("origin_mm")):Point{0,0,0};
        const auto name=part.value("id").toString();
        const auto color=part.value("color").toString();
        bool valid=false;
        const auto rgb=color.mid(1).toUInt(&valid,16);
        if(!valid||color.size()!=7||!color.startsWith(QLatin1Char(35))||name.isEmpty())throw std::runtime_error("Invalid heatsink region appearance");
        Mesh local;
        if(shape=="extrusion") {
            QList<QPointF> outline;
            for(const auto &point:part.value("profile_yz_mm").toArray()) {
                const auto row=point.toArray();
                if(row.size()!=2)throw std::runtime_error("Invalid heatsink cross-section point");
                outline.append({row[0].toDouble(),row[1].toDouble()});
            }
            extrude(local,outline,part.value("length_mm").toDouble(),region);
        } else if(shape=="heat_pipe") {
            sweptPipe(local,part,region);
        } else {
            const auto size=xyz(part.value("size_mm"));
            if(std::min({size.x,size.y,size.z})<=0)throw std::runtime_error("Heat sink part dimensions must be positive");
            if(shape=="box")local.box({0,0,size.z/2},size,region);
            else if(shape=="axial_fan") {
                if(std::abs(size.x-size.y)>1e-8)throw std::runtime_error("Axial fan requires a square frame");
                fan(local,size.x,size.z,0,part);
            } else if(shape=="plate") {
                QList<Hole> holes;
                for(const auto &value:part.value("holes").toArray()) {
                    const auto h=xyz(value);
                    if(h.z<=0)throw std::runtime_error("Heat sink bore diameter must be positive");
                    holes.append({h.x,h.y,h.z/2});
                }
                for(const auto &value:part.value("slots").toArray()) {
                    const auto row=value.toArray();
                    if(row.size()!=4) throw std::runtime_error("Expected four slot parameters");
                    const auto width=row.at(2).toDouble(),length=row.at(3).toDouble();
                    if(width<=0||length<width)
                        throw std::runtime_error("Expected a slot with width and overall length");
                    holes.append({row[0].toDouble(),row[1].toDouble(),width/2,(length-width)/2});
                }
                base(local,size.x,size.y,0,size.z,region,holes);
            } else if(shape=="pin_array") {
                const int cols=part.value("columns").toInt(),rows=part.value("rows").toInt();
                const auto px=part.value("pitch_x_mm").toDouble(),py=part.value("pitch_y_mm").toDouble();
                const auto w=part.value("pin_width_mm").toDouble(),d=part.value("pin_depth_mm").toDouble();
                if(std::min(rows,cols)<1||std::max(rows,cols)>36||w<=0||d<=0||px<w||py<d)
                    throw std::runtime_error("Invalid heat-sink pin array");
                for(int i=0;i<cols;++i)for(int j=0;j<rows;++j) {
                    const Point p{(i-(cols-1)/2.)*px,(j-(rows-1)/2.)*py,size.z/2};
                    if(part.value("section")=="round")local.cylinder(p,w/2,size.z,false,region);
                    else if(part.value("clip_to_size").toBool()) {
                        const auto left=std::max(-size.x/2,p.x-w/2),right=std::min(size.x/2,p.x+w/2);
                        const auto lower=std::max(-size.y/2,p.y-d/2),upper=std::min(size.y/2,p.y+d/2);
                        if(right>left && upper>lower)
                            local.box({(left+right)/2,(lower+upper)/2,p.z},{right-left,upper-lower,size.z},region);
                    } else local.box(p,{w,d,size.z},region);
                }
            } else throw std::runtime_error("Unknown heatsink construction part");
        }
        labels.insert(QString::number(region),part.value("region"));
        mesh.setPartColor(region,{((rgb>>16)&255)/255.,((rgb>>8)&255)/255.,(rgb&255)/255.});
        QHash<int,int> fanMaterials;
        if(shape=="axial_fan") {
            using Appearance=std::tuple<int,QString,QString,QString>;
            for(const auto &[role,key,defaultColor,label]:std::array<Appearance,6>{
                    Appearance{fanFrame,"frame_color",color,"Stationary frame"},
                    {fanBlade,"blade_color",color,"Impeller blades"}, {fanHub,"hub_color","#573c31","Impeller hub"},
                    {fanCap,"cap_color","#685a4e","Impeller cap"}, {fanMotor,"motor_color","#353a41","Stationary motor"},
                    {fanBrace,"frame_color",color,"Stationary supports"}}) {
                const auto tint=part.value(key).toString(defaultColor);
                bool tintValid=false;
                const auto value=tint.mid(1).toUInt(&tintValid,16);
                if(!tintValid||tint.size()!=7||!tint.startsWith(QLatin1Char(35)))
                    throw std::runtime_error("Invalid fan material color");
                const int id=200+region*8+fanMaterials.size();
                fanMaterials.insert(role,id);
                labels.insert(QString::number(id),name+": "+label);
                mesh.setPartColor(id,{((value>>16)&255)/255.,((value>>8)&255)/255.,(value&255)/255.});
            }
            fanRegions.append(Object{{"id",name},{"impeller_id",name+".impeller"},{"stationary_id",name+".stationary"},{"origin_mm",Array{origin.x,origin.y,origin.z}},{"axis",Array{0,0,1}},
                {"blade_count",part.value("blade_count").toInt(9)},
                {"impeller",Array{fanMaterials[fanBlade],fanMaterials[fanHub],fanMaterials[fanCap]}},
                {"frame",Array{fanMaterials[fanFrame]}},{"motor",Array{fanMaterials[fanMotor]}},
                {"supports",Array{fanMaterials[fanBrace]}}});
        }
        local.visit([&](const auto &vertices,int material,int) {
            QList<Point> shifted;
            for(const auto &p:vertices)shifted.append({p.x+origin.x,p.y+origin.y,p.z+origin.z});
            mesh.face(shifted,fanMaterials.value(material,region));
        });
        ++region;
    }
    Object result=recipe;
    result.insert("terminals",Array{});
    result.insert("coordinate_system","Millimetres; right-handed; model-local coordinates.");
    result.insert("representation","Source-attributed construction geometry; thermal measurements are separate.");
    result.insert("part_roles",labels);
    if(!fanRegions.isEmpty()) result.insert("fan_regions",fanRegions);
    return result;
}
