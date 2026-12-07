// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QtCore>
#include <QtGui/QPainterPath>
#include <QtGui/QTransform>
#include <cmath>
#include <numbers>
#include <optional>
#include <stdexcept>

using Object = QJsonObject;
using Array = QJsonArray;
using Value = QJsonValue;

inline QString text(const Object &object, const QString &key) { return object.value(key).toString(); }
inline double number(const Object &object, const QString &key) { return object.value(key).toDouble(); }
inline Array point(QPointF p) { return {p.x(), p.y()}; }
inline QPointF point(const Value &value) { auto a = value.toArray(); return {a.at(0).toDouble(), a.at(1).toDouble()}; }
inline QString capture(const QString &source, const QRegularExpression &pattern, int group = 1) {
    return pattern.match(source).captured(group);
}

inline QPainterPath apertureShape(const Object &aperture);

struct Bounds {
    double left = INFINITY, bottom = INFINITY, right = -INFINITY, top = -INFINITY;
    void add(QPointF p, double margin = 0) {
        left = std::min(left, p.x()-margin); right = std::max(right, p.x()+margin);
        bottom = std::min(bottom, p.y()-margin); top = std::max(top, p.y()+margin);
    }
    void merge(const Bounds &other) {
        if (other.valid()) { add({other.left, other.bottom}); add({other.right, other.top}); }
    }
    bool valid() const { return left <= right && bottom <= top; }
    Value json() const { return valid() ? Value(Array{left,bottom,right,top}) : Value(); }
};

struct Source {
    QString id, name, format, units, cad;
    QByteArray bytes;
    qint64 size = -1;
    Object function, attributes;
    Array issues;
    int issueCount = 0, instructions = 0;
    void warn(int ordinal, const QString &message, const QString &raw = {}) {
        ++issueCount;
        if (issues.size()<250) issues.append(Object{{"source_id",id},{"ordinal",ordinal},{"message",message},{"original",raw}});
    }
};

inline double angle(QPointF p) { return std::atan2(p.y(), p.x()); }
inline double sweep(QPointF a, QPointF b, QPointF c, bool clockwise) {
    double result = angle(b-c)-angle(a-c);
    constexpr double turn = 2*std::numbers::pi;
    while (clockwise && result >= -1e-12) result -= turn;
    while (!clockwise && result <= 1e-12) result += turn;
    return result;
}

inline void includeSegment(Bounds &bounds, const Object &segment, double margin) {
    auto a = point(segment["start"]), b = point(segment["end"]);
    bounds.add(a,margin); bounds.add(b,margin);
    if (!segment.contains("center")) return;
    auto c = point(segment["center"]);
    double radius = QLineF(c,a).length();
    const bool clockwise = segment["clockwise"].toBool();
    const double extent = std::abs(sweep(a,b,c,clockwise));
    for (int quadrant=0; quadrant<4; ++quadrant) {
        double phi = quadrant*std::numbers::pi/2;
        auto p = c + QPointF(radius*std::cos(phi),radius*std::sin(phi));
        double relative = std::remainder(phi-angle(a-c),2*std::numbers::pi) * (clockwise ? -1 : 1);
        if (relative < -1e-10) relative += 2*std::numbers::pi;
        if (relative <= extent+1e-10) bounds.add(p, margin);
    }
}

// Gerber macro arithmetic has no functions or external evaluation.
class Expression {
    QString input;
    const QHash<int,double> &variables;
    qsizetype i = 0;
    bool take(QChar ch) { if (i<input.size() && input[i]==ch) { ++i; return true; } return false; }
    [[noreturn]] static void invalid() { throw std::runtime_error("Invalid aperture macro expression"); }
    double factor() {
        if (take('+')) return factor();
        if (take('-')) return -factor();
        if (take('(')) { double value=sum(); if (!take(')')) invalid(); return value; }
        bool variable=take('$');
        auto start=i;
        while (i<input.size() && (input[i].isDigit() || (!variable && input[i]=='.'))) ++i;
        bool ok=false;
        if (variable) { int index=input.mid(start,i-start).toInt(&ok); if (!ok) invalid(); return variables.value(index); }
        double value=input.mid(start,i-start).toDouble(&ok);
        if (!ok) invalid();
        return value;
    }
    double product() {
        double value=factor();
        for (;;) {
            if (take('x') || take('X')) value*=factor();
            else if (take('/')) value/=factor();
            else return value;
        }
    }
    double sum() {
        double value=product();
        for (;;) {
            if (take('+')) value+=product();
            else if (take('-')) value-=product();
            else return value;
        }
    }
public:
    Expression(QString value, const QHash<int,double> &vars) : input(std::move(value)), variables(vars) {
        input.remove(QRegularExpression("\\s+"));
        if (input.size()>512) invalid();
    }
    double evaluate() { double value=sum(); if (i!=input.size() || !std::isfinite(value)) invalid(); return value; }
};

