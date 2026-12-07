// SPDX-License-Identifier: GPL-3.0-only
// This parser runs in the RAW worker and shares its bounded text decoder.
namespace log_reader {

const auto insensitive = QRegularExpression::CaseInsensitiveOption;
const QString numeric = QStringLiteral(R"([+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)");

QJsonValue number(const QString &text)
{
    bool ok = false;
    const auto value = text.toDouble(&ok);
    return ok && std::isfinite(value) ? QJsonValue(value) : QJsonValue();
}

struct Directive {
    QString text;
    QString expression;
    QString analysis;
    int line;
};

QHash<QString, Directive> directives(QString source)
{
    source.replace("\r\n", "\n").replace('\r', '\n');
    const auto lines = source.split('\n');
    const QRegularExpression statement(R"(^\s*\.(?:meas|measure)\s+(?:(tran|ac|dc|op|noise)\s+)?(\S+)\s+(.+)$)", insensitive);
    QHash<QString, Directive> results;
    QSet<QString> duplicates;
    int depth = 0;
    for (qsizetype i = 0; i < lines.size(); ++i) {
        const auto first = int(i + 1);
        auto line = lines[i].trimmed();
        if (line.startsWith(".subckt ", Qt::CaseInsensitive)) ++depth;
        if (line.startsWith(".ends", Qt::CaseInsensitive)) depth = std::max(0, depth - 1);
        if (depth) continue;
        while (i + 1 < lines.size() && lines[i + 1].trimmed().startsWith('+'))
            line += ' ' + lines[++i].trimmed().mid(1).trimmed();
        const auto match = statement.match(line);
        if (!match.hasMatch()) continue;
        const auto name = match.captured(2).toLower();
        if (results.contains(name)) duplicates.insert(name);
        results[name] = {line, match.captured(3), match.captured(1).toLower(), first};
    }
    for (const auto &name : duplicates) results.remove(name);
    return results;
}

QString measureUnit(const QString &expression, const QString &analysis)
{
    // Only assign dimensions for a simple named voltage/current or its
    // integral. Expressions involving arithmetic may have different units.
    const QRegularExpression simple(R"(^\s*(?:(MAX|MIN|AVG|RMS|PP|FIND|INTEG)\s+)?([VI])\([\w:.]+(?:,[\w:.]+)?\)(?:\s+(?:FROM|TO|AT|WHEN)\b.*)?\s*$)", insensitive);
    if (analysis == "noise") {
        // LTspice .MEAS NOISE INTEG integrates squared ASD and reports its
        // square root. Direct density measurements retain the ASD unit.
        const QRegularExpression integrated(R"(^\s*INTEG(?:\s+|\(\s*)([VI])\([\w:.]+(?:,[\w:.]+)?\)\s*\)?(?:\s+(?:FROM|TO)\b.*)?\s*$)", insensitive);
        const auto integral = integrated.match(expression);
        if (integral.hasMatch()) return integral.captured(1).compare("V", Qt::CaseInsensitive) == 0 ? "V" : "A";
        const auto density = simple.match(expression);
        if (!density.hasMatch() || density.captured(1).compare("INTEG", Qt::CaseInsensitive) == 0) return {};
        return density.captured(2).compare("V", Qt::CaseInsensitive) == 0 ? "V/sqrt(Hz)" : "A/sqrt(Hz)";
    }
    const auto match = simple.match(expression);
    if (!match.hasMatch()) return {};
    if (match.captured(1).compare("INTEG", Qt::CaseInsensitive) == 0) return {};
    return match.captured(2).compare("V", Qt::CaseInsensitive) == 0 ? "V" : "A";
}

QJsonObject diagnostic(int line, const QString &category, const QString &message)
{
    return {{"line", line}, {"category", category}, {"text", message}};
}

QJsonObject parse(QString source, const QString &netlist, bool noiseHint)
{
    if (source.isEmpty()) return {};
    source.replace("\r\n", "\n").replace('\r', '\n');
    const auto catalog = directives(netlist);
    QJsonObject general;
    QJsonArray steps, measurements, diagnostics;
    int preserved = 0;
    QString block, blockExpression;
    QStringList columns;
    const QRegularExpression program(R"(^\s*LTspice\b)", insensitive);
    const QRegularExpression fields(R"(^\s*([^:=]+)\s*[:=]\s*(.*)$)");
    const QRegularExpression stepLine(R"(^\s*\.step\s+(.*)$)", insensitive);
    const QRegularExpression assignment(R"((\S+?)\s*=\s*(\{[^}]*\}|"[^"]*"|\S+))");
    const QRegularExpression blockLine(R"(^\s*Measurement:\s*([^\s:]+)\s*(.*)$)", insensitive);
    const QRegularExpression point("^(" + numeric + R"()(?:\s|$))");
    const QRegularExpression pair(R"(^\(\s*()" + numeric + R"()\s*(dB)?\s*,\s*()" + numeric + R"()\s*(°|deg)?\s*\))", insensitive);
    const QRegularExpression stepHeading(R"(^step\b)", insensitive);
    const QRegularExpression measureExpression(R"(^(MAX|MIN|AVG|RMS|INTEG|FIND|PARAM|PP|TRIG)\b)", insensitive);
    const QRegularExpression simpleMeasurement(R"(^([^\s:=]+)\s*:\s*(.*?)\s*=\s*(.*)$)");
    const QRegularExpression bareMeasurement(R"(^([A-Za-z_][\w.]*)\s*=\s*(.+)$)");
    const QRegularExpression triggerExpression(R"(^TRIG\b)", insensitive);
    const QRegularExpression failed(R"(^\s*(?:Measurement\s+["']?([^\s"']+)["']?\s+(?:failed|FAIL'ed)|([^\s:]+)\s*:\s*(?:FAIL'ed|failed)|Measurement\s+["']?([^\s"']+)["']?\s+FAIL'd))", insensitive);
    const QRegularExpression interval("\\b(FROM|TO|at)\\s*(?:=)?\\s*(" + numeric + ")", insensitive);
    auto add = [&](const QString &identifier, int step, const QString &rawValue, const QString &echo,
                   const QString &conditions, int line, bool failure) {
        const auto entry = catalog.value(identifier.toLower());
        QString expression = entry.expression.isEmpty() ? echo : entry.expression;
        QJsonArray dependencies;
        const QRegularExpression words(R"((?<![\w.])[A-Za-z_][\w.]*(?![\w.]))");
        auto iterator = words.globalMatch(expression);
        QSet<QString> found;
        while (iterator.hasNext()) {
            const auto token = iterator.next().captured().toLower();
            if (token != identifier.toLower() && catalog.contains(token) && !found.contains(token)) {
                dependencies.append(token);
                found.insert(token);
            }
        }
        const auto valueMatch = point.match(rawValue.trimmed());
        const auto pairMatch = pair.match(rawValue.trimmed());
        QJsonValue value, secondary;
        QString analysis = entry.analysis;
        // An associated Noise RAW can identify the reserved noise trace
        // names even when the original .MEAS directive is unavailable.
        const QRegularExpression noiseTrace(R"(\b[VI]\((?:inoise|onoise)\))", insensitive);
        if (analysis.isEmpty() && noiseHint && noiseTrace.match(expression).hasMatch()) analysis = "noise";
        QString unit = measureUnit(expression, analysis), secondaryUnit, representation = "scalar";
        if (triggerExpression.match(expression).hasMatch()) {
            if (entry.analysis == "tran") unit = "s";
            else if (analysis == "ac" || analysis == "noise") unit = "Hz";
        }
        if (!failure && pairMatch.hasMatch()) {
            value = number(pairMatch.captured(1));
            secondary = number(pairMatch.captured(3));
            if (!pairMatch.captured(4).isEmpty()) {
                representation = "polar";
                secondaryUnit = "deg";
                if (!pairMatch.captured(2).isEmpty()) unit = "dB";
            } else {
                representation = "rectangular";
                secondaryUnit = unit;
            }
        } else if (!failure && valueMatch.hasMatch()) {
            value = number(valueMatch.captured(1));
        }
        QJsonObject limits;
        auto matches = interval.globalMatch(conditions);
        while (matches.hasNext()) {
            const auto match = matches.next();
            limits[match.captured(1).toLower()] = number(match.captured(2));
        }
        measurements.append(QJsonObject{{"name", identifier}, {"step", step}, {"value", value},
            {"status", failure ? "Failed" : value.isDouble() ? "Calculated" : "Preserved as reported"},
            {"expression", expression}, {"directive", entry.text}, {"netlist_line", entry.line},
            {"analysis", analysis}, {"unit", unit}, {"reported", rawValue}, {"representation", representation},
            {"secondary", secondary}, {"secondary_unit", secondaryUnit},
            {"conditions", conditions}, {"limits", limits}, {"dependencies", dependencies}, {"log_line", line}});
    };
    int lineNumber = 0;
    for (const auto &original : source.split('\n')) {
        ++lineNumber;
        const auto line = original.trimmed();
        if (line.isEmpty()) {block.clear(); columns.clear(); continue;}
        if (program.match(line).hasMatch()) {general["program"] = line; continue;}
        const auto stepMatch = stepLine.match(line);
        if (stepMatch.hasMatch()) {
            QJsonObject parameters;
            auto iterator = assignment.globalMatch(stepMatch.captured(1));
            while (iterator.hasNext()) {
                const auto match = iterator.next();
                const auto token = match.captured(2);
                parameters[match.captured(1)] = QJsonObject{{"expression", token}, {"value", number(token)}};
            }
            steps.append(QJsonObject{{"index", steps.size() + 1}, {"parameters", parameters}, {"original", line}});
            continue;
        }
        const auto blockMatch = blockLine.match(line);
        if (blockMatch.hasMatch()) {
            block = blockMatch.captured(1);
            blockExpression = blockMatch.captured(2);
            columns.clear();
            continue;
        }
        const auto failure = failed.match(line);
        if (failure.hasMatch()) {
            const auto name = failure.captured(1) + failure.captured(2) + failure.captured(3);
            add(name, 0, line, {}, {}, lineNumber, true);
            diagnostics.append(diagnostic(lineNumber, "Failed measurement", line));
            continue;
        }
        if (!block.isEmpty()) {
            if (stepHeading.match(line).hasMatch()) {
                columns = line.split(whitespace, Qt::SkipEmptyParts);
                if (columns.size() > 1 && blockExpression.isEmpty()) blockExpression = columns[1];
                continue;
            }
            const auto cells = line.split(whitespace, Qt::SkipEmptyParts);
            bool ok = false;
            const auto step = cells.value(0).toInt(&ok);
            if (ok && step > 0 && cells.size() > 1) {
                QString conditions;
                for (qsizetype i = 2; i < std::min(columns.size(), cells.size()); ++i)
                    conditions += columns[i] + ' ' + cells[i] + ' ';
                const auto outcome = cells.mid(1).join(' ');
                const bool failure = outcome.contains("fail", Qt::CaseInsensitive);
                add(block, step, cells[1], blockExpression, conditions.trimmed(), lineNumber, failure);
                if (failure) diagnostics.append(diagnostic(lineNumber, "Failed measurement", line));
                continue;
            }
            block.clear();
        }
        const auto lower = line.toLower();
        QString category;
        if (lower.contains("warning")) category = "Warning";
        else if (lower.contains("error") || lower.contains("fatal")) category = "Error";
        else if (lower.contains("converg") || lower.contains("singular") || lower.contains("gmin")) category = "Convergence";
        else if (lower.contains("iteration") || lower.contains("rejected") || lower.contains("time point")) category = "Solver statistics";
        if (!category.isEmpty()) {
            diagnostics.append(diagnostic(lineNumber, category, line));
            continue;
        }
        const auto field = fields.match(line);
        const auto key = field.captured(1).trimmed().toLower();
        if (field.hasMatch() && (key == "circuit" || key == "start time" || key == "solver" ||
            key == "total elapsed time" || key == "threads" || key == "tnom" || key == "temp" ||
            key == "method" || key == "elapsed time" || key == "maximum thread count" || key == "options")) {
            general[key] = field.captured(2);
            if (key != "circuit" && key != "start time") diagnostics.append(diagnostic(lineNumber, "Execution", line));
            continue;
        }
        const auto measurement = simpleMeasurement.match(line);
        if (measurement.hasMatch() && (point.match(measurement.captured(3)).hasMatch() ||
            catalog.contains(measurement.captured(1).toLower()) || measureExpression.match(measurement.captured(2)).hasMatch())) {
            add(measurement.captured(1), 0, measurement.captured(3), measurement.captured(2),
                measurement.captured(3), lineNumber, false);
            continue;
        }
        // LTspice can write interval measurements as "name=value FROM ...",
        // with no colon or echoed expression. A directive or interval evidence
        // distinguishes these lines from other LOG key/value fields.
        const auto bare = bareMeasurement.match(line);
        if (bare.hasMatch() && point.match(bare.captured(2)).hasMatch() &&
            (catalog.contains(bare.captured(1).toLower()) || interval.match(bare.captured(2)).hasMatch())) {
            add(bare.captured(1), 0, bare.captured(2), {}, bare.captured(2), lineNumber, false);
            continue;
        }
        diagnostics.append(diagnostic(lineNumber, "Preserved only", line));
        ++preserved;
    }
    if (!general.contains("program") && steps.isEmpty() && measurements.isEmpty())
        fail("The selected LOG has no recognizable LTspice simulation records.");
    return {{"general", general}, {"steps", steps}, {"measurements", measurements},
            {"diagnostics", diagnostics}, {"preserved", preserved}};
}
} // namespace log_reader

QJsonObject parseLog(const QString &source, const QString &netlist, bool noiseHint)
{
    return log_reader::parse(source, netlist, noiseHint);
}
