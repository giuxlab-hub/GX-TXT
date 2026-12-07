// SPDX-License-Identifier: GPL-3.0-only
#include "gerber.hpp"
#include "render.hpp"
#include "eagle_schematic.hpp"
#include "pcb_sources.hpp"
#include "kicad_netlist.hpp"
#include <QtEndian>
#include <zlib.h>
#include <cstdio>
#include <iostream>

constexpr qint64 sourceLimit=32*1024*1024, packetLimit=128*1024*1024;
static void check(bool accepted, const QString &message) {
    if (!accepted) throw std::runtime_error(message.toUtf8().constData());
}

static QByteArray readFile(const QString &path, qint64 limit=packetLimit) {
    QFile file(path);
    check(file.open(QIODevice::ReadOnly),"Cannot read "+path);
    check(file.size()<=limit,"File exceeds the CAM size limit: "+path);
    auto bytes=file.readAll();
    check(bytes.size()==file.size(),"Incomplete read: "+path);
    return bytes;
}

static QString documentName(const QString &name) {
    QRegularExpression controls("[\\x00-\\x1f]");
    auto clean=QString(name).replace('\\','/');
    check(!clean.contains(controls) && !clean.startsWith('/') && !clean.contains(':') &&
          !clean.split('/').contains("..") && !clean.split('/').contains("."),
          "Unsafe CAM archive member name");
    return clean;
}

static Source entry(const QString &name,QByteArray bytes, qint64 size=-1) {
    Source result;
    result.name=name;
    result.bytes=std::move(bytes);
    result.size=size<0 ? result.bytes.size() : size;
    return result;
}

// Read ZIP members in memory and validate their CRC. No member is extracted to disk.
static QList<Source> readArchive(const QByteArray &zip, bool headerOnly) {
    const auto *raw=reinterpret_cast<const uchar *>(zip.constData());
    auto u16=[&](qsizetype offset) { check(offset>=0 && offset+2<=zip.size(),"Truncated ZIP"); return qFromLittleEndian<quint16>(raw+offset); };
    auto u32=[&](qsizetype offset) { check(offset>=0 && offset+4<=zip.size(),"Truncated ZIP"); return qFromLittleEndian<quint32>(raw+offset); };
    qsizetype end=zip.size()-22;
    const auto minimum=std::max<qsizetype>(0,end-65535);
    while (end>=minimum && (u32(end)!=0x06054b50 || end+22+u16(end+20)!=zip.size())) --end;
    check(end>=minimum && u16(end+4)==0 && u16(end+6)==0 && u16(end+8)==u16(end+10),
          "Invalid or multi-volume ZIP archive");
    const auto count=u16(end+10);
    qsizetype offset=u32(end+16);
    const auto length=u32(end+12);
    check(count>0 && count<=2048 && offset+length<=end,"Invalid or unsupported ZIP central directory");
    const auto centralEnd=offset+length;
    QList<Source> output;
    QSet<QString> seen;
    qint64 total=0;
    for (int index=0; index<count; ++index) {
        check(offset+46<=centralEnd && u32(offset)==0x02014b50,"Invalid ZIP member directory");
        const auto flags=u16(offset+8), method=u16(offset+10);
        const auto crc=u32(offset+16), compressed=u32(offset+20), size=u32(offset+24);
        const auto filenameBytes=u16(offset+28);
        qsizetype local=u32(offset+42);
        check(offset+46+filenameBytes<=centralEnd,"Invalid ZIP member name");
        const auto encoded=zip.sliced(offset+46,filenameBytes);
        auto name=documentName(flags&0x800 ? QString::fromUtf8(encoded) : QString::fromLatin1(encoded));
        offset+=46+filenameBytes+u16(offset+30)+u16(offset+32);
        if (name.endsWith('/') || name.startsWith("__MACOSX/")) continue;
        check(!name.isEmpty() && !seen.contains(name),"Duplicate or empty CAM archive member name");
        seen.insert(name);
        total+=size;
        check(size<=sourceLimit && total<=packetLimit,"Expanded CAM archive exceeds its size limit");
        check(!(flags&1) && (method==0 || method==8),"Encrypted or unsupported ZIP member: "+name);
        check(local+30<=zip.size() && u32(local)==0x04034b50,"Invalid local ZIP record");
        local+=30+u16(local+26)+u16(local+28);
        check(local+compressed<=zip.size(),"Truncated ZIP member");
        auto wanted=headerOnly ? std::min<quint32>(size,96*1024) : size;
        QByteArray bytes(std::max<quint32>(1,wanted),Qt::Uninitialized);
        if (method==0) {
            check(compressed==size,"Invalid stored ZIP size");
            bytes=zip.mid(local,wanted);
        } else {
            z_stream stream{};
            stream.next_in=const_cast<Bytef *>(raw+local); stream.avail_in=compressed;
            stream.next_out=reinterpret_cast<Bytef *>(bytes.data()); stream.avail_out=bytes.size();
            check(inflateInit2(&stream,-MAX_WBITS)==Z_OK,"Cannot start ZIP decompression");
            const int result=inflate(&stream,Z_FINISH);
            const auto produced=stream.total_out;
            inflateEnd(&stream);
            check(produced==wanted && (size>wanted ? result==Z_BUF_ERROR : result==Z_STREAM_END),
                  "Invalid compressed ZIP member: "+name);
            bytes.resize(wanted);
        }
        if (wanted==size) check(::crc32(0,reinterpret_cast<const Bytef *>(bytes.constData()),bytes.size())==crc,
                                 "ZIP member checksum mismatch: "+name);
        output.append(entry(name,std::move(bytes),size));
    }
    return output;
}

static Object layerFunction(QString declaration, const QString &origin) {
    auto tokens=declaration.trimmed().split(',');
    auto value=tokens.value(0).toLower().simplified();
    QString function,side;
    Value index, span;
    if (value=="copper" || value.contains("copper")) function="copper";
    else if (value=="profile" || value.contains("outline") || value.contains("edge_cuts")) function="outline";
    else if (value=="soldermask" || value.contains("mask")) function="solder_mask";
    else if (value=="solderpaste" || value.contains("paste") || value.contains("cream")) function="solder_paste";
    else if (value=="legend" || value.contains("silk")) function="silkscreen";
    else if (value=="plated" || value=="nonplated" || value=="mixedplating" || value=="drill") function="drill";
    else if (value.contains("assembly")) function="assembly";
    else if (value.contains("placement")) function="placement";
    else if (value=="job") function="job";
    else if (value.contains("mechanical") || value=="other" || value=="route") function="mechanical";
    else function="unknown";
    for (const auto &token : tokens) {
        const auto key=token.trimmed().toLower();
        if (key=="top" || key.startsWith("top ") || key.endsWith(" top")) side="top";
        else if (key=="bot" || key=="bottom" || key.startsWith("bottom ") || key.endsWith(" bottom")) side="bottom";
        else if (key=="inr" || key=="inner" || key.startsWith("inner ") || key.endsWith(" inner")) side="inner";
        static const QRegularExpression layer(R"(^l(\d+)$)");
        auto label=capture(key,layer);
        if (!label.isEmpty()) index=label.toInt();
    }
    if (function=="drill" && value!="drill") {
        bool a,b;
        const auto first=tokens.value(1).toInt(&a), last=tokens.value(2).toInt(&b);
        if (a && b) span=Array{first,last};
    }
    const auto plating=origin=="filename" ? Value() : value=="plated" ? Value("plated") :
        value=="nonplated" ? Value("non_plated") : Value();
    return {{"role",function},{"declaration",declaration},{"origin",origin},{"side",side.isEmpty() ? Value() : Value(side)},
            {"declared_layer_number",index},{"layer_span",span},{"plating",plating}};
}

static Object guessFunction(const QString &name) {
    const auto lower=name.toLower();
    const auto suffix=QFileInfo(lower).suffix();
    const QHash<QString,QString> standard{{"gtl","Copper,Top"},{"gbl","Copper,Bot"},{"gts","SolderMask,Top"},
        {"gbs","SolderMask,Bot"},{"gto","Legend,Top"},{"gbo","Legend,Bot"},{"gtp","SolderPaste,Top"},
        {"gbp","SolderPaste,Bot"},{"gko","Profile"},{"gml","Mechanical"},{"gbrjob","Job"}};
    QString result=standard.value(suffix);
    if (result.isEmpty()) {
        if (lower.contains("edge_cuts") || lower.contains("outline") || lower.contains("profile") ||
            lower.contains("boardshape")) result="Profile";
        else if (lower.contains("-npth.") || lower.contains("_npth.")) result="NonPlated";
        else if (lower.contains("-pth.") || lower.contains("_pth.")) result="Plated";
        else if (QRegularExpression(R"(^g\d+$)").match(suffix).hasMatch()) result="Copper,Inner";
        else if (lower.contains("assembly")) result="Assembly";
        else if (suffix=="drl" || suffix=="xln" || suffix=="exc" || suffix=="drd" || suffix=="tap") result="Drill";
    }
    return layerFunction(result,"filename");
}

static Array splitCsv(QString row);
static QString normalizedHeading(QString field) {
    return field.trimmed().toCaseFolded().remove(QRegularExpression("[^a-z0-9]"));
}
static bool kicadBomHeader(const QString &line) {
    QSet<QString> fields;
    for (const auto &cell : splitCsv(line)) fields.insert(normalizedHeading(cell.toString()));
    return (fields.contains("refs") || fields.contains("reference") || fields.contains("references")) &&
        fields.contains("footprint") && fields.contains("value") &&
        (fields.contains("qty") || fields.contains("quantity") || fields.contains("dnp"));
}
static bool isSchematic(const QString &format) {
    return format=="EAGLE Schematic XML" || format=="KiCad Netlist XML" || format=="KiCad Netlist S-expression";
}

