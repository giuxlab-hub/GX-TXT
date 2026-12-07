// SPDX-License-Identifier: GPL-3.0-only
#include "../../../../core/native/em_transformer/ei_geometry.hpp"
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QPointF>
#include <QSaveFile>
#include <QSet>
#include <QTextStream>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <numbers>
#include <stdexcept>

namespace GXPackage {
using Object=QJsonObject;
using Array=QJsonArray;
struct Point { double x, y, z; };
struct Face { QList<int> vertices; int part; int terminal; };

inline std::array<double,3> partColor(int part) {
    static constexpr std::array<double,3> colors[]={
        {.28,.45,.63},{.82,.86,.90},{.98,.79,.35},{.86,.62,.29},
        {.33,.37,.43},{.45,.49,.56},{.35,.39,.45},{.76,.66,.42},{.76,.36,.15},{.85,.54,.23},
        {.29,.19,.125},{.067,.073,.082},{.26,.30,.34},{.047,.048,.052},{.255,.27,.29},
        {.18,.205,.23},{.78,.66,.41},{.79,.16,.12},{.16,.19,.23},{.26,.29,.34},{.72,.44,.28},
        {.32,.35,.39},{.69,.55,.38},{.64,.69,.74},{.74,.77,.79},
        {.74,.39,.23},{.50,.54,.56},{.10,.115,.132},{.20,.225,.25}
    };
    if(part>=0 && part<int(std::size(colors))) return colors[part];
    static constexpr std::array<double,3> fanColors[]={{.24,.26,.29},{.39,.42,.46},{.16,.17,.19},{.23,.25,.28}};
    if(part>=29 && part<33) return fanColors[part-29];
    return {.64,.69,.74};
}

class Mesh {
    QList<Point> vertices;
    QList<Face> faces;
    QMap<int,std::array<double,3>> colors;

public:
    std::array<double,3> colorForPart(int part) const {return colors.value(part,partColor(part));}
    void setPartColor(int part,std::array<double,3> color) { colors.insert(part,color); }

    void face(const QList<Point> &points,int part,int terminal=0) {
        QList<int> indices;
        for (auto point:points) {indices.append(vertices.size());vertices.append(point);}
        faces.append({indices,part,terminal});
    }

    template <class Receiver>
    void visit(Receiver receive) const {
        for (const auto &face : faces) {
            QList<Point> points;
            for (int vertex : face.vertices) points.append(vertices.at(vertex));
            receive(points, face.part, face.terminal);
        }
    }

    void box(Point center, Point size, int part, int terminal=0) {
        const int base=vertices.size();
        for (int z : {-1,1}) for (int y : {-1,1}) for (int x : {-1,1})
            vertices.append({center.x+x*size.x/2,center.y+y*size.y/2,center.z+z*size.z/2});
        for (const QList<int> &face : QList<QList<int>>{{0,2,3,1},{4,5,7,6},{0,1,5,4},{2,6,7,3},{0,4,6,2},{1,3,7,5}}) {
            QList<int> indices;
            for (int vertex : face) indices.append(base+vertex);
            faces.append({indices,part,terminal});
        }
    }

    void cylinder(Point center,double radius,double height,bool alongX,int part,int terminal=0) {
        constexpr int sides=48;
        int base=vertices.size();
        for (int layer : {-1,1}) for (int index=0;index<sides;++index) {
            const double angle=2*std::numbers::pi*index/sides;
            const double first=radius*std::cos(angle),second=radius*std::sin(angle);
            vertices.append(alongX ? Point{center.x+layer*height/2,center.y+first,center.z+second} :
                Point{center.x+first,center.y+second,center.z+layer*height/2});
        }
        QList<int> bottom,top;
        for (int i=0;i<sides;++i) {
            const int next=(i+1)%sides;
            bottom.prepend(base+i);
            top.append(base+sides+i);
            faces.append({{base+i,base+next,base+sides+next,base+sides+i},part,terminal});
        }
        faces.append({bottom,part,terminal});
        faces.append({top,part,terminal});
    }

