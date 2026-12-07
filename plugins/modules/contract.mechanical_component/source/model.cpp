// SPDX-License-Identifier: GPL-3.0-only
#include "model.hpp"
#include <QFile>
#include <QJsonDocument>
#include <QSaveFile>
#include <QTextStream>

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    QFile source;
    if (!source.open(stdin,QIODevice::ReadOnly)) return 2;
    const auto document = QJsonDocument::fromJson(source.readAll());
    if (document.object().value("schema").toString() != "gxtxt.mechanical.component.v1") return 2;
    QString points, connectivity, offsets, colors, parts;
    QTextStream p(&points), c(&connectivity), o(&offsets), paint(&colors), ids(&parts);
    qsizetype vertices = 0, faces = 0;
    MechanicalComponent::mesh(document.object(), [&](const auto &face, const QColor &color, int part) {
        for (int i = 2; i < face.size(); ++i) {
            for (const auto &point : {face[0], face[i-1], face[i]}) {
                p << point.x() << ' ' << point.y() << ' ' << point.z() << ' ';
                c << vertices++ << ' ';
            }
            o << vertices << ' ';
            paint << color.redF() << ' ' << color.greenF() << ' ' << color.blueF() << ' ';
            ids << part << ' ';
            ++faces;
        }
    });
    if (faces == 0) return 2;
    QSaveFile target(QString::fromLocal8Bit(argv[1]));
    if (!target.open(QIODevice::WriteOnly)) return 2;
    {
        QTextStream xml(&target);
        xml << "<?xml version=\"1.0\"?>\n<VTKFile type=\"PolyData\" version=\"0.1\" byte_order=\"LittleEndian\">\n"
            << "<PolyData><Piece NumberOfPoints=\"" << vertices << "\" NumberOfPolys=\"" << faces
            << "\" NumberOfVerts=\"0\" NumberOfLines=\"0\" NumberOfStrips=\"0\">\n"
            << "<Points><DataArray type=\"Float64\" NumberOfComponents=\"3\" format=\"ascii\">"
            << points << "</DataArray></Points>\n"
            << "<Polys><DataArray type=\"Int64\" Name=\"connectivity\" format=\"ascii\">"
            << connectivity << "</DataArray><DataArray type=\"Int64\" Name=\"offsets\" format=\"ascii\">"
            << offsets << "</DataArray></Polys>\n"
            << "<CellData><DataArray type=\"Float32\" Name=\"ComponentColor\" NumberOfComponents=\"3\" format=\"ascii\">"
            << colors << "</DataArray><DataArray type=\"Int32\" Name=\"PartId\" format=\"ascii\">"
            << parts << "</DataArray></CellData>\n</Piece></PolyData></VTKFile>\n";
    }
    if (!target.commit()) return 2;
    QTextStream(stdout) << "ok 1\n";
}
