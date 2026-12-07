// SPDX-License-Identifier: GPL-3.0-only
#include <QBuffer>
#include <QFile>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QStringDecoder>
#include <QUrl>

#include <cmath>
#include <cstdio>
#include <stdexcept>

namespace {
using Object = QJsonObject;
using Array = QJsonArray;
using Value = QJsonValue;

QString text(const Object &object, const QString &key) {
    return object.value(key).toString().trimmed();
}

Array list(const Value &value) {
    if (value.isArray()) return value.toArray();
    return value.isNull() || value.isUndefined() ? Array{} : Array{value};
}

QList<Object> products(const QString &html, Object &page) {
    QList<Object> result;
    // Inspect only public, embedded JSON. Execute no scripts and follow no private endpoints.
    const QRegularExpression scripts(R"(<script\b([^>]*)>([\s\S]*?)</script\s*>)",
        QRegularExpression::CaseInsensitiveOption);
    const QRegularExpression linkedData(R"(\btype\s*=\s*['"]application/ld\+json['"])",
        QRegularExpression::CaseInsensitiveOption);
    const QRegularExpression nextData(R"(\bid\s*=\s*['"]__NEXT_DATA__['"])");
    auto matches = scripts.globalMatch(html);
    while (matches.hasNext()) {
        const auto match = matches.next();
        const auto attributes = match.captured(1);
        const bool next = nextData.match(attributes).hasMatch();
        if (!next && !linkedData.match(attributes).hasMatch()) continue;
        const auto document = QJsonDocument::fromJson(match.captured(2).toUtf8());
        if (next) {
            page = document.object().value("props").toObject().value("pageProps").toObject().value("webData").toObject();
        } else {
            auto values = document.isArray() ? document.array() : list(document.object());
            for (const auto &entry : document.object().value("@graph").toArray()) values.append(entry);
            for (const auto &entry : values) {
                const auto object = entry.toObject();
                if (list(object.value("@type")).contains("Product")) result.append(object);
            }
        }
    }
    return result;
}

Object readPage(const QByteArray &raw, const QString &sku) {
    QStringDecoder decoder(QStringDecoder::Utf8);
    const auto html = decoder(raw);
    if (decoder.hasError()) throw std::runtime_error("LCSC product page is not valid UTF-8");
    Object page;
    const auto candidates = products(html, page);
    const auto reported = text(page, "productCode");
    if (!reported.isEmpty() && reported != sku)
        throw std::runtime_error("The public LCSC page identifies a different part number");
    Object product;
    for (const auto &item : candidates) {
        if (text(item, "sku") != sku) continue;
        if (!product.isEmpty() && (text(product, "mpn") != text(item, "mpn") ||
            product.value("brand") != item.value("brand")))
            throw std::runtime_error("The public LCSC page contains conflicting product identities");
        product = item;
    }
    if (product.isEmpty())
        throw std::runtime_error("LCSC did not expose a matching product record. The page may be unavailable, restricted or changed.");
    const auto brand = product.value("brand");
    const auto manufacturer = brand.isString() ? brand.toString() : text(brand.toObject(), "name");
    const auto mpn = text(product, "mpn");
    if (manufacturer.isEmpty() || mpn.isEmpty())
        throw std::runtime_error("The public product record lacks manufacturer or part number");
    if (reported == sku && ((!text(page,"productModel").isEmpty() && text(page,"productModel") != mpn) ||
        (!text(page,"brandNameEn").isEmpty() && text(page,"brandNameEn") != manufacturer)))
        throw std::runtime_error("The structured and visible LCSC product identities disagree");

    Array properties, assets;
    QSet<QString> propertyKeys, urls;
    QString package = reported.isEmpty() ? QString() : text(page,"encapStandard");
    auto property = [&](const QString &name, const Value &value, const Object &evidence) {
        if (name.isEmpty() || value.isNull() || value.isUndefined() || properties.size() >= 256) return;
        const auto key = name.toCaseFolded() + QChar(0x1f) +
            QString::fromUtf8(QJsonDocument(Array{value}).toJson(QJsonDocument::Compact));
        if (propertyKeys.contains(key)) return;
        propertyKeys.insert(key);
        if (name.compare("Package", Qt::CaseInsensitive)==0 && package.isEmpty()) package=value.toString();
        properties.append(Object{{"name",name},{"value",value},{"evidence",evidence}});
    };
    if (reported == sku) for (const auto &entry : page.value("paramVOList").toArray()) {
        const auto row = entry.toObject();
        auto value = row.value("paramValueEn");
        if (value.isNull() || value.isUndefined()) value = row.value("paramValue");
        property(text(row,"paramNameEn"),value,row);
    }
    for (const auto &entry : product.value("additionalProperty").toArray()) {
        const auto row = entry.toObject();
        property(text(row,"name"),row.value("value"),row);
    }

    auto asset = [&](QString rawUrl, const QString &role, const QString &name) {
        if (rawUrl.startsWith("//")) rawUrl.prepend("https:");
        const QUrl url(rawUrl);
        if (url.scheme()!="https" || url.host().isEmpty() || !url.userInfo().isEmpty() ||
            url.port(443)!=443 || urls.contains(rawUrl) || assets.size()>=24) return;
        urls.insert(rawUrl);
        assets.append(Object{{"url",rawUrl},{"role",role},{"title",name}});
    };
    for (const auto &image : list(product.value("image"))) {
        const auto url = image.isString() ? image.toString() : text(image.toObject(),"contentUrl");
        asset(url,"photo","Product photograph");
    }
    for (const auto &document : list(product.value("subjectOf"))) {
        const auto row = document.toObject();
        auto url = text(row,"url");
        if (url.isEmpty()) url = text(row,"contentUrl");
        const auto name = text(row,"name");
        const auto path = QUrl(url).path().toLower();
        if (path.endsWith(".pdf")) asset(url,name.contains("datasheet",Qt::CaseInsensitive)?"datasheet":"document",name);
        if (path.endsWith(".step") || path.endsWith(".stp")) asset(url,"step_model",name);
    }
    if (reported == sku) {
        asset(text(page,"pdfUrl"),"datasheet","Datasheet");
        for (const auto &image : page.value("productImages").toArray()) asset(image.toString(),"photo","Product photograph");
        const auto graphics = page.value("edaSvgInfo").toObject();
        asset(text(graphics,"schSvg"),"symbol_illustration","Schematic symbol illustration");
        asset(text(graphics,"pcbSvg"),"footprint_illustration","Footprint illustration");
    }

    auto category = text(product,"category");
    auto subcategory = category.section('/',-1);
    if (reported == sku && !text(page,"catalogName").isEmpty()) subcategory = text(page,"catalogName");
    return {{"sku",sku},{"manufacturer",manufacturer},{"mpn",mpn},{"name",text(product,"name")},
        {"description",text(product,"description")},{"category",category},{"subcategory",subcategory},
        {"package",package},{"properties",properties},{"assets",assets}};
}

Object inspectAsset(const QByteArray &bytes) {
    const auto view = bytes.trimmed();
    if (bytes.startsWith("%PDF-") && bytes.right(8192).contains("%%EOF"))
        return {{"media_type","application/pdf"},{"extension",".pdf"}};
    if (view.startsWith("ISO-10303-21;") && view.endsWith("END-ISO-10303-21;") &&
        QRegularExpression(R"(\bFILE_SCHEMA\s*\()").match(QString::fromLatin1(view.left(65536))).hasMatch() && view.contains("DATA;"))
        return {{"media_type","model/step"},{"extension",".step"}};
    QBuffer buffer;
    buffer.setData(bytes);
    buffer.open(QIODevice::ReadOnly);
    QImageReader reader(&buffer);
    reader.setDecideFormatFromContent(true);
    const auto format = reader.format().toLower();
    const auto dimensions = reader.size();
    if ((format=="png" || format=="jpeg" || format=="gif" || format=="webp") &&
        dimensions.isValid() && qint64(dimensions.width())*dimensions.height()<=24000000 &&
        !reader.read().isNull()) {
        return {{"media_type","image/"+QString::fromLatin1(format)},
            {"extension",format=="jpeg" ? ".jpg" : "."+QString::fromLatin1(format)},
            {"width",dimensions.width()},{"height",dimensions.height()}};
    }
    throw std::runtime_error("Downloaded resource is incomplete or has an unsupported format");
}
}

int main(int argc, char **argv) {
    try {
        QFile input;
        if (!input.open(stdin,QIODevice::ReadOnly)) throw std::runtime_error("Cannot read input");
        constexpr qsizetype limit=8*1024*1024;
        QByteArray raw;
        for (;;) {
            auto chunk=input.read(65536);
            if (chunk.isEmpty()) break;
            raw+=chunk;
            if (raw.size()>limit) throw std::runtime_error("Input exceeds the resource limit");
        }
        if (input.error()!=QFileDevice::NoError) throw std::runtime_error("Input was incomplete");
        Object response;
        if (argc==3 && QByteArray(argv[1])=="page") response=readPage(raw,QString::fromLatin1(argv[2]));
        else if (argc==2 && QByteArray(argv[1])=="asset") response=inspectAsset(raw);
        else throw std::runtime_error("Expected page <part number> or asset");
        const auto output=QJsonDocument(response).toJson(QJsonDocument::Compact);
        return std::fwrite(output.constData(),1,output.size(),stdout)==size_t(output.size()) ? 0 : 1;
    } catch (const std::exception &error) {
        std::fprintf(stderr,"%s\n",error.what());
        return 1;
    }
}
