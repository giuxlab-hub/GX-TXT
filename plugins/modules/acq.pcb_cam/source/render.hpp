// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QtGui/QImage>
#include <QtGui/QPainter>
#include <QtGui/QPainterPath>
#include <QtGui/QTransform>

inline QPainterPath disk(QPointF center,double diameter) {
    QPainterPath result;
    result.addEllipse(center,diameter/2,diameter/2); return result;
}

inline QPainterPath rectangle(QPointF center,double width,double height) {
    QPainterPath result;
    result.addRect(center.x()-width/2,center.y()-height/2,width,height); return result;
}

inline QPainterPath polygon(const QPolygonF &vertices) {
    QPainterPath result;
    if (!vertices.empty()) { result.addPolygon(vertices); result.closeSubpath(); }
    return result;
}

inline QPainterPath regularPolygon(QPointF center,int sides,double diameter) {
    QPolygonF vertices;
    for (int n=0;n<sides;++n) {
        double theta=2*std::numbers::pi*n/sides;
        vertices.append(center+QPointF(std::cos(theta)*diameter/2,std::sin(theta)*diameter/2));
    }
    return polygon(vertices);
}

inline QPainterPath stroke(const QPainterPath &centerline,double diameter,Qt::PenCapStyle cap=Qt::RoundCap) {
    QPainterPathStroker tool;
    tool.setWidth(diameter); tool.setCapStyle(cap); tool.setJoinStyle(Qt::RoundJoin);
    return tool.createStroke(centerline);
}

inline QPainterPath macroShape(const Array &primitives) {
    QPainterPath result;
    for (const auto &entry : primitives) {
        const auto primitive=entry.toObject();
        auto a=primitive["parameters"].toArray();
        auto n=[&](int i) { return a.at(i).toDouble(); };
        auto p=[&](int i) { return QPointF(n(i),n(i+1)); };
        const int code=primitive["code"].toInt();
        QPainterPath part;
        double rotation=n(a.size()-1);
        bool exposed=n(0)!=0;
        switch (code) {
        case 1:
            part=disk(p(2),n(1)); rotation=a.size()==5 ? n(4) : 0; break;
        case 2: case 20: {
            QPainterPath line(p(2)); line.lineTo(p(4));
            part=stroke(line,n(1),Qt::FlatCap); break;
        }
        case 21: case 22: {
            auto center=p(3);
            if (code==22) center+=QPointF(n(1)/2,n(2)/2);
            part=rectangle(center,n(1),n(2)); break;
        }
        case 4: {
            QPolygonF points;
            for (int i=0;i<int(n(1));++i) points.append(p(2+2*i));
            part=polygon(points); break;
        }
        case 5: part=regularPolygon(p(2),int(n(1)),n(4)); break;
        case 6: {
            exposed=true;
            const auto center=p(0);
            for (int i=0;i<int(n(5));++i) {
                double outer=n(2)-2*i*(n(3)+n(4));
                if (outer<=0) break;
                auto ring=disk(center,outer);
                if (outer>2*n(3)) ring=ring.subtracted(disk(center,outer-2*n(3)));
                part=part.united(ring);
            }
            part=part.united(rectangle(center,n(6),n(7))).united(rectangle(center,n(7),n(6)));
            break;
        }
        case 7: {
            exposed=true;
            const auto center=p(0);
            part=disk(center,n(2)).subtracted(disk(center,n(3)));
            part=part.subtracted(rectangle(center,n(2),n(4))).subtracted(rectangle(center,n(4),n(2)));
            break;
        }
        }
        part=QTransform().rotate(rotation).map(part);
        result=exposed ? result.united(part) : result.subtracted(part);
    }
    return result;
}

inline QPainterPath apertureShape(const Object &aperture) {
    const auto type=text(aperture,"shape");
    const auto props=aperture["parameters"].toArray();
    const auto w=props.at(0).toDouble(), h=props.at(1).toDouble();
    double hole=0;
    QPainterPath path;
    if (type=="C") { path=disk({},w); hole=h; }
    else if (type=="R") { path=rectangle({},w,h); hole=props.at(2).toDouble(); }
    else if (type=="O") {
        const double diameter=std::min(w,h);
        path.addRoundedRect(QRectF(-w/2,-h/2,w,h),diameter/2,diameter/2);
        hole=props.at(2).toDouble();
    } else if (type=="P") {
        path=QTransform().rotate(props.at(2).toDouble()).map(regularPolygon({},int(h),w));
        hole=props.at(3).toDouble();
    } else path=macroShape(aperture["primitives"].toArray());
    if (hole>0) path=path.subtracted(disk({},hole));
    const auto scale=number(aperture,"unit_scale_mm");
    return QTransform::fromScale(scale,scale).map(path);
}

