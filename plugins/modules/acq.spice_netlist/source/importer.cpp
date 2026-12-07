// SPDX-License-Identifier: GPL-3.0-only
#include <QByteArray>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QStringConverter>
#include <QStringList>
#include <QLocale>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <functional>
#include <optional>
#include <stdexcept>
#include <utility>
#include <vector>

namespace {
constexpr qint64 sourceLimit = 1024 * 1024;
constexpr qint64 datasetLimit = 8 * 1024 * 1024;
constexpr int cardLimit = 12000;
const QString mainScope = QStringLiteral("main");
const QString globalScope = QStringLiteral("global");

QString key(const QString& text) { return text.toLower(); }
QString at(const QStringList& tokens, qsizetype i) { return tokens.value(i); }
QString lineId(const QString& prefix, int line) { return prefix + QString::number(line); }
QJsonValue nonempty(const QString& text) {
    return text.isEmpty() ? QJsonValue(QJsonValue::Null) : QJsonValue(text);
}
QJsonValue number(const std::optional<double>& value) {
    return value ? QJsonValue(*value) : QJsonValue(QJsonValue::Null);
}
QString unquote(QString text) {
    if (text.size() >= 2 && (text.front() == '"' || text.front() == '\'') &&
        text.front() == text.back()) return text.mid(1, text.size() - 2);
    return text;
}

struct Card {
    int first, last;
    QString text;
    QString kind;
};
QJsonObject span(const Card& card) {
    return {{"first_line", card.first}, {"last_line", card.last}};
}

// Keep lexical grouping inside quoted paths, brace expressions and source
// functions. Top-level equals is optional punctuation for assignment parsing.
using TokenRanges = QList<QPair<qsizetype, qsizetype>>;
QStringList tokenize(const QString& text, bool splitEquals = false, bool* balanced = nullptr,
                     TokenRanges* ranges = nullptr, bool splitCommas = false) {
    QStringList tokens;
    QString token;
    QList<QChar> closing;
    QChar quote;
    bool valid = true;
    qsizetype first = 0;
    const auto flush = [&] {
        if (token.isEmpty()) return;
        if (ranges) ranges->append({first, token.size()});
        tokens.append(std::exchange(token, {}));
    };
    for (qsizetype i = 0; i < text.size(); ++i) {
        const QChar ch = text[i];
        if (token.isEmpty()) first = i;
        if (!quote.isNull()) {
            token += ch;
            if (ch == quote) quote = QChar{};
            continue;
        }
        if (ch == '"' || ch == '\'') quote = ch;
        else if (ch == '{' || ch == '(') closing.append(ch == '{' ? '}' : ')');
        else if (ch == '}' || ch == ')') {
            if (closing.isEmpty() || closing.takeLast() != ch) valid = false;
        }
        if (closing.isEmpty() && quote.isNull()) {
            if (ch == ';' || (ch == '$' && (i == 0 || text[i - 1].isSpace()))) break;
            if (ch.isSpace() || (splitEquals && ch == '=') || (splitCommas && ch == ',')) {
                flush();
                if (ch == '=' || ch == ',') {
                    if (ranges) ranges->append({i, 1});
                    tokens.append(QString(ch));
                }
                continue;
            }
        }
        token += ch;
    }
    flush();
    if (balanced) *balanced = valid && quote.isNull() && closing.isEmpty();
    return tokens;
}

QString expressionText(const QString& text, const TokenRanges& ranges,
                       qsizetype first, qsizetype end) {
    if (first >= end) return {};
    const auto start = ranges[first].first;
    const auto [last, length] = ranges[end - 1];
    return text.mid(start, last + length - start);
}

QList<Card> cards(const QString& source) {
    QList<Card> result;
    QStringList lines = source.split('\n');
    if (!lines.isEmpty() && lines.last().isEmpty()) lines.removeLast();
    if (lines.size() > cardLimit) throw std::runtime_error("Netlist exceeds 12000 physical lines.");
    qsizetype previous = -1;
    for (qsizetype i = 0; i < lines.size(); ++i) {
        QString text = lines[i].trimmed();
        if (i == 0 && text.startsWith(QChar(0xfeff))) text.remove(0, 1);
        if (text.isEmpty()) continue;
        const int line = static_cast<int>(i + 1);
        if (text.startsWith('*') || text.startsWith(';') || text.startsWith('$')) {
            result.append({line, line, text, "comment"});
        } else if (text.startsWith('+')) {
            if (previous < 0) result.append({line, line, text, "orphan"});
            else {
                auto& card = result[previous];
                TokenRanges ranges;
                tokenize(card.text, false, nullptr, &ranges);
                // A trailing comment on an earlier card cannot swallow the
                // operands of its following physical continuation line.
                if (!ranges.isEmpty()) {
                    const auto [start, length] = ranges.last();
                    card.text.truncate(start + length);
                }
                card.last = line;
                card.text += ' ' + text.mid(1).trimmed();
            }
        } else {
            previous = result.size();
            result.append({line, line, text, "card"});
        }
    }
    return result;
}

struct Assignment { QString name, expression; };
bool isName(const QString& text) {
    static const QRegularExpression name("^[A-Za-z_][A-Za-z0-9_.$]*$");
    return name.match(text).hasMatch();
}
bool isModelName(const QString& text) {
    static const QRegularExpression name("^[A-Za-z0-9_][A-Za-z0-9_.$:+-]*$");
    return name.match(text).hasMatch();
}
qsizetype assignmentStart(const QStringList& tokens, qsizetype start) {
    for (qsizetype i = start; i < tokens.size(); ++i)
        if (tokens[i] == "," || tokens[i].compare("params:", Qt::CaseInsensitive) == 0 ||
            (isName(tokens[i]) && at(tokens, i + 1) == "=")) return i;
    return tokens.size();
}
std::vector<Assignment> assignments(const QString& text, const QStringList& tokens,
                                    const TokenRanges& ranges, qsizetype start, bool& complete) {
    if (at(tokens, start).compare("params:", Qt::CaseInsensitive) == 0) ++start;
    std::vector<Assignment> result;
    while (start < tokens.size()) {
        if (!isName(tokens[start]) || at(tokens, start + 1) != "=") {
            complete = false;
            break;
        }
        const qsizetype next = assignmentStart(tokens, start + 2);
        const QString expression = expressionText(text, ranges, start + 2, next);
        if (!expression.isEmpty() && !tokens.mid(start + 2, next - start - 2).contains("="))
            result.push_back({tokens[start], expression});
        else complete = false;
        start = at(tokens, next) == "," ? next + 1 : next;
    }
    return result;
}

// Evaluate only deterministic scalar literals, references and arithmetic.
// Unknown functions, ambiguous bindings and nonfinite results stay unresolved.
class Expression {
public:
    using Lookup = std::function<std::optional<double>(const QString&)>;
    Expression(QString text, const Lookup& lookup) : text_(std::move(text)), lookup_(lookup) {}
    std::optional<double> evaluate() {
        if (text_.size() > 4096) return {};
        text_ = text_.trimmed();
        if ((text_.startsWith('{') && text_.endsWith('}')) ||
            (text_.startsWith('\'') && text_.endsWith('\''))) text_ = text_.mid(1, text_.size() - 2);
        try {
            const double value = sum(0);
            skip();
            if (offset_ == text_.size() && std::isfinite(value)) return value;
        } catch (const Invalid&) {}
        return {};
    }
private:
    struct Invalid {};
    QString text_;
    const Lookup& lookup_;
    qsizetype offset_ = 0;
    void skip() { while (offset_ < text_.size() && text_[offset_].isSpace()) ++offset_; }
    bool take(QChar ch) {
        skip();
        if (offset_ >= text_.size() || text_[offset_] != ch) return false;
        ++offset_;
        return true;
    }
    double sum(int depth) {
        double value = product(depth);
        for (;;) {
            if (take('+')) value += product(depth);
            else if (take('-')) value -= product(depth);
            else return value;
        }
    }
    double product(int depth) {
        double value = atom(depth);
        for (;;) {
            if (take('*')) value *= atom(depth);
            else if (take('/')) {
                const double divisor = atom(depth);
                if (divisor == 0) throw Invalid{};
                value /= divisor;
            } else return value;
        }
    }
    double atom(int depth) {
        if (depth > 48) throw Invalid{};
        if (take('+')) return atom(depth + 1);
        if (take('-')) return -atom(depth + 1);
        if (take('(')) {
            const double value = sum(depth + 1);
            if (!take(')')) throw Invalid{};
            return value;
        }
        static const QRegularExpression literal(
            R"((?:(?:\d+(?:\.\d*)?)|(?:\.\d+))(?:[eE][+-]?\d+)?([A-Za-z]*))");
        const auto match = literal.match(text_, offset_, QRegularExpression::NormalMatch,
                                         QRegularExpression::AnchorAtOffsetMatchOption);
        if (match.hasMatch()) {
            const QString suffix = key(match.captured(1));
            const QString scalar = match.captured().chopped(suffix.size());
            bool ok = false;
            const double value = QLocale::c().toDouble(scalar, &ok);
            if (!ok) throw Invalid{};
            offset_ = match.capturedEnd();
            static const QHash<QChar, double> scales{
                {'t', 1e12}, {'g', 1e9}, {'k', 1e3}, {'m', 1e-3}, {'u', 1e-6},
                {'n', 1e-9}, {'p', 1e-12}, {'f', 1e-15}};
            const double factor = suffix.startsWith("meg") ? 1e6 : suffix.startsWith("mil")
                ? 25.4e-6 : scales.value(suffix.isEmpty() ? QChar{} : suffix.front(), 1);
            if (!std::isfinite(value * factor)) throw Invalid{};
            return value * factor;
        }
        static const QRegularExpression name("[A-Za-z_][A-Za-z0-9_.$]*");
        const auto identifier = name.match(text_, offset_, QRegularExpression::NormalMatch,
                                           QRegularExpression::AnchorAtOffsetMatchOption);
        if (!identifier.hasMatch()) throw Invalid{};
        offset_ = identifier.capturedEnd();
        const auto value = lookup_(key(identifier.captured()));
        if (!value) throw Invalid{};
        return *value;
    }
};

bool couldBeModel(const QString& token) {
    const Expression::Lookup noParameters = [](const QString&) { return std::nullopt; };
    return isModelName(token) && key(token) != "off" &&
           !Expression(token, noParameters).evaluate();
}

struct Scope {
    QString id, name, parent;
    QJsonObject source;
    QStringList ports;
    QHash<QString, std::vector<std::size_t>> parameters;
    QHash<QString, QStringList> definitions;
    QSet<QString> identifiers;
};
struct Parameter {
    QString id, scope, name, expression, declaration;
    QJsonObject source;
    std::optional<double> value;
    int result = 0; // 0 pending, 1 visiting, 2 complete
};
struct Component {
    Card card;
    QString identifier, type, typeLabel, scope, value, valueForm, scalar, unit, reference, referenceKind;
    QString alternateModel, alternateValue;
    QStringList nodes, roles, controls;
    std::vector<Assignment> parameters;
    bool complete = true;
};
struct Node {
    QString id, name, scope;
    QJsonArray connections;
};

class Netlist {
public:
    Netlist(QByteArray bytes, QString sourcePath, bool forceLtspice)
        : original_(std::move(bytes)), originalFile_(std::move(sourcePath)), forceLtspice_(forceLtspice) {}
    QJsonObject parse();
private:
    QByteArray original_;
    QString originalFile_, title_;
    bool forceLtspice_;
    QString dialectOrigin_;
    QJsonObject generator_;
    std::vector<Scope> scopes_{{mainScope, "Main", {}, {}, {}, {}, {}, {}}};
    std::vector<std::size_t> stack_{0};
    QHash<QString, std::size_t> scopeIndex_{{mainScope, 0}};
    QHash<QString, QString> globalNames_{{"0", "0"}};
    std::vector<Component> components_;
    std::vector<Parameter> parameters_;
    std::vector<Node> nodes_;
    QHash<QString, std::size_t> nodeIndex_;
    QJsonArray models_, dependencies_, diagnostics_, statements_, commands_;
    int recognized_ = 0, preserved_ = 0, warnings_ = 0, errors_ = 0, missing_ = 0;
    int unresolvedParameters_ = 0, unresolvedValues_ = 0;
    int conditional_ = 0;
    bool control_ = false, library_ = false, ended_ = false;

