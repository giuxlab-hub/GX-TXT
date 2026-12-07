// SPDX-License-Identifier: GPL-3.0-only
#pragma once

QList<QStringList> csvRows(const String &text) {
    QList<QStringList> result;
    QStringList row; String field;
    bool quoted=false;
    for(qsizetype i=0;i<text.size();++i) {
        auto c=text[i];
        if(c==QChar('"')) {
            if(quoted && i+1<text.size() && text[i+1]==QChar('"')) {field+=c;++i;}
            else quoted=!quoted;
        } else if(!quoted && (c==QChar(',')||c==QChar('\n'))) {
            row.append(field);field.clear();
            if(c==QChar('\n')) {result.append(row);row.clear();}
        } else if(c!=QChar('\r')||quoted) field+=c;
    }
    if(quoted) fail(u"Unterminated quoted CSV value."_s);
    if(!field.isEmpty()||!row.isEmpty()) {row.append(field);result.append(row);}
    return result;
}