static void identify(Source &source, const QHash<QString,QString> &jobFunctions, const Object &overrides) {
    const QString head=QString::fromLatin1(source.bytes.constData(),std::min<qsizetype>(source.bytes.size(),96*1024));
    const auto tail=QFileInfo(source.name).fileName();
    const auto suffix=QFileInfo(tail).suffix().toLower();
    const auto lower=tail.toLower();
    source.function=guessFunction(source.name);
    const auto declared=capture(head,QRegularExpression(R"(TF\.FileFunction,([^*\r\n]+))"));
    const auto generation=capture(head,QRegularExpression(R"((?:GenerationSoftware|TF\.GenerationSoftware),([^*\r\n]+))"));
    if (!generation.isEmpty()) {
        source.attributes["generation_software"]=generation;
        if (generation.contains("KiCad",Qt::CaseInsensitive)) source.cad="KiCad";
        else if (generation.contains("Autodesk",Qt::CaseInsensitive)) source.cad="Fusion 360 / Autodesk Electronics";
    }
    const auto gerberUnit=capture(head,QRegularExpression(R"(%MO(MM|IN)\*)"));
    auto job=QJsonDocument::fromJson(source.bytes).object();
    auto lead=QString::fromUtf8(source.bytes.constData(),std::min<qsizetype>(source.bytes.size(),96*1024));
    if (lead.startsWith(QChar(0xfeff))) lead.remove(0,1);
    lead=lead.trimmed();
    const bool nativeKiCad=QRegularExpression(R"(^\(\s*kicad_pcb(?=\s+|\())").match(lead).hasMatch();
    const bool kicadSexpr=QRegularExpression(R"(^\(\s*export(?=\s+|\())").match(lead).hasMatch() &&
        lead.contains(QRegularExpression(R"(\(\s*tool\s+"(?:Eeschema|KiCad))",QRegularExpression::CaseInsensitiveOption));
    const bool kicadXml=lead.contains(QRegularExpression(R"(<export\s+version\s*=)")) &&
        lead.contains(QRegularExpression(R"(<tool>\s*(?:Eeschema|KiCad))",QRegularExpression::CaseInsensitiveOption));
    if (nativeKiCad || kicadSexpr || kicadXml) {
        source.format=nativeKiCad ? "KiCad PCB S-expression" : kicadXml ? "KiCad Netlist XML" : "KiCad Netlist S-expression";
        source.cad="KiCad";
        if (nativeKiCad) {
            source.units="mm";
            source.attributes["stackup_declared_in_header"]=lead.contains(QRegularExpression(R"(\(\s*stackup(?=\s+|\())"));
        }
        source.function=Object{{"role",nativeKiCad?"board_design":"schematic"},
            {"declaration",nativeKiCad?"PCB design":"Electrical schematic connectivity"},{"origin","native_structure"}};
        return;
    }
    if (kicadBomHeader(lead.section('\n',0,0))) {
        source.format="KiCad BOM";source.cad="KiCad";
        source.function=Object{{"role","bill_of_materials"},{"declaration","Bill of materials"},{"origin","table_header"}};
        return;
    }
    const auto xmlVersion=capture(head,QRegularExpression(R"(<eagle\s+version\s*=\s*["']([^"']+)["'])"));
    const bool nativeBoard=!xmlVersion.isEmpty() && (suffix=="brd" || head.contains(QRegularExpression(R"(<board[\s>])")));
    const bool nativeSchematic=!xmlVersion.isEmpty() && (suffix=="sch" || head.contains(QRegularExpression(R"(<schematic[\s>])")));
    if (nativeBoard || nativeSchematic) {
        source.format=nativeBoard ? "EAGLE Board XML" : "EAGLE Schematic XML";
        source.cad="EAGLE / Fusion Electronics";
        if (nativeBoard) source.units="mm";
        source.attributes["eagle_version"]=xmlVersion;
        source.function=Object{{"role",nativeBoard ? "board_design" : "schematic"},
            {"declaration",nativeBoard ? "PCB design" : "Electrical schematic"},{"origin","xml_structure"}};
        return;
    }
    const auto probability=QRegularExpression(R"((?m)^(?:307|317|327|367)\S[^\r\n]{35,})").match(head);
    if ((suffix=="ipc" || suffix=="d356" || suffix=="ipc356" || head.contains("IPC-D-356",Qt::CaseInsensitive)) &&
        (probability.hasMatch() || head.contains(QRegularExpression(R"((?m)^P\s+UNITS\s+)")))) {
        source.format="IPC-D-356";
        auto units=capture(head,QRegularExpression(R"((?m)^P\s+UNITS\s+([^\r\n]+))"));
        auto scale=ipcScale(units);
        if (scale) source.units=*scale==.001 ? "mm" : "in";
        if (head.contains("EAGLE",Qt::CaseInsensitive)) source.cad="EAGLE / Fusion Electronics";
        source.function=Object{{"role","test_connectivity"},{"declaration","Electrical test contacts"},{"origin","ipc_structure"}};
        return;
    }
    if (fusionBom(head)) {
        source.format="Fusion BOM";source.cad="Fusion 360 / Autodesk Electronics";
        source.function=Object{{"role","bill_of_materials"},{"declaration","Bill of materials"},{"origin","table_header"}};
        return;
    }
    if (suffix=="gbrjob" || (job.contains("Header") &&
        (job.contains("GeneralSpecs") || job.contains("FilesAttributes") || job.contains("Overall")))) {
        source.format="Gerber Job";
        source.function=layerFunction("Job","document");
        auto software=job["Header"].toObject()["GenerationSoftware"].toObject();
        auto vendor=text(software,"Vendor"), application=text(software,"Application");
        if (vendor.contains("KiCad",Qt::CaseInsensitive)) source.cad="KiCad";
        else if (vendor.contains("Autodesk",Qt::CaseInsensitive)) source.cad="Fusion 360 / Autodesk Electronics";
        else source.cad=application;
        if (!job.isEmpty()) { source.attributes["generation_software"]=software; source.units="mm"; }
    } else if (head.contains(QRegularExpression(R"((?:^|[\r\n])\s*M48(?:[\r\n]|$))")) ||
               (text(source.function,"role")=="drill" && head.contains(QRegularExpression(R"((?:^|[\r\n])(?:T\d+C|X[+-]?\d))")))) {
        source.format="Excellon";
        if (head.contains(QRegularExpression(R"((?:^|\n)\s*(?:METRIC|M71)\b)"))) source.units="mm";
        else if (head.contains(QRegularExpression(R"((?:^|\n)\s*(?:INCH|M72)\b)"))) source.units="in";
        if (text(source.function,"role")!="drill") source.function=layerFunction("Drill","document");
    } else if (head.contains("%FS") || (!gerberUnit.isEmpty() && head.contains("D0"))) {
        source.format=declared.isEmpty() && !head.contains("%TF.") ? "Gerber RS-274X" : "Gerber X2";
        if (!gerberUnit.isEmpty()) source.units=gerberUnit=="MM" ? "mm" : "in";
        const auto image=capture(head,QRegularExpression(R"(%IN([^*]+)\*)"));
        if (!image.isEmpty()) {
            auto detected=layerFunction(image,"image_name");
            if (text(detected,"role")!="unknown") source.function=detected;
        }
    } else if (lead.startsWith("Ref,Val,Package,PosX,PosY,Rot,Side") ||
               ((lead.contains("### Module positions") || lead.contains("### Footprint positions")) && lead.contains("PosX"))) {
        source.format="KiCad Placement";
        source.cad="KiCad";
        const auto units=capture(head,QRegularExpression(R"((?i)\bunits?\s*[:=]\s*(mm|inch|in)\b)")).toLower();
        if (!units.isEmpty()) source.units=units=="mm" ? "mm" : "in";
        if (!source.units.isEmpty()) source.attributes["placement_units_basis"]="document declaration";
        source.function=layerFunction("Placement","document");
    } else if ((lower.startsWith("pnp") || lower.contains("pick") || suffix=="mnt" || suffix=="mnb") &&
               head.contains(QRegularExpression(R"((?m)^\S+\s+[-+]?\d+(?:\.\d+)?\s+[-+]?\d+(?:\.\d+)?\s+[-+]?\d+(?:\.\d+)?)"))) {
        source.format="Fusion Placement";
        source.cad="Fusion 360 / Autodesk Electronics";
        const auto units=capture(head,QRegularExpression(R"((?i)\bunits?\s*[:=]\s*(mm|inch|in)\b)")).toLower();
        if (!units.isEmpty()) source.units=units=="mm" ? "mm" : "in";
        if (!source.units.isEmpty()) source.attributes["placement_units_basis"]="document declaration";
        source.function=layerFunction("Placement","document");
    } else {
        source.format="Unrecognized";
    }
    auto jobRole=jobFunctions.value(tail.toCaseFolded());
    if (!jobRole.isEmpty()) source.function=layerFunction(jobRole,"gerber_job");
    if (!declared.isEmpty()) {
        auto function=layerFunction(declared,"file_attribute");
        if (text(source.function,"role")!="unknown" && text(function,"role")!=text(source.function,"role"))
            source.warn(0,"File function disagrees with another identification source: "+text(source.function,"declaration"));
        source.function=function;
    }
    if (overrides.contains(source.name)) {
        auto replacement=layerFunction(overrides[source.name].toString(),"manual");
        if (source.format=="Excellon" && text(replacement,"role")=="drill") {
            if (replacement["plating"].isNull()) replacement["plating"]=Value(source.function["plating"]);
            if (replacement["layer_span"].isNull()) replacement["layer_span"]=Value(source.function["layer_span"]);
        }
        source.function=replacement;
    }
}