inline bool macroSupported(int code, qsizetype count, const Array &args) {
    switch (code) {
        case 1: return count==4 || count==5;
        case 2: case 20: return count==7;
        case 21: case 22: return count==6;
        case 4: return count>=9 && args.at(1).toInt()>=3 && args.at(1).toInt()<=5000 && count==2*args.at(1).toInt()+5;
        case 5: return count==6 && args.at(1).toInt()>=3 && args.at(1).toInt()<=1000;
        case 6: return count==9 && args.at(5).toInt()>=0 && args.at(5).toInt()<=1000;
        case 7: return count==6;
        default: return false;
    }
}

class Gerber {
    Source &source;
    QHash<QString,Array> macros;
    QHash<QString,QPainterPath> shapes;
    Object apertures, apertureAttributes, objectAttributes;
    Array operations, contours, contour;
    QPointF position;
    double factor=0, rotation=0, scale=1, pitchX=0, pitchY=0;
    int xInteger=0,xDecimal=0,yInteger=0,yDecimal=0, mode=2, interpolation=1, active=0, repeatX=1, repeatY=1;
    bool trailing=false, incremental=false, dark=true, region=false, multi=true, positionKnown=false, ended=false;
    QString mirror="N";
    int apertureBlockDepth=0;
    Bounds bounds, centerBounds;
    bool negative=false;

    double coordinate(QString word, bool x) const {
        if (factor==0 || xInteger==0) throw std::runtime_error("Coordinates precede valid FS and MO records");
        const auto sign=word.startsWith('-') ? -1.0 : 1.0;
        if (word.startsWith('-') || word.startsWith('+')) word.remove(0,1);
        int digits=(x ? xInteger+xDecimal : yInteger+yDecimal);
        if (!word.isEmpty() && word.size()<=digits) {
            if (trailing) word=word.leftJustified(digits,'0');
            bool ok;
            auto value=word.toLongLong(&ok);
            if (ok) return value*sign*factor/std::pow(10.,x ? xDecimal : yDecimal);
        }
        throw std::runtime_error("Invalid fixed-point Gerber coordinate");
    }

    void aperture(const QString &command) {
        static const QRegularExpression pattern(R"(^ADD(\d+)([^,]+)(?:,(.*))?$)");
        auto match=pattern.match(command);
        if (!match.hasMatch() || factor==0) throw std::runtime_error("Invalid aperture definition or absent units");
        auto key=match.captured(1), shape=match.captured(2), values=match.captured(3);
        Array parameters, primitives;
        QHash<int,double> variables;
        if (!values.isEmpty()) for (const auto &word : values.split('X',Qt::KeepEmptyParts)) {
            bool ok;
            double size=word.toDouble(&ok);
            if (!ok || !std::isfinite(size)) throw std::runtime_error("Invalid aperture parameter");
            variables.insert(variables.size()+1,size);
            parameters.append(size);
        }
        if (shape=="C" || shape=="R" || shape=="O" || shape=="P") {
            int required=shape=="C" ? 1 : 2;
            if (parameters.size()<required || parameters.at(0).toDouble()<0 ||
                ((shape=="R" || shape=="O") && parameters.at(1).toDouble()<=0) ||
                (shape=="P" && (parameters.at(1).toInt()<3 || parameters.at(1).toInt()>1000)))
                throw std::runtime_error("Invalid standard aperture dimensions");
        } else {
            if (!macros.contains(shape)) throw std::runtime_error("Undefined aperture macro");
            for (const auto &entry : macros.value(shape)) {
                auto primitive=entry.toString();
                if (primitive.startsWith("0")) continue;
                if (primitive.startsWith('$')) {
                    auto fields=primitive.split('=');
                    bool ok=false;
                    auto index=fields.value(0).mid(1).toInt(&ok);
                    if (fields.size()!=2 || !ok) throw std::runtime_error("Invalid aperture macro assignment");
                    variables[index]=Expression(fields[1],variables).evaluate();
                    continue;
                }
                auto fields=primitive.split(',');
                bool ok=false;
                int code=fields.takeFirst().toInt(&ok);
                if (!ok) throw std::runtime_error("Invalid aperture macro primitive");
                Array args;
                for (const auto &expr : fields) args.append(Expression(expr,variables).evaluate());
                if (!macroSupported(code,args.size(),args)) throw std::runtime_error("Unsupported aperture macro primitive");
                primitives.append(Object{{"code",code},{"parameters",args}});
            }
        }
        shapes.remove(key);
        apertures.insert(key,Object{{"id",key},{"shape",shape},{"parameters",parameters},
                              {"primitives",primitives},{"unit_scale_mm",factor},{"attributes",apertureAttributes}});
    }