inline void pathSegment(QPainterPath &path,const Object &segment,double pixelScale) {
    const auto start=point(segment["start"]),end=point(segment["end"]);
    if (path.isEmpty()) path.moveTo(start);
    if (segment["control1"].isArray() && segment["control2"].isArray()) {
        path.cubicTo(point(segment["control1"]),point(segment["control2"]),end);
        return;
    }
    if (segment.contains("center")) {
        const auto center=point(segment["center"]);
        const auto radius=QLineF(start,center).length();
        double begin=angle(start-center), extent=sweep(start,end,center,segment["clockwise"].toBool());
        // Tessellate solely for preview. Keep the screen-space chord error below a quarter pixel.
        const double step=std::clamp(2*std::acos(std::max(-1.,1-.22/std::max(.11,radius*pixelScale))),.006,.4);
        const int segments=std::max(1,int(std::ceil(std::abs(extent)/step)));
        for (int n=1;n<segments;++n) {
            double theta=begin+extent*n/segments;
            path.lineTo(center+QPointF(radius*std::cos(theta),radius*std::sin(theta)));
        }
    }
    path.lineTo(end);
}

inline QPainterPath regionShape(const Array &contours,double pixelScale) {
    QPainterPath result;
    result.setFillRule(Qt::OddEvenFill);
    for (const auto &entry : contours) {
        QPainterPath path;
        for (const auto &segment : entry.toArray()) pathSegment(path,segment.toObject(),pixelScale);
        path.closeSubpath();
        result.addPath(path);
    }
    return result;
}

inline QPainterPath outlineMask(const Object &dataset,double pixelScale) {
    QHash<QString,Object> geometry;
    for (const auto &entry : dataset["layers"].toArray()) {
        auto layer=entry.toObject();
        if (text(layer["function"].toObject(),"role")!="outline" || text(layer,"representation")=="design") continue;
        for (const auto &row : layer["operations"].toArray()) {
            auto segment=row.toObject();
            geometry.insert(text(segment,"id"),segment);
        }
    }
    QPainterPath mask;
    mask.setFillRule(Qt::OddEvenFill);
    for (const auto &entry : dataset["outlines"].toArray()) {
        QPainterPath path;
        for (const auto &row : entry.toObject()["members"].toArray()) {
            auto member=row.toObject();
            auto segment=geometry.value(text(member,"geometry_id"));
            if (segment.isEmpty()) continue;
            if (member["reversed"].toBool()) {
                auto start=segment.take("start");
                segment["start"]=segment["end"]; segment["end"]=start;
                if (segment.contains("clockwise")) segment["clockwise"]=!segment["clockwise"].toBool();
            }
            pathSegment(path,segment,pixelScale);
        }
        path.closeSubpath();
        mask.addPath(path);
    }
    return mask;
}

inline QRectF rectangleFromJson(const Value &value) {
    auto range=value.toArray();
    if (range.size()!=4) return {};
    return QRectF(QPointF(range.at(0).toDouble(),range.at(1).toDouble()),
                  QPointF(range.at(2).toDouble(),range.at(3).toDouble())).normalized();
}

inline QPainterPath padShape(const Object &operation,const Object &aperture) {
    const auto dimensions=aperture["parameters"].toArray();
    const double w=dimensions.at(0).toDouble()/2,h=dimensions.at(1).toDouble()/2;
    const auto selected=operation["chamfer_corners"].toArray();
    const auto chamfer=std::clamp(number(operation,"chamfer_mm"),0.,std::min(w,h));
    const auto radius=std::clamp(number(operation,"rounded_radius_mm"),0.,std::min(w,h));
    if (selected.isEmpty() || chamfer==0) {
        QPainterPath rounded;
        rounded.addRoundedRect(QRectF(-w,-h,2*w,2*h),radius,radius);
        return rounded;
    }
    const QList<QPointF> points{{-w,h},{w,h},{w,-h},{-w,-h}};
    const QStringList corners{"top_left","top_right","bottom_right","bottom_left"};
    QPainterPath outline;
    for (int i=0;i<points.size();++i) {
        const auto corner=points.at(i);
        const auto previous=points.at((i+3)%4)-corner,next=points.at((i+1)%4)-corner;
        const bool cut=selected.contains(corners.at(i));
        const auto inset=cut?chamfer:radius;
        const auto before=corner+previous*inset/std::hypot(previous.x(),previous.y());
        const auto after=corner+next*inset/std::hypot(next.x(),next.y());
        if (!i) outline.moveTo(before); else outline.lineTo(before);
        if (cut || radius==0) outline.lineTo(after);
        else outline.quadTo(corner,after);
    }
    outline.closeSubpath();
    return outline;
}