    void identifyDialect(const QList<Card>& input);
    bool ltspice() const { return !dialectOrigin_.isEmpty(); }
    Scope& scope() { return scopes_[stack_.back()]; }
    const Scope& scope(const QString& id) const { return scopes_[scopeIndex_.value(id)]; }
    void note(const QString& code, const QString& message, const Card& card, bool error = false);
    void record(const Card& card, const QString& kind, const QString& scopeId,
                const QString& status, const QString& id = {});
    void command(const Card& card, const QString& name, const QString& arguments,
                 const QString& scopeId, const QString& status, const QString& object = {});
    void directive(const Card& card, const QStringList& tokens);
    void device(const Card& card, const QStringList& tokens);
    void addParameters(const Card& card, Scope& target, const QString& declaration,
                       const std::vector<Assignment>& assignments);
    QString dependency(const Card& card, const QString& name, const QString& argument,
                       const QString& section);
    std::optional<double> evaluate(const QString& expression, const QString& scopeId, int depth = 0);
    std::optional<double> resolveParameter(std::size_t index, int depth);
    QString definition(const QString& scopeId, const QString& kind, const QString& name) const;
    Node& node(const QString& name, const QString& scopeId);
    QJsonArray componentRows();
    QJsonArray scopeRows();
    QJsonArray parameterRows();
};

void Netlist::note(const QString& code, const QString& message, const Card& card, bool error) {
    if (error) ++errors_; else ++warnings_;
    diagnostics_.append(QJsonObject{{"code", code}, {"severity", error ? "error" : "warning"},
                                        {"message", message}, {"source", span(card)}});
}

void Netlist::record(const Card& card, const QString& kind, const QString& scopeId,
                     const QString& status, const QString& id) {
    if (status == "recognized") ++recognized_;
    if (status == "partial" || status == "preserved") ++preserved_;
    statements_.append(QJsonObject{{"kind", kind}, {"scope_id", scopeId}, {"status", status},
                                     {"object_id", nonempty(id)}, {"source", span(card)}});
}

void Netlist::command(const Card& card, const QString& name, const QString& arguments,
                      const QString& scopeId, const QString& status, const QString& object) {
    commands_.append(QJsonObject{{"name", name}, {"arguments", arguments}, {"scope_id", scopeId},
                                    {"status", status}, {"object_id", nonempty(object)},
                                    {"source", span(card)}});
    record(card, "command", scopeId, status, object);
}

void Netlist::addParameters(const Card& card, Scope& target, const QString& declaration,
                            const std::vector<Assignment>& values) {
    for (const auto& value : values) {
        const QString normalized = key(value.name);
        auto& indexes = target.parameters[normalized];
        if (!indexes.empty())
            note("duplicate_parameter", "Multiple definitions of " + value.name +
                 " make its effective value ambiguous in this scope.", card);
        indexes.push_back(parameters_.size());
        const auto id = lineId("p:", card.first) + ':' + QString::number(indexes.size()) +
                        ':' + normalized;
        parameters_.push_back({id, target.id, value.name, value.expression, declaration, span(card), {}, 0});
    }
}

void Netlist::identifyDialect(const QList<Card>& input) {
    // Modern LTspice emits an explicit stamp. Older automatic exports can
    // be identified by the opening schematic path and the netlister annotation.
    static const QRegularExpression stamp(
        R"(^\*\s*Generated by LTspice(?:\s+([0-9][A-Za-z0-9._-]*))?(?:\s+for\s+([A-Za-z][A-Za-z0-9 _-]*))?\.?\s*$)",
        QRegularExpression::CaseInsensitiveOption);
    for (const auto& card : input) {
        if (card.kind != "comment") break;
        const auto match = stamp.match(card.text);
        if (!match.hasMatch()) continue;
        QString version = match.captured(1);
        if (version.endsWith('.')) version.chop(1);
        generator_ = {{"name", "LTspice"}, {"version", nonempty(version)},
                      {"platform", nonempty(match.captured(2).trimmed())}};
        dialectOrigin_ = "netlister_stamp";
        return;
    }
    static const QRegularExpression schematic(
        R"(^\*\s*["']?(?:[A-Za-z]:[\\/]|[\\/]).+\.asc["']?\s*$)",
        QRegularExpression::CaseInsensitiveOption);
    if (schematic.match(input.first().text).hasMatch()) {
        const auto isAnnotation = [](const Card& card) {
            return card.kind == "card" && key(tokenize(card.text).value(0)) == ".backanno";
        };
        if (std::any_of(input.cbegin(), input.cend(), isAnnotation)) {
            dialectOrigin_ = "schematic_header_and_backanno";
            return;
        }
    }
    if (forceLtspice_) dialectOrigin_ = "selected";
}