static Array splitCsv(QString row) {
    Array result;
    QString current;
    bool quoted=false;
    for (qsizetype index=0; index<row.size(); ++index) {
        auto ch=row[index];
        if (ch=='"') {
            if (quoted && index+1<row.size() && row[index+1]=='"') { current+='"'; ++index; }
            else quoted=!quoted;
        } else if (ch==',' && !quoted) { result.append(current); current.clear(); }
        else current+=ch;
    }
    if (quoted) return {};
    result.append(current); return result;
}

static Array parseKiCadBom(Source &source) {
    auto content=QString::fromUtf8(source.bytes);
    if (content.startsWith(QChar(0xfeff))) content.remove(0,1);
    QString pending;
    int ordinal=0,recordLine=0;
    Array result;
    QStringList headers;
    QHash<QString,int> columns;
    for (auto line : content.split('\n')) {
        ++ordinal;
        if (line.endsWith('\r')) line.chop(1);
        if (pending.isEmpty()) {recordLine=ordinal;pending=line;}
        else pending+='\n'+line;
        if (pending.trimmed().isEmpty()) {pending.clear();continue;}
        const auto cells=splitCsv(pending);
        if (cells.isEmpty()) continue;
        pending.clear();
        if (headers.isEmpty()) {
            for (const auto &cell : cells) {
                columns[normalizedHeading(cell.toString())]=headers.size();
                headers.append(cell.toString());
            }
            continue;
        }
        auto field=[&](const QStringList &names) {
            for (const auto &name : names) if (columns.contains(name))
                return cells.at(columns.value(name)).toString().trimmed();
            return QString();
        };
        auto references=field({"refs","reference","references"}).split(QRegularExpression(R"([,;\s]+)"),Qt::SkipEmptyParts);
        const auto qtyText=field({"qty","quantity"});
        const auto status=field({"dnp","donotpopulate","unmounted"}).toLower();
        Object attrs;
        for (int i=0;i<headers.size();++i) attrs[headers[i]]=cells.at(i);
        QStringList expanded;
        for (const auto &item : references) {
            auto range=QRegularExpression(R"(^([A-Za-z]+)(\d+)\s*[-–]\s*([A-Za-z]*)(\d+)$)").match(item);
            if (!range.hasMatch() || (!range.captured(3).isEmpty() && range.captured(1)!=range.captured(3))) {
                expanded.append(item);
                continue;
            }
            const auto first=range.captured(2).toInt(),last=range.captured(4).toInt();
            if (last<first || last-first>4096) {source.warn(recordLine,"KiCad BOM reference range is unsupported",item);continue;}
            for (int i=first;i<=last;++i) expanded.append(range.captured(1)+QString::number(i));
        }
        if (expanded.isEmpty()) {source.warn(recordLine,"KiCad BOM row has no component references");continue;}
        bool qtyOK=false;
        const auto qty=qtyText.toInt(&qtyOK);
        if (qtyOK && expanded.size()!=qty) source.warn(recordLine,"KiCad BOM quantity differs from its reference list");
        Value unmounted;
        if (columns.contains("dnp") || columns.contains("donotpopulate") || columns.contains("unmounted")) {
            unmounted=QStringList{"dnp","yes","true","1","do not populate"}.contains(status);
            if (!status.isEmpty() && !unmounted.toBool() && !QStringList{"0","no","false","populated"}.contains(status)) unmounted=Value();
        }
        for (const auto &reference : expanded) result.append(Object{{"reference",reference},{"source_id",source.id},{"source_kind","bom"},
            {"ordinal",recordLine},{"value",field({"value"})},{"footprint",field({"footprint"})},
            {"manufacturer",field({"manufacturer","mfr"})},{"part_number",field({"mpn","manufacturerpartnumber","partnumber"})},
            {"description",field({"description"})},{"row_quantity",qtyOK?Value(qty):Value()},
            {"unmounted",unmounted},{"attributes",attrs}});
        ++source.instructions;
    }
    if (!pending.isEmpty()) source.warn(recordLine,"Unterminated quoted KiCad BOM row");
    return result;
}

static Array parsePlacement(Source &source) {
    Array result;
    const auto lines=QString::fromUtf8(source.bytes).split('\n');
    const bool kicad=source.format=="KiCad Placement", comma=lines.value(0).trimmed().remove(QChar(0xfeff)).startsWith("Ref,");
    const auto lower=source.name.toLower();
    QString side=lower.contains("front") || lower.endsWith(".mnt") ? "top"
                 : lower.contains("back") || lower.endsWith(".mnb") ? "bottom" : QString();
    const double factor=source.units=="in" ? 25.4 : 1;
    int ordinal=0;
    for (QString line : lines) {
        ++ordinal;
        line=line.trimmed();
        if (line.isEmpty() || line[0]=='#' || line[0]==';' || (comma && ordinal==1)) continue;
        auto fields=comma ? splitCsv(line) : Array::fromStringList(
            line.contains('\t') ? line.split('\t',Qt::KeepEmptyParts) : line.split(QRegularExpression("\\s+"),Qt::SkipEmptyParts));
        const int column=kicad ? 3 : 1;
        if (fields.size()<(kicad ? 7 : 6)) { source.warn(ordinal,"Unrecognized placement record",line); continue; }
        bool xOK,yOK,rOK;
        auto x=fields.at(column).toString().toDouble(&xOK);
        auto y=fields.at(column+1).toString().toDouble(&yOK);
        auto angle=fields.at(column+2).toString().toDouble(&rOK);
        if (!xOK || !yOK || !rOK || !std::isfinite(x) || !std::isfinite(y) || !std::isfinite(angle)) {
            source.warn(ordinal,"Invalid placement coordinates or rotation",line); continue;
        }
        if (kicad) {
            side=fields.at(6).toString().toLower();
            if (side=="front") side="top";
            if (side=="back") side="bottom";
        }
        if (side!="top" && side!="bottom") side.clear();
        result.append(Object{{"id",source.id+":p"+QString::number(ordinal)},{"reference",fields.at(0)},
            {"source_id",source.id},{"ordinal",ordinal},{"value",fields.at(kicad?1:4)},{"footprint",fields.at(kicad?2:5)},
            {"source_position",point({x,y})},{"position_mm",source.units.isEmpty()?Value():Value(point({x*factor,y*factor}))},
            {"source_rotation_deg",angle},
            {"rotation_convention",kicad?"KiCad placement angle in degrees":"As exported in the placement document"},{"side",side.isEmpty()?Value():Value(side)},
            {"pad_ids",Array{}},{"terminals",Array{}},{"model_references",Array{}},{"component_dataset_reference",Value()}});
    }
    return result;
}