inline QImage renderImage(const Object &dataset,const Object &options,
                   QHash<QString,QPainterPath> &apertureCache) {
    if (text(dataset,"schema")!="gxtxt.pcb.v1") throw std::runtime_error("Invalid PCB dataset for preview");
    const int width=std::clamp(options["width"].toInt(800),32,2200),height=std::clamp(options["height"].toInt(500),32,1600);
    const double scale=number(options,"pixels_per_mm");
    if (!std::isfinite(scale) || scale<0.000001 || scale>10000000) throw std::runtime_error("Invalid PCB view scale");
    const auto center=point(options["center_mm"]);
    const QRectF viewport(center-QPointF(width/(2*scale),height/(2*scale)),QSizeF(width/scale,height/scale));
    QTransform transform;
    transform.translate(width/2.,height/2.);
    transform.scale(options["bottom"].toBool() ? -scale : scale,-scale);
    transform.translate(-center.x(),-center.y());
    QImage image(width,height,QImage::Format_ARGB32_Premultiplied);
    image.fill(QColor("#18212a"));
    QPainter composite(&image);
    composite.setRenderHint(QPainter::Antialiasing);
    const auto visible=options["layers"].toObject();
    const auto colors=options["colors"].toObject();
    const auto highlighted=options["geometry_ids"].toArray();
    QSet<QString> highlight;
    for (const auto &entry : highlighted) highlight.insert(entry.toString());
    const auto layers=dataset["layers"].toArray();
    auto paintLayer=[&](const Object &layer) {
        const auto id=text(layer,"id");
        double opacity=visible.value(id).toDouble();
        if (opacity<=0) return;
        const bool negative=text(layer,"image_polarity")=="negative";
        const auto mask=negative ? outlineMask(dataset,scale) : QPainterPath{};
        if (negative && mask.isEmpty()) return;
        const QColor base(colors.value(id).toString("#89caff"));
        QImage canvas(width,height,QImage::Format_ARGB32_Premultiplied);
        canvas.fill(Qt::transparent);
        QPainter painter(&canvas);
        painter.setRenderHint(QPainter::Antialiasing);
        painter.setTransform(transform);
        const auto offset=point(layer["view_offset_mm"]);
        painter.translate(offset.x(),offset.y());
        if (negative) {
            painter.setClipPath(mask);
            painter.fillPath(mask,base);
        }
        const auto apertures=layer["apertures"].toObject();
        for (const auto &entry : layer["operations"].toArray()) {
            const auto op=entry.toObject();
            auto box=rectangleFromJson(op["bounds_mm"]).translated(offset);
            if (op.contains("bounds_mm") && !box.adjusted(-2/scale,-2/scale,2/scale,2/scale).intersects(viewport)) continue;
            const auto kind=text(op,"kind");
            const auto key=text(op,"aperture_id");
            const auto aperture=apertures.value(key).toObject();
            const auto set=op["transform"].toObject();
            const auto mirror=text(set,"mirror");
            double apertureScale=set.value("scale").toDouble(1);
            const auto purpose=text(op,"design_geometry_kind");
            const auto brush=highlight.contains(text(op,"id")) ? QColor("#fff36a") :
                purpose=="keepout" ? QColor("#ff7697") : purpose=="unfilled_zone" ? QColor("#ffbd74") :
                purpose=="zone_boundary" ? base.lighter(155) : base;
            if ((text(op,"polarity")=="clear") != negative) painter.setCompositionMode(QPainter::CompositionMode_DestinationOut);
            else painter.setCompositionMode(QPainter::CompositionMode_SourceOver);
            QPainterPath shape,centerline;
            double thickness=0;
            if (kind=="test_contact") {
                shape=disk(point(op["position"]),5/scale);
            } else if (kind=="flash") {
                const auto cacheKey=id+'|'+key;
                if (!apertureCache.contains(cacheKey)) apertureCache.insert(cacheKey,apertureShape(aperture));
                const auto p=point(op["position"]);
                QTransform place;
                place.translate(p.x(),p.y());
                place.rotate(number(set,"rotation_deg"));
                place.scale(mirror.contains('X') ? -apertureScale : apertureScale,
                            mirror.contains('Y') ? -apertureScale : apertureScale);
                if (number(op,"rounded_radius_mm")>0 || number(op,"chamfer_mm")>0) shape=place.map(padShape(op,aperture));
                else shape=place.map(apertureCache.value(cacheKey));
            } else if (kind=="region" && op["design_boundary_only"].toBool()) {
                centerline=regionShape(op["contours"].toArray(),scale);
                thickness=1/scale;
            } else if (kind=="region") shape=regionShape(op["contours"].toArray(),scale);
            else if (kind=="hole") shape=disk(point(op["start"]),number(op,"diameter_mm"));
            else {
                pathSegment(centerline,op,scale);
                thickness=op.contains("diameter_mm") ? number(op,"diameter_mm") :
                    aperture["parameters"].toArray().at(0).toDouble()*number(aperture,"unit_scale_mm")*apertureScale;
            }
            const auto repeat=op["repeat"].toObject();
            const double pitchX=number(repeat,"x_pitch_mm"),pitchY=number(repeat,"y_pitch_mm");
            const int countX=repeat["x_count"].toInt(1),countY=repeat["y_count"].toInt(1);
            for (int x=0;x<countX;++x) for (int y=0;y<countY;++y) {
                painter.save(); painter.translate(x*pitchX,y*pitchY);
                if (centerline.isEmpty()) {
                    painter.fillPath(shape,brush);
                    if (number(op,"stroke_width_mm")>0)
                        painter.strokePath(shape,QPen(brush,number(op,"stroke_width_mm"),Qt::SolidLine,Qt::RoundCap,Qt::RoundJoin));
                } else {
                    QPen pen(brush,thickness,Qt::SolidLine,Qt::RoundCap,Qt::RoundJoin);
                    if (purpose=="keepout" || purpose=="unfilled_zone" || purpose=="zone_boundary") {
                        pen.setWidthF(1); pen.setCosmetic(true);
                        pen.setStyle(purpose=="keepout" ? Qt::DashDotLine : Qt::DashLine);
                    }
                    if (text(layer["function"].toObject(),"role")=="outline" || thickness==0) {
                        pen.setWidthF(1); pen.setCosmetic(true);
                    }
                    painter.strokePath(centerline,pen);
                }
                painter.restore();
            }
        }
        painter.end();
        composite.setOpacity(std::clamp(opacity,0.,1.)); composite.drawImage(0,0,canvas);
    };
    const bool bottom=options["bottom"].toBool();
    QList<Object> boardLayers, annotations;
    for (const auto &entry : layers) {
        auto layer=entry.toObject();
        auto role=text(layer["function"].toObject(),"role");
        if (role=="outline" || role=="drill") annotations.append(layer);
        else boardLayers.append(layer);
    }
    auto depth=[bottom](const Object &layer) {
        auto function=layer["function"].toObject();
        auto side=text(function,"side"), role=text(function,"role");
        int group=role=="copper" ? 0 : role=="solder_mask" ? 1 : role=="solder_paste" ? 2 : 3;
        if (side=="inner") {
            const int position=function["declared_layer_number"].toInt();
            return qMakePair(1,bottom ? position : -position);
        }
        if (side==(bottom ? "bottom" : "top")) return qMakePair(2,group);
        return qMakePair(0,-group);
    };
    // Paint the far side first while retaining the exported order within each layer.
    std::stable_sort(boardLayers.begin(),boardLayers.end(),[&](const auto &a,const auto &b) { return depth(a)<depth(b); });
    for (const auto &layer : boardLayers) paintLayer(layer);
    for (const auto &layer : annotations) paintLayer(layer);
    composite.end();
    return image;
}

inline void render(const Object &dataset,const Object &options,const QString &output,
                   QHash<QString,QPainterPath> &apertureCache) {
    if (!renderImage(dataset,options,apertureCache).save(output,"PNG"))
        throw std::runtime_error("Could not write PCB preview image");
}