// Report presence within the imported file's directory. Keep only the portable
// path and the import-time result; never open a dependency or search simulator paths.
QString Netlist::dependency(const Card& card, const QString& name, const QString& argument,
                            const QString& section) {
    const QString id = lineId("dep:", card.first);
    const QString literal = unquote(argument);
    QString relative, status, detail;
    static const QRegularExpression drivePrefix("^[A-Za-z]:");
    const bool windowsAbsolute = ltspice() &&
        (literal.startsWith('\\') || drivePrefix.match(literal).hasMatch());
    if (windowsAbsolute) {
        status = "unresolved";
        detail = "Windows absolute paths require the original host's library setup.";
    } else if (literal.isEmpty() || literal.contains('{') || literal.contains('$') ||
               literal.contains('%') || (!ltspice() && literal.contains('\\')) ||
               literal.startsWith('~') || literal.contains("://")) {
        status = "unresolved";
        detail = "Dynamic or unsupported dependency path.";
    } else {
        const QString sourceRoot = QFileInfo(QFileInfo(originalFile_).absolutePath()).canonicalFilePath();
        const QDir root(sourceRoot);
        QString lookup = literal;
        if (ltspice()) lookup.replace('\\', '/');
        const QString candidate = root.absoluteFilePath(lookup);
        relative = root.relativeFilePath(QDir::cleanPath(candidate));
        const auto inside = [](const QString& path) {
            return !path.isEmpty() && path != ".." && !path.startsWith("../") && !QDir::isAbsolutePath(path);
        };
        if (sourceRoot.isEmpty()) {
            status = "unresolved";
            detail = "Original source directory is unavailable.";
        } else if (!inside(relative)) {
            relative.clear();
            status = "unresolved";
            detail = "Reference is outside the original source directory.";
        } else {
            // Check every existing prefix before inspecting a child through a link.
            QFileInfo current;
            QString prefix = sourceRoot;
            for (const auto& part : relative.split('/')) {
                prefix = QDir(prefix).filePath(part);
                current.setFile(prefix);
                const QString canonical = current.canonicalFilePath();
                if ((current.isSymLink() && canonical.isEmpty()) ||
                    (!canonical.isEmpty() && !inside(root.relativeFilePath(canonical)))) {
                    status = "unresolved";
                    detail = "Reference traverses a symbolic link outside the source directory or a broken link.";
                    relative.clear();
                    break;
                }
                if (!current.exists()) break;
            }
            if (status.isEmpty()) {
                status = current.isFile() ? "present_at_import" : "missing_at_import";
                detail = current.isFile() ? "File present at import. Contents and any library section were not inspected."
                                          : "No regular file at the referenced location.";
            }
        }
    }
    if (status == "missing_at_import") ++missing_;
    if (status != "present_at_import") note("dependency_" + status, detail + ' ' + argument, card);
    dependencies_.append(QJsonObject{{"id", id}, {"directive", key(name)}, {"reference", argument},
                                      {"relative_path", nonempty(relative)}, {"section", nonempty(section)},
                                      {"resolution", status}, {"detail", detail}, {"source", span(card)}});
    return id;
}

