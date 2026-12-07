/* SPDX-License-Identifier: GPL-3.0-or-later
 * Canonical CSV provider adapter. No source paths, storage registry, renderer,
 * persistent parser, Tcl evaluation, worker process or GUI access lives here.
 */
#include "gx2d_csv_provider_v1.h"
#include <tcl.h>
#include <algorithm>
#include <cstdint>
#include <limits>
#include <memory>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace {
using Unicode = std::basic_string<Tcl_UniChar>;
class Object {
public:
    explicit Object(Tcl_Obj *p) : value(p) { Tcl_IncrRefCount(value); }
    ~Object() { Tcl_DecrRefCount(value); }
    Object(const Object &) = delete;
    Object &operator=(const Object &) = delete;
    Tcl_Obj *get() const { return value; }
private:
    Tcl_Obj *value;
};
Tcl_Obj *text(const char *s) { return Tcl_NewStringObj(s, -1); }
void put(Tcl_Interp *ip, Tcl_Obj *dict, const char *key, Tcl_Obj *value) {
    Object name(text(key));
    if (Tcl_DictObjPut(ip, dict, name.get(), value) != TCL_OK)
        throw std::runtime_error(Tcl_GetStringResult(ip));
}
Tcl_Obj *field(Tcl_Interp *ip, Tcl_Obj *dict, const char *key) {
    Object name(text(key)); Tcl_Obj *out = nullptr;
    if (Tcl_DictObjGet(ip, dict, name.get(), &out) != TCL_OK || !out)
        throw std::runtime_error(std::string("CSV variable specification is missing ") + key);
    return out;
}
Unicode unicode(Tcl_Obj *value) {
    int count = 0; const auto *p = Tcl_GetUnicodeFromObj(value, &count);
    return Unicode(p, p + count);
}
Tcl_Obj *unicodeObject(const Unicode &value) {
    if (value.size() > static_cast<std::size_t>(std::numeric_limits<int>::max()))
        throw std::runtime_error("CSV field exceeds the Tcl string capacity");
    return Tcl_NewUnicodeObj(value.data(), static_cast<int>(value.size()));
}
bool blank(const Unicode &value) {
    return std::all_of(value.begin(), value.end(), [](Tcl_UniChar c) {
        return Tcl_UniCharIsSpace(c) != 0;
    });
}
bool physicalLine(Tcl_Interp *ip, Tcl_Channel channel, Tcl_Obj *line) {
    Tcl_SetObjLength(line, 0);
    if (Tcl_GetsObj(channel, line) >= 0) return true;
    if (Tcl_Eof(channel)) return false;
    throw std::runtime_error(std::string("Cannot read canonical CSV channel: ") + Tcl_PosixError(ip));
}
bool physical(Tcl_Interp *ip, Tcl_Channel channel, Unicode &out) {
    Object line(Tcl_NewObj());
    if (!physicalLine(ip, channel, line.get())) return false;
    out = unicode(line.get());
    return true;
}
// Same quote admission/continuation policy as datasetSchemaCsvSplit. In
// particular, a quote following whitespace is scientific text, not syntax.
template <typename ReadLine>
std::vector<Unicode> record(Unicode line, Tcl_UniChar separator, ReadLine &&readLine) {
    std::vector<Unicode> out; Unicode buffer; bool quoted = false;
    for (std::size_t i = 0; i < line.size(); ++i) {
        const auto c = line[i];
        if (quoted) {
            if (c == '"') {
                if (i + 1 < line.size() && line[i + 1] == '"') { buffer.push_back('"'); ++i; }
                else quoted = false;
            } else buffer.push_back(c);
        } else if (c == separator) { out.push_back(std::move(buffer)); buffer.clear(); }
        else if (c == '"' && buffer.empty()) quoted = true;
        else buffer.push_back(c);
        if (i == line.size() - 1 && quoted) {
            Unicode continuation;
            if (!readLine(continuation))
                throw std::runtime_error("Unterminated quoted CSV field");
            line.assign(1, '\n'); line += continuation;
            // Unsigned wrap is defined; the loop increment resumes at zero.
            i = std::numeric_limits<std::size_t>::max();
        }
    }
    if (quoted) throw std::runtime_error("Unterminated quoted CSV field");
    out.push_back(std::move(buffer)); return out;
}
std::vector<Unicode> record(Tcl_Interp *ip, Tcl_Channel channel,
                            Unicode line, Tcl_UniChar separator) {
    return record(std::move(line), separator, [&](Unicode &next) {
        return physical(ip, channel, next);
    });
}