static Object parseDrill(Source &source) {
    Object tools;
    Array geometry;
    double factor=0;
    int decimals=-1, integers=-1, mode=5, row=0, selected=-1;
    bool trailingOmitted=false, absolute=true, active=false, known=false;
    QPointF cursor;
    Bounds bounds;
    Array toolFunction;
    auto readCoordinate=[&](QString token) {
        if (!factor) throw std::runtime_error("Drill coordinates precede units");
        bool negative=token.startsWith('-');
        if (negative || token.startsWith('+')) token.remove(0,1);
        bool ok=false;
        double result=0;
        if (token.contains('.')) result=token.toDouble(&ok);
        else if (decimals>=0) {
            if (trailingOmitted) token=token.leftJustified(integers+decimals,'0');
            result=token.toLongLong(&ok)/std::pow(10.,decimals);
        }
        if (!ok) throw std::runtime_error("Fixed-point drill coordinate format is not declared");
        return result * factor * (negative ? -1 : 1);
    };
    auto machining=[&](QString kind,QPointF first,QPointF last,Object extra) {
        auto tool=tools.value(QString::number(selected)).toObject();
        if (tool.isEmpty()) throw std::runtime_error("Machining record has no defined drill tool");
        const auto diameter=number(tool,"diameter_mm");
        Object shape{{"id",source.id+":d"+QString::number(geometry.size()+1)},{"kind",kind},
            {"start",point(first)},{"end",point(last)},{"source_id",source.id},{"ordinal",row},
            {"tool_id",text(tool,"id")},{"diameter_mm",diameter},{"layer_span",Value(source.function["layer_span"])},
            {"plating",Value(source.function["plating"])},{"plating_thickness_mm",Value()},{"via_type",Value()}};
        auto attributes=tool["attributes"].toArray();
        if (attributes.at(0)=="Plated" || attributes.at(0)=="NonPlated") {
            auto plating=attributes.at(0)=="Plated" ? "plated" : "non_plated";
            if (!shape["plating"].isNull() && shape["plating"]!=plating)
                source.warn(row,"Tool plating differs from the file declaration");
            shape["plating"]=plating;
        }
        if (attributes.contains("ViaDrill")) {
            shape["usage"]="via";
            auto declaration=text(source.function,"declaration");
            if (declaration.endsWith(",PTH")) shape["via_type"]="through";
            if (declaration.endsWith(",Blind")) shape["via_type"]="blind";
            if (declaration.endsWith(",Buried")) shape["via_type"]="buried";
        }
        for (auto it=extra.begin();it!=extra.end();++it) shape[it.key()]=it.value();
        includeSegment(bounds,shape,diameter/2);
        geometry.append(shape);
    };
    static const QRegularExpression axis(R"(([XYIJ])([+-]?(?:\d+(?:\.\d*)?|\.\d+)))");
    auto position=[&](const QString &record) {
        auto result=cursor;
        QHash<QChar,double> values;
        auto matches=axis.globalMatch(record);
        while (matches.hasNext()) {
            auto match=matches.next();
            values.insert(match.captured(1)[0],readCoordinate(match.captured(2)));
        }
        if (!known && !(values.contains('X') && values.contains('Y')))
            throw std::runtime_error("Initial drilling position is missing an axis");
        if (values.contains('X')) result.setX((absolute?0:cursor.x())+values['X']);
        if (values.contains('Y')) result.setY((absolute?0:cursor.y())+values['Y']);
        return qMakePair(result,values);
    };
    for (auto line : QString::fromLatin1(source.bytes).split('\n')) {
        ++row;
        line=line.trimmed();
        if (line.isEmpty()) continue;
        try {
            if (line[0]==';') {
                auto declaration=capture(line,QRegularExpression(R"(TA\.AperFunction,([^\r\n*]+))"));
                if (!declaration.isEmpty()) toolFunction=Array::fromStringList(declaration.split(','));
                auto format=QRegularExpression(R"((?:FILE_FORMAT\s*=\s*|FORMAT\s*=\s*\{)(\d+):(\d+))").match(line);
                if (format.hasMatch()) {
                    integers=format.captured(1).toInt(); decimals=format.captured(2).toInt();
                    if (integers<1 || integers>8 || decimals<0 || decimals>8) {
                        integers=decimals=-1;
                        source.warn(row,"Unsupported Excellon fixed-point field width",line);
                    }
                }
                continue;
            }
            ++source.instructions;
            if (line.startsWith("METRIC") || line.startsWith("INCH") || line=="M71" || line=="M72") {
                factor=(line.startsWith("METRIC") || line=="M71") ? 1 : 25.4;
                source.units=factor==1 ? "mm" : "in";
                auto format=QRegularExpression(R"(,(0+)\.(0+))").match(line);
                if (format.hasMatch()) { integers=format.captured(1).size(); decimals=format.captured(2).size(); }
                // Excellon calls the field by the zeros included in it.
                if (line.contains(",LZ")) trailingOmitted=true;
                if (line.contains(",TZ")) trailingOmitted=false;
                continue;
            }
            if (line=="M48" || line=="M95" || line=="%" || line=="M00" || line=="M30" ||
                line.startsWith("FMAT,") || line.startsWith("VER,") || line.startsWith("ATC")) continue;
            if (line=="G90" || line=="ICI,OFF") { absolute=true; continue; }
            if (line=="G91" || line=="ICI,ON") { absolute=false; continue; }
            if (line=="M15") { active=true; continue; }
            if (line=="M16" || line=="M17") { active=false; continue; }
            auto tool=QRegularExpression(R"(^T(\d+)(?:[FS][\d.]+)*?(?:C([\d.]+))?(?:[FS][\d.]+)*$)").match(line);
            if (tool.hasMatch()) {
                selected=tool.captured(1).toInt();
                if (!tool.captured(2).isEmpty()) {
                    bool ok;
                    const auto diameter=tool.captured(2).toDouble(&ok);
                    if (!ok || diameter<=0 || !factor) throw std::runtime_error("Invalid drill tool diameter or units");
                    tools[QString::number(selected)]=Object{{"id",source.id+":T"+QString::number(selected)},{"tool",selected},
                        {"diameter_mm",diameter*factor},{"attributes",toolFunction},{"original",line}};
                    toolFunction={};
                }
                continue;
            }
            auto slot=line.indexOf("G85");
            if (slot>=0) {
                if (slot>0) { cursor=position(line.left(slot)).first; known=true; }
                if (!known) throw std::runtime_error("Slot has no starting coordinate");
                auto end=position(line.mid(slot+3)).first;
                machining("slot",cursor,end,{});
                cursor=end;
                continue;
            }
            auto directive=QRegularExpression(R"(^G0?([01235])(?=[XY]|$))").match(line);
            if (directive.hasMatch()) { mode=directive.captured(1).toInt(); line.remove(0,directive.capturedLength()); }
            if (line.isEmpty() && directive.hasMatch()) continue;
            static const QRegularExpression coordinateLine(R"(^(?:[XYIJ][+-]?(?:\d+(?:\.\d*)?|\.\d+))+$)");
            if (!coordinateLine.match(line).hasMatch()) throw std::runtime_error("Unsupported Excellon command");
            auto [end,axes]=position(line);
            if (mode==5) machining("hole",end,end,{});
            else if (active && mode==1 && known) machining("slot",cursor,end,{});
            else if (active && (mode==2 || mode==3) && known && (axes.contains('I') || axes.contains('J'))) {
                auto center=cursor+QPointF(axes.value('I'),axes.value('J'));
                if (std::abs(QLineF(center,cursor).length()-QLineF(center,end).length())>0.005)
                    throw std::runtime_error("Inconsistent routed-arc radii");
                machining("routed_arc",cursor,end,{{"center",point(center)},{"clockwise",mode==2}});
            } else if (mode!=0) throw std::runtime_error("Unsupported drill routing operation");
            cursor=end; known=true;
        } catch (const std::exception &error) { source.warn(row,QString::fromUtf8(error.what()),line); }
    }
    return {{"id",source.id+":layer"},{"operations",geometry},{"tools",tools},{"source_ids",Array{source.id}},
            {"bounds_mm",bounds.json()}};
}

static Object describe(const Source &source,bool preserve) {
    Object info{{"id",source.id},{"name",source.name},{"format",source.format},{"size",source.size},
        {"units",source.units.isEmpty()?Value():Value(source.units)},{"function",source.function},{"attributes",source.attributes},
        {"status",source.format=="Unrecognized" ? "preserved" : source.issueCount ? "partial" : preserve ? "interpreted" : "recognized"},
        {"instructions",source.instructions},{"diagnostic_count",source.issueCount},{"source_cad",source.cad}};
    if (preserve) {
        info["sha256"]=QString::fromLatin1(QCryptographicHash::hash(source.bytes,QCryptographicHash::Sha256).toHex());
        info["original_base64"]=QString::fromLatin1(source.bytes.toBase64());
    }
    return info;
}

static void append(Array &target,const Array &from) { for (const auto &entry : from) target.append(entry); }
static void includeBounds(Bounds &bounds, const Value &array) {
    const auto box=array.toArray();
    if (box.size()==4) { bounds.add({box.at(0).toDouble(),box.at(1).toDouble()}); bounds.add({box.at(2).toDouble(),box.at(3).toDouble()}); }
}

static QList<QPair<QString,QString>> expandArguments(const QStringList &arguments) {
    check(arguments.size()%2==0 && !arguments.isEmpty(),"CAM import expects source path and display name pairs");
    QList<QPair<QString,QString>> files;
    for (qsizetype i=0;i<arguments.size();i+=2) {
        const auto source=arguments[i];
        if (!QFileInfo(source).isDir()) { files.append({source,arguments[i+1]}); continue; }
        const QDir folder(QFileInfo(source).absoluteFilePath());
        QDirIterator entries(folder.absolutePath(),QDir::Files|QDir::NoSymLinks,QDirIterator::Subdirectories);
        while (entries.hasNext()) {
            check(files.size()<2048,"Too many CAM documents");
            const auto path=entries.next();
            files.append({path,folder.relativeFilePath(path)});
        }
    }
    check(!files.isEmpty() && files.size()<=2048,"No CAM files found or too many CAM documents");
    return files;
}

// Profile paths are built by exact endpoint identity on a nanometre grid.
// References retain the original segments and their traversal direction.
static Array profileContours(const Array &layers,Array &diagnostics) {
    Array contours;
    QList<QPainterPath> footprints;
    QStringList representations;
    for (const auto &entry : layers) {
        const auto layer=entry.toObject();
        if (text(layer["function"].toObject(),"role")!="outline") continue;
        const auto sourceId=layer["source_ids"].toArray().at(0);
        QList<Object> segments;
        QHash<QPair<qint64,qint64>,QList<int>> endpoints;
        auto key=[](QPointF p) { return qMakePair(qRound64(p.x()*1000000),qRound64(p.y()*1000000)); };
        for (const auto &row : layer["operations"].toArray()) {
            auto operation=row.toObject();
            if (!operation.contains("start") || text(operation,"polarity")!="dark" || operation.contains("repeat")) continue;
            const auto first=key(point(operation["start"])),last=key(point(operation["end"]));
            const int index=segments.size();
            segments.append(operation);
            endpoints[first].append(index);
            if (first!=last) endpoints[last].append(index);
        }
        QSet<int> used;
        int ambiguous=0;
        for (int first=0;first<segments.size();++first) {
            if (used.contains(first)) continue;
            auto origin=key(point(segments[first]["start"])), cursor=origin;
            int edge=first;
            Array members;
            QPainterPath path;
            bool closed=false;
            while (edge>=0 && !used.contains(edge)) {
                used.insert(edge);
                auto segment=segments[edge];
                bool backward=key(point(segment["start"]))!=cursor;
                if (backward) {
                    auto start=segment.take("start");
                    segment["start"]=segment["end"]; segment["end"]=start;
                    if (segment.contains("clockwise")) segment["clockwise"]=!segment["clockwise"].toBool();
                }
                members.append(Object{{"geometry_id",segment["id"]},{"reversed",backward}});
                pathSegment(path,segment,1000);
                cursor=key(point(segment["end"]));
                if (cursor==origin) { closed=true; break; }
                edge=-1;
                for (auto neighbor : endpoints.value(cursor)) {
                    if (used.contains(neighbor)) continue;
                    if (edge>=0) { edge=-1; break; }
                    edge=neighbor;
                }
            }
            if (!closed) { ++ambiguous; continue; }
            path.closeSubpath();
            const auto box=path.boundingRect();
            contours.append(Object{{"id","outline"+QString::number(contours.size()+1)},
                {"layer_id",layer["id"]},{"members",members},{"bounds_mm",Array{box.left(),box.top(),box.right(),box.bottom()}},
                {"source_id",sourceId},{"classification_basis","Closed declared profile centerlines"}});
            footprints.append(path);
            representations.append(text(layer,"representation"));
        }
        if (ambiguous) diagnostics.append(Object{{"source_id",sourceId},{"ordinal",0},
            {"message",QString::number(ambiguous)+" open or ambiguous profile chains retained as vector primitives"}});
    }
    for (qsizetype index=0;index<contours.size();++index) {
        const auto &path=footprints[index];
        const auto start=path.elementAt(0);
        const auto box=path.boundingRect();
        int depth=0;
        for (qsizetype candidate=0;candidate<footprints.size();++candidate) {
            if (index!=candidate && representations[index]==representations[candidate] && footprints[candidate].boundingRect().contains(box) &&
                footprints[candidate].boundingRect()!=box && footprints[candidate].contains({start.x,start.y})) ++depth;
        }
        auto contour=contours.at(index).toObject();
        contour["kind"]=depth%2 ? "internal" : "external";
        contours[index]=contour;
    }
    return contours;
}