    void attribute(const QString &command) {
        auto parts=command.mid(2).split(',',Qt::KeepEmptyParts);
        const auto name=parts.takeFirst();
        if (command.startsWith("TD")) {
            if (name.isEmpty()) { objectAttributes={}; apertureAttributes={}; }
            else { objectAttributes.remove(name); apertureAttributes.remove(name); }
        } else {
            const Value values=Array::fromStringList(parts);
            if (command.startsWith("TO")) objectAttributes.insert(name,values);
            else if (command.startsWith("TA")) apertureAttributes.insert(name,values);
            else source.attributes.insert(name,values);
        }
    }

    void extended(QStringList commands) {
        if (commands.isEmpty()) return;
        auto first=commands.front();
        if (first.startsWith("AM")) {
            commands.removeFirst();
            macros.insert(first.mid(2),Array::fromStringList(commands));
            return;
        }
        for (const auto &command : commands) {
            ++source.instructions;
            try {
                if (command.startsWith("AB")) {
                    if (command=="AB") apertureBlockDepth=std::max(0,apertureBlockDepth-1);
                    else { ++apertureBlockDepth; throw std::runtime_error("Aperture blocks are preserved without interpretation"); }
                    continue;
                }
                if (apertureBlockDepth) continue;
                if (command.startsWith("FS")) {
                    static const QRegularExpression format(R"(^FS([LT]?)([AI]?)X([1-6])([0-8])Y([1-6])([0-8])$)");
                    auto match=format.match(command);
                    if (!match.hasMatch()) throw std::runtime_error("Unsupported coordinate format");
                    trailing=match.captured(1)=="T"; incremental=match.captured(2)=="I";
                    xInteger=match.captured(3).toInt(); xDecimal=match.captured(4).toInt();
                    yInteger=match.captured(5).toInt(); yDecimal=match.captured(6).toInt();
                } else if (command=="MOMM" || command=="MOIN") {
                    factor=command=="MOMM" ? 1 : 25.4;
                    source.units=factor==1 ? "mm" : "in";
                } else if (command.startsWith("ADD")) aperture(command);
                else if (command=="LPD" || command=="LPC") dark=command=="LPD";
                else if (command=="IPPOS" || command=="IPNEG") {
                    negative=command=="IPNEG";

                } else if (command.startsWith("LM") && QStringList{"N","X","Y","XY"}.contains(command.mid(2))) mirror=command.mid(2);
                else if (command.startsWith("LR") || command.startsWith("LS")) {
                    bool ok;
                    double val=command.mid(2).toDouble(&ok);
                    if (!ok || !std::isfinite(val) || (command.startsWith("LS") && val<=0))
                        throw std::runtime_error("Invalid aperture transform");
                    if (command.startsWith("LR")) rotation=val; else scale=val;
                } else if (command=="SR") { repeatX=repeatY=1; pitchX=pitchY=0; }
                else if (command.startsWith("SR")) {
                    static const QRegularExpression repeat(R"(^SRX(\d+)Y(\d+)I([+-]?[\d.]+)J([+-]?[\d.]+)$)");
                    auto match=repeat.match(command);
                    if (!match.hasMatch() || !factor || match.captured(1).toInt()<1 || match.captured(2).toInt()<1 ||
                        qint64(match.captured(1).toInt())*match.captured(2).toInt()>100000)
                        throw std::runtime_error("Unsupported step-and-repeat");
                    repeatX=match.captured(1).toInt(); repeatY=match.captured(2).toInt();
                    pitchX=match.captured(3).toDouble()*factor; pitchY=match.captured(4).toDouble()*factor;
                } else if (command.startsWith("TF") || command.startsWith("TA") || command.startsWith("TO") || command.startsWith("TD")) attribute(command);
                else if (command.startsWith("IN") || command.startsWith("LN")) source.attributes["legacy_image_name"]=command.mid(2);
                else if (command!="ASAXBY" && command!="MIA0B0" && command!="OFA0B0" &&
                         command!="SFA1B1" && command!="IR0")
                    throw std::runtime_error("Unsupported extended Gerber command");
            } catch (const std::exception &error) { source.warn(source.instructions,QString::fromUtf8(error.what()),command); }
        }
    }

