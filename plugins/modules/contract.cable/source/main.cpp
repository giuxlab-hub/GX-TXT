// SPDX-License-Identifier: GPL-3.0-only
#include "cable.hpp"
#include <QCoreApplication>
#include <QFile>
#include <QJsonDocument>
#include <QSaveFile>
#include <QTextStream>

namespace {
using namespace GXCable;
Object json(const QString &path) {
    QFile f(path);
    check(f.open(QIODevice::ReadOnly)&&f.size()<4*1024*1024,u"Cannot read cable record"_s);
    const auto doc=QJsonDocument::fromJson(f.readAll());
    check(doc.isObject(),u"Cable record must be a JSON object"_s);
    return doc.object();
}
void write(const QString &path,const QByteArray &bytes) {
    QSaveFile f(path);
    check(f.open(QIODevice::WriteOnly)&&f.write(bytes)==bytes.size()&&f.commit(),u"Cannot save cable result"_s);
}
QByteArray sampleMesh(const Object &model) {
    QList<Vec> points;
    QList<QList<int>> faces;
    QList<Vec> colors;
    const auto size=model.value(u"outside_mm"_s).toDouble();
    const auto length=std::min(model.value(u"nominal_length_mm"_s).toDouble(),std::max(80.,size*18));
    const auto spec=model.value(u"specification"_s).toObject();
    const auto rgb=model.value(u"color"_s).toString().sliced(1).toUInt(nullptr,16);
    const Vec jacket{((rgb>>16)&255)/255.,((rgb>>8)&255)/255.,(rgb&255)/255.};
    Vec color=jacket;
    auto face=[&](const QList<Vec>& p) {
        QList<int> ids;
        for(auto point:p){ids.append(points.size());points.append(point);}
        faces.append(ids);
        colors.append(color);
    };
    const QList<Vec> path{{0,0,0},{length/2,0,0},{length,length/4,0}};
    auto rounded=route(path,size*2).points;
    const auto construction=spec.value(u"construction"_s).toString();
    if(construction==u"ribbon"||construction==u"parallel_pair") {
        const double pitch=spec.value(u"pitch_mm"_s).toDouble(1.27);
        const int count=spec.value(u"conductor_count"_s).toInt();
        for(int i=0;i<count;++i) {
            color=i==0?Vec{.69,.16,.18}:jacket;
            tube(rounded,size/2,face,{(i-(count-1)/2.)*pitch,0,0});
        }
    } else tube(rounded,size/2,face);
    const auto axis=unit(sub(rounded.last(),rounded[rounded.size()-2]));
    const auto exposed=[&](double begin,double end,double radius,Vec tint) {
        color=tint;
        const auto tip=rounded.last();
        tube({add(tip,mul(axis,begin)),add(tip,mul(axis,end))},radius,face);
    };
    const auto finish=model.value(u"connector_b"_s).toString();
    if(construction==u"coax"&&finish==u"bare") {
        // Use the documented dielectric and conductor diameters. The
        // shield thickness is illustrative when its diameter is unavailable.
        const auto dielectric=spec.value(u"dielectric_diameter_mm"_s).toDouble(size*.58)/2;
        const auto core=spec.value(u"conductor_diameter_mm"_s).toDouble(size*.20)/2;
        exposed(0,size*.8,std::min(size*.49,dielectric+size*.05),{.64,.67,.70});
        exposed(size*.80,size*1.6,dielectric,{.87,.85,.77});
        exposed(size*1.60,size*2.15,core,{.78,.44,.22});
    } else if(construction==u"wire"&&finish==u"bare") {
        double diameter=std::sqrt(spec.value(u"area_mm2"_s).toDouble(0.)/std::numbers::pi);
        if(diameter<=0||diameter>=size/2)diameter=size*.23;
        exposed(0,size*2,diameter,{.77,.45,.24});
    } else if((construction==u"twisted_pair"||construction==u"bundle")&&finish==u"bare") {
        const int count=spec.value(u"conductor_count"_s).toInt();
        const Vec side=unit(cross(axis,Vec{0,0,1})),up=cross(axis,side);
        const double diameter=spec.value(u"core_diameter_mm"_s).toDouble(size/std::max(2.5,std::sqrt(count)*2.));
        const double spacing=std::min(size*.3,(size-diameter)/2);
        const Vec insulationColors[]={{.19,.24,.31},{.81,.31,.25},{.78,.74,.62},{.35,.55,.31},{.32,.48,.74}};
        for(int i=0;i<count;++i) {
            QList<Vec> strip;
            const double phase=2*std::numbers::pi*i/count;
            for(int j=0;j<=32;++j) {
                const double t=j/32.;
                const double angle=phase+(construction==u"twisted_pair"?t*std::numbers::pi:0.);
                strip.append(add(add(rounded.last(),mul(axis,t*size*3)),
                    mul(add(mul(side,std::cos(angle)),mul(up,std::sin(angle))),spacing)));
            }
            color=insulationColors[i%std::size(insulationColors)];
            tube(strip,diameter/2,face);
            color={.79,.47,.25};
            tube({strip.last(),add(strip.last(),mul(axis,diameter*1.6))},diameter*.27,face);
        }
    }
    for (auto raw:model.value(u"connectors"_s).toArray()) {
        const auto connector=raw.toObject();
        const bool atB=connector.value(u"end"_s).toString()==u"b";
        connectorMesh(connector.value(u"geometry"_s).toObject(),atB?rounded.last():rounded.first(),atB?axis:Vec{-1,0,0},
            [&](const QList<Vec> &p,Vec tint){color=tint;face(p);});
    }
    QByteArray bytes;
    QTextStream out(&bytes);
    out<<"<VTKFile type=\"PolyData\" version=\"0.1\" byte_order=\"LittleEndian\"><PolyData><Piece NumberOfPoints=\""
       <<points.size()<<"\" NumberOfVerts=\"0\" NumberOfLines=\"0\" NumberOfStrips=\"0\" NumberOfPolys=\""
       <<faces.size()<<"\"><Points><DataArray type=\"Float64\" NumberOfComponents=\"3\" format=\"ascii\">";
    for(auto p:points) out<<p[0]<<' '<<p[1]<<' '<<p[2]<<' ';
    out<<"</DataArray></Points><Polys><DataArray type=\"Int32\" Name=\"connectivity\" format=\"ascii\">";
    for(const auto &ids:faces) for(auto id:ids) out<<id<<' ';
    out<<"</DataArray><DataArray type=\"Int32\" Name=\"offsets\" format=\"ascii\">";
    int total=0;for(const auto &ids:faces){total+=ids.size();out<<total<<' ';}
    out<<"</DataArray></Polys><CellData><DataArray type=\"Float32\" Name=\"ComponentColor\" NumberOfComponents=\"3\" format=\"ascii\">";
    for (const auto &rgb:colors) out<<rgb[0]<<' '<<rgb[1]<<' '<<rgb[2]<<' ';
    out<<"</DataArray></CellData></Piece></PolyData></VTKFile>";
    out.flush();
    return bytes;
}
}
int main(int argc,char **argv) {
    QCoreApplication app(argc,argv);
    const auto args=app.arguments();
    try {
        check(args.size()==5,u"Usage: cable-worker normalize|sample catalog.json input.json output"_s);
        const auto model=normalize(json(args[3]),json(args[2]));
        if(args[1]==u"normalize") write(args[4],QJsonDocument(model).toJson(QJsonDocument::Compact));
        else if(args[1]==u"sample") write(args[4],sampleMesh(model));
        else check(false,u"Unknown cable operation"_s);
        return 0;
    } catch(const std::exception &error) {
        QTextStream(stderr)<<error.what()<<'\n';return 1;
    }
}