void Netlist::directive(const Card& card, const QStringList& tokens) {
    const QString name = tokens.front();
    const QString type = key(name);
    // Preserve the argument text, including inline comments and spacing.
    const QString args = card.text.mid(name.size()).trimmed();
    QString scopeId = scope().id, status = "recognized", object;
    const auto preserve = [&](const QString& reason) {
        status = "preserved";
        note("uninterpreted_directive", reason, card);
    };
    if (type == ".control") {
        control_ = true;
        preserve("Control block retained as text.");
    } else if (type == ".if") {
        conditional_ = 1;
        preserve("Conditional block retained without choosing a branch.");
    } else if (type == ".lib" && !ltspice() && tokens.size() == 2 && isName(tokens[1]) &&
               !tokens[1].contains('.')) {
        library_ = true;
        preserve("Inline library definition retained without selecting a section.");
    } else if (type == ".include" || type == ".inc" || type == ".lib") {
        const qsizetype required = type == ".lib" && tokens.size() > 2 ? 3 : 2;
        if (tokens.size() < required) preserve("File reference has missing arguments.");
        else {
            object = dependency(card, name, tokens[1], type == ".lib" ? at(tokens, 2) : QString{});
            if (tokens.size() != required) {
                status = "partial";
                note("dependency_arguments", "Additional file directive arguments were retained as text.", card);
            }
        }
    } else if (type == ".param") {
        bool complete = true;
        TokenRanges ranges;
        const auto fields = tokenize(card.text, true, nullptr, &ranges);
        const auto values = assignments(card.text, fields, ranges, 1, complete);
        addParameters(card, scope(), "param", values);
        if (scopeId == mainScope) scopeId = globalScope;
        if (!complete || values.empty()) {
            status = values.empty() ? "preserved" : "partial";
            note("parameter_syntax", "At least one parameter assignment could not be identified.", card);
        }
    } else if (type == ".global") {
        if (tokens.size() < 2) preserve("Global node directive has no node names.");
        for (const auto& nodeName : tokens.sliced(1)) {
            if (!globalNames_.contains(key(nodeName))) globalNames_.insert(key(nodeName), nodeName);
        }
        scopeId = globalScope;
    } else if (type == ".subckt") {
        TokenRanges ranges;
        const QStringList fields = tokenize(card.text, true, nullptr, &ranges);
        if (fields.size() < 2 || fields[1] == "=" || stack_.size() >= 32) {
            preserve("Missing subcircuit name or nesting limit exceeded.");
        } else {
            const qsizetype first = assignmentStart(fields, 2);
            const auto ports = fields.mid(2, first - 2);
            if (ports.contains("=")) {
                preserve("Invalid subcircuit interface.");
            } else {
                object = lineId("s:", card.first);
                auto& known = scope().definitions["subcircuit:" + key(fields[1])];
                if (!known.isEmpty()) note("duplicate_subcircuit", "Duplicate subcircuit definition.", card);
                known.append(object);
                QSet<QString> unique;
                for (const auto& port : ports) unique.insert(key(port));
                if (unique.size() != ports.size()) {
                    status = "partial";
                    note("duplicate_port", "Subcircuit repeats a formal node name.", card);
                }
                scopeIndex_.insert(object, scopes_.size());
                stack_.push_back(scopes_.size());
                scopes_.push_back({object, fields[1], scopeId, span(card), ports, {}, {}, {}});
                bool complete = true;
                addParameters(card, scope(), "subcircuit_default",
                              assignments(card.text, fields, ranges, first, complete));
                if (!complete) {
                    status = "partial";
                    note("parameter_syntax", "Part of the subcircuit's parameter defaults was retained as text.", card);
                }
            }
        }
    } else if (type == ".ends") {
        if (stack_.size() == 1) preserve("No matching .subckt definition.");
        else {
            object = scopeId;
            if ((tokens.size() > 1 && key(tokens[1]) != key(scope().name)) || tokens.size() > 2) {
                status = "partial";
                note("subcircuit_end", "The .ends arguments differ from the open subcircuit.", card);
            }
            stack_.pop_back();
        }
    } else if (type == ".model") {
        if (tokens.size() < 3 || !isModelName(tokens[1])) preserve("Unsupported model declaration.");
        else {
            object = lineId("m:", card.first);
            const QString modelBody = args.mid(tokens[1].size()).trimmed();
            const auto modelType = tokens[2].section('(', 0, 0);
            if (!isName(modelType)) {
                object.clear();
                preserve("Unrecognized model type syntax.");
            } else {
                auto& known = scope().definitions["model:" + key(tokens[1])];
                if (!known.isEmpty()) note("duplicate_model", "Duplicate model definition.", card);
                known.append(object);
                QString parameterText = modelBody.mid(modelType.size()).trimmed();
                if (parameterText.startsWith('(') && parameterText.endsWith(')'))
                    parameterText = parameterText.mid(1, parameterText.size() - 2);
                bool complete = true;
                QJsonArray parsed;
                TokenRanges ranges;
                const auto fields = tokenize(parameterText, true, nullptr, &ranges, true);
                for (const auto& parameter : assignments(parameterText, fields, ranges, 0, complete))
                    parsed.append(QJsonObject{{"name", parameter.name}, {"expression", parameter.expression}});
                if (!complete) {
                    status = "partial";
                    note("model_parameters", "Part of the model parameter syntax was retained as text.", card);
                }
                models_.append(QJsonObject{{"id", object}, {"name", tokens[1]}, {"type", modelType},
                                           {"expression", modelBody}, {"scope_id", scopeId},
                                           {"parameters", parsed}, {"source", span(card)}});
            }
        }
    } else if (type == ".end") {
        ended_ = true;
    } else {
        static const QSet<QString> known{".title", ".op", ".ac", ".dc", ".tran", ".tf",
            ".noise", ".pz", ".sens", ".options", ".option", ".temp", ".ic", ".nodeset",
            ".save", ".print", ".plot", ".measure", ".meas", ".four", ".step"};
        static const QSet<QString> ltspiceCommands{".backanno", ".func", ".net", ".fra"};
        if (!known.contains(type) && !(ltspice() && ltspiceCommands.contains(type)))
            preserve("Directive was retained without interpretation.");
        if (type == ".title" && title_.isEmpty()) title_ = args;
    }
    command(card, name, args, scopeId, status, object);
}