static Object packet(const QStringList &arguments,const Object &options,bool inspecting,const Object &base={}) {
    QList<Source> sources;
    qint64 expanded=0;
    const auto excluded=options["exclude"].toArray();
    const auto overrides=options["functions"].toObject();
    for (const auto &[path,providedName] : expandArguments(arguments)) {
        QString name=documentName(providedName);
        if (name.isEmpty()) name=QFileInfo(path).fileName();
        if (name.endsWith(".zip",Qt::CaseInsensitive)) sources.append(readArchive(readFile(path),inspecting));
        else {
            QFile file(path);
            check(file.open(QIODevice::ReadOnly),"Cannot read CAM document: "+name);
            check(file.size()<=sourceLimit,"CAM document exceeds the size limit: "+name);
            sources.append(entry(name,inspecting ? file.read(96*1024) : file.readAll(),file.size()));
        }
    }
    QHash<QString,QString> jobFunctions;
    QSet<QString> names;
    Array diagnostics;
    auto warn=[&](QString message, QString id={}) { diagnostics.append(Object{{"message",message},{"source_id",id},{"ordinal",0}}); };
    for (auto &source : sources) {
        if (excluded.contains(source.name)) continue;
        expanded+=source.size;
        check(expanded<=packetLimit && sources.size()<=2048,"CAM input exceeds its size limit");
        check(!names.contains(source.name),"Duplicate CAM document name: "+source.name);
        names.insert(source.name);
        const auto job=QJsonDocument::fromJson(source.bytes).object();
        for (const auto &record : job["FilesAttributes"].toArray()) {
            const auto row=record.toObject();
            const auto key=QFileInfo(text(row,"Path")).fileName().toCaseFolded();
            if (!key.isEmpty() && !text(row,"FileFunction").isEmpty()) {
                if (jobFunctions.contains(key) && jobFunctions.value(key)!=text(row,"FileFunction"))
                    check(false,"Conflicting Gerber Job functions for "+key);
                jobFunctions.insert(key,text(row,"FileFunction"));
            }
        }
    }
    Array files,layers,stackup,materials,drills,components,nets;
    Array boardDesigns,footprints,pads,designVias,designZones,designAnnotations,ipcData,ipcContacts,schematics,bomRows,physicalClaims;
    QSet<QByteArray> existingBytes;
    int docSerial=0;
    for (const auto &item : base["documents"].toArray()) {
        auto document=item.toObject();
        existingBytes.insert(text(document,"sha256").toLatin1());
        docSerial=std::max(docSerial,text(document,"id").mid(3).toInt());
    }
    QMap<QString,Array> netMembership,padMembership;
    QHash<QString,QString> materialIds;
    QSet<QString> cadNames;
    Bounds allBounds, profileBounds;
    Object board{{"id","board"},{"name",options["title"]},{"thickness_mm",Value()},{"conductive_layer_count",Value()}};
    QString preferredCad;
    int processed=0,copper=0,holes=0,vias=0,partial=0,recognized=0,placements=0,jobs=0,declaredStackup=0;
    int pcbDocuments=0,schematicDocuments=0;
    Bounds designProfile;
    for (auto &source : sources) {
        if (excluded.contains(source.name)) continue;
        ++processed;
        if (!inspecting && !existingBytes.isEmpty()) {
            auto digest=QCryptographicHash::hash(source.bytes,QCryptographicHash::Sha256).toHex();
            if (existingBytes.contains(digest)) continue;
        }
        source.id="doc"+QString::number(++docSerial);
        identify(source,jobFunctions,overrides);
        if (!source.cad.isEmpty()) cadNames.insert(source.cad);
        if (source.format=="Unrecognized") source.warn(0,"Document preserved without interpretation");
        else {
            ++recognized;
            if (isSchematic(source.format)) ++schematicDocuments; else ++pcbDocuments;
        }
        const auto role=text(source.function,"role");
        if (source.format=="Excellon") ++holes;
        if (role=="placement") ++placements;
        if (role=="job") {
            ++jobs;
            declaredStackup+=QJsonDocument::fromJson(source.bytes).object()["MaterialStackup"].toArray().size();
        }
        if (!inspecting) {
            if (source.format=="EAGLE Board XML" || source.format=="KiCad PCB S-expression") {
                if (!boardDesigns.isEmpty() || !base["board_designs"].toArray().isEmpty())
                    throw std::runtime_error("This PCB already has a native design source. Import another board revision as a separate Dataset.");
                auto design=source.format=="EAGLE Board XML" ? eagle::board(source) : kicad::board(source);
                append(layers,design["layers"].toArray());append(components,design["components"].toArray());
                for (const auto &layer : design["layers"].toArray()) includeBounds(allBounds,layer.toObject()["bounds_mm"]);
                append(drills,design["drills"].toArray());append(footprints,design["footprints"].toArray());
                append(pads,design["pads"].toArray());append(designVias,design["design_vias"].toArray());
                append(stackup,design["stackup"].toArray());append(nets,design["nets"].toArray());
                append(materials,design["materials"].toArray());append(designZones,design["design_zones"].toArray());
                append(designAnnotations,design["design_annotations"].toArray());
                auto properties=design["board"].toObject();
                boardDesigns.append(properties);
                board["design_geometry_size_mm"]=properties["profile_size_mm"];
                includeBounds(designProfile,properties["profile_bounds_mm"]);
                board["nominal_layer_count"]=properties["nominal_layer_count"];
                board["nominal_thickness_mm"]=properties["nominal_thickness_mm"];
                if (properties.contains("auxiliary_origin_mm")) board["auxiliary_origin_mm"]=properties["auxiliary_origin_mm"];
                if (properties.contains("surface_finish")) board["surface_finish"]=properties["surface_finish"];
                if (properties.contains("format_version")) board["native_format_version"]=properties["format_version"];
                physicalClaims.append(Object{{"origin","nominal_design"},{"source_id",source.id},
                    {"thickness_mm",properties["nominal_thickness_mm"]},{"layer_count",properties["nominal_layer_count"]},
                    {"size_mm",properties["profile_size_mm"]},{"surface_finish",properties["surface_finish"]}});
            } else if (isSchematic(source.format)) {
                if (source.format=="EAGLE Schematic XML") {
                    if (!schematics.isEmpty()) throw std::runtime_error("Choose one schematic project for this import.");
                    schematics.append(eagle::schematic(source,pcbDocuments>0 || !base.isEmpty() ? text(options,"pcb_id") : QString()));
                } else {
                    auto incoming=kicad::netlist(source,source.format=="KiCad Netlist XML");
                    if (schematics.isEmpty()) schematics.append(incoming);
                    else {
                        auto prior=schematics.at(0).toObject();
                        const auto firstFormat=text(prior["source"].toObject(),"format");
                        const auto newFormat=text(incoming["source"].toObject(),"format");
                        if (!firstFormat.startsWith("kicad") || firstFormat==newFormat ||
                            !prior["alternate_sources"].toArray().isEmpty() ||
                            text(prior["source"].toObject(),"schematic_source")!=text(incoming["source"].toObject(),"schematic_source"))
                            throw std::runtime_error("Select exports of one schematic project in distinct KiCad formats.");
                        kicad::addAlternate(prior,incoming);schematics[0]=prior;
                    }
                }
            } else if (source.format=="IPC-D-356") {
                auto document=ipc(source);
                append(ipcContacts,document.take("contacts").toArray());
                document["source_id"]=source.id; ipcData.append(document);
            } else if (source.format=="Fusion BOM" || source.format=="KiCad BOM") {
                append(bomRows,source.format=="KiCad BOM" ? parseKiCadBom(source) : bom(source));
            } else if (source.format.startsWith("Gerber ") && source.format!="Gerber Job") {
                const auto before=source.issueCount;
                auto layer=Gerber(source).parse();
                if (source.issueCount>before && layer["operations"].toArray().isEmpty())
                    source.warn(0,"No drawable Gerber operations were interpreted");
                layer["function"]=source.function; layer["name"]=QFileInfo(source.name).fileName();
                layer["representation"]="manufacturing";
                if (role=="outline") includeBounds(profileBounds,layer["centerline_bounds_mm"]);
                includeBounds(allBounds,layer["bounds_mm"]);
                if (role=="copper") {
                    ++copper;
                    for (const auto &op : layer["operations"].toArray()) {
                        const auto operation=op.toObject(), attr=operation["attributes"].toObject();
                        const auto net=attr[".N"].toArray().at(0).toString();
                        const auto pin=attr[".P"].toArray();
                        QString component=pin.at(0).toString();
                        if (component.isEmpty()) component=attr[".C"].toArray().at(0).toString();
                        auto ref=Object{{"geometry_id",operation["id"]},{"layer_id",layer["id"]},{"source_id",source.id},
                            {"kind",operation["kind"]},{"component_reference",component},{"terminal",pin.at(1)}};
                        if (!net.isEmpty() && net!="N/C") netMembership[net].append(ref);
                        if (!component.isEmpty() && !pin.isEmpty()) padMembership[component].append(ref);
                    }
                }
                layers.append(layer);
            } else if (source.format=="Excellon") {
                auto layer=parseDrill(source);
                layer["function"]=source.function; layer["name"]=QFileInfo(source.name).fileName();
                layer["representation"]="manufacturing";
                includeBounds(allBounds,layer["bounds_mm"]);
                // A reference identifies each drill operation in its owning layer.
                for (const auto &operation : layer["operations"].toArray()) {
                    auto row=operation.toObject();
                    if (text(row,"usage")=="via") ++vias;
                    row.remove("start"); row.remove("end"); row.remove("center");
                    row["layer_id"]=layer["id"];
                    drills.append(row);
                }
                layers.append(layer);
            } else if (role=="placement") {
                for (const auto &entry : parsePlacement(source)) {
                    auto p=entry.toObject();p["source_kind"]="placement";components.append(p);
                }
            } else if (source.format=="Gerber Job") {
                const auto job=QJsonDocument::fromJson(source.bytes).object();
                if (job.isEmpty()) { source.warn(0,"Invalid Gerber Job JSON"); }
                else {
                    if (jobs>1) source.warn(0,"Additional Gerber Job. Board-level metadata follows source order where fields overlap");
                    if (!source.cad.isEmpty()) preferredCad=source.cad;
                    const auto specs=job.value("GeneralSpecs").toObject();
                    const auto other=job.value("Overall").toObject();
                    const auto data=specs.isEmpty() ? other : specs;
                    auto project=data["ProjectId"].toObject();
                    if (project.isEmpty()) project=data["Name"].toObject();
                    const auto projectName=text(project,"Name").isEmpty() ? text(project,"ProjectId") : text(project,"Name");
                    if (!projectName.isEmpty()) board["project_name"]=projectName;
                    if (!project.isEmpty()) board["source_project_id"]=project;
                    if (data["LayerNumber"].isDouble()) board["conductive_layer_count"]=data["LayerNumber"];
                    if (data["BoardThickness"].isDouble()) board["thickness_mm"]=data["BoardThickness"];
                    if (data["Size"].isObject()) board["declared_size_mm"]=data["Size"];
                    board["job_source_id"]=source.id;
                    board["job_metadata"]=job["Header"];
                    physicalClaims.append(Object{{"origin","cam_declared"},{"source_id",source.id},
                        {"thickness_mm",data["BoardThickness"]},{"layer_count",data["LayerNumber"]},{"declared_size_mm",data["Size"]}});
                    int order=0;
                    std::optional<double> z=0.;
                    const bool existingStackup=std::any_of(stackup.begin(),stackup.end(),[](const auto &item) {
                        return text(item.toObject(),"origin")=="cam_declared";
                    }) && job["MaterialStackup"].isArray();
                    if (existingStackup) source.warn(0,"Multiple stackup declarations; additional stackup kept in the source document");
                    for (const auto &item : existingStackup ? Array{} : job["MaterialStackup"].toArray()) {
                        const auto row=item.toObject();
                        const auto material=text(row,"Material");
                        Value materialId;
                        Object properties;
                        for (const auto &[key,outputKey] : QList<QPair<QString,QString>>{
                                {"DielectricConstant","relative_permittivity"},{"LossTangent","loss_tangent"}}) {
                            bool ok=false;
                            const double value=row[key].isDouble() ? row[key].toDouble() : row[key].toString().toDouble(&ok);
                            if ((ok || row[key].isDouble()) && std::isfinite(value))
                                properties[outputKey]=Object{{"value",value},{"unit","1"},
                                    {"origin","cam_declared"},{"source_id",source.id}};
                        }
                        if (!material.isEmpty() || !properties.isEmpty()) {
                            const auto key=material+QString::fromUtf8(QJsonDocument(properties).toJson(QJsonDocument::Compact));
                            if (!materialIds.contains(key)) {
                                materialIds[key]=source.id+":material:"+QString::number(materials.size()+1);
                                materials.append(Object{{"id",materialIds[key]},{"name",material},{"source_id",source.id},{"properties",properties}});
                            }
                            materialId=materialIds[key];
                        }
                        const auto thickness=row["Thickness"];
                        auto type=text(row,"Type");
                        const bool physical=type=="Copper" || type=="Dielectric" || type=="SolderMask";
                        stackup.append(Object{{"id","stack"+QString::number(++order)},{"order",order},
                            {"name",row["Name"]},{"function",type.toLower()},{"source_id",source.id},
                            {"material_id",materialId},{"thickness_mm",thickness},{"origin","cam_declared"},{"properties",properties},
                            {"depth_from_top_mm",physical && z ? Value(*z) : Value()},{"original",row}});
                        if (physical) {
                            if (z && thickness.isDouble()) *z+=thickness.toDouble();
                            else z.reset();
                        }
                    }
                }
            }
        }
        if (source.issueCount) ++partial;
        append(diagnostics,source.issues);
        if (source.issueCount>source.issues.size()) warn(QString::number(source.issueCount-source.issues.size())+
            " additional diagnostics are represented in the source diagnostic count",source.id);
        if (inspecting || !isSchematic(source.format)) files.append(describe(source,!inspecting));
        if (!inspecting) std::fprintf(stderr,"[IMPORT] rows=%d progress=%d%%\n",processed,processed*100/int(sources.size()));
    }
    if (!inspecting && !base.isEmpty() && !recognized) throw std::runtime_error("The selected documents are already present in this PCB Dataset.");
    check(recognized>0,"No recognizable PCB, CAM or EAGLE schematic documents");
    // CSV placement can omit units. Only normalize an undeclared scale
    // when the exported profile rules out the other unit for this file.
    if (!inspecting) for (auto &source : sources) {
        if (excluded.contains(source.name) || !source.format.endsWith("Placement") || !source.units.isEmpty()) continue;
        QList<qsizetype> rows;
        if (!profileBounds.valid() && !base.isEmpty()) includeBounds(profileBounds,base["board"].toObject()["bounds_mm"]);
        Bounds nativeBounds=designProfile;
        auto nativeBoard=board;
        if (!nativeBounds.valid()) {
            includeBounds(nativeBounds,base["board_designs"].toArray().at(0).toObject()["profile_bounds_mm"]);
            if (!nativeBoard["auxiliary_origin_mm"].isArray()) nativeBoard=base["board"].toObject();
        }
        const bool kiCad=source.format=="KiCad Placement";
        const bool hasAux=nativeBoard["auxiliary_origin_mm"].isArray();
        const auto origin=hasAux ? point(nativeBoard["auxiliary_origin_mm"]) : QPointF();
        bool metric=profileBounds.valid() || (kiCad && nativeBounds.valid()), imperial=metric;
        for (qsizetype i=0;i<components.size();++i) {
            auto record=components.at(i).toObject();
            if (text(record,"source_id")!=source.id) continue;
            const auto p=point(record["source_position"]);
            auto fitsBounds=[](QPointF v,const Bounds &bounds) {
                constexpr double tolerance=.1;
                return bounds.valid() && v.x()>=bounds.left-tolerance && v.y()>=bounds.bottom-tolerance &&
                       v.x()<=bounds.right+tolerance && v.y()<=bounds.top+tolerance;
            };
            auto fits=[&](QPointF v) {
                return fitsBounds(v,profileBounds) || (kiCad && (fitsBounds(v,nativeBounds) ||
                    (hasAux && fitsBounds(v+origin,nativeBounds))));
            };
            metric=metric && fits(p);
            imperial=imperial && fits(p*25.4);
            rows.append(i);
        }
        if (rows.isEmpty()) continue;
        if (metric!=imperial) {
            source.units=metric ? "mm" : "in";
            source.attributes["placement_units_basis"]="unique scale consistent with the exported profile bounds";
            for (auto i : rows) {
                auto record=components.at(i).toObject();
                record["position_mm"]=point(point(record["source_position"])*(metric ? 1 : 25.4));
                components[i]=record;
            }
        } else {
            auto message="Placement units are ambiguous. Source positions were preserved without normalization.";
            source.warn(0,message);
            ++partial;
            diagnostics.append(source.issues.last());
        }
        for (qsizetype index=0;index<files.size();++index) {
            if (text(files.at(index).toObject(),"id")==source.id) {
                files[index]=describe(source,true);
                break;
            }
        }
    }
    for (auto it=netMembership.cbegin();it!=netMembership.cend();++it)
        nets.append(Object{{"id","net"+QString::number(nets.size()+1)},{"name",it.key()},{"members",it.value()},
             {"provenance","declared"},{"method","Gerber object attributes"}});
    QSet<QString> placed;
    for (qsizetype i=0;i<components.size();++i) {
        auto component=components[i].toObject();
        auto reference=text(component,"reference");
        placed.insert(reference);
        const auto pins=padMembership.value(reference);
        if (!QStringList{"brd","kicad_board"}.contains(text(component,"source_kind")) && !pins.isEmpty()) {
            Array padIds;
            for (const auto &entry : pins) padIds.append(entry.toObject()["geometry_id"]);
            component["pad_ids"]=padIds; component["terminals"]=pins;
        }
        components[i]=component;
    }
    for (auto it=padMembership.cbegin();it!=padMembership.cend();++it) {
        if (placed.contains(it.key())) continue;
        Array pads;
        for (const auto &entry : it.value()) pads.append(entry.toObject()["geometry_id"]);
        components.append(Object{{"id","component"+QString::number(components.size()+1)},{"reference",it.key()},
            {"source_id",it.value().first().toObject()["source_id"]},{"position_mm",Value()},{"pad_ids",pads},{"terminals",it.value()}});
    }
    for (qsizetype i=0;i<stackup.size();++i) {
        auto physical=stackup.at(i).toObject();
        if (text(physical,"function")!="copper") continue;
        auto name=text(physical,"name"); name.replace('.','_');
        for (qsizetype j=0;j<layers.size();++j) {
            auto layer=layers.at(j).toObject();
            if (!text(layer,"name").contains('-'+name+'.',Qt::CaseInsensitive)) continue;
            physical["layer_id"]=layer["id"];
            layer["stackup_id"]=physical["id"]; layer["material_id"]=physical["material_id"];
            layer["thickness_mm"]=physical["thickness_mm"]; layer["depth_from_top_mm"]=physical["depth_from_top_mm"];
            layers[j]=layer;
        }
        stackup[i]=physical;
    }
    auto outlines=profileContours(layers,diagnostics);
    if (!designProfile.valid() && !ipcContacts.isEmpty() && !profileBounds.valid() && !allBounds.valid()) {
        Bounds extent;
        for (const auto &contact : ipcContacts) {
            const Value position=contact.toObject()["position_mm"];
            if (position.isArray()) extent.add(point(position));
        }
        board["test_contact_bounds_mm"]=extent.json();
    }
    if (!inspecting && outlines.isEmpty()) {
        for (const auto &entry : layers) {
            auto layer=entry.toObject();
            if (text(layer,"image_polarity")=="negative")
                diagnostics.append(Object{{"source_id",layer["source_ids"].toArray().at(0)},{"ordinal",0},
                    {"message","Negative image polarity is preserved. Rendering requires a closed board outline."}});
        }
    }
    if (!inspecting) {
        const auto bounds=profileBounds.valid() ? profileBounds : designProfile.valid() ? designProfile : allBounds;
        if (bounds.valid()) {
            board["bounds_mm"]=bounds.json();
            board["size_basis"]=profileBounds.valid() ? "outline_centerlines" : designProfile.valid() ? "design_profile_centerlines" : "geometry_extent";
            board["geometry_size_mm"]=Array{bounds.right-bounds.left,bounds.top-bounds.bottom};
            const auto declared=board["declared_size_mm"].toObject();
            if (declared.contains("X") && declared.contains("Y") &&
                (std::abs(number(declared,"X")-(bounds.right-bounds.left))>0.1 ||
                 std::abs(number(declared,"Y")-(bounds.top-bounds.bottom))>0.1))
                warn("Gerber Job dimensions differ from interpreted geometry. Original coordinates were retained.");
        }
        if (copper>0 && board["conductive_layer_count"].isDouble() && board["conductive_layer_count"].toInt()!=copper)
            warn("Gerber Job conductive layer count differs from the imported copper document count.");
    }
    if (preferredCad.isEmpty() && cadNames.size()==1) preferredCad=*cadNames.begin();
    if (cadNames.size()>1 && cadNames!=QSet<QString>{"EAGLE / Fusion Electronics","Fusion 360 / Autodesk Electronics"})
        warn("Source files declare multiple CAD generators");
    board["source_cad"]=preferredCad.isEmpty() ? Value() : Value(preferredCad);
    if (board["name"].toString().isEmpty()) {
        board["name"]=board["project_name"];
        if (board["name"].toString().isEmpty()) board["name"]=QFileInfo(sources.front().name).completeBaseName();
    }
    append(components,bomRows);
    board["physical_claims"]=physicalClaims;
    Object pcb{{"schema","gxtxt.pcb.v1"},{"version",1},{"board",board},{"documents",files},{"layers",layers},
        {"outlines",outlines},{"stackup",stackup},{"materials",materials},{"drills",drills},
        {"component_claims",components},{"net_declarations",nets},{"footprints",footprints},{"pads",pads},
        {"design_vias",designVias},{"design_zones",designZones},{"board_designs",boardDesigns},{"design_annotations",designAnnotations},
        {"ipc_contacts",ipcContacts},{"ipc_sources",ipcData},{"schematics",schematics},
        {"dataset_references",Array{}},{"coordinate_system",Object{{"length_unit","mm"},{"angle_unit","degree"},
            {"x","right in top view"},{"y","up in top view"},{"origin","exported origins retained"},
            {"transformation","unit conversion only"},{"z","stackup depth positive from top when available"}}},
        {"diagnostics",diagnostics},{"summary",Object{{"state",partial || !diagnostics.isEmpty() ? "partial" : "interpreted"},
            {"source_files",files.size()},{"drill_files",holes},{"placement_files",placements},{"job_files",jobs},{"stackup_layers",declaredStackup},
            {"diagnostics",diagnostics.size()},{"conductive_documents",copper},{"vias",vias},
            {"pcb_documents",pcbDocuments},{"schematic_documents",schematicDocuments}}}};
    if (inspecting) return pcb;
    // Merge structured records directly. Existing originals and geometry
    // are copied from the canonical Dataset without parsing them again.
    if (!base.isEmpty()) {
        auto oldBoard=base["board"].toObject();
        const auto newBoard=pcb["board"].toObject();
        for (auto it=newBoard.begin();it!=newBoard.end();++it) {
            if (missing(it.value()) || it.key()=="name" || it.key()=="physical_claims") continue;
            if ((it.key()=="bounds_mm" || it.key()=="size_basis" || it.key()=="geometry_size_mm") &&
                oldBoard.contains("bounds_mm") && text(oldBoard,"size_basis")=="outline_centerlines" &&
                text(newBoard,"size_basis")!="outline_centerlines") continue;
            if (it.key()=="source_cad" && !missing(oldBoard[it.key()])) continue;
            oldBoard[it.key()]=it.value();
        }
        auto claims=oldBoard["physical_claims"].toArray();
        if (claims.isEmpty() && oldBoard["thickness_mm"].isDouble() && oldBoard.contains("job_source_id"))
            claims.append(Object{{"origin","cam_declared"},{"thickness_mm",oldBoard["thickness_mm"]},
                {"source_id",oldBoard["job_source_id"]},{"declared_size_mm",oldBoard["declared_size_mm"]}});
        extend(claims,physicalClaims);oldBoard["physical_claims"]=claims;
        pcb["board"]=oldBoard;
        const auto oldSummary=base["summary"].toObject();
        auto summary=pcb["summary"].toObject();
        for (const auto &key : {"drill_files","placement_files","job_files","stackup_layers","conductive_documents","vias"})
            summary[key]=summary[key].toInt()+oldSummary[key].toInt();
        summary["pcb_documents"]=summary["pcb_documents"].toInt()+base["documents"].toArray().size();
        pcb["summary"]=summary;
        for (const auto &key : {"documents","layers","outlines","stackup","materials","drills","footprints","pads","design_vias","design_zones",
             "board_designs","design_annotations","ipc_contacts","ipc_sources","component_claims","net_declarations",
             "dataset_references","diagnostics"}) {
            auto rows=base[key].toArray();
            if (key==QString("component_claims") && !base.contains(key)) {
                QHash<QString,QString> formats;
                for (const auto &entry : base["documents"].toArray()) {
                    auto document=entry.toObject();formats[text(document,"id")]=text(document,"format");
                }
                for (const auto &entry : base["components"].toArray()) {
                    auto component=entry.toObject();
                    if (formats.value(text(component,"source_id")).endsWith("Placement")) component["source_kind"]="placement";
                    rows.append(component);
                }
            }
            if (key==QString("net_declarations") && !base.contains(key)) rows=base["nets"].toArray();
            extend(rows,pcb[key]);pcb[key]=rows;
        }
    }
    if (!schematics.isEmpty() && !text(options,"netlist_id").isEmpty() && (pcbDocuments>0 || !base.isEmpty())) {
        auto related=pcb["dataset_references"].toArray();
        related.append(Object{{"dataset_id",options["netlist_id"]},{"role","related_schematic"}});
        pcb["dataset_references"]=related;
        auto schematic=schematics.at(0).toObject();
        schematic["dataset_references"]=Array{Object{{"dataset_id",options["pcb_id"]},{"role","related_pcb"}}};
        schematics[0]=schematic;pcb["schematics"]=schematics;
    }
    reconcile(pcb);
    return pcb;
}