// A terminal count owns the rest of the open channel. Read translated Tcl
// blocks and borrow complete physical lines, copying only split lines.
class TerminalLines {
public:
    TerminalLines(Tcl_Interp *ip, Tcl_Channel channel) : ip(ip), channel(channel), data(Tcl_NewObj()) {}
    bool next(std::string_view &line) {
        split.clear();
        while (true) {
            const auto newline = unread.find('\n');
            if (newline != std::string_view::npos) {
                line = unread.substr(0, newline);
                unread.remove_prefix(newline + 1);
                if (!split.empty()) {
                    split.append(line);
                    line = split;
                }
                return true;
            }
            if (!unread.empty()) split.append(unread);
            const auto n = Tcl_ReadChars(channel, data.get(), 32768, 0);
            if (n < 0 || (n == 0 && !Tcl_Eof(channel)))
                throw std::runtime_error(std::string("Cannot read canonical CSV channel: ") + Tcl_PosixError(ip));
            if (n == 0) {
                unread = {};
                line = split;
                return !split.empty();
            }
            int bytes = 0;
            const auto *start = Tcl_GetStringFromObj(data.get(), &bytes);
            unread = std::string_view(start, static_cast<std::size_t>(bytes));
        }
    }

    bool nextUnicode(Unicode &line) {
        std::string_view bytes;
        if (!next(bytes)) return false;
        line = decode(bytes);
        return true;
    }

    static Unicode decode(std::string_view bytes) {
        if (bytes.size() > static_cast<std::size_t>(std::numeric_limits<int>::max()))
            throw std::runtime_error("CSV line exceeds the Tcl string capacity");
        Object value(Tcl_NewStringObj(bytes.data(), static_cast<int>(bytes.size())));
        return unicode(value.get());
    }

private:
    Tcl_Interp *ip;
    Tcl_Channel channel;
    Object data;
    std::string_view unread;
    std::string split;
};

// Most unquoted rows have a visible ASCII first field. Their remaining
// characters cannot affect blank-line or record-boundary decisions.
bool countedRecord(TerminalLines &lines, std::string_view line, Tcl_UniChar separator) {
    const auto visible = line.find_first_not_of(" \t");
    if (visible == std::string_view::npos) return false;
    const auto first = static_cast<unsigned char>(line[visible]);
    if (first >= '!' && first <= '~' && line.find('"') == std::string_view::npos)
        return true;
    auto wide = TerminalLines::decode(line);
    if (blank(wide)) return false;
    record(std::move(wide), separator, [&](Unicode &next) {
        return lines.nextUnicode(next);
    });
    return true;
}

