// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "gerber.hpp"

namespace sexpr {
struct Node {
    QString token;
    QList<Node> children;
    int line=0;
    bool list=false;
    const Node &child(QStringView name) const {
        for (const auto &entry : children) if (entry.list && entry.token==name) return entry;
        static const Node empty;
        return empty;
    }
    QString value(int index=0) const {
        return index>=0 && index<children.size() && !children[index].list ? children[index].token : QString();
    }
    QString get(QStringView name) const {return child(name).value();}
    double number(int index=0,double fallback=0) const {
        bool ok;
        auto num=value(index).toDouble(&ok);
        return ok && std::isfinite(num) ? num : fallback;
    }
    Value numeric(int index=0) const {
        auto n=number(index,NAN);
        return std::isfinite(n) ? Value(n) : Value();
    }
    bool has(QStringView name) const {return child(name).list;}
    bool flag(QStringView name) const {
        if (has(name)) return get(name)!="no";
        for (const auto &item : children) if (!item.list && item.token==name) return true;
        return false;
    }
};
class Reader {
    const QString document;
    qsizetype i=0;
    int line=1, count=0;
    [[noreturn]] void error(const QString &message) const {
        throw std::runtime_error(QString("KiCad S-expression, line %1: %2").arg(line).arg(message).toUtf8().constData());
    }
    void skip() {
        while (i<document.size()) {
            if (document[i]=='\n') ++line;
            if (document[i].isSpace() || document[i]==QChar(0xfeff)) {++i;continue;}
            if (document[i]!=';') break;
            while (i<document.size() && document[i]!='\n') ++i;
        }
    }
    QString atom() {
        if (i>=document.size()) error("Missing token");
        if (document[i]!='"') {
            const auto first=i;
            while (i<document.size() && !document[i].isSpace() && document[i]!='(' && document[i]!=')') ++i;
            if (first==i) error("Missing atom");
            return document.mid(first,i-first);
        }
        ++i;
        QString result;
        while (i<document.size()) {
            const auto c=document[i++];
            if (c=='"') return result;
            if (c=='\n') ++line;
            if (c!='\\') {result+=c;continue;}
            if (i>=document.size()) error("Unterminated escape");
            const auto escaped=document[i++];
            if (escaped=='n') result+='\n';
            else if (escaped=='r') result+='\r';
            else if (escaped=='t') result+='\t';
            else if (escaped=='\\' || escaped=='"') result+=escaped;
            else {result+='\\';result+=escaped;}
        }
        error("Unterminated string");
    }
    Node node(int depth) {
        skip();
        if (depth>100 || ++count>2500000) error("Structural limit exceeded");
        if (i>=document.size()) error("Unexpected end of document");
        if (document[i]!='(') return {atom(),{},line,false};
        ++i;
        skip();
        Node result{atom(),{},line,true};
        for (;;) {
            skip();
            if (i>=document.size()) error("Missing closing parenthesis");
            if (document[i]==')') {++i;return result;}
            result.children.append(node(depth+1));
        }
    }
public:
    explicit Reader(const QByteArray &bytes):document([&]{
        QStringDecoder decoder(QStringDecoder::Utf8);
        const QString content=decoder(bytes);
        if (decoder.hasError()) throw std::runtime_error("KiCad S-expression is not valid UTF-8");
        return content;
    }()) {}
    Node read(const QString &root) {
        auto item=node(0);
        skip();
        if (!item.list || item.token!=root || i!=document.size()) error("Unexpected document root or trailing data");
        return item;
    }
};
inline Value encode(const Node &node,bool omitIds=false) {
    if (!node.list) return node.token;
    Array items{node.token};
    for (const auto &item : node.children) {
        if (omitIds && item.list && (item.token=="uuid" || item.token=="tstamp")) continue;
        items.append(encode(item,omitIds));
    }
    return items;
}
inline QString uuid(const Node &node) {
    const auto id=node.get(u"uuid");
    return id.isEmpty()?node.get(u"tstamp"):id;
}
} // namespace sexpr
