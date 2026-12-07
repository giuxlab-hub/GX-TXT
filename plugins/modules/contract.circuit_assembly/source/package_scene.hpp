// SPDX-License-Identifier: GPL-3.0-only
#pragma once

struct PackageInstance {
    GXPackage::Mesh surface;
    Object recipe;
    Matrix transform;
};

String footprintVariant(const String &footprint, const Object &catalog) {
    const auto name=footprint.section(QChar(':'),-1);
    auto key=QString::fromStdString(assembly::folded(name.toStdString()));
    // Match declared variants before considering the standard footprint names.
    QStringList builtins, installed;
    for (auto i=catalog.begin();i!=catalog.end();++i) {
        const auto definition=i.value().toObject();
        auto aliases=definition.value(u"aliases"_s).toArray();
        aliases.append(i.key());
        for (auto alias:aliases) {
            if (!eq(key,alias.toString())) continue;
            auto &matching=definition.contains(u"package_library"_s)?installed:builtins;
            if (!matching.contains(i.key())) matching.append(i.key());
        }
    }
    const auto &matches=builtins.isEmpty()?installed:builtins;
    if (!matches.isEmpty()) return matches.size()==1?matches.first():String{};
    static const QRegularExpression chip(u"^([cr])_?(0201|0402|0603|0805|1206|1210|2512)(?:_\\d+metric)?$"_s,QRegularExpression::CaseInsensitiveOption);
    const auto size=chip.match(name);
    if (size.hasMatch()) {
        auto ceramic=u"Ceramic "_s+size.captured(2)+(size.captured(2)==u"0805"?u" 1.25 mm"_s:u" 1.60 mm"_s);
        if (size.captured(1).toLower()==u"c" && catalog.contains(ceramic)) return ceramic;
        return u"Chip "_s+size.captured(2);
    }
    const QList<QPair<String,String>> patterns{
        {u"soic-8_3.9x4.9mm_p1.27mm"_s,u"SOIC-8 narrow"_s},
        {u"dip-8_w7.62mm"_s,u"DIP-8 7.62 mm"_s},
        {u"dip-14_w7.62mm"_s,u"DIP-14 7.62 mm"_s},
        {u"dip-16_w7.62mm"_s,u"DIP-16 7.62 mm"_s},
        {u"sot23_3p_smd"_s,u"SOT-23-3"_s}, {u"sot-23"_s,u"SOT-23-3"_s},
        {u"to-92_inline"_s,u"TO-92 inline"_s},
        {u"to-126-3_vertical"_s,u"TO-126-3 straight"_s},
        {u"to-220-3_vertical"_s,u"TO-220-3 straight"_s},
        {u"d_sod-123"_s,u"SOD-123"_s}, {u"d_sma"_s,u"SMA DO-214AC"_s},
        {u"d_do-201ad_p12.70mm_horizontal"_s,u"DO-201AD 12.70 mm mounted"_s},
        {u"terminalblock_phoenix_mkds-1,5-2-5.08_1x02_p5.08mm_horizontal"_s,u"MKDS 1.5 2-pin 5.08 mm"_s},
        {u"led_tht_d3.0mm_p2.54mm"_s,u"LED T-1 3 mm"_s},
        {u"cp_radial_d6.3mm_p2.50mm"_s,u"Radial capacitor 6.3 × 11 mm"_s}};
    for (const auto &[candidate,variant]:patterns) if (key==candidate) return variant;
    return {};
}