struct Projection {
    std::string id, dtype, kind, format, decimal;
    std::size_t column;
    std::unique_ptr<Object> values;
};
std::vector<Projection> projections(Tcl_Interp *ip, Tcl_Obj *specifications) {
    Tcl_DictSearch search; Tcl_Obj *key, *item; int done = 0;
    if (Tcl_DictObjFirst(ip, specifications, &search, &key, &item, &done) != TCL_OK)
        throw std::runtime_error(Tcl_GetStringResult(ip));
    std::vector<Projection> out;
    try {
        for (; !done; Tcl_DictObjNext(&search, &key, &item, &done)) {
            Tcl_WideInt position;
            if (Tcl_GetWideIntFromObj(ip, field(ip, item, "column"), &position) != TCL_OK || position < 0)
                throw std::runtime_error("Invalid canonical CSV column position");
            auto variable = field(ip, item, "variable");
            Projection p;
            p.id = Tcl_GetString(key);
            p.column = static_cast<std::size_t>(position);
            p.dtype = Tcl_GetString(field(ip, variable, "dtype"));
            p.kind = Tcl_GetString(field(ip, variable, "value_kind"));
            p.format = Tcl_GetString(field(ip, variable, "value_format"));
            p.decimal = Tcl_GetString(field(ip, variable, "decimal_separator"));
            p.values = std::make_unique<Object>(Tcl_NewListObj(0, nullptr));
            out.push_back(std::move(p));
        }
    } catch (...) { Tcl_DictObjDone(&search); throw; }
    Tcl_DictObjDone(&search); return out;
}
Unicode trimNumeric(Unicode raw) {
    const auto space = [](Tcl_UniChar c) { return c == ' ' || c == '\t' || c == '\r' || c == '\n'; };
    const auto first = std::find_if_not(raw.begin(), raw.end(), space);
    const auto last = std::find_if_not(raw.rbegin(), raw.rend(), space).base();
    return first < last ? Unicode(first, last) : Unicode();
}
bool hmsParts(const Unicode &raw, Unicode &hours, Unicode &minutes, Unicode &seconds) {
    const auto digit = [](Tcl_UniChar c) { return c >= '0' && c <= '9'; };
    auto colon = std::find(raw.begin(), raw.end(), ':');
    if (colon == raw.begin() || colon == raw.end() || !std::all_of(raw.begin(), colon, digit)) return false;
    const auto start = static_cast<std::size_t>(colon - raw.begin());
    if (raw.size() < start + 6 || raw[start + 1] < '0' || raw[start + 1] > '5' ||
        !digit(raw[start + 2]) || raw[start + 3] != ':' || raw[start + 4] < '0' ||
        raw[start + 4] > '5' || !digit(raw[start + 5])) return false;
    if (raw.size() != start + 6) {
        if (raw.size() < start + 8 || (raw[start + 6] != '.' && raw[start + 6] != ',') ||
            !std::all_of(raw.begin() + start + 7, raw.end(), digit)) return false;
    }
    hours.assign(raw.begin(), colon);
    minutes.assign(raw.begin() + start + 1, raw.begin() + start + 3);
    seconds.assign(raw.begin() + start + 4, raw.end());
    std::replace(seconds.begin(), seconds.end(), static_cast<Tcl_UniChar>(','), static_cast<Tcl_UniChar>('.'));
    return true;
}
double hmsNumber(Tcl_Interp *ip, Unicode value) {
    // HMS components are decimal. Tcl treats an integer with a leading zero
    // as octal, while a decimal point selects its floating-point grammar.
    if (value.find('.') == Unicode::npos) value.push_back('.');
    Object operand(unicodeObject(value)); double result;
    if (Tcl_GetDoubleFromObj(ip, operand.get(), &result) != TCL_OK)
        throw std::runtime_error(Tcl_GetStringResult(ip));
    return result;
}
Tcl_Obj *typedValue(Tcl_Interp *ip, const Projection &p, const Unicode &source) {
    if (p.dtype == "string" || p.kind == "text") return unicodeObject(source);
    auto raw = trimNumeric(source);
    if (raw.empty()) return Tcl_NewObj();
    if (p.kind == "elapsed_time" && p.format == "hms") {
        Unicode hours, minutes, seconds;
        if (!hmsParts(raw, hours, minutes, seconds)) return text("NaN");
        const auto h = hmsNumber(ip, hours), m = hmsNumber(ip, minutes), s = hmsNumber(ip, seconds);
        return Tcl_NewDoubleObj(h * 3600.0 + m * 60.0 + s);
    }
    if (p.decimal == ",")
        std::replace(raw.begin(), raw.end(), static_cast<Tcl_UniChar>(','), static_cast<Tcl_UniChar>('.'));
    Object candidate(unicodeObject(raw));
    int utf8Bytes = 0;
    const auto utf8 = Tcl_GetStringFromObj(candidate.get(), &utf8Bytes);
    std::string lower(utf8, static_cast<std::size_t>(utf8Bytes));
    for (auto &c : lower) if (c >= 'A' && c <= 'Z') c += 'a' - 'A';
    if (lower == "nan" || lower == "+nan" || lower == "-nan" || lower == "inf" ||
        lower == "+inf" || lower == "-inf" || lower == "infinity" ||
        lower == "+infinity" || lower == "-infinity") return unicodeObject(raw);
    double ignored;
    if (Tcl_GetDoubleFromObj(nullptr, candidate.get(), &ignored) == TCL_OK) return unicodeObject(raw);
    return text("NaN");
}
// Use views into the channel's existing Tcl string for ordinary ASCII CSV.
// Admit no quoted or non-ASCII records here. The Unicode parser still owns
// escapes, continuation lines, and all non-ASCII whitespace behavior.
bool asciiFields(Tcl_Obj *line, Tcl_UniChar separator, std::vector<std::string_view> &fields) {
    if (separator > '~' || (separator < ' ' && separator != '\t') || separator == '"') return false;
    int length = 0;
    const auto *data = Tcl_GetStringFromObj(line, &length);
    const std::string_view bytes(data, static_cast<std::size_t>(length));
    fields.clear();
    std::size_t start = 0;
    bool visible = false;
    for (std::size_t i = 0; i < bytes.size(); ++i) {
        const auto c = static_cast<unsigned char>(bytes[i]);
        if (c > '~' || (c < ' ' && c != '\t') || c == '"') return false;
        visible |= c != ' ' && c != '\t';
        if (c == separator) {
            fields.push_back(bytes.substr(start, i - start));
            start = i + 1;
        }
    }
    if (visible) fields.push_back(bytes.substr(start));
    else fields.clear();
    return true;
}

