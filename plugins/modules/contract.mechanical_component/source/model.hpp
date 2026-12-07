// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QColor>
#include <QJsonArray>
#include <QJsonObject>
#include <QVector3D>
#include <QMatrix4x4>
#include <numbers>
#include <cmath>

namespace MechanicalComponent {
inline QVector3D vector(const QJsonValue &value) {
    const auto row = value.toArray();
    return {float(row.at(0).toDouble()), float(row.at(1).toDouble()), float(row.at(2).toDouble())};
}

template<class Face>
void mesh(const QJsonObject &definition, Face face) {
    const auto materials = definition.value("materials").toObject();
    int partIndex = 0;
    for (const auto &value : definition.value("geometry").toObject().value("parts").toArray()) {
        const auto part = value.toObject();
        const auto color = QColor(materials.value(part.value("material").toString()).toObject().value("color").toString());
        QMatrix4x4 transform;
        transform.translate(vector(part.value("origin_mm")));
        const auto rotation = vector(part.value("rotation_deg"));
        transform.rotate(rotation.z(), 0, 0, 1);
        transform.rotate(rotation.y(), 0, 1, 0);
        transform.rotate(rotation.x(), 1, 0, 0);
        ++partIndex;
        const auto emitFace = [&](QVector<QVector3D> points) {
            for (auto &point : points) point = transform.map(point);
            face(points, color, partIndex);
        };
        const auto shape = part.value("shape").toString();
        if (shape == "box") {
            const auto size = vector(part.value("size_mm"));
            const float x = size.x()/2, y = size.y()/2, z = size.z();
            const QVector<QVector3D> points = {{-x,-y,0}, {x,-y,0}, {x,y,0}, {-x,y,0},
                                               {-x,-y,z}, {x,-y,z}, {x,y,z}, {-x,y,z}};
            emitFace({points[3],points[2],points[1],points[0]});
            emitFace({points[4],points[5],points[6],points[7]});
            for (int i=0; i<4; ++i) {
                const int next = (i+1)%4;
                emitFace({points[i],points[next],points[next+4],points[i+4]});
            }
            continue;
        }
        const float outer = part.value("outer_mm").toDouble();
        const float inner = part.value("inner_mm").toDouble();
        const float height = part.value("height_mm").toDouble();
        const float bevel = part.value("bevel_mm").toDouble();
        const bool arc = shape == "arc";
        const int steps = shape == "hex" ? 6 : 48;
        const double sweep = (arc ? part.value("sweep_deg").toDouble() : 360) * std::numbers::pi / 180;
        const auto point = [=](int step, float radius, float z) -> QVector3D {
            const auto angle = sweep * step / steps;
            return {float(radius*std::cos(angle)),float(radius*std::sin(angle)),z};
        };
        const auto ring = [&](int i, float radius0, float z0, float radius1, float z1) {
            const auto a = point(i,radius0,z0), b = point(i+1,radius0,z0);
            const auto c = point(i+1,radius1,z1), d = point(i,radius1,z1);
            if (radius0 == 0) emitFace({a,c,d});
            else if (radius1 == 0) emitFace({a,b,c});
            else emitFace({a,b,c,d});
        };
        for (int i=0; i<steps; ++i) {
            const float rim=outer-bevel;
            ring(i,inner,0,rim,0);
            if (bevel > 0) ring(i,rim,0,outer,bevel);
            ring(i,outer,bevel,outer,height-bevel);
            if (bevel > 0) ring(i,outer,height-bevel,rim,height);
            ring(i,rim,height,inner,height);
            if (inner > 0) ring(i,inner,height,inner,0);
        }
        if (arc) {
            emitFace({point(0,outer,0),point(0,outer,height),point(0,inner,height),point(0,inner,0)});
            emitFace({point(steps,outer,0),point(steps,inner,0),point(steps,inner,height),point(steps,outer,height)});
        }
    }
}
}