    void writeStl(const QString &path,const QString &label,const QSet<int> &parts) const {
        QSaveFile file(path);
        if (!file.open(QIODevice::WriteOnly)) throw std::runtime_error("Cannot write the fan surface");
        QTextStream out(&file);
        out.setRealNumberPrecision(13);
        out << "solid " << label << "\n";
        for (const auto &face : faces) {
            if(!parts.contains(face.part)) continue;
            const auto a=vertices.at(face.vertices[0]);
            for(qsizetype i=2;i<face.vertices.size();++i) {
                const auto b=vertices.at(face.vertices[i-1]),c=vertices.at(face.vertices[i]);
                const Point u{b.x-a.x,b.y-a.y,b.z-a.z},v{c.x-a.x,c.y-a.y,c.z-a.z};
                const Point n{u.y*v.z-u.z*v.y,u.z*v.x-u.x*v.z,u.x*v.y-u.y*v.x};
                const auto norm=std::hypot(n.x,n.y,n.z);
                if(norm<1e-14) continue;
                out << "  facet normal " << n.x/norm << ' ' << n.y/norm << ' ' << n.z/norm
                    << "\n    outer loop\n";
                for(const auto &p:{a,b,c}) out << "      vertex " << p.x << ' ' << p.y << ' ' << p.z << '\n';
                out << "    endloop\n  endfacet\n";
            }
        }
        out << "endsolid " << label << '\n';
        out.flush();
        if(out.status()!=QTextStream::Ok || !file.commit()) throw std::runtime_error("Cannot commit the fan surface");
    }