void Netlist::device(const Card& card, const QStringList& tokens) {
    struct Device { QString type, label; QStringList roles; QString unit; };
    static const QHash<QChar, Device> types{
        {'r', {"resistor", "Resistor", {"positive", "negative"}, "Ω"}},
        {'c', {"capacitor", "Capacitor", {"positive", "negative"}, "F"}},
        {'l', {"inductor", "Inductor", {"positive", "negative"}, "H"}},
        {'v', {"voltage_source", "Voltage source", {"positive", "negative"}, "V"}},
        {'i', {"current_source", "Current source", {"positive", "negative"}, "A"}},
        {'d', {"diode", "Diode", {"anode", "cathode"}, {}}},
        {'q', {"bjt", "Bipolar transistor", {"collector", "base", "emitter"}, {}}},
        {'m', {"mosfet", "MOSFET", {"drain", "gate", "source", "bulk"}, {}}},
        {'j', {"jfet", "JFET", {"drain", "gate", "source"}, {}}},
        {'s', {"voltage_controlled_switch", "Voltage-controlled switch", {"positive", "negative", "control+", "control-"}, {}}},
        {'w', {"current_controlled_switch", "Current-controlled switch", {"positive", "negative"}, {}}},
        {'e', {"vcvs", "Voltage-controlled voltage source", {"positive", "negative", "control+", "control-"}, {}}},
        {'g', {"vccs", "Voltage-controlled current source", {"positive", "negative", "control+", "control-"}, {}}},
        {'f', {"cccs", "Current-controlled current source", {"positive", "negative"}, {}}},
        {'h', {"ccvs", "Current-controlled voltage source", {"positive", "negative"}, {}}},
        {'b', {"behavioral_source", "Behavioral source", {"positive", "negative"}, {}}},
        {'k', {"mutual_inductance", "Coupled inductors", {}, {}}},
        {'x', {"subcircuit_instance", "Subcircuit instance", {}, {}}}
    };
    const QString ident = tokens.front();
    const QChar code = ident.front().toLower();
    const QString scopeId = scope().id;
    const auto reject = [&] {
        record(card, "unsupported", scopeId, "preserved");
        note("uninterpreted_component", "Unrecognized or unsupported component syntax: " + ident, card);
    };
    if (!types.contains(code) || ident.size() < 2 || tokens.size() < 3) {
        reject();
        return;
    }
    const auto type = types.value(code);
    Component item;
    item.card = card;
    item.identifier = ident;
    item.type = type.type;
    item.typeLabel = type.label;
    item.scope = scopeId;
    item.unit = type.unit;
    item.roles = type.roles;
    TokenRanges ranges;
    const QStringList fields = tokenize(card.text, true, nullptr, &ranges);
    qsizetype afterNodes = type.roles.size() + 1;
    qsizetype firstParam = assignmentStart(fields, afterNodes);
    bool parametersComplete = true;
    if (code == 'x') {
        if (firstParam < 2) { reject(); return; }
        afterNodes = firstParam - 1;
        item.reference = at(fields, afterNodes);
        item.referenceKind = "subcircuit";
    } else if (QString("dqmjsw").contains(code)) {
        qsizetype modelIndex = afterNodes + (code == 'w' ? 1 : 0);
        if (modelIndex >= firstParam) { reject(); return; }
        item.reference = at(fields, modelIndex);
        item.referenceKind = "model";
        if (code == 'w') item.controls.append(at(fields, afterNodes));
        item.value = expressionText(card.text, ranges, modelIndex + 1, firstParam);
        if (code == 'q' && firstParam > modelIndex + 1) {
            const auto candidate = fields[modelIndex + 1];
            if (couldBeModel(candidate)) {
                item.alternateModel = candidate;
                item.alternateValue = expressionText(card.text, ranges, modelIndex + 2, firstParam);
            }
        }
    } else if (QString("vib").contains(code)) {
        TokenRanges sourceRanges;
        tokenize(card.text, false, nullptr, &sourceRanges);
        item.value = expressionText(card.text, sourceRanges, afterNodes, tokens.size());
        static const QRegularExpression waveform(
            R"(^(pulse|sine|sin|exp|pwl|sffm|am|trnoise|trrandom)\()",
            QRegularExpression::CaseInsensitiveOption);
        if (code != 'b' && tokens.size() == afterNodes + 1 &&
            !waveform.match(at(tokens, afterNodes)).hasMatch()) item.scalar = at(tokens, afterNodes);
        if (code != 'b' && key(at(tokens, afterNodes)) == "dc" && tokens.size() > afterNodes + 1)
            item.scalar = tokens[afterNodes + 1];
        if (code == 'b' && ltspice()) {
            static const QRegularExpression behavioral(
                R"(^([vipr])\s*=\s*\S)", QRegularExpression::CaseInsensitiveOption);
            const auto match = behavioral.match(item.value);
            if (!match.hasMatch()) { reject(); return; }
            static const QHash<QString, QPair<QString, QString>> forms{
                {"v", {"voltage_expression", "Behavioral voltage source"}},
                {"i", {"current_expression", "Behavioral current source"}},
                {"p", {"power_expression", "Behavioral power device"}},
                {"r", {"resistance_expression", "Behavioral resistor"}}};
            const auto form = forms.value(key(match.captured(1)));
            item.valueForm = form.first;
            item.typeLabel = form.second;
            item.complete = false;
            note("behavioral_expression_preserved", "Runtime expression retained as written for " + ident + '.', card);
        }
        firstParam = fields.size(); // Source function/behavioral arguments are opaque.
    } else if (code == 'k' || code == 'f' || code == 'h') {
        const qsizetype count = code == 'k' ? 2 : 1;
        if (firstParam <= afterNodes + count || key(at(fields, afterNodes)).startsWith("poly")) {
            reject();
            return;
        }
        item.controls = fields.mid(afterNodes, count);
        item.scalar = expressionText(card.text, ranges, afterNodes + count, firstParam);
        item.value = item.scalar;
    } else {
        if (QString("eg").contains(code) &&
            (key(at(fields, 3)).startsWith("poly") ||
             QSet<QString>{"value", "table", "laplace", "freq", "="}.contains(key(at(fields, 3))))) {
            reject();
            return;
        }
        if (afterNodes == firstParam && QString("rcl").contains(code) &&
            key(at(fields, firstParam)) == QString(code) && at(fields, firstParam + 1) == "=") {
            const auto values = assignments(card.text, fields, ranges, firstParam, parametersComplete);
            if (!values.empty()) {
                item.scalar = values.front().expression;
                item.value = item.scalar;
                firstParam = assignmentStart(fields, firstParam + 2);
            }
        } else if (firstParam > afterNodes) {
            item.value = expressionText(card.text, ranges, afterNodes, firstParam);
            item.scalar = item.value;
            if (QString("rcl").contains(code) && firstParam == afterNodes + 2 &&
                couldBeModel(at(fields, afterNodes + 1))) {
                item.scalar = fields[afterNodes];
                item.reference = fields[afterNodes + 1];
                item.referenceKind = "model";
            }
        }
    }
    if (fields.size() < afterNodes || (item.value.isEmpty() && item.reference.isEmpty())) {
        reject();
        return;
    }
    item.nodes = fields.mid(1, afterNodes - 1);
    for (const auto& name : item.nodes) {
        if (name.isEmpty() || name.contains(QRegularExpression("[={}()\\s]"))) {
            reject();
            return;
        }
    }
    if (firstParam < fields.size())
        item.parameters = assignments(card.text, fields, ranges, firstParam, parametersComplete);
    if (!parametersComplete) {
        item.complete = false;
        note("instance_parameters", "Part of the instance parameter syntax was retained as text.", card);
    }
    if (scope().identifiers.contains(key(item.identifier)))
        note("duplicate_component", "Duplicate component identifier within this scope.", card);
    scope().identifiers.insert(key(item.identifier));
    record(card, "component", scopeId, item.complete ? "recognized" : "partial", lineId("c:", card.first));
    components_.push_back(std::move(item));
}