static void writeJson(const Object &object, const QString &path={}) {
    const auto bytes=QJsonDocument(object).toJson(QJsonDocument::Compact);
    if (path.isEmpty()) {
        check(std::fwrite(bytes.constData(),1,bytes.size(),stdout)==size_t(bytes.size()),"Cannot write CAM response");
        std::fputc('\n',stdout);
    } else {
        QSaveFile file(path);
        check(bytes.size()<=packetLimit && file.open(QIODevice::WriteOnly) &&
              file.write(bytes)==bytes.size() && file.commit(),"Cannot publish PCB dataset");
    }
}

static Object checkedDataset(const QString &path,const QString &digest={}) {
    const auto bytes=readFile(path);
    if (!digest.isEmpty())
        check(QCryptographicHash::hash(bytes,QCryptographicHash::Sha256).toHex()==digest.toLatin1(),
              "PCB dataset changed before preview");
    const auto dataset=QJsonDocument::fromJson(bytes).object();
    check(text(dataset,"schema")=="gxtxt.pcb.v1" && dataset["version"].toInt()==1,"Unsupported PCB dataset representation");
    return dataset;
}

static Object catalog(Object dataset) {
    Array documents,layers,drills;
    QHash<QString,int> toolCounts;
    const auto originalLayers=dataset["layers"].toArray();
    for (const auto &entry : originalLayers) {
        auto layer=entry.toObject();
        auto operations=layer.take("operations").toArray();
        layer.remove("apertures"); layer.remove("macro_definitions");
        layer["operation_count"]=operations.size();
        layers.append(layer);
        const auto role=text(layer["function"].toObject(),"role");
        if (role!="drill" && role!="milling" && !layer.contains("tools")) continue;
        for (const auto &operation : operations) ++toolCounts[text(operation.toObject(),"tool_id")];
        for (const auto &operation : operations) {
            auto drill=operation.toObject();
            if (role=="milling") {
                if (!drill["machining_path"].toBool()) continue;
                drill["kind"]="milling_path";
            } else drill["tool_count"]=toolCounts.value(text(drill,"tool_id"));
            drill["representation"]=layer.value("representation").toString("manufacturing");
            drill["layer_id"]=layer["id"];
            if (drill["start"].isArray() && layer["view_offset_mm"].isArray())
                drill["aligned_start_mm"]=point(point(drill["start"])+point(layer["view_offset_mm"]));
            drills.append(drill);
        }
    }
    for (const auto &entry : dataset["documents"].toArray()) {
        auto document=entry.toObject(); document.remove("original_base64"); documents.append(document);
    }
    for (const auto &entry : dataset["ipc_contacts"].toArray()) {
        auto contact=entry.toObject();
        if (!contact["drill_diameter_mm"].isDouble()) continue;
        drills.append(Object{{"id",contact["id"]},{"tool_id",Value()},{"kind",contact["kind"]},{"start",contact["position_mm"]},
            {"end",contact["position_mm"]},{"aligned_start_mm",contact["aligned_position_mm"]},{"diameter_mm",contact["drill_diameter_mm"]},{"source_id",contact["source_id"]},
            {"plating",contact["plating"]},{"layer_span",contact["layer_span"]},{"access_code",contact["access_code"]},
            {"source_layer_codes",contact["source_layer_codes"]},{"representation","test_contacts"},
            {"layer_id",text(contact,"source_id")+":contact_layer"}});
    }
    dataset["documents"]=documents; dataset["layers"]=layers; dataset["drills"]=drills;
    dataset.remove("component_claims");dataset.remove("net_declarations");
    Array footprints;
    for (const auto &row : dataset["footprints"].toArray()) {
        auto footprint=row.toObject();footprint.remove("original");footprints.append(footprint);
    }
    dataset["footprints"]=footprints;
    dataset.remove("pads");dataset.remove("design_annotations");dataset.remove("ipc_contacts");
    return dataset;
}