    void write(const QString &path) {
        QSaveFile file(path);
        if (!file.open(QIODevice::WriteOnly)) throw std::runtime_error("Cannot write the 3D geometry");
        QTextStream out(&file);
        out.setRealNumberPrecision(11);
        qsizetype triangles=0;
        for (const auto &face : faces) triangles += face.vertices.size()-2;
        out << "<?xml version=\"1.0\"?>\n"
            << "<!-- SPDX-License-Identifier: GPL-3.0-only -->\n"
            << "<VTKFile type=\"PolyData\" version=\"0.1\" byte_order=\"LittleEndian\"><PolyData>"
            << "<Piece NumberOfPoints=\"" << vertices.size() << "\" NumberOfVerts=\"0\" NumberOfLines=\"0\" NumberOfStrips=\"0\" NumberOfPolys=\""
            << triangles << "\">\n<Points><DataArray type=\"Float64\" NumberOfComponents=\"3\" format=\"ascii\">\n";
        for (auto v : vertices) out << v.x << ' ' << v.y << ' ' << v.z << '\n';
        out << "</DataArray></Points><Polys><DataArray type=\"Int32\" Name=\"connectivity\" format=\"ascii\">\n";
        // Fan triangulation is exact for these convex faces.
        for (const auto &f : faces) for (int i=2;i<f.vertices.size();++i)
            out << f.vertices[0] << ' ' << f.vertices[i-1] << ' ' << f.vertices[i] << '\n';
        out << "</DataArray><DataArray type=\"Int32\" Name=\"offsets\" format=\"ascii\">";
        for (qsizetype i=1;i<=triangles;++i) out << i*3 << ' ';
        out << "</DataArray></Polys><CellData Scalars=\"Part\"><DataArray type=\"Int32\" Name=\"Part\" format=\"ascii\">";
        for (const auto &f : faces) for (int i=2;i<f.vertices.size();++i) out << f.part << ' ';
        out << "</DataArray><DataArray type=\"Int32\" Name=\"Terminal\" format=\"ascii\">";
        for (const auto &f : faces) for (int i=2;i<f.vertices.size();++i) out << f.terminal << ' ';
        out << "</DataArray><DataArray type=\"Float32\" Name=\"ComponentColor\" NumberOfComponents=\"3\" format=\"ascii\">";
        for (const auto &f : faces) {
            const auto color=colors.value(f.part,partColor(f.part));
            for (int i=2;i<f.vertices.size();++i) out << color[0] << ' ' << color[1] << ' ' << color[2] << ' ';
        }
        out << "</DataArray></CellData></Piece></PolyData></VTKFile>\n";
        out.flush();
        if (out.status()!=QTextStream::Ok || !file.commit()) throw std::runtime_error("Cannot publish the 3D geometry");
    }
};

double dimension(const Object &parameters,const QString &key,double fallback=-1) {
    const auto value=parameters.value(key);
    const auto result=value.isUndefined() ? fallback : value.toDouble(-1);
    if (!std::isfinite(result) || result<0 || result>250)
        throw std::runtime_error(("Invalid package dimension: "+key).toStdString());
    return result;
}

#include "ei_package.hpp"
#include "audio_monitor.hpp"
#include "heatsink.hpp"

#include "perfboard_package.hpp"

inline Object generate(const Object &recipe,const QString &path,Mesh *geometry=nullptr) {
    if (recipe.value("version").toInt()!=1) throw std::runtime_error("Unsupported package definition version");
    const auto type=recipe.value("layout").toString();
    if (type=="heatsink") {
        Mesh mesh;
        const auto result=HeatSink::build(recipe,mesh);
        if (!path.isEmpty()) mesh.write(path);
        if (geometry) *geometry=std::move(mesh);
        return result;
    }
    if (type=="transistor_heatsink") {
        const auto parameters=recipe.value("parameters_mm").toObject();
        const double width=dimension(parameters,"body_length");
        const double depth=dimension(parameters,"body_width");
        const double height=dimension(parameters,"body_height");
        const double front=dimension(parameters,"contact_y");
        const double lower=dimension(parameters,"contact_bottom");
        const double finStart=dimension(parameters,"fin_bottom");
        if (width<3 || depth<3 || finStart<=lower || finStart>=lower+height)
            throw std::runtime_error("Invalid vertical heatsink envelope");
        Mesh mesh;
        // The isolator touches the tab at +Y. Fins begin above the
        // contact area so the lower shoe stays within the transistor site.
        mesh.box({0,front+.15,lower+4},{width-.8,.30,8},22);
        mesh.box({0,front+.95,lower+height/2},{width,1.30,height},21);
        for (int fin=-2;fin<=2;++fin)
            mesh.box({fin*width/5,front+(depth+1.6)/2,(finStart+lower+height)/2},
                {width/12,depth-1.6,lower+height-finStart},21);
        if (!path.isEmpty()) mesh.write(path);
        if (geometry) *geometry=std::move(mesh);
        Object result=recipe;
        result.insert("terminals",Array{});
        result.insert("representation","Nominal individual extruded heatsink and electrical isolator. Thermal resistance requires separate characterization.");
        return result;
    }
    if (type=="laminated_ei"||type=="audio_monitor") {
        Mesh mesh;
        const auto result=type=="laminated_ei"?generateEITransformer(recipe,mesh):generateAudioMonitor(recipe,mesh);
        if (!path.isEmpty()) mesh.write(path);
        if (geometry) *geometry=std::move(mesh);
        return result;
    }
    const auto p=recipe.value("parameters_mm").toObject();
    const auto l=dimension(p,"body_length"), w=dimension(p,"body_width"), h=dimension(p,"body_height");
    const auto pitch=dimension(p,"pitch",0), span=dimension(p,"lead_span",0);
    const auto leadWidth=dimension(p,"lead_width"), leadLength=dimension(p,"lead_length");
    const auto leadThickness=dimension(p,"lead_thickness");
    const auto standoff=dimension(p,"standoff",0);
    const auto postHeight=dimension(p,"post_height",0);
    if (postHeight>0 && type!="header") throw std::runtime_error("Mating post height applies only to pin headers");
    const auto declared=recipe.value("pin_count").toDouble();
    if (std::floor(declared)!=declared || declared<2 || declared>128 || std::min({l,w,h,leadWidth,leadLength,leadThickness})<=0)
        throw std::runtime_error("Positive body and lead dimensions and 2–128 terminals are required");
    const int count=int(declared);
    if (pitch && leadWidth>=pitch && type!="chip" && type!="axial") throw std::runtime_error("Terminal width reaches or exceeds pitch");
    Mesh mesh;
    Array terminals;
    const auto through=type=="dip" || type=="radial" || type=="header" || type=="axial" || type=="single_th" || type=="explicit_th";
    const bool axial=type=="axial", radial=type=="radial";
    const auto family=recipe.value("family").toString();
    const bool endCaps=type=="chip" && (family=="Passive SMD chip" || family=="SMD ceramic capacitor");
    if (endCaps && 2*leadLength>=l) throw std::runtime_error("End terminations overlap");
    double bodyBase=standoff;
    if (axial) bodyBase=std::max(standoff,leadThickness);
    const auto style=recipe.value("body_style").toString();
    if (perfboardBody(mesh,style,p,bodyBase,l,w,h,count)) {}
    else if (radial || axial) mesh.cylinder({0,0,bodyBase+(axial?w:h)/2},w/2,axial?l:h,axial,0);
    else if (family=="Tactile switch" || family=="Trimmer potentiometer") {
        mesh.box({0,0,bodyBase+h*.37},{l,w,h*.74},0);
        mesh.cylinder({0,0,bodyBase+h*.87},std::min(l,w)*.29,h*.26,false,2);
    } else mesh.box({0,0,bodyBase+h/2},{endCaps?l-2*leadLength:l,w,h},0);
    auto lead=[&](int pin, double x,double y, bool xwise, bool underside=false) {
        const double z=through ? -leadLength/2 : leadThickness/2;
        Point size=xwise?Point{leadLength,leadWidth,leadThickness}:Point{leadWidth,leadLength,leadThickness};
        if (through) {
            // A header with a specified post extends above the insulating body.
            const double top=bodyBase+(postHeight>0 ? h+postHeight : leadThickness);
            mesh.box({x,y,(top-leadLength)/2},{leadWidth,leadThickness,leadLength+top},1,pin);
        }
        else if (endCaps) mesh.box({x,y,bodyBase+h/2},{leadLength,w,h},1,pin);
        else mesh.box({x,y,z},size,underside?3:1,pin);
        const bool bentLead=type=="dual_smd" || type=="quad" || type=="sot23" || type=="single_smd" || type=="opposed_smd";
        const double distanceToBody=xwise ? std::abs(x)-l/2 : std::abs(y)-w/2;
        // Join the foot to the body when the nominal envelope leaves a gap,
        // including low-standoff packages whose feet sit farther out.
        if (bentLead && (bodyBase>leadThickness || distanceToBody>leadLength/2)) {
            const double edge=xwise?std::copysign(l/2,x):std::copysign(w/2,y);
            const double rise=bodyBase+std::min(h/2,leadThickness*2);
            const double join=xwise? x-edge : y-edge;
            if (std::abs(join)>0.001) {
                mesh.box({xwise?(x+edge)/2:x,xwise?y:(y+edge)/2,rise},
                         xwise?Point{std::abs(join)+leadThickness,leadWidth,leadThickness}:
                               Point{leadWidth,std::abs(join)+leadThickness,leadThickness},1,pin);
                mesh.box({x,y,(rise+leadThickness)/2},{leadWidth,leadWidth,rise},1,pin);
            }
        }
        terminals.append(Object{{"number",QString::number(pin)},{"position_mm",Array{x,y,0}},
            {"geometry_part",1},{"provenance","nominal_package"}});
    };
    if (type=="chip" || type=="opposed_smd" || axial) {
        if (count!=2 || (type=="chip" && leadLength*2>=l) || ((axial || type=="opposed_smd") && span<=l))
            throw std::runtime_error("Two-end package has incompatible body or terminal dimensions");
        const auto distance=axial?span/2:(type=="opposed_smd"?span-leadLength:l-leadLength)/2;
        for (int n=0;n<2;++n) {
            const double x=n?distance:-distance;
            lead(n+1,x,0,true);
            if (axial) mesh.cylinder({(x+std::copysign(l/2,x))/2,0,bodyBase+w/2},leadThickness/2,distance-l/2,true,1,n+1);
        }
    } else if (type=="dual_smd" || type=="dip" || type=="dual_leadless") {
        if (count%2 || pitch<=0 || span<=0 || (count/2-1)*pitch+leadWidth>l+pitch)
            throw std::runtime_error("Dual-row package needs an even pin count, compatible pitch and lead span");
        const auto side=(through?span:span-leadLength)/2;
        if (side<=0) throw std::runtime_error("Lead span must exceed lead length");
        for (int i=0;i<count/2;++i) {
            const auto x=(i-(count/2-1)/2.)*pitch;
            lead(i+1,x,-side,false,type=="dual_leadless");
            lead(count-i,x,side,false,type=="dual_leadless");
            if (through && side>w/2)
                for (auto y : {-side,side}) mesh.box({x,(y+std::copysign(w/2,y))/2,bodyBase+leadThickness/2},
                    {leadWidth,side-w/2+leadThickness,leadThickness},1,y<0?i+1:count-i);
        }
    } else if (type=="quad" || type=="quad_leadless") {
        if (count%4 || pitch<=0 || span<=leadLength || (count/4-1)*pitch+leadWidth>std::min(l,w)+pitch)
            throw std::runtime_error("Four-sided package needs a pin count divisible by four and consistent spacing");
        const auto side=(span-leadLength)/2;
        const int n=count/4;
        for (int i=0;i<n;++i) {
            const auto shift=(i-(n-1)/2.)*pitch;
            const bool contact=type=="quad_leadless";
            lead(i+1,shift,-side,false,contact);
            lead(n+i+1,side,shift,true,contact);
            lead(2*n+i+1,-shift,side,false,contact);
            lead(3*n+i+1,-side,-shift,true,contact);
        }
    } else if (type=="sot23") {
        if (count!=3 || pitch<=0 || span<=leadLength) throw std::runtime_error("SOT-23 needs a three-terminal two-plus-one layout");
        const auto side=(span-leadLength)/2;
        lead(1,-pitch/2,-side,false);lead(2,pitch/2,-side,false);lead(3,0,side,false);
    } else if (type=="explicit_th") {
        const auto pattern=recipe.value("terminal_positions_mm").toArray();
        if (pattern.size()!=count) throw std::runtime_error("Explicit layout needs a position per terminal");
        QSet<int> used;
        for (auto entry:pattern) {
            const auto pin=entry.toArray();
            if (pin.size()!=3 || !pin[0].isDouble() || !pin[1].isDouble() || !pin[2].isDouble())
                throw std::runtime_error("Explicit terminal positions require number, X and Y");
            const int number=pin[0].toInt();
            if (number<1 || number>count || used.contains(number) || std::abs(pin[1].toDouble())>l || std::abs(pin[2].toDouble())>w)
                throw std::runtime_error("Explicit terminal position is inconsistent with the package dimensions");
            used.insert(number);
            lead(number,pin[1].toDouble(),pin[2].toDouble(),false);
        }
    } else if (type=="single_smd" || type=="single_th" || type=="radial" || type=="header") {
        if (pitch<=0 || (count-1)*pitch+leadWidth>l+pitch) throw std::runtime_error("Single row exceeds body or uses invalid pitch");
        const double y=type=="single_smd" ? -(span-leadLength)/2 : 0;
        const auto numbers=recipe.value("pin_numbers").toArray();
        for (int i=0;i<count;++i) lead(numbers.size()==count ? numbers.at(i).toInt() : i+1,
            (i-(count-1)/2.)*pitch,y,false);
    } else throw std::runtime_error("Unknown package terminal layout");

    const double tabX=dimension(p,"tab_length",0),tabY=dimension(p,"tab_width",0);
    if (const auto flange=dimension(p,"vertical_tab_height",0); flange>0) {
        const double thickness=dimension(p,"vertical_tab_thickness");
        const double start=bodyBase+1;
        if (thickness<=0 || tabX<=0 || tabX>l) throw std::runtime_error("Invalid vertical mounting tab");
        mesh.box({0,(w+thickness)/2,start+flange/2},{tabX,thickness,flange},3);
    } else if (tabX>0 && tabY>0) {
        const auto y=(w+tabY)/2;
        const int pin=recipe.value("tab_terminal").toInt();
        mesh.box({0,y,leadThickness/2},{tabX,tabY,leadThickness},3,pin);
        if (pin) terminals.append(Object{{"number",QString::number(pin)},{"position_mm",Array{0,y,0}},
            {"geometry_part",3},{"provenance","nominal_package"}});
    }
    const double exposedX=dimension(p,"exposed_length",0),exposedY=dimension(p,"exposed_width",0);
    if (exposedX>l || exposedY>w) throw std::runtime_error("Exposed pad exceeds the package body");
    if (exposedX>0 && exposedY>0) mesh.box({0,0,leadThickness/2},{exposedX,exposedY,leadThickness},3);
    if (family=="Horizontal rotary potentiometer") {
        const auto shaft=dimension(p,"shaft_length"), diameter=dimension(p,"shaft_diameter");
        const auto bushing=dimension(p,"bushing_length"), axis=dimension(p,"shaft_axis_height");
        if (bushing<=0 || shaft<=bushing || diameter<=0 || axis<=diameter/2 || axis>=bodyBase+h)
            throw std::runtime_error("Rotary shaft dimensions are inconsistent with the mounting face");
        mesh.cylinder({-(l+bushing)/2,0,axis},(diameter+1)/2,bushing,true,3);
        mesh.cylinder({-(l+shaft+bushing)/2,0,axis},diameter/2,shaft-bushing,true,1);
    }
    const auto first=terminals.first().toObject().value("position_mm").toArray();
    const auto marker=std::min(l,w)*.05;
    if ((style.isEmpty() || style=="dip" || style=="adapter" || style=="to92") && (type!="chip" || family=="SMD tantalum") && type!="explicit_th") mesh.cylinder({first[0].toDouble()<0?-l*.35:l*.35,first[1].toDouble()<0?-w*.3:w*.3,
                                    bodyBase+h+marker*.12},marker,marker*.24,false,2);
    if (!path.isEmpty()) mesh.write(path);
    if (geometry) *geometry=std::move(mesh);
    auto output=recipe;
    output["terminals"]=terminals;
    output["terminal_count"]=terminals.size();
    output["working_unit"]="mm";
    output["coordinate_system"]="Body centered in XY, Z up, mounting plane Z=0, nominal pin numbering viewed from above.";
    output["parts"]=Object{{"0","Body"},{"1","Terminals"},{"2","Orientation marker"},{"3","Contact or heat transfer surface"}};
    output["model_type"]="nominal_parametric";
    output["representation"]="Convex surface primitives. Cylinders use 48 facets. Leads show nominal envelopes.";
    return output;
}
}