    void emitOperation(Object operation, Bounds local, Bounds centers) {
        operation["id"]=source.id+":g"+QString::number(operations.size()+1);
        operation["ordinal"]=source.instructions; operation["polarity"]=dark ? "dark" : "clear";
        operation["attributes"]=objectAttributes;
        if (repeatX!=1 || repeatY!=1) {
            operation["repeat"]=Object{{"x_count",repeatX},{"y_count",repeatY},{"x_pitch_mm",pitchX},{"y_pitch_mm",pitchY}};
            const QPointF shift((repeatX-1)*pitchX,(repeatY-1)*pitchY);
            for (auto *extent : {&local,&centers}) if (extent->valid()) {
                auto original=*extent;
                extent->add({original.left+shift.x(),original.bottom+shift.y()});
                extent->add({original.right+shift.x(),original.top+shift.y()});
            }
        }
        operation["bounds_mm"]=local.json();
        if (dark) { bounds.merge(local); centerBounds.merge(centers); }
        operations.append(operation);
    }

    void closeContour() {
        if (contour.isEmpty()) return;
        const auto start=point(contour.first().toObject()["start"]), end=point(contour.last().toObject()["end"]);
        if (start!=end) source.warn(source.instructions,"Open region contour was not filled");
        else contours.append(contour);
        contour={};
    }