Object footprintRecipe(const String &footprint, const Object &catalog) {
    auto variant=footprintVariant(footprint,catalog);
    auto recipe=catalog.value(variant).toObject();
    const auto name=footprint.section(QChar(':'),-1);
    static const QRegularExpression header(u"^PinHeader_1x(\\d{1,2})_P2\\.54mm_Vertical$"_s);
    const auto pins=header.match(name);
    if (recipe.isEmpty() && pins.hasMatch()) {
        const int count=pins.captured(1).toInt();
        if (count<2) return {};
        variant=u"Pin header 1×%1 2.54 mm"_s.arg(count);
        recipe=catalog.value(u"Pin header 1×4 2.54 mm"_s).toObject();
        auto dimensions=recipe.value(u"parameters_mm"_s).toObject();
        dimensions.insert(u"body_length"_s,2.54*count);
        recipe.insert(u"pin_count"_s,count);
        recipe.insert(u"parameters_mm"_s,dimensions);
    }
    static const QRegularExpression radial(u"^CP_Radial_D(\\d+(?:\\.\\d+)?)mm_P(\\d+(?:\\.\\d+)?)mm(?:_SnapIn)?$"_s);
    const auto radialDimensions=radial.match(name);
    if (recipe.isEmpty() && radialDimensions.hasMatch()) {
        const double diameter=radialDimensions.captured(1).toDouble(), pitch=radialDimensions.captured(2).toDouble();
        for (auto i=catalog.begin();i!=catalog.end();++i) {
            const auto candidate=i.value().toObject();
            const auto dimensions=candidate.value(u"parameters_mm"_s).toObject();
            if (s(candidate,u"family"_s)!=u"Radial capacitor" || candidate.value(u"pin_count"_s).toInt()!=2 ||
                std::abs(dimensions.value(u"body_width"_s).toDouble()-diameter)>.005 ||
                std::abs(dimensions.value(u"pitch"_s).toDouble()-pitch)>.005) continue;
            if (!recipe.isEmpty()) return {};
            variant=i.key();
            recipe=candidate;
        }
    }
    // The footprint explicitly supplies the envelope dimensions of the
    // horizontal cylindrical body and the distance between its lead bends.
    static const QRegularExpression axial(u"^[RL]_Axial(?:_DIN\\d+)?_L(\\d+(?:\\.\\d+)?)mm_D(\\d+(?:\\.\\d+)?)mm_P(\\d+(?:\\.\\d+)?)mm_Horizontal(?:_.*)?$"_s);
    const auto envelope=axial.match(name);
    if (recipe.isEmpty() && envelope.hasMatch()) {
        variant=name;
        const double diameter=envelope.captured(2).toDouble();
        recipe=Object{{u"family"_s,name.startsWith(u"L")?u"Axial inductor"_s:u"Axial resistor"_s},
            {u"layout"_s,u"axial"_s},{u"pin_count"_s,2},{u"source"_s,u"Footprint envelope and lead bend span"_s},
            {u"parameters_mm"_s,Object{{u"body_length"_s,envelope.captured(1).toDouble()},{u"body_width"_s,diameter},
                {u"body_height"_s,diameter},{u"lead_span"_s,envelope.captured(3).toDouble()},{u"lead_length"_s,3},
                {u"lead_width"_s,0.6},{u"lead_thickness"_s,0.6}}}};
    }
    if (recipe.isEmpty()) return {};
    recipe.insert(u"version"_s,1);
    recipe.insert(u"variant"_s,variant);
    return recipe;
}

std::optional<Matrix> registerPackage(const Object &model, const Object &part,
        const QHash<String,Object> &pads, double z, bool bottom) {
    QHash<String,QPointF> centres;
    QSet<String> duplicates;
    for (auto raw:part.value(u"pad_ids"_s).toArray()) {
        const auto pad=pads.value(raw.toString());
        auto number=s(pad,u"terminal"_s);
        static const QRegularExpression marked(u"^([0-9]+)[+-]$"_s);
        const auto polarity=marked.match(number);
        if (polarity.hasMatch()) number=polarity.captured(1);
        const auto coordinates=pad.value(u"position_mm"_s).toArray();
        if (number.isEmpty() || !numbers(coordinates,2)) continue;
        const auto p=point(coordinates);
        if (centres.contains(number) && QLineF(centres.value(number),p).length()>.01) duplicates.insert(number);
        centres.insert(number,p);
    }
    QList<QPair<QPointF,QPointF>> pairs;
    QPointF modelCentre, pcbCentre;
    const double sign=bottom?-1.:1.;
    for (auto entry:model.value(u"terminals"_s).toArray()) {
        const auto row=entry.toObject();
        const auto pin=s(row,u"number"_s);
        if (duplicates.contains(pin) || !centres.contains(pin)) continue;
        auto src=point(row.value(u"position_mm"_s));
        src.setY(src.y()*sign);
        const auto dst=centres.value(pin);
        pairs.append({src,dst});
        modelCentre+=src;
        pcbCentre+=dst;
    }
    if (pairs.size()<2) return {};
    modelCentre/=pairs.size();
    pcbCentre/=pairs.size();
    double dot=0,cross=0;
    for (const auto &[source,destination]:pairs) {
        auto a=source-modelCentre,b=destination-pcbCentre;
        dot+=QPointF::dotProduct(a,b);
        cross+=a.x()*b.y()-a.y()*b.x();
    }
    const auto length=std::hypot(dot,cross);
    if (length<1e-8) return {};
    const double c=dot/length,sn=cross/length;
    auto rotate=[=](QPointF p){return QPointF(c*p.x()-sn*p.y(),sn*p.x()+c*p.y());};
    const auto origin=pcbCentre-rotate(modelCentre);
    // Pad and nominal lead centres can differ within a land pattern. Large
    // residuals indicate the wrong variant or pin order. Keep the pads then.
    const auto type=s(model,u"layout"_s);
    const double tolerance=QStringList{u"dip"_s,u"single_th"_s,u"header"_s,u"radial"_s,u"axial"_s,u"explicit_th"_s}.contains(type) ? .45 : .65;
    for (const auto &[source,destination]:pairs)
        if (QLineF(origin+rotate(source),destination).length()>tolerance) return {};
    return Matrix{c,sn,0,0,-sn*sign,c*sign,0,0,0,0,sign,0,origin.x(),origin.y(),z,1};
}

