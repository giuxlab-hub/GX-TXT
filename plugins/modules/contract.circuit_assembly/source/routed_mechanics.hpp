// SPDX-License-Identifier: GPL-3.0-only
#pragma once

struct RoutedMechanics {
    GXCable::Path path;
    double required=0,effectiveRadius=0,restLength=0,stretch=0,slack=0,remainingSlack=0,shortfall=0;
};
RoutedMechanics deformCable(const QList<Point> &vertices,const Object &model,const Object &route) {
    const auto spec=model.value(u"specification"_s).toObject();
    const auto props=model.value(u"mechanical"_s).toObject();
    auto scalar=[&](const String &id) {
        return route.value(id).toDouble(props.value(id).toDouble(spec.value(id).toDouble()));
    };
    const double outer=model.value(u"outside_mm"_s).toDouble()/2.;
    RoutedMechanics result;
    result.effectiveRadius=std::max(model.value(u"bend_radius_mm"_s).toDouble(),scalar(u"min_bend_radius_mm"_s));
    if(const double strain=scalar(u"max_bend_strain"_s);strain>0)
        result.effectiveRadius=std::max(result.effectiveRadius,outer/strain);
    if(const double moment=scalar(u"max_moment_nmm"_s);moment>0)
        result.effectiveRadius=std::max(result.effectiveRadius,scalar(u"bending_n_mm2"_s)/moment);
    result.path=GXCable::route(vertices,result.effectiveRadius);
    result.required=result.path.length;
    if(s(route,u"length_mode"_s)!=u"fixed") {result.restLength=result.required;return result;}
    result.restLength=route.value(u"length_mm"_s).toDouble();
    result.slack=std::max(0.,result.restLength-result.required);
    result.remainingSlack=result.slack;
    if(result.required>result.restLength) {
        // The stated allowable pulling force is only a capacity. Extend the
        // physical cable by what this route actually needs, up to that capacity.
        const double ea=scalar(u"sheath_modulus_mpa"_s)*scalar(u"sheath_area_mm2"_s)+
                        scalar(u"insulation_modulus_mpa"_s)*scalar(u"insulation_area_mm2"_s);
        double strain=ea>0?scalar(u"pull_n"_s)/ea:0.;
        if(const double limit=scalar(u"max_pull_strain"_s);limit>0)strain=std::min(strain,limit);
        const double allowed=result.restLength*strain;
        result.stretch=std::min(result.required-result.restLength,allowed);
        result.shortfall=result.required-result.restLength-result.stretch;
        return result;
    }
    if(result.slack<.001||result.path.tight)return result;
    // A tangent-matched bow puts slack into the longest straight segment.
    // The amplitude cap is a conservative curvature bound for sin²(pi*t).
    auto &path=result.path;
    qsizetype insertion=1;
    double longest=0;
    for(qsizetype i=1;i<path.points.size();++i) {
        const auto d=GXCable::norm(GXCable::sub(path.points[i],path.points[i-1]));
        if(d>longest){longest=d;insertion=i;}
    }
    if(longest<.1)return result;
    const auto start=path.points[insertion-1],end=path.points[insertion];
    const auto delta=GXCable::sub(end,start),axis=GXCable::unit(delta);
    auto normal=GXCable::sub({0,0,-1},GXCable::mul(axis,-axis[2]));
    if(GXCable::norm(normal)<.01)normal=GXCable::sub({1,0,0},GXCable::mul(axis,axis[0]));
    normal=GXCable::unit(normal);
    auto bow=[&](double amplitude) {
        QList<Point> points{start};
        double length=0;
        for(int i=1;i<=64;++i) {
            const double ratio=i/64.,height=std::pow(std::sin(ratio*std::numbers::pi),2)*amplitude;
            const auto next=GXCable::add(start,GXCable::add(GXCable::mul(delta,ratio),GXCable::mul(normal,height)));
            length+=GXCable::norm(GXCable::sub(next,points.last()));
            points.append(next);
        }
        return std::pair{points,length};
    };
    double low=0,high=longest*.8;
    if(result.effectiveRadius>0)high=std::min(high,longest*longest/(2*std::numbers::pi*std::numbers::pi*result.effectiveRadius));
    for(int i=0;i<30;++i) {
        const double mid=(low+high)/2;
        if(bow(mid).second-longest<result.slack)low=mid;else high=mid;
    }
    const auto [bent,length]=bow(low);
    if(length-longest>.00001) {
        for(qsizetype i=bent.size()-2;i>0;--i)path.points.insert(insertion,bent[i]);
        path.length+=length-longest;
        result.remainingSlack=std::max(0.,result.restLength-path.length);
        const double radius=longest*longest/(2*std::numbers::pi*std::numbers::pi*low);
        if(path.minRadius==0||radius<path.minRadius)path.minRadius=radius;
    }
    return result;
}