static void renderSession(const Object &dataset,const QString &directory) {
    QHash<QString,QPainterPath> cache;
    std::string input;
    while (std::getline(std::cin,input)) {
        check(input.size()<=2*1024*1024,"Oversized PCB preview request");
        auto request=QJsonDocument::fromJson(QByteArray(input.data(),input.size())).object();
        const auto frame=request["frame"].toInteger();
        check(frame>0 && request["view"].isObject(),"Invalid PCB preview request");
        try {
            render(dataset,request["view"].toObject(),QDir(directory).filePath("frame-"+QString::number(frame)+".png"),cache);
            writeJson({{"frame",frame},{"ok",true}});
        } catch (const std::exception &error) {
            writeJson({{"frame",frame},{"ok",false},{"error",QString::fromUtf8(error.what())}});
        }
        std::fflush(stdout);
    }
}

int main(int argc,char **argv) {
    QCoreApplication app(argc,argv);
    auto args=app.arguments().mid(1);
    try {
        check(!args.isEmpty(),"Missing PCB CAM operation");
        const auto operation=args.takeFirst();
        if (operation=="render") {
            check(args.size()==4,"Render expects dataset, digest, options and output");
            const auto dataset=checkedDataset(args[0],args[1]);
            const auto options=QJsonDocument::fromJson(args[2].toUtf8()).object();
            QHash<QString,QPainterPath> cache;
            render(dataset,options,args[3],cache);
            std::puts("ok 1");
        } else if (operation=="render-session") {
            check(args.size()==3,"Render session expects dataset, digest and work directory");
            renderSession(checkedDataset(args[0],args[1]),args[2]);
        } else if (operation=="catalog") {
            check(args.size()==3,"Catalog expects dataset, digest and output");
            writeJson(catalog(checkedDataset(args[0],args[1])),args[2]);
            std::puts("ok 1");
        } else if (operation=="describe") {
            check(args.size()==2,"Describe expects dataset and digest");
            auto dataset=checkedDataset(args[0],args[1]);
            writeJson({{"board",dataset["board"]},{"summary",dataset["summary"]},
                       {"coordinate_system",dataset["coordinate_system"]}});
        } else if (operation=="page") {
            check(args.size()==6,"Page expects dataset, digest, collection, offset, count and layer");
            auto dataset=checkedDataset(args[0],args[1]);
            const auto group=args[2];
            bool a,b;
            auto offset=args[3].toLongLong(&a), count=args[4].toLongLong(&b);
            check(a && b && offset>=0 && count>0 && count<=100,"Invalid PCB page range");
            Array collection;
            if (group=="operations") {
                bool found=false;
                for (const auto &entry : dataset["layers"].toArray()) {
                    auto layer=entry.toObject();
                    if (text(layer,"id")==args[5]) { collection=layer["operations"].toArray(); found=true; break; }
                }
                check(found,"PCB layer ID is required for operations");
            } else {
                check(dataset[group].isArray(),"Unknown PCB collection");
                collection=dataset[group].toArray();
            }
            Array rows;
            for (qsizetype i=std::min<qsizetype>(offset,collection.size());i<collection.size() && rows.size()<count;++i) {
                auto row=collection.at(i).toObject();
                if (group=="documents") row.remove("original_base64");
                if (group=="layers") {
                    row["operation_count"]=row.take("operations").toArray().size();
                }
                rows.append(row);
            }
            Object reply{{"rows",rows},{"total",collection.size()},{"offset",offset}};
            check(QJsonDocument(reply).toJson(QJsonDocument::Compact).size()<=4*1024*1024,"PCB page is too large; request fewer rows");
            writeJson(reply);
        } else if (operation=="source") {
            check(args.size()==4,"Source expects dataset, digest, document ID and output");
            const auto dataset=checkedDataset(args[0],args[1]);
            for (const auto &entry : dataset["documents"].toArray()) {
                const auto document=entry.toObject();
                if (text(document,"id")!=args[2]) continue;
                auto decoded=QByteArray::fromBase64Encoding(text(document,"original_base64").toLatin1(),QByteArray::AbortOnBase64DecodingErrors);
                check(bool(decoded) && decoded.decoded.size()==document["size"].toInteger() &&
                      QCryptographicHash::hash(decoded.decoded,QCryptographicHash::Sha256).toHex()==text(document,"sha256").toLatin1(),
                      "PCB source document differs from its stored identity");
                if (args[3]=="-") {
                    check(std::fwrite(decoded.decoded.constData(),1,decoded.decoded.size(),stdout)==size_t(decoded.decoded.size()),
                          "Cannot read PCB source document");
                } else {
                    QSaveFile file(args[3]);
                    check(file.open(QIODevice::WriteOnly) && file.write(decoded.decoded)==decoded.decoded.size() && file.commit(),
                          "Cannot read PCB source document");
                    std::puts("ok 1");
                }
                return 0;
            }
            check(false,"PCB source document is unavailable");
        } else {
            bool inspect=operation=="inspect";
            check((inspect || operation=="import") && args.size()>=4,"Import expects output, options and CAM paths");
            const auto destination=args.takeFirst();
            QJsonParseError error;
            const auto options=QJsonDocument::fromJson(args.takeFirst().toUtf8(),&error);
            check(error.error==QJsonParseError::NoError && options.isObject(),"Invalid CAM import options");
            const auto settings=options.object();
            Object base;
            if (!inspect && !text(settings,"base_path").isEmpty())
                base=checkedDataset(text(settings,"base_path"),text(settings,"base_sha256"));
            auto pcb=packet(args,settings,inspect,base);
            if (inspect) writeJson({{"board",pcb["board"]},{"documents",pcb["documents"]},{"summary",pcb["summary"]},{"diagnostics",pcb["diagnostics"]}});
            else {
                const auto netlists=pcb.take("schematics").toArray();
                const bool hasPcb=pcb["summary"].toObject()["pcb_documents"].toInt()>0;
                if (hasPcb) writeJson(pcb,destination);
                Object receipt{{"board",pcb["board"]},{"summary",pcb["summary"]},{"has_pcb",hasPcb},{"has_schematic",!netlists.isEmpty()}};
                if (!netlists.isEmpty()) {
                    const auto netlist=netlists.first().toObject();
                    check(QJsonDocument(netlist).toJson(QJsonDocument::Compact).size()<=16*1024*1024,
                          "Schematic connectivity exceeds the canonical Netlist JSON limit");
                    writeJson(netlist,destination+".netlist");
                    receipt["schematic_name"]=netlist["title"];
                    receipt["schematic_source"]=netlist["source"].toObject()["filename"];
                    receipt["schematic_format"]=netlist["source"].toObject()["format"];
                    receipt["schematic_dialect"]=netlist["source"].toObject()["dialect"];
                    receipt["schematic_summary"]=netlist["summary"];
                }
                writeJson(receipt,destination+".receipt");
            }
        }
        return 0;
    } catch (const std::exception &error) {
        std::fprintf(stderr,"PCB CAM: %s\n",error.what());
        return 1;
    }
}