std::optional<double> Netlist::evaluate(const QString& expression, const QString& scopeId, int depth) {
    if (depth >= 64 || expression.isEmpty()) return {};
    const Expression::Lookup lookup = [&](const QString& name) -> std::optional<double> {
        QString current = scopeId;
        while (!current.isEmpty()) {
            const auto& home = scope(current);
            const auto matches = home.parameters.constFind(name);
            if (matches != home.parameters.cend())
                return matches->size() == 1 ? resolveParameter(matches->front(), depth + 1) : std::nullopt;
            current = home.parent;
        }
        return {};
    };
    return Expression(expression, lookup).evaluate();
}

std::optional<double> Netlist::resolveParameter(std::size_t index, int depth) {
    if (depth >= 64) return {};
    auto& parameter = parameters_[index];
    if (parameter.result == 2) return parameter.value;
    if (parameter.result == 1) return {}; // Dependency cycle.
    parameter.result = 1;
    const auto& matches = scope(parameter.scope).parameters.constFind(key(parameter.name));
    if (matches->size() == 1) parameter.value = evaluate(parameter.expression, parameter.scope, depth);
    parameter.result = 2;
    return parameter.value;
}

QString Netlist::definition(const QString& scopeId, const QString& kind, const QString& name) const {
    // Look up visible definitions without substituting a name from a sibling
    // scope or pretending a dependency's contents have already been loaded.
    QString current = scopeId;
    while (!current.isEmpty()) {
        const auto& home = scope(current);
        const auto it = home.definitions.constFind(kind + ':' + key(name));
        if (it != home.definitions.cend()) return it->size() == 1 ? it->front() : QString{};
        current = home.parent;
    }
    return {};
}

Node& Netlist::node(const QString& name, const QString& scopeId) {
    const QString normalized = key(name);
    const bool global = globalNames_.contains(normalized);
    const QString owner = global ? globalScope : scopeId;
    const QString id = "n:" + owner + ':' + normalized;
    const auto current = nodeIndex_.constFind(id);
    if (current != nodeIndex_.cend()) return nodes_[*current];
    nodeIndex_.insert(id, nodes_.size());
    nodes_.push_back({id, global ? globalNames_.value(normalized) : name, owner, {}});
    return nodes_.back();
}

QJsonArray Netlist::scopeRows() {
    QJsonArray rows;
    rows.append(QJsonObject{{"id", globalScope}, {"name", "Global"}, {"kind", "global"},
                            {"parent_scope_id", QJsonValue::Null}, {"ports", QJsonArray{}},
                            {"source", QJsonValue::Null}});
    for (const auto& home : scopes_) {
        QJsonArray ports;
        for (qsizetype i = 0; i < home.ports.size(); ++i) {
            const Node& pin = node(home.ports[i], home.id);
            ports.append(QJsonObject{{"position", i + 1}, {"name", home.ports[i]},
                                     {"node_id", pin.id}, {"id", home.id + ':' + QString::number(i + 1)}});
        }
        rows.append(QJsonObject{{"id", home.id}, {"name", home.name},
                                {"kind", home.parent.isEmpty() ? "circuit" : "subcircuit"},
                                {"parent_scope_id", nonempty(home.parent)}, {"ports", ports},
                                {"source", home.source.isEmpty() ? QJsonValue(QJsonValue::Null) : QJsonValue(home.source)}});
    }
    return rows;
}