std::optional<PackageInstance> mountPackage(const Object &part,const Object &preferred,
        const Object &catalog,const QHash<String,Object> &pads,double z,bool bottom) {
    const QList<Object> recipes{preferred,footprintRecipe(s(part,u"footprint"_s),catalog)};
    for (const auto &recipe:recipes) {
        if (recipe.isEmpty()) continue;
        GXPackage::Mesh surface;
        Object built;
        try {built=GXPackage::generate(recipe,{},&surface);}
        catch (const std::exception &) {continue;}
        if (auto t=registerPackage(built,part,pads,z,bottom)) return PackageInstance{std::move(surface),recipe,*t};
    }
    return {};
}

Object stepAttachmentAsset(const Object &found,const String &directory) {
    if (found.isEmpty()) return {};
    const auto decoded=QByteArray::fromBase64Encoding(s(found,u"data_base64"_s).toLatin1(),QByteArray::AbortOnBase64DecodingErrors);
    const auto sha=s(found,u"sha256"_s);
    if (!decoded || !decoded.decoded.startsWith("ISO-10303-21") || !hash(sha) || digest(decoded.decoded)!=sha) return {};
    const auto filename=u"package-"_s+sha+u".step"_s;
    const auto path=QDir(directory).filePath(filename);
    if (!QFileInfo::exists(path) || digest(read(path))!=sha) write(path,decoded.decoded);
    return {{u"artifact"_s,filename},{u"sha256"_s,sha},{u"format"_s,u"step"_s},
        {u"color"_s,u"0.71;0.69;0.58"_s},{u"opacity"_s,1.0}};
}

Object stepAttachment(const Object &part,const Object &definition,const String &directory) {
    if (s(part,u"source_kind"_s)!=u"kicad_board") return {};
    const auto sources=part.value(u"model_references"_s).toArray();
    if (sources.isEmpty()) return {};
    const auto footprint=s(part,u"footprint"_s).section(QChar(':'),-1);
    const auto attached=definition.value(u"resources"_s).toArray();
    bool sameFootprint=false;
    for (auto v:attached) {
        const auto row=v.toObject();
        if (s(row,u"role"_s)==u"footprint_file" &&
            QFileInfo(s(row,u"original_filename"_s)).completeBaseName()==footprint) sameFootprint=true;
    }
    Object found;
    for (auto v:attached) {
        const auto row=v.toObject();
        if (s(row,u"role"_s)!=u"step_model" || s(row,u"data_base64"_s).isEmpty()) continue;
        const auto filename=s(row,u"original_filename"_s);
        bool matches=sameFootprint;
        for (auto path:sources) if (eq(QFileInfo(path.toString()).fileName(),filename)) matches=true;
        if (!matches) continue;
        if (!found.isEmpty()) return {};
        found=row;
    }
    return stepAttachmentAsset(found,directory);
}