// The bounded decimal grammar is a subset of Tcl's floating grammar. Leave
// leading-zero integers, other bases, long exponents and special values to Tcl.
bool ordinaryDecimal(std::string_view token) {
    if (token.empty() || token.size() > 24) return false;
    const auto digit = [](char c) { return c >= '0' && c <= '9'; };
    if (token.front() == '+' || token.front() == '-') token.remove_prefix(1);
    const auto integer = token;
    std::size_t whole = 0;
    while (whole < token.size() && digit(token[whole])) ++whole;
    token.remove_prefix(whole);
    if (token.empty()) return whole && (whole == 1 || integer.front() != '0');
    std::size_t fraction = 0;
    if (token.front() == '.') {
        token.remove_prefix(1);
        while (fraction < token.size() && digit(token[fraction])) ++fraction;
        token.remove_prefix(fraction);
    }
    if (whole + fraction == 0) return false;
    if (token.empty()) return true;
    if (token.front() != 'e' && token.front() != 'E') return false;
    token.remove_prefix(1);
    if (!token.empty() && (token.front() == '+' || token.front() == '-')) token.remove_prefix(1);
    return !token.empty() && token.size() <= 2 && std::all_of(token.begin(), token.end(), digit);
}

Tcl_Obj *typedAsciiValue(Tcl_Interp *ip, const Projection &p, std::string_view field) {
    if (field.empty()) return Tcl_NewObj();
    if (p.dtype == "string" || p.kind == "text")
        return Tcl_NewStringObj(field.data(), static_cast<int>(field.size()));
    while (!field.empty() && (field.front() == ' ' || field.front() == '\t')) field.remove_prefix(1);
    while (!field.empty() && (field.back() == ' ' || field.back() == '\t')) field.remove_suffix(1);
    if (field.empty()) return Tcl_NewObj();
    if (!(p.kind == "elapsed_time" && p.format == "hms") && ordinaryDecimal(field))
        return Tcl_NewStringObj(field.data(), static_cast<int>(field.size()));
    return typedValue(ip, p, Unicode(field.begin(), field.end()));
}