QJsonArray Netlist::componentRows() {
    QJsonArray rows;
    for (const auto& item : components_) {
        const auto id = lineId("c:", item.card.first);
        QString referenceName = item.reference, referenceKind = item.referenceKind;
        QString scalar = item.scalar, expression = item.value;
        auto pins = item.nodes;
        auto roles = item.roles;
        auto target = referenceName.isEmpty() ? QString{} : definition(item.scope, referenceKind, referenceName);
        // A BJT's optional fourth node is distinguishable from its model
        // and area argument when the applicable model definition is visible.
        if (!item.alternateModel.isEmpty() && target.isEmpty()) {
            const auto alternate = definition(item.scope, "model", item.alternateModel);
            if (alternate.isEmpty()) {
                note("ambiguous_bjt_substrate", "The optional substrate terminal could not be distinguished "
                     "from the model and instance arguments.", item.card);
            } else {
                pins.append(referenceName);
                roles.append("substrate");
                target = alternate;
                referenceName = item.alternateModel;
                expression = item.alternateValue;
            }
        }
        if (referenceName.isEmpty() && (item.type == "resistor" || item.type == "capacitor" ||
            item.type == "inductor") && couldBeModel(scalar)) {
            const auto model = definition(item.scope, "model", scalar);
            if (!model.isEmpty()) {
                target = model;
                referenceName = scalar;
                referenceKind = "model";
                scalar.clear();
                expression.clear();
            }
        }
        const bool subcircuit = referenceKind == "subcircuit";
        bool matchPorts = false;
        if (!referenceName.isEmpty() && target.isEmpty()) {
            note("unresolved_definition", "No unique local " + referenceKind +
                 " definition for " + referenceName + '.', item.card);
        }
        if (subcircuit && !target.isEmpty()) {
            matchPorts = item.nodes.size() == scope(target).ports.size();
            if (!matchPorts) note("port_count", "Instance pin count differs from " + item.reference +
                                  "'s formal port count.", item.card, true);
        }
        QJsonArray terminals;
        for (qsizetype i = 0; i < pins.size(); ++i) {
            Node& connection = node(pins[i], item.scope);
            const auto pin = id + ':' + QString::number(i + 1);
            connection.connections.append(QJsonObject{{"component_id", id}, {"terminal_id", pin},
                                                       {"position", i + 1}});
            terminals.append(QJsonObject{{"id", pin}, {"position", i + 1},
                                         {"role", nonempty(roles.value(i))},
                                         {"node_name", pins[i]}, {"node_id", connection.id},
                                         {"definition_port_id", matchPorts ? QJsonValue(target + ':' + QString::number(i + 1))
                                                                           : QJsonValue(QJsonValue::Null)}});
        }
        QJsonArray arguments;
        for (const auto& parameter : item.parameters) {
            const auto value = evaluate(parameter.expression, item.scope);
            if (!value) {
                ++unresolvedValues_;
                note("unresolved_instance_parameter", "Instance parameter expression retained: " +
                     parameter.name + '.', item.card);
            }
            arguments.append(QJsonObject{{"name", parameter.name}, {"expression", parameter.expression},
                                          {"number", number(value)}, {"unit", QJsonValue::Null}});
        }
        const auto value = evaluate(scalar, item.scope);
        if (!scalar.isEmpty() && !value) {
            ++unresolvedValues_;
            note("unresolved_component_value", "Component value expression retained: " +
                 item.identifier + '.', item.card);
        }
        QJsonValue reference(QJsonValue::Null);
        if (!referenceName.isEmpty())
            reference = QJsonObject{{"kind", referenceKind}, {"name", referenceName},
                                    {"definition_id", nonempty(target)}};
        QJsonValue electricalValue(QJsonValue::Null);
        if (!expression.isEmpty()) {
            QJsonObject valueRecord{{"expression", expression}, {"scalar_expression", nonempty(scalar)},
                                           {"number", number(value)}, {"unit", value ? nonempty(item.unit)
                                                                                     : QJsonValue(QJsonValue::Null)},
                                           {"evaluation", value ? (item.scope == mainScope ? "static" : "definition_defaults") :
                                               (scalar.isEmpty() ? "opaque" : "unresolved")}};
            if (!item.valueForm.isEmpty()) valueRecord.insert("form", item.valueForm);
            electricalValue = valueRecord;
        }
        rows.append(QJsonObject{{"id", id}, {"identifier", item.identifier}, {"type", item.type},
                                {"type_label", item.typeLabel},
                                {"scope_id", item.scope}, {"terminals", terminals},
                                {"value", electricalValue}, {"reference", reference},
                                {"parameters", arguments}, {"control_references", QJsonArray::fromStringList(item.controls)},
                                {"source", span(item.card)}});
    }
    return rows;
}

QJsonArray Netlist::parameterRows() {
    QJsonArray rows;
    for (std::size_t i = 0; i < parameters_.size(); ++i) {
        const auto value = resolveParameter(i, 0);
        const auto& parameter = parameters_[i];
        if (!value) {
            ++unresolvedParameters_;
            const Card origin{parameter.source["first_line"].toInt(),
                              parameter.source["last_line"].toInt(), {}, {}};
            note("unresolved_parameter", "Parameter expression retained: " + parameter.name + '.', origin);
        }
        rows.append(QJsonObject{{"id", parameter.id}, {"name", parameter.name},
                                {"scope_id", parameter.scope == mainScope ? globalScope : parameter.scope},
                                {"declaration", parameter.declaration}, {"expression", parameter.expression},
                                {"number", number(value)}, {"unit", QJsonValue::Null},
                                {"evaluation", value ? (parameter.scope == mainScope ? "static" : "definition_defaults")
                                                     : "unresolved"},
                                {"source", parameter.source}});
    }
    return rows;
}

