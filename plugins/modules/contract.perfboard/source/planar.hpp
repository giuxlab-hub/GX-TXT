// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "geometry.hpp"

namespace perf {
inline Array planarPoint(const Vec &point) {return {point[0],point[1]};}
inline Object planarPart(const Model &model,const Object &part) {
    const auto pose=partPose(model,part);
    const auto recipe=part.value(u"package_recipe"_s).toObject();
    const auto form=text(part,u"form"_s);
    const auto style=text(recipe,u"body_style"_s);
    const auto sizes=recipe.value(u"parameters_mm"_s).toObject();
    const auto nominal=part.contains(u"body_mm"_s)?vector(part.value(u"body_mm"_s)):Vec{};
    const double halfLength=.5*sizes.value(u"body_length"_s).toDouble(nominal[0]);
    const double halfWidth=.5*sizes.value(u"body_width"_s).toDouble(nominal[1]);
    const auto center=recipe.isEmpty()?pose.midpoint:pose.origin;
    const auto c=std::cos(pose.angle),s=std::sin(pose.angle);
    Array outline,pins;
    if(halfLength>0. && halfWidth>0.) {
        const bool round=form==u"led" || style==u"radial" || style==u"radial_capacitor";
        const int steps=round?20:4;
        for(int p=0;p<steps;++p) {
            const double a=(round?0.:std::numbers::pi/4.)+2.*std::numbers::pi*p/steps;
            const double scale=round?1.:std::numbers::sqrt2;
            const double x=scale*halfLength*std::cos(a), y=scale*halfWidth*std::sin(a);
            outline.append(Array{center[0]+c*x-s*y,center[1]+s*x+c*y});
        }
    }
    const auto &holes=model.terminals(part);
    const auto &board=model.boards[holes.front().board];
    const auto terminals=array(part,u"terminals"_s);
    for(qsizetype i=0;i<holes.size();++i) {
        const auto terminal=terminals[i].toObject();
        pins.append(Object{{u"pin"_s,text(terminal,u"pin"_s)},{u"hole"_s,model.canonical(holes[i])},
            {u"point"_s,planarPoint(board.center(holes[i].index))}});
    }
    auto color=form==u"axial"?u"#d6b77c"_s:form==u"led"?u"#cd5244"_s:u"#303b4b"_s;
    if(style==u"adapter") color=u"#3d815e"_s;
    return {{u"id"_s,text(part,u"id"_s)},{u"side"_s,pose.side<0.?u"bottom"_s:u"top"_s},
        {u"center"_s,planarPoint(center)},{u"outline"_s,outline},{u"pins"_s,pins},{u"color"_s,color}};
}
inline Array visibleRoute(const QList<Vec> &points,double plane,double side) {
    // Clip the polyline to the visible side of the laminate.
    Array spans,span;
    for(qsizetype i=1;i<points.size();++i) {
        const auto p=points[i-1],q=points[i];
        const double a=side*(p[2]-plane),b=side*(q[2]-plane);
        if(a<0. && b<0.) continue;
        const auto cross=[&] {return GXCable::add(p,GXCable::mul(GXCable::sub(q,p),a/(a-b)));};
        if(span.isEmpty()) span.append(planarPoint(a<0.?cross():p));
        auto end=planarPoint(b<0.?cross():q);
        if(span.last()!=QJsonValue(end)) span.append(end);
        if(b<0.) {
            if(span.size()>1) spans.append(span);
            span={};
        }
    }
    if(span.size()>1) spans.append(span);
    return spans;
}
inline Object planarBoard(const Object &request) {
    const Model model(request.value(u"model"_s).toObject());
    const auto id=identity(request,u"board"_s);
    if(!model.board_by_id.contains(id)) fail(u"Unknown board."_s);
    const int index=model.board_by_id.value(id);
    const auto &board=model.boards[index];
    const auto side=text(request,u"side"_s);
    if(side!=u"top" && side!=u"bottom") fail(u"Choose Top or Bottom."_s);
    const bool bottom=side==u"bottom";
    Object parts,routes;
    for(const auto &raw:array(model.data,u"parts"_s)) {
        const auto part=raw.toObject();
        if(model.hole(text(array(part,u"terminals"_s).first().toObject(),u"hole"_s)).board==index)
            parts.insert(text(part,u"id"_s),planarPart(model,part));
    }
    for(const auto &raw:array(model.data,u"links"_s)) {
        const auto edge=raw.toObject();
        const auto a=model.hole(text(edge,u"a"_s)),b=model.hole(text(edge,u"b"_s));
        if(a.board!=index && b.board!=index) continue;
        const auto kind=text(edge,u"kind"_s);
        const auto spans=visibleRoute(route(model,edge).points,bottom?board.z-board.thickness:board.z,bottom?-1.:1.);
        if(spans.isEmpty()) continue;
        double radius=kind==u"solder"?.42:std::sqrt(edge.value(u"area_mm2"_s).toDouble()/std::numbers::pi);
        auto color=kind==u"solder"?u"#c5c6c7"_s:u"#c58a51"_s;
        if(kind==u"insulated"||kind==u"cable") {
            radius=kind==u"cable"?std::max(radius,edge.value(u"outside_mm"_s).toDouble()/2.):
                radius+edge.value(u"jacket_mm"_s).toDouble();
            color=text(edge,u"color"_s);
        }
        Array joints;
        if(bottom) {
            for(const auto &end:{a,b}) {
                if(end.board==index) joints.append(planarPoint(board.center(end.index)));
            }
        }
        routes.insert(text(edge,u"id"_s),Object{{u"spans"_s,spans},{u"width"_s,2.*radius},
            {u"color"_s,color},{u"joints"_s,joints}});
    }
    Array cuts,strips;
    if(bottom) {
        for(const auto &raw:array(model.data,u"cuts"_s)) {
            const auto hole=model.hole(raw.toString());
            if(hole.board==index) cuts.append(model.canonical(hole));
        }
        for(int r=0;r<board.rows;++r) if(board.strip(r)) strips.append(r+1);
    }
    auto definition=array(model.data,u"boards"_s)[index].toObject();
    definition.insert(u"color"_s,board.color.name());
    definition.insert(u"strips"_s,strips);
    definition.insert(u"cuts"_s,cuts);
    return {{u"board"_s,definition},{u"parts"_s,parts},{u"routes"_s,routes}};
}
}