#ifndef GXTXT_PACKAGE_EMBEDDED
int main(int argc,char **argv) {
    using namespace GXPackage;
    try {
        const bool fanSurface=argc==5 && QByteArray(argv[1])=="--fan-surface";
        const bool validateLibrary=argc==2 && QByteArray(argv[1])=="--validate-library";
        const qsizetype inputLimit=validateLibrary ? 1024*1024 : 128*1024;
        QFile input;
        if (!input.open(stdin,QIODevice::ReadOnly)) throw std::runtime_error("Cannot read the package definition");
        QByteArray data;
        for (;;) {
            const auto part=input.read(8192);
            if (part.isEmpty()) break;
            data+=part;
            if (data.size()>inputLimit) throw std::runtime_error("Invalid package input");
        }
        if ((!fanSurface && argc>2) || input.error()!=QFileDevice::NoError) throw std::runtime_error("Invalid package input");
        QJsonParseError error;
        const auto recipe=QJsonDocument::fromJson(data,&error);
        if (error.error!=QJsonParseError::NoError || !recipe.isObject()) throw std::runtime_error("Package definition must be a JSON object");
        if (validateLibrary) {
            const auto definitions=recipe.object();
            if (definitions.isEmpty() || definitions.size()>256)
                throw std::runtime_error("A package library requires 1–256 definitions");
            // Validate with the same geometry path used to build a component model.
            for (auto item=definitions.begin(); item!=definitions.end(); ++item) {
                try {
                    generate(item.value().toObject(),{});
                } catch (const std::exception &error) {
                    throw std::runtime_error(item.key().toStdString()+": "+error.what());
                }
            }
            return 0;
        }
        if(fanSurface) {
            const auto id=QString::fromUtf8(argv[2]), type=QString::fromUtf8(argv[3]);
            if(!QStringList{"impeller","frame","supports","motor"}.contains(type))
                throw std::runtime_error("Choose impeller, frame, supports or motor");
            Mesh mesh;
            const auto model=generate(recipe.object(),{},&mesh);
            for(const auto &value:model.value("fan_regions").toArray()) {
                const auto item=value.toObject();
                if(item.value("id").toString()!=id) continue;
                QSet<int> parts;
                for(const auto &part:item.value(type).toArray())parts.insert(part.toInt());
                if(parts.isEmpty()) break;
                mesh.writeStl(QString::fromLocal8Bit(argv[4]),"gxtxt_fan_"+type+"_millimetres",parts);
                return 0;
            }
            throw std::runtime_error("The selected fan surface is not available in this model");
        }
        const auto result=QJsonDocument(generate(recipe.object(),argc==2?QString::fromLocal8Bit(argv[1]):QString{})).toJson(QJsonDocument::Compact);
        return std::fwrite(result.constData(),1,result.size(),stdout)==size_t(result.size()) ? 0 : 1;
    } catch (const std::exception &error) {
        std::fprintf(stderr,"%s\n",error.what());
        return 1;
    }
}
#endif