    void ordinary(QString command) {
        if (command.isEmpty()) return;
        ++source.instructions;
        if (apertureBlockDepth || ended) return;
        if (command.startsWith("G04") || command.startsWith("G4 ")) {
            auto mark=command.indexOf("#@!");
            if (mark>=0) {
                auto attr=command.mid(mark+3).trimmed();
                if (attr.startsWith("TF") || attr.startsWith("TA") || attr.startsWith("TO") || attr.startsWith("TD")) attribute(attr);
            }
            return;
        }
        if (command=="M02" || command=="M00" || command=="M2") { ended=true; return; }
        command.remove(QRegularExpression("\\s+"));
        static const QRegularExpression word(R"(([GDMXYIJ])([+-]?\d+))");
        QHash<QChar,QString> coordinates;
        int nextMode=mode;
        bool explicitOperation=false;
        qsizetype consumed=0;
        auto words=word.globalMatch(command);
        while (words.hasNext()) {
            auto match=words.next();
            if (match.capturedStart()!=consumed) throw std::runtime_error("Unrecognized Gerber data word");
            consumed=match.capturedEnd();
            QChar key=match.captured(1)[0];
            const auto digits=match.captured(2);
            if (key=='D') {
                int code=digits.toInt();
                if (code>=10) active=code;
                else if (code>=1 && code<=3) { nextMode=code; explicitOperation=true; }
                else throw std::runtime_error("Unsupported D code");
            } else if (key=='G') {
                int code=digits.toInt();
                if (code>=1 && code<=3) interpolation=code;
                else if (code==36 && !region) { region=true; contour={}; contours={}; }
                else if (code==37 && region) {
                    closeContour(); region=false;
                    Bounds local;
                    for (const auto &path : contours) for (const auto &segment : path.toArray()) includeSegment(local,segment.toObject(),0);
                    if (local.valid()) emitOperation({{"kind","region"},{"contours",contours}},local,local);
                } else if (code==74 || code==75) multi=code==75;
                else if (code==70 || code==71) { factor=code==70 ? 25.4 : 1; source.units=code==70 ? "in" : "mm"; }
                else if (code==90 || code==91) incremental=code==91;
                else if (code!=54 && code!=55) throw std::runtime_error("Unsupported G code");
            } else if (key=='M') throw std::runtime_error("Unsupported Gerber M code");
            else coordinates.insert(key,digits);
        }
        if (consumed!=command.size()) throw std::runtime_error("Unrecognized Gerber command");
        mode=nextMode;
        if (coordinates.isEmpty() && !explicitOperation) return;
        const QPointF from=position;
        const bool fromKnown=positionKnown;
        const bool both=coordinates.contains('X') && coordinates.contains('Y');
        if (coordinates.contains('X')) position.setX((incremental?from.x():0)+coordinate(coordinates['X'],true));
        if (coordinates.contains('Y')) position.setY((incremental?from.y():0)+coordinate(coordinates['Y'],false));
        positionKnown=fromKnown || both;
        if (!positionKnown) throw std::runtime_error("Initial position is missing an axis");
        if (mode==2) { if (region) closeContour(); return; }
        Object geometry;
        if (mode==1) {
            if (!fromKnown) throw std::runtime_error("Stroke has no initial position");
            geometry={{"kind",interpolation==1 ? "line" : "arc"},{"start",point(from)},{"end",point(position)}};
            if (interpolation!=1) {
                double i=coordinates.contains('I') ? coordinate(coordinates['I'],true) : 0;
                double j=coordinates.contains('J') ? coordinate(coordinates['J'],false) : 0;
                bool clockwise=interpolation==2;
                QPointF center=from+QPointF(i,j);
                double tolerance=2*factor*std::pow(10.,-std::min(xDecimal,yDecimal));
                if (!multi) {
                    double best=INFINITY;
                    for (double sx : {-1.,1.}) for (double sy : {-1.,1.}) {
                        auto candidate=from+QPointF(sx*std::abs(i),sy*std::abs(j));
                        double difference=std::abs(QLineF(candidate,from).length()-QLineF(candidate,position).length());
                        if (difference<best && std::abs(sweep(from,position,candidate,clockwise))<=std::numbers::pi/2+0.002) {
                            best=difference; center=candidate;
                        }
                    }
                    if (best>tolerance) throw std::runtime_error("Unable to resolve single-quadrant arc");
                }
                double radius=QLineF(center,from).length();
                if (radius<=0 || std::abs(radius-QLineF(center,position).length())>tolerance)
                    throw std::runtime_error("Inconsistent circular interpolation radii");
                geometry["center"]=point(center); geometry["clockwise"]=clockwise;
            }
            if (region) { contour.append(geometry); return; }
        } else {
            if (region) throw std::runtime_error("Flash inside a region");
            geometry={{"kind","flash"},{"position",point(position)}};
        }
        auto key=QString::number(active);
        auto definition=apertures[key].toObject();
        if (definition.isEmpty()) throw std::runtime_error("Missing or unsupported aperture definition");
        auto shape=text(definition,"shape");
        if (mode==1 && shape!="C") throw std::runtime_error("Non-circular stroke aperture preserved without interpretation");
        const auto params=definition["parameters"].toArray();
        const double unit=number(definition,"unit_scale_mm")*scale;
        geometry["aperture_id"]=key;
        if (mirror!="N" || rotation!=0 || scale!=1)
            geometry["transform"]=Object{{"mirror",mirror},{"rotation_deg",rotation},{"scale",scale}};
        Bounds local, centers;
        if (mode==3) {
            if (!shapes.contains(key)) shapes.insert(key,apertureShape(definition));
            QTransform transform;
            transform.translate(position.x(),position.y()); transform.rotate(rotation);
            transform.scale(mirror.contains('X') ? -scale : scale,mirror.contains('Y') ? -scale : scale);
            auto box=transform.map(shapes.value(key)).boundingRect();
            if (box.isEmpty()) local.add(position);
            else { local.add(box.topLeft()); local.add(box.bottomRight()); }
            centers.add(position);
        } else {
            includeSegment(local,geometry,params.at(0).toDouble()*unit/2);
            includeSegment(centers,geometry,0);
        }
        emitOperation(geometry,local,centers);
    }

public:
    explicit Gerber(Source &entry) : source(entry) {}
    Object parse() {
        const auto content=QString::fromLatin1(source.bytes);
        qsizetype cursor=0;
        while (cursor<content.size()) {
            if (content[cursor].isSpace()) { ++cursor; continue; }
            bool special=content[cursor]=='%';
            const auto end=content.indexOf(special ? '%' : '*',cursor+qsizetype(special));
            if (end<0) { source.warn(source.instructions+1,"Unterminated Gerber command"); break; }
            if (special) {
                const auto block=content.mid(cursor+1,end-cursor-1).split('*',Qt::SkipEmptyParts);
                QStringList commands;
                for (const auto &entry : block) if (!entry.trimmed().isEmpty()) commands.append(entry.trimmed());
                extended(commands);
            } else {
                const auto command=content.mid(cursor,end-cursor).trimmed();
                try { ordinary(command); }
                catch (const std::exception &error) { source.warn(source.instructions,QString::fromUtf8(error.what()),command); }
            }
            cursor=end+1;
        }
        if (!ended) source.warn(source.instructions,"Gerber end-of-file command is absent");
        if (region || apertureBlockDepth) source.warn(source.instructions,"Unclosed Gerber region or aperture block");
        return {{"id",source.id+":layer"},{"source_ids",Array{source.id}},{"operations",operations},{"apertures",apertures},
                {"macro_definitions",QJsonObject::fromVariantMap([&]{
                    QVariantMap result;
                    for (auto it=macros.cbegin();it!=macros.cend();++it) result.insert(it.key(),it.value().toVariantList());
                    return result;
                }())},{"bounds_mm",bounds.json()},{"centerline_bounds_mm",centerBounds.json()},
                {"image_polarity",negative ? "negative" : "positive"}};
    }
};