QJsonObject Netlist::parse() {
    if (original_.isEmpty() || original_.contains('\0'))
        throw std::runtime_error("Select a nonempty plain-text SPICE netlist.");
    QStringDecoder decoder(QStringDecoder::Utf8, QStringConverter::Flag::ConvertInitialBom);
    QString text = decoder(original_);
    const bool utf8 = !decoder.hasError() && text.toUtf8() == original_;
    if (!utf8) {
        text = QString::fromLatin1(original_);
        note("source_encoding", "Source is displayed as ISO-8859-1. The original bytes are preserved.",
             {1, 1, {}, {}});
    }
    // Normalize line separators for the parser and GUI, not for the saved source.
    text.replace("\r\n", "\n");
    text.replace('\r', '\n');
    const auto input = cards(text);
    if (input.isEmpty()) throw std::runtime_error("The SPICE netlist contains no statements.");
    identifyDialect(input);
    for (const auto& card : input) {
        if (card.kind == "comment") {
            record(card, "comment", scope().id, "comment");
            continue;
        }
        bool balanced = true;
        const auto tokens = tokenize(card.text, false, &balanced);
        if (tokens.isEmpty()) continue;
        const QString name = key(tokens.front());
        if (card.kind == "orphan" || !balanced || ended_) {
            if (name.startsWith('.') || control_)
                command(card, tokens.front(), card.text.mid(tokens.front().size()).trimmed(),
                        scope().id, "preserved");
            else record(card, "unsupported", scope().id, "preserved");
            note("uninterpreted_statement", ended_ ? "Statement after .end was retained as text." :
                 "Orphan continuation or unbalanced expression was retained as text.", card);
            continue;
        }
        if (control_ || library_ || conditional_) {
            if (control_ && name == ".endc") control_ = false;
            else if (library_ && name == ".endl") library_ = false;
            else if (conditional_) {
                if (name == ".if") ++conditional_;
                if (name == ".endif") --conditional_;
            }
            command(card, tokens.front(), card.text.mid(tokens.front().size()).trimmed(),
                    scope().id, "preserved");
            continue;
        }
        if (name.startsWith('.')) {
            directive(card, tokens);
        } else {
            // Accept common titleless decks while keeping traditional first
            // line title cards. A leading conventional designator plus digit
            // or underscore and at least two operands denotes an instance.
            static const QRegularExpression firstDevice("^[a-z][^ \\t]*[0-9_]", QRegularExpression::CaseInsensitiveOption);
            if (card.first == 1 && (tokens.size() < 3 || !firstDevice.match(tokens.front()).hasMatch())) {
                title_ = card.text;
                record(card, "title", mainScope, "title");
            } else device(card, tokens);
        }
    }
    if (stack_.size() > 1 || control_ || library_ || conditional_)
        note("unclosed_scope", "A subcircuit or inert block has no closing directive.", input.last(), true);
    if (recognized_ == 0) note("no_interpreted_statements", "No electrical or directive statements were interpreted.", input.last());
    // Resolve named globals and forward definitions only after collecting the
    // complete deck. In particular, identical local names remain distinct.
    auto names = globalNames_.keys();
    names.sort();
    for (const auto& name : names)
        if (name != "0") node(globalNames_.value(name), globalScope);
    const auto scopes = scopeRows();
    const auto components = componentRows();
    const auto parameters = parameterRows();
    QJsonArray nodes;
    for (const auto& net : nodes_)
        nodes.append(QJsonObject{{"id", net.id}, {"name", net.name}, {"scope_id", net.scope},
                                 {"connections", net.connections}});
    const auto summary = QJsonObject{{"state", preserved_ || warnings_ || errors_ ? "partial" : "complete"},
        {"recognized", recognized_}, {"preserved", preserved_}, {"unresolved_parameters", unresolvedParameters_},
        {"unresolved_values", unresolvedValues_}, {"missing_dependencies", missing_}, {"warnings", warnings_},
        {"errors", errors_}, {"components", components.size()}, {"nodes", nodes.size()},
        {"parameters", parameters.size()}, {"subcircuits", static_cast<int>(scopes_.size() - 1)}};
    auto source = QJsonObject{{"filename", QFileInfo(originalFile_).fileName()},
        {"format", "spice"}, {"dialect", ltspice() ? QJsonValue("LTspice") : QJsonValue(QJsonValue::Null)},
        {"encoding", utf8 ? "UTF-8" : "ISO-8859-1"},
        {"sha256", QString::fromLatin1(QCryptographicHash::hash(original_, QCryptographicHash::Sha256).toHex())},
        {"original_base64", QString::fromLatin1(original_.toBase64())}};
    if (ltspice()) source.insert("dialect_origin", dialectOrigin_);
    if (!generator_.isEmpty()) source.insert("generator", generator_);
    return {{"schema", "gxtxt.electrical_netlist.v1"}, {"version", 1}, {"source", source},
            {"title", nonempty(title_)}, {"scopes", scopes}, {"nodes", nodes}, {"components", components},
            {"parameters", parameters}, {"models", models_}, {"commands", commands_},
            {"dependencies", dependencies_}, {"dataset_references", QJsonArray{}},
            {"statements", statements_}, {"diagnostics", diagnostics_}, {"summary", summary}};
}

QByteArray readSource(const QString& path) {
    if (!QFileInfo(path).isFile()) throw std::runtime_error("Select a regular SPICE source file.");
    QFile input(path);
    if (!input.open(QIODevice::ReadOnly)) throw std::runtime_error("Could not read the SPICE source.");
    const auto bytes = input.read(sourceLimit + 1);
    auto header = QString::fromUtf8(bytes.left(65536));
    if (header.startsWith(QChar(0xfeff))) header.remove(0,1);
    header = header.trimmed();
    static const QRegularExpression sexpr(R"gx(\A\(\s*export\s+\(\s*version\b[\s\S]*?\(\s*tool\s+"(?:Eeschema|KiCad))gx");
    static const QRegularExpression xml(R"gx(\A(?:<\?xml[^>]*>\s*)?<export\b[\s\S]*?<tool>\s*(?:Eeschema|KiCad))gx");
    if (sexpr.match(header).hasMatch() || xml.match(header).hasMatch())
        throw std::runtime_error("This is a KiCad connectivity netlist. Select PCB and CAD Netlist Import.");

    if (input.error() != QFileDevice::NoError) throw std::runtime_error("Could not read the complete SPICE source.");
    if (bytes.size() > sourceLimit) throw std::runtime_error("Netlist exceeds 1 MiB.");
    return bytes;
}
} // namespace

int main(int argc, char** argv) {
    int start = 1;
    bool forceLtspice = false;
    if (argc > 2 && QByteArray(argv[1]) == "--dialect") {
        const QByteArray mode(argv[2]);
        if (mode != "auto" && mode != "ltspice") {
            std::fputs("Use --dialect auto or ltspice.\n", stderr);
            return 2;
        }
        forceLtspice = mode == "ltspice";
        start = 3;
    }
    if (argc - start != 2 && argc - start != 3) {
        std::fputs("Usage: spice-netlist [--dialect auto|ltspice] SOURCE ORIGINAL_PATH [OUTPUT]\n", stderr);
        return 2;
    }
    try {
        const auto path = QString::fromLocal8Bit(argv[start]);
        const auto document = Netlist(readSource(path), QString::fromLocal8Bit(argv[start + 1]), forceLtspice).parse();
        const auto serialized = QJsonDocument(document).toJson(QJsonDocument::Compact);
        if (serialized.size() > datasetLimit) throw std::runtime_error("Structured netlist exceeds 8 MiB.");
        if (argc - start == 3) {
            QFile output(QString::fromLocal8Bit(argv[start + 2]));
            if (!output.open(QIODevice::WriteOnly | QIODevice::NewOnly))
                throw std::runtime_error("Could not create the staged Netlist Dataset.");
            if (output.write(serialized) != serialized.size() || !output.flush())
                throw std::runtime_error("Could not finish the staged Netlist Dataset.");
        }
        // Inspection and import share a parser. Only a small metadata receipt
        // crosses the acquisition callback transport.
        const auto source = document.value("source").toObject();
        const QJsonObject report{{"source", source.value("filename")}, {"dialect", source.value("dialect")},
                                 {"summary", document.value("summary")}};
        const auto receipt = QJsonDocument(report).toJson(QJsonDocument::Compact);
        std::fwrite(receipt.constData(), 1, receipt.size(), stdout);
        std::fputc('\n', stdout);
        return 0;
    } catch (const std::exception& error) {
        std::fprintf(stderr, "%s\n", error.what());
        return 1;
    }
}