Tcl_Channel readable(Tcl_Interp *ip, Tcl_Obj *name) {
    int mode = 0; const auto channel = Tcl_GetChannel(ip, Tcl_GetString(name), &mode);
    if (!channel || !(mode & TCL_READABLE)) throw std::runtime_error("Canonical CSV channel is not readable");
    return channel;
}
Tcl_UniChar delimiter(Tcl_Obj *value) {
    const auto u = unicode(value);
    if (u.size() != 1) throw std::runtime_error("Native CSV requires one Unicode delimiter character");
    return u[0];
}
int command(ClientData, Tcl_Interp *ip, int argc, Tcl_Obj *const argv[]) {
    try {
        if (argc < 2) throw std::runtime_error("Expected canonical CSV native operation");
        const std::string operation = Tcl_GetString(argv[1]);
        if (operation == "api_info" && argc == 2) {
            Object result(Tcl_NewDictObj());
            put(ip, result.get(), "abi_version", Tcl_NewIntObj(1));
            put(ip, result.get(), "operations", text("header read count_tail"));
            put(ip, result.get(), "transport", text("canonical_values"));
            Tcl_SetObjResult(ip, result.get()); return TCL_OK;
        }
        if (operation == "header" && argc == 4) {
            const auto channel = readable(ip, argv[2]); const auto sep = delimiter(argv[3]);
            Unicode line; if (physical(ip, channel, line)) record(ip, channel, std::move(line), sep);
            return TCL_OK;
        }
        if (operation == "count_tail" && argc == 7) {
            const auto channel = readable(ip, argv[2]); const auto sep = delimiter(argv[3]);
            Tcl_WideInt row, start, count;
            if (Tcl_GetWideIntFromObj(ip, argv[4], &row) != TCL_OK || row < 0 ||
                Tcl_GetWideIntFromObj(ip, argv[5], &start) != TCL_OK || start < row ||
                Tcl_GetWideIntFromObj(ip, argv[6], &count) != TCL_OK || count < -1)
                throw std::runtime_error("Invalid canonical CSV native range");
            TerminalLines lines(ip, channel);
            std::string_view line;
            Tcl_WideInt taken = 0;
            while ((row < start || count < 0 || taken < count) && lines.next(line)) {
                if (!countedRecord(lines, line, sep)) continue;
                if (row < start) {
                    ++row;
                    continue;
                }
                if (row == std::numeric_limits<Tcl_WideInt>::max())
                    throw std::runtime_error("CSV row identity exceeds supported range");
                ++row;
                ++taken;
            }
            Tcl_SetObjResult(ip, Tcl_NewWideIntObj(taken));
            return TCL_OK;
        }
        if (operation != "read" || argc != 8)
            throw std::runtime_error("Usage: canonical CSV native read channel delimiter specifications next_row start count");
        const auto channel = readable(ip, argv[2]); const auto sep = delimiter(argv[3]);
        auto projected = projections(ip, argv[4]);
        Tcl_WideInt row, start, count;
        if (Tcl_GetWideIntFromObj(ip, argv[5], &row) != TCL_OK || row < 0 ||
            Tcl_GetWideIntFromObj(ip, argv[6], &start) != TCL_OK || start < row ||
            Tcl_GetWideIntFromObj(ip, argv[7], &count) != TCL_OK || count < -1)
            throw std::runtime_error("Invalid canonical CSV native range");
        Tcl_WideInt skipped = 0, taken = 0;
        Object line(Tcl_NewObj());
        std::vector<std::string_view> slices;
        while (row < start && physicalLine(ip, channel, line.get())) {
            if (asciiFields(line.get(), sep, slices)) {
                if (slices.empty()) continue;
            } else {
                auto wide = unicode(line.get());
                if (blank(wide)) continue;
                record(ip, channel, std::move(wide), sep);
            }
            ++row; ++skipped;
        }
        while (count < 0 || taken < count) {
            if (!physicalLine(ip, channel, line.get())) break;
            if (asciiFields(line.get(), sep, slices)) {
                if (slices.empty()) continue;
                for (auto &p : projected) {
                    const auto value = p.column < slices.size() ? slices[p.column] : std::string_view();
                    if (Tcl_ListObjAppendElement(ip, p.values->get(), typedAsciiValue(ip, p, value)) != TCL_OK)
                        throw std::runtime_error(Tcl_GetStringResult(ip));
                }
            } else {
                auto wide = unicode(line.get());
                if (blank(wide)) continue;
                const auto fields = record(ip, channel, std::move(wide), sep);
                for (auto &p : projected) {
                    const Unicode empty;
                    if (Tcl_ListObjAppendElement(ip, p.values->get(), typedValue(ip, p, p.column < fields.size() ? fields[p.column] : empty)) != TCL_OK)
                        throw std::runtime_error(Tcl_GetStringResult(ip));
                }
            }
            if (row == std::numeric_limits<Tcl_WideInt>::max()) throw std::runtime_error("CSV row identity exceeds supported range");
            ++row; ++taken;
        }
        Object result(Tcl_NewDictObj()), columns(Tcl_NewDictObj());
        for (const auto &p : projected) put(ip, columns.get(), p.id.c_str(), p.values->get());
        put(ip, result.get(), "values", columns.get());
        put(ip, result.get(), "next_row", Tcl_NewWideIntObj(row));
        put(ip, result.get(), "taken", Tcl_NewWideIntObj(taken));
        put(ip, result.get(), "skipped", Tcl_NewWideIntObj(skipped));
        Tcl_SetObjResult(ip, result.get()); return TCL_OK;
    } catch (const std::exception &e) {
        Tcl_SetObjResult(ip, text(e.what()));
        Tcl_SetErrorCode(ip, "GXTXT", "CanonicalCSV", "NativeRead", nullptr);
        return TCL_ERROR;
    }
}
} // namespace

extern "C" int gx2d_csv_provider_v1_init(Tcl_Interp *ip) {
    if (!Tcl_FindNamespace(ip, "::GX", nullptr, TCL_GLOBAL_ONLY))
        Tcl_CreateNamespace(ip, "::GX", nullptr, nullptr);
    if (!Tcl_FindNamespace(ip, "::GX::DatasetCSV", nullptr, TCL_GLOBAL_ONLY))
        Tcl_CreateNamespace(ip, "::GX::DatasetCSV", nullptr, nullptr);
    Tcl_CreateObjCommand(ip, "::GX::DatasetCSV::native", command, nullptr, nullptr);
    return TCL_OK;
}

// Developer-only standalone build entry; normal installation registers through
// the existing gx2dtcl initializer. This entry never opens a display.
extern "C" int Gxtxtcsv_Init(Tcl_Interp *ip) {
    if (!Tcl_InitStubs(ip, "8.6", 0)) return TCL_ERROR;
    return gx2d_csv_provider_v1_init(ip);
}
