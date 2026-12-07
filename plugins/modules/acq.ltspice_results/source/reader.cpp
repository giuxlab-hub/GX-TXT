// SPDX-License-Identifier: GPL-3.0-only
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QSet>
#include <QRegularExpression>
#include <QStringDecoder>
#include <QtEndian>

#include <algorithm>
#include <bit>
#include <cmath>
#include <cstring>
#include <exception>
#include <iostream>
#include <limits>
#include <memory>
#include <numbers>
#include <stdexcept>
#include <vector>
#include <sys/stat.h>

namespace {

[[noreturn]] void fail(const QString &message)
{
    throw std::runtime_error(message.toStdString());
}

const QRegularExpression whitespace(QStringLiteral("\\s+"));

QString decode(const QByteArray &bytes)
{
    if (bytes.startsWith("\xff\xfe") || (bytes.size() >= 2 && bytes[1] == '\0')) {
        return QStringDecoder(QStringDecoder::Utf16LE)(bytes);
    }
    if (bytes.startsWith("\xfe\xff") || (bytes.size() >= 2 && bytes[0] == '\0')) {
        return QStringDecoder(QStringDecoder::Utf16BE)(bytes);
    }
    QStringDecoder utf8(QStringDecoder::Utf8);
    const QString text = utf8(bytes);
    return utf8.hasError() ? QString::fromLatin1(bytes) : text;
}

QString readText(const QString &path)
{
    if (path.isEmpty()) return {};
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) fail("Cannot open " + path + ": " + file.errorString());
    // Text companions are bounded separately from the multi-gigabyte RAW data.
    constexpr qint64 limit = 64 * 1024 * 1024;
    if (file.size() > limit) fail("Text companion exceeds 64 MiB: " + path);
    return decode(file.readAll());
}

#include "log.hpp"

struct Quantity {
    QString name;
    QString physical;
    QString unit;
};

QString unitOf(const QString &physical)
{
    const static QHash<QString, QString> units{
        {"time", "s"}, {"frequency", "Hz"}, {"voltage", "V"},
        {"current", "A"}, {"device_current", "A"}, {"subckt_current", "A"},
        {"power", "W"}, {"resistance", "Ω"}, {"temperature", "°C"},
        {"capacitance", "F"}, {"inductance", "H"}
    };
    return units.value(physical.toLower());
}

struct Raw {
    QFile file;
    struct stat identity {};
    QJsonObject headers;
    std::vector<Quantity> quantities;
    QString analysis;
    qint64 count = 0;
    qint64 bytes = 0;
    qint64 offset = 0;
    qint64 record = 0;
    int sampleWidth = 0;
    int axisWidth = 0;
    bool complex = false;
    bool fast = false;
    bool stepped = false;
    bool axis = true;

    explicit Raw(const QString &path) : file(path)
    {
        if (!file.open(QIODevice::ReadOnly) || fstat(file.handle(), &identity) != 0 ||
            !S_ISREG(identity.st_mode)) fail("Cannot open binary RAW: " + path);
        bytes = file.size();
        readHeader();
    }

    // Reading the header never scans the numeric payload. UTF-16 headers and
    // ASCII headers both end immediately after the physical Binary: line.
    void readHeader()
    {
        const auto first = file.peek(6);
        const bool utf16 = first.startsWith("\xff\xfe") ||
                           (first.size() >= 2 && first[1] == '\0');
        const int stride = utf16 ? 2 : 1;
        bool variables = false;
        int declared = 0;
        while (file.pos() < 1024 * 1024) {
            QByteArray line;
            for (;;) {
                const auto ch = file.read(stride);
                if (ch.size() != stride) fail("RAW header ends before Binary:");
                line += ch;
                if (ch[0] == '\n') break;
                if (line.size() > 32768) fail("RAW header line exceeds 32 KiB");
            }
            const auto card = decode(line).remove(QChar(0xfeff)).trimmed();
            if (card == "Binary:") {
                offset = file.pos();
                break;
            }
            if (card == "Values:") fail("ASCII LTspice RAW files are unsupported; use a binary RAW export.");
            if (card == "Variables:") {variables = true; continue;}
            if (card.isEmpty()) continue;
            if (variables) {
                const auto tokens = card.split(whitespace);
                bool ok = false;
                const auto index = tokens.value(0).toInt(&ok);
                if (!ok || size_t(index) != quantities.size() || tokens.size() < 3)
                    fail("Malformed RAW quantity declaration: " + card);
                quantities.push_back({tokens[1], tokens[2], unitOf(tokens[2])});
            } else {
                const auto colon = card.indexOf(':');
                if (colon < 1) fail("Unrecognized RAW header: " + card);
                const auto key = card.left(colon);
                headers[key] = card.mid(colon + 1).trimmed();
                if (key == "No. Variables") declared = headers[key].toString().toInt();
                if (key == "No. Points") count = headers[key].toString().toLongLong();
            }
        }
        if (!offset || count < 1 || declared < 1 || size_t(declared) != quantities.size())
            fail("Missing or invalid RAW point and variable counts.");
        const auto plot = headers.value("Plotname").toString().toLower();
        if (plot == "transient analysis") analysis = "Transient";
        else if (plot == "ac analysis") analysis = "AC";
        else if (plot.startsWith("noise spectral density")) analysis = "Noise";
        else if (plot == "dc transfer characteristic" || plot == "dc sweep") analysis = "DC";
        else if (plot == "operating point") {analysis = "Operating point"; axis = false;}
        else fail("Unsupported LTspice plot type: " + plot);
        const auto flags = headers.value("Flags").toString().toLower().split(whitespace, Qt::SkipEmptyParts);
        complex = flags.contains("complex");
        fast = flags.contains("fastaccess");
        stepped = flags.contains("stepped");
        if (analysis == "Noise") {
            if (complex || quantities.front().physical.compare("frequency", Qt::CaseInsensitive) != 0)
                fail("Noise RAW requires real spectral densities on a frequency axis.");
            // LTspice uses voltage/current type names for amplitude spectral
            // densities. The gain column has its own transfer dimension.
            for (size_t i = 1; i < quantities.size(); ++i) {
                auto &q = quantities[i];
                const auto type = q.physical.toLower();
                if (q.unit == "V" || q.unit == "A") q.unit += "/sqrt(Hz)";
                else if (type == "gain") q.unit = "1";
                else if (type == "impedance") q.unit = "Ω";
                else if (type == "admittance" || type == "conductance") q.unit = "S";
                else q.unit.clear();
            }
        }
        if (flags.contains("real") == complex || (flags.contains("log") && analysis == "Transient"))
            fail("Unsupported LTspice RAW flags: " + flags.join(' '));
        for (const auto &flag : flags)
            if (!QStringList{"real", "complex", "forward", "log", "linear", "stepped", "fastaccess", "double", "nocompression"}.contains(flag))
                fail("Unsupported LTspice RAW flag: " + flag);

        // LTspice real transient/sweep records use an eight-byte coordinate and
        // four- or eight-byte ordinates. Complex records use two doubles.
        if (count > bytes - offset || (bytes - offset) % count != 0)
            fail("RAW binary size does not match the declared point count or contains an additional plot.");
        record = (bytes - offset) / count;
        if (complex) {
            axisWidth = sampleWidth = 16;
            if (record != 16LL * declared) fail("Unsupported complex RAW record size.");
        } else {
            axisWidth = axis ? 8 : 0;
            const auto traces = declared - (axis ? 1 : 0);
            if (record == axisWidth + 4LL * traces) sampleWidth = 4;
            else if (record == axisWidth + 8LL * traces) sampleWidth = 8;
            else if (!axis && record == 8 + 4LL * (declared - 1)) {
                // Some operating-point files give their first value the same
                // width as an independent coordinate. It remains an ordinate.
                axisWidth = 8;
                sampleWidth = 4;
            } else fail("Unsupported real RAW record size.");
        }
    }

    int width(int index) const {return index == 0 && axisWidth ? axisWidth : sampleWidth;}
    qint64 field(int index) const
    {
        return index == 0 ? 0 : width(0) + qint64(index - 1) * sampleWidth;
    }

    void checkIdentity() const
    {
        struct stat now {};
        if (fstat(file.handle(), &now) != 0 || now.st_size != identity.st_size ||
            now.st_mtim.tv_sec != identity.st_mtim.tv_sec || now.st_mtim.tv_nsec != identity.st_mtim.tv_nsec ||
            now.st_ctim.tv_sec != identity.st_ctim.tv_sec || now.st_ctim.tv_nsec != identity.st_ctim.tv_nsec)
            fail("RAW file changed while it was being read.");
    }

    QJsonObject describe() const
    {
        QJsonArray rows;
        for (size_t i = 0; i < quantities.size(); ++i) {
            const auto &quantity = quantities[i];
            const auto stored = width(int(i));
            const bool coordinate = i == 0 && axis;
            rows.append(QJsonObject{{"name", quantity.name}, {"physical", quantity.physical}, {"unit", quantity.unit},
                                    {"coordinate", coordinate}, {"output_bytes", stored==16 ? (coordinate ? 8 : 32) : stored}});
        }
        return {{"analysis", analysis}, {"available_samples", count}, {"raw_bytes", bytes},
                {"title", headers.value("Title")}, {"header", headers},
                {"stepped", stepped}, {"fast_access", fast}, {"complex", complex},
                {"has_axis", axis}, {"quantities", rows}};
    }
};

// Read one contiguous block, either whole interleaved records or just the
// requested range of each selected Fast Access column.
struct RawBlock {
    QByteArray records;
    std::vector<QByteArray> columns;
    const Raw &raw;

    RawBlock(Raw &input, qint64 first, int rows, const std::vector<int> &requested) : raw(input)
    {
        auto read = [&](qint64 position, qint64 size) {
            if (!input.file.seek(position)) fail("Cannot seek in RAW payload.");
            auto bytes = input.file.read(size);
            if (bytes.size() != size) fail("Truncated RAW payload.");
            return bytes;
        };
        if (raw.fast) {
            columns.resize(raw.quantities.size());
            for (const auto index : requested)
                columns[index] = read(raw.offset + raw.field(index) * raw.count + first * raw.width(index),
                                      qint64(rows) * raw.width(index));
        } else {
            records = read(raw.offset + first * raw.record, rows * raw.record);
        }
    }

    const char *at(int row, int column) const
    {
        return raw.fast ? columns[column].constData() + qint64(row) * raw.width(column) :
                          records.constData() + row * raw.record + raw.field(column);
    }
};

double readDouble(const char *p)
{
    return std::bit_cast<double>(qFromLittleEndian<quint64>(p));
}

struct ParameterList {
    QString name;
    QStringList expressions;
    std::vector<double> values;
};

std::vector<ParameterList> explicitParameterLists(QString netlist)
{
    const QRegularExpression directive(R"(^\.step\s+param\s+(\S+)\s+list\s+(.+)$)", log_reader::insensitive);
    const QRegularExpression value(R"(^()" + log_reader::numeric + R"()(meg|mil|[tgkmunpf])?$)",
                                   log_reader::insensitive);
    const QHash<QString, double> scale{{"", 1.0}, {"t", 1e12}, {"g", 1e9}, {"meg", 1e6}, {"k", 1e3},
                                     {"m", 1e-3}, {"mil", 25.4e-6}, {"u", 1e-6}, {"n", 1e-9},
                                     {"p", 1e-12}, {"f", 1e-15}};
    std::vector<ParameterList> lists;
    netlist.replace("\r\n", "\n").replace('\r', '\n');
    netlist.replace(QRegularExpression("\n[ \t]*\\+[ \t]*"), " ");
    for (const auto &card : netlist.split('\n')) {
        const auto line = card.section(';', 0, 0).trimmed();
        if (!line.startsWith(".step", Qt::CaseInsensitive)) continue;
        const auto match = directive.match(line);
        if (!match.hasMatch()) return {};
        ParameterList list{match.captured(1), match.captured(2).split(whitespace, Qt::SkipEmptyParts), {}};
        for (const auto &token : list.expressions) {
            const auto part = value.match(token);
            if (!part.hasMatch()) return {};
            bool ok = false;
            const double number = part.captured(1).toDouble(&ok) * scale.value(part.captured(2).toLower());
            if (!ok || !std::isfinite(number)) return {};
            list.values.push_back(number);
        }
        if (list.values.empty()) return {};
        lists.push_back(std::move(list));
    }
    return lists;
}

QJsonArray nestedOperatingPointSteps(Raw &raw, const QJsonArray &groups, const QString &netlist)
{
    // LTspice can write one LOG heading per outer step and one RAW row per
    // operating point. Associate the headings only when the netlist lists,
    // LOG group order, and saved inner parameter sequence all agree.
    const auto lists = explicitParameterLists(netlist);
    if (lists.size() != 2 || raw.complex || raw.count > 100000) return {};
    const auto &savedName = raw.quantities.front().name;
    const int innerIndex = lists[0].name.compare(savedName, Qt::CaseInsensitive) == 0 ? 0 : 1;
    const auto &inner = lists[innerIndex];
    const auto &outer = lists[1 - innerIndex];
    const auto groupSize = qint64(inner.values.size());
    if (inner.name.compare(savedName, Qt::CaseInsensitive) != 0 ||
        outer.name.compare(inner.name, Qt::CaseInsensitive) == 0 ||
        groupSize <= 1 || qsizetype(outer.values.size()) != groups.size() ||
        raw.count % groupSize || raw.count / groupSize != groups.size()) return {};
    for (qsizetype i = 0; i < groups.size(); ++i) {
        const auto parameters = groups[i].toObject().value("parameters").toObject();
        if (parameters.size() != 1 || parameters.keys().front().compare(outer.name, Qt::CaseInsensitive) != 0)
            return {};
        const auto logged = parameters.begin().value().toObject().value("value");
        const double nominal = outer.values[i];
        if (!logged.isDouble() || std::abs(logged.toDouble() - nominal) >
            8 * std::numeric_limits<double>::epsilon() * std::abs(nominal)) return {};
    }
    QJsonArray steps;
    const int width = raw.width(0);
    const auto blockSize = int(std::clamp<qint64>(4 * 1024 * 1024 / raw.record, 1, 32768));
    for (qint64 first = 0; first < raw.count; first += blockSize) {
        const auto count = int(std::min<qint64>(blockSize, raw.count - first));
        const RawBlock block(raw, first, count, {0});
        for (int row = 0; row < count; ++row) {
            const auto index = first + row;
            const auto item = index % groupSize;
            const auto p = block.at(row, 0);
            const double saved = width == 8 ? readDouble(p) : std::bit_cast<float>(qFromLittleEndian<quint32>(p));
            const double expected = inner.values[item];
            if (saved != (width == 8 ? expected : static_cast<float>(expected))) return {};
            auto step = groups[index / groupSize].toObject();
            auto parameters = step.value("parameters").toObject();
            parameters[inner.name] = QJsonObject{{"expression", inner.expressions[item]}, {"value", saved}};
            step["index"] = index + 1;
            step["parameters"] = parameters;
            step["association"] = "verified_raw_parameter_and_log_group";
            steps.append(step);
        }
    }
    return steps;
}

void writeAll(QFile &file, const QByteArray &data)
{
    if (file.write(data) != data.size()) fail("Could not write " + file.fileName() + ": " + file.errorString());
}

void progress(qint64 current, qint64 total)
{
    // Standard runnable acquisition worker protocol; only periodic progress
    // crosses stdout. The separate receipt has the actual output descriptors.
    std::cout << "[IMPORT] rows=" << current << " progress=" << (100.0 * current / total) << "%" << std::endl;
}

struct Run {
    qint64 first = 0;
    qint64 rows = 0;
    qint64 imported = 0;
    double initial = 0;
    double last = 0;
    double minDelta = std::numeric_limits<double>::infinity();
    double maxDelta = 0;
    long double sumDelta = 0;
    qint64 deltas = 0;
    qint64 duplicates = 0;
    qint64 previousRow = -2;
    double previousAxis = 0;
    QMap<int, qint64> histogram;
};

struct SamplingBucket {
    qint64 saved = 0;
    qint64 positive = 0;
    double first = 0;
    double last = 0;
    double minimum = std::numeric_limits<double>::infinity();
    double maximum = 0;
    long double sum = 0;

    void sample(double coordinate)
    {
        if (!saved) first = coordinate;
        last = coordinate;
        ++saved;
    }

    void interval(double delta)
    {
        minimum = std::min(minimum, delta);
        maximum = std::max(maximum, delta);
        sum += delta;
        ++positive;
    }
};

class WaveWriter {
public:
    QJsonArray schemas;
    qint64 rows = 0;
    explicit WaveWriter(const QString &out, const QString &prefix, const Raw &raw,
                        const std::vector<int> &selected, bool stepColumn, qint64 expectedRows)
        : capacity(int(std::clamp<qint64>(expectedRows, 1, 8192)))
    {
        auto add = [&](const QString &id, const QString &label, const QString &unit, const QString &type,
                       const QString &role, const QString &coordinate) {
            const QString name = prefix + id + ".bin";
            auto file = std::make_unique<QFile>(QDir(out).filePath(name));
            if (!file->open(QIODevice::WriteOnly | QIODevice::NewOnly)) fail("Cannot stage " + name);
            const int width = type == "float32" ? 4 : 8;
            columns.push_back({std::move(file), width, std::vector<char>(capacity * width)});
            schemas.append(QJsonObject{{"variable_id", id}, {"label", label}, {"unit", unit},
                                       {"dtype", type}, {"role", role}, {"coordinate", coordinate}, {"path", name}});
        };
        if (stepColumn) add("step", "Step", {}, "uint64", "step", {});
        for (const auto index : selected) {
            const auto &q = raw.quantities[index];
            const bool coordinate = raw.axis && index == 0;
            const auto id = coordinate ? QString("axis") : QString("q%1").arg(index);
            const auto role = coordinate ? (raw.analysis == "Transient" ? "time" :
                               (raw.analysis == "AC" || raw.analysis == "Noise") ? "frequency" : "coordinate") : "measure";
            const QString waveAxis = !coordinate && raw.axis ? "axis" : "";
            if (raw.width(index) == 16 && !coordinate) {
                add(id + "_real", q.name + " (real)", q.unit, "float64", role, waveAxis);
                add(id + "_imag", q.name + " (imaginary)", q.unit, "float64", role, waveAxis);
                add(id + "_magnitude", q.name + " (magnitude)", q.unit, "float64", role, waveAxis);
                add(id + "_phase", q.name + " (phase)", "deg", "float64", "phase", waveAxis);
            } else {
                add(id, q.name, q.unit, raw.width(index) == 4 ? "float32" : "float64", role, waveAxis);
            }
        }
    }

    void append(const RawBlock &block, int row, qint64 step, const std::vector<int> &selected, bool stepColumn)
    {
        size_t out = 0;
        const auto copy = [&](const char *bytes) {
            auto &column = columns[out++];
            std::memcpy(column.values.data() + pendingRows * column.width, bytes, column.width);
        };
        if (stepColumn) {
            const auto le = qToLittleEndian(quint64(step));
            copy(reinterpret_cast<const char *>(&le));
        }
        for (const auto index : selected) {
            const char *p = block.at(row, index);
            const auto width = block.raw.width(index);
            copy(p);
            // The complex axis in LTspice represents a real frequency; its
            // auxiliary lane is not an independent frequency coordinate.
            if (width == 16 && !(block.raw.axis && index == 0)) {
                copy(p + 8);
                const double real = readDouble(p);
                const double imag = readDouble(p + 8);
                for (const double value : {std::hypot(real, imag), std::atan2(imag, real) * (180 / std::numbers::pi)}) {
                    const auto le = qToLittleEndian(std::bit_cast<quint64>(value));
                    copy(reinterpret_cast<const char *>(&le));
                }
            }
        }
        ++rows;
        if (++pendingRows == capacity) flush();
    }

    void finish()
    {
        flush();
        for (auto &column : columns) {
            if (!column.file->flush()) fail("Could not finish " + column.file->fileName());
            column.file->close();
        }
    }

private:
    // Refill fixed blocks sequentially. RAW lanes and the typed handoff use
    // the same little-endian bytes, including special floating-point values.
    const int capacity;
    struct Column {
        std::unique_ptr<QFile> file;
        int width;
        std::vector<char> values;
    };
    std::vector<Column> columns;
    int pendingRows = 0;

    void flush()
    {
        if (!pendingRows) return;
        for (auto &column : columns) {
            const auto count = qint64(pendingRows) * column.width;
            if (column.file->write(column.values.data(), count) != count)
                fail("Could not write " + column.file->fileName() + ": " + column.file->errorString());
        }
        pendingRows = 0;
    }
};

std::vector<int> select(const Raw &raw, const QString &filter)
{
    std::vector<int> result;
    QStringList names;
    // Semicolons leave commas available inside differential node names.
    for (const auto &name : filter.split(';', Qt::SkipEmptyParts)) names.append(name.trimmed().toLower());
    for (size_t i = 0; i < raw.quantities.size(); ++i) {
        const auto name = raw.quantities[i].name.toLower();
        if (names.isEmpty() || (raw.axis && i == 0) || names.contains(name)) result.push_back(int(i));
    }
    for (const auto &name : names) {
        if (std::none_of(raw.quantities.begin(), raw.quantities.end(), [&](const auto &q) {return q.name.compare(name, Qt::CaseInsensitive) == 0;}))
            fail("Unknown quantity: " + name);
    }
    return result;
}

QJsonObject extract(Raw &raw, const QString &out, const QString &mode, const QString &filter,
                    const QString &steps, double lower, double upper, int loggedSteps)
{
    const bool final = mode == "final";
    const bool filtered = mode == "selected";
    if (!(mode == "full" || final || filtered)) fail("Unknown waveform import mode.");
    if (!raw.axis && (std::isfinite(lower) || std::isfinite(upper))) fail("This plot has no independent axis.");
    const auto selected = select(raw, filtered ? filter : QString{});
    if (selected.size() > (raw.complex ? 128U : 511U))
        fail("The selected RAW variables exceed the canonical column limit.");
    QSet<int> wanted;
    if (filtered) for (const auto &step : steps.split(QRegularExpression("[,; ]+"), Qt::SkipEmptyParts)) {
        bool ok = false;
        const int value = step.toInt(&ok);
        if (!ok || value < 1) fail("Step selections are positive, one-based indices.");
        wanted.insert(value);
    }
    const bool stepColumn = raw.stepped || loggedSteps > 1 || final || !raw.axis;
    const int blockSize = int(std::clamp<qint64>(4 * 1024 * 1024 / raw.record, 1, 32768));
    std::vector<Run> runs;
    const bool needsRuns = raw.stepped || loggedSteps > 1;
    auto axisAt = [&](const RawBlock &block, int row) {return raw.axis ? readDouble(block.at(row, 0)) : 0;};

    // Discover run boundaries from the saved coordinate, before applying
    // selections. A reset towards the first run's start is distinct from
    // equal neighbouring coordinates. Descending DC sweeps are supported.
    if (needsRuns && raw.axis) {
        double previous = 0;
        double firstAxis = 0;
        int direction = 0;
        for (qint64 first = 0; first < raw.count; first += blockSize) {
            const auto count = int(std::min<qint64>(blockSize, raw.count - first));
            const RawBlock block(raw, first, count, {0});
            for (int row = 0; row < count; ++row) {
                const double coordinate = axisAt(block, row);
                if (!std::isfinite(coordinate)) fail("Non-finite independent coordinate in stepped RAW.");
                if (runs.empty()) {
                    firstAxis = coordinate;
                    runs.emplace_back();
                } else {
                    if (!direction && coordinate != previous) direction = coordinate > previous ? 1 : -1;
                    const bool reversed = direction && direction * (coordinate - previous) < 0;
                    const double tolerance = 8 * std::numeric_limits<double>::epsilon() * std::max(std::abs(firstAxis), std::abs(coordinate));
                    if (reversed && std::abs(coordinate - firstAxis) <= tolerance) {
                        if (runs.size() >= 100000) fail("Too many recognizable RAW runs.");
                        runs.emplace_back().first = first + row;
                    }
                }
                ++runs.back().rows;
                previous = coordinate;
            }
        }
        if (loggedSteps > 0 && loggedSteps != int(runs.size()))
            fail("RAW run boundaries disagree with the LOG step count; leave the LOG unassociated to inspect RAW independently.");
        if (raw.stepped && runs.size() < 2 && loggedSteps != 1)
            fail("The stepped RAW does not provide recognizable coordinate resets.");
    } else if (needsRuns && !raw.axis) {
        if (raw.count > 100000 || (loggedSteps && loggedSteps != raw.count))
            fail("Operating-point row count does not match its run count.");
        for (qint64 i = 0; i < raw.count; ++i) {
            auto &run = runs.emplace_back();
            run.first = i;
            run.rows = 1;
        }
    } else {
        runs.emplace_back().rows = raw.count;
    }
    for (const auto step : wanted)
        if (step > int(runs.size())) fail(QString("Step %1 was not found.").arg(step));
    // Keep normal parametric runs in independent HDF5 tables. Very large
    // ensembles use one step-indexed table with contiguous exact row ranges.
    const bool separate = !final && runs.size() > 1 && (wanted.isEmpty() ? runs.size() : size_t(wanted.size())) <= 64;
    std::unique_ptr<WaveWriter> shared;
    if (!separate) shared = std::make_unique<WaveWriter>(out, QString{}, raw, selected, stepColumn,
                                                          final ? qint64(runs.size()) : raw.count);
    QJsonArray info;
    QJsonArray waves;
    qint64 imported = 0;
    for (size_t r = 0; r < runs.size(); ++r) {
        auto &run = runs[r];
        const int step = int(r + 1);
        const auto datasetStart = separate ? 0 : shared->rows;
        std::unique_ptr<WaveWriter> separateWriter;
        // Summarize the display distribution in a bounded number of
        // independent-axis intervals, without storing a second time vector.
        const auto bucketCount = raw.axis && !final && runs.size()<=1024 ?
            std::clamp<size_t>(4096 / runs.size(), 1, 128) : 0;
        std::vector<SamplingBucket> sampling(bucketCount);
        if (raw.axis) {
            run.initial = axisAt(RawBlock(raw, run.first, 1, {0}), 0);
            run.last = axisAt(RawBlock(raw, run.first + run.rows - 1, 1, {0}), 0);
        }
        if (!filtered || wanted.isEmpty() || wanted.contains(step)) {
            const auto samplingSpan = static_cast<long double>(run.last) - run.initial;
            double lastHistogramInterval = 0;
            qint64 *histogramCount = nullptr;
            if (separate) separateWriter = std::make_unique<WaveWriter>(
                out, QString("run%1-").arg(step), raw, selected, stepColumn, run.rows);
            auto &writer = separate ? *separateWriter : *shared;
            const auto end = run.first + run.rows;
            for (auto first = final ? end - 1 : run.first; first < end; first += blockSize) {
                const auto count = int(std::min<qint64>(blockSize, end - first));
                const RawBlock block(raw, first, count, selected);
                for (int row = 0; row < count; ++row) {
                    const double coordinate = axisAt(block, row);
                    if (filtered && (coordinate < lower || coordinate > upper)) continue;
                    writer.append(block, row, step, selected, stepColumn);
                    ++run.imported;
                    SamplingBucket *bucket = nullptr;
                    if (bucketCount && std::isfinite(coordinate)) {
                        const auto delta = static_cast<long double>(coordinate) - run.initial;
                        const auto ratio = samplingSpan == 0 ? 0 : std::clamp(delta/samplingSpan, 0.0L, 1.0L);
                        bucket = &sampling[std::min(bucketCount-1, size_t(ratio * bucketCount))];
                        bucket->sample(coordinate);
                    }
                    if (raw.axis && run.previousRow + 1 == first + row) {
                        const double delta = std::abs(coordinate - run.previousAxis);
                        if (delta > 0 && std::isfinite(delta)) {
                            run.minDelta = std::min(run.minDelta, delta);
                            run.maxDelta = std::max(run.maxDelta, delta);
                            run.sumDelta += delta;
                            ++run.deltas;
                            // Uniform runs revisit the same interval. Keep
                            // the original floating-point decade calculation
                            // when the exact interval differs.
                            if (delta != lastHistogramInterval) {
                                histogramCount = &run.histogram[int(std::floor(std::log10(delta)))];
                                lastHistogramInterval = delta;
                            }
                            ++*histogramCount;
                            if (bucket) bucket->interval(delta);
                        } else if (delta == 0) ++run.duplicates;
                    }
                    run.previousRow = first + row;
                    run.previousAxis = coordinate;
                }
                if ((first - run.first) / blockSize % 24 == 0) progress(first, raw.count);
            }
            if (separate) {
                writer.finish();
                if (writer.rows) {
                    waves.append(QJsonObject{{"step", step}, {"rows", writer.rows}, {"schemas", writer.schemas}});
                }
            }
            imported += run.imported;
        }
        QJsonObject item{{"step", step}, {"available", run.rows}, {"imported", run.imported}, {"start_row", datasetStart}};
        if (raw.axis) {
            item["axis_first"] = run.initial;
            item["axis_last"] = run.last;
        }
        if (run.deltas || run.duplicates) {
            QJsonArray bins;
            for (auto it = run.histogram.begin(); it != run.histogram.end(); ++it)
                bins.append(QJsonObject{{"decade", it.key()}, {"count", it.value()}});
            QJsonArray distribution;
            for (const auto &bin : sampling) {
                if (!bin.saved) continue;
                distribution.append(QJsonObject{{"first", bin.first}, {"last", bin.last}, {"count", bin.saved},
                    {"minimum", bin.positive ? QJsonValue(bin.minimum) : QJsonValue()},
                    {"maximum", bin.positive ? QJsonValue(bin.maximum) : QJsonValue()},
                    {"mean", bin.positive ? QJsonValue(double(bin.sum / bin.positive)) : QJsonValue()}});
            }
            item["sampling"] = QJsonObject{{"positive_intervals", run.deltas}, {"zero_intervals", run.duplicates},
                {"minimum", run.deltas ? QJsonValue(run.minDelta) : QJsonValue()},
                {"maximum", run.deltas ? QJsonValue(run.maxDelta) : QJsonValue()},
                {"mean", run.deltas ? QJsonValue(double(run.sumDelta / run.deltas)) : QJsonValue()},
                {"bins", bins}, {"distribution", distribution}};
        }
        info.append(item);
    }
    if (!imported) fail("Selection contains no saved samples.");
    if (shared) shared->finish();
    raw.checkIdentity();
    auto result = raw.describe();
    result["runs"] = info;
    result["rows"] = imported;
    if (shared) result["schemas"] = shared->schemas;
    if (separate) result["waves"] = waves;
    return result;
}

double bound(const QJsonObject &options, const QString &name, double fallback)
{
    const auto token = options.value(name).toString().trimmed();
    if (token.isEmpty()) return fallback;
    bool ok = false;
    const auto value = token.toDouble(&ok);
    if (!ok || !std::isfinite(value)) fail("Invalid selection bound: " + name);
    return value;
}

QString circuitIdentity(QString title)
{
    title = title.trimmed();
    if (title.startsWith('*')) title = title.mid(1).trimmed();
    title.replace('\\', '/');
    const QRegularExpression extension(R"(\.(asc|net|cir|spice)$)", QRegularExpression::CaseInsensitiveOption);
    if (!title.contains('/') || !title.contains(extension)) return {};
    return title.remove(extension).toCaseFolded();
}

} // namespace

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const auto a = app.arguments();
    try {
        if (a.size() != 7) fail("Usage: ltspice-results inspect|import RAW LOG NETLIST OUT OPTIONS_JSON");
        const auto operation = a[1];
        if (operation != "inspect" && operation != "import") fail("Unknown command.");
        QJsonParseError error{};
        const auto options = QJsonDocument::fromJson(a[6].toUtf8(), &error).object();
        if (error.error != QJsonParseError::NoError) fail("Invalid import options.");
        std::unique_ptr<Raw> raw;
        QString warning;
        const auto optionalRaw = options.value("optional_raw").toString() == "1";
        if (!a[2].isEmpty()) {
            try {raw = std::make_unique<Raw>(a[2]);}
            catch (const std::exception &reason) {
                if (!optionalRaw) throw;
                warning = QString::fromUtf8(reason.what());
            }
        }
        const auto netlist = readText(a[4]);
        auto log = parseLog(readText(a[3]), netlist, raw && raw->analysis == "Noise");
        if (raw && !log.isEmpty()) {
            const auto rawCircuit = circuitIdentity(raw->headers.value("Title").toString());
            const auto logCircuit = circuitIdentity(log.value("general").toObject().value("circuit").toString());
            if (!rawCircuit.isEmpty() && !logCircuit.isEmpty() && rawCircuit != logCircuit) {
                if (!optionalRaw) fail("The RAW Title and LOG Circuit point to different circuits. Select the corresponding LOG.");
                raw.reset();
                warning = "The adjacent RAW names a different circuit. Imported the LOG independently.";
            }
        }
        const auto mode = options.value("mode").toString();
        const auto logSteps = log.value("steps").toArray();
        if (raw && raw->stepped && !raw->axis && !logSteps.isEmpty() && logSteps.size() != raw->count &&
            operation == "import" && mode != "summary") {
            auto associates = nestedOperatingPointSteps(*raw, logSteps, netlist);
            if (associates.isEmpty()) {
                warning = "The LOG step headings could not be matched to individual operating points. "
                          "Every saved RAW point was imported in order; the unmatched headings are retained.";
            }
            log["step_groups"] = logSteps;
            log["steps"] = associates;
        }
        const auto loggedSteps = log.value("steps").toArray().size();
        if (operation == "inspect") {
            log.remove("steps");
            log.remove("measurements");
            log.remove("diagnostics");
            log["step_count"] = loggedSteps;
        }
        QJsonObject report{{"log", log}, {"mode", mode}, {"warning", warning}};
        if (raw) {
            report["raw"] = raw->describe();
            if (operation == "import" && mode != "summary") {
                const auto lower = bound(options, "minimum", -std::numeric_limits<double>::infinity());
                const auto upper = bound(options, "maximum", std::numeric_limits<double>::infinity());
                if (lower > upper) fail("The minimum independent value exceeds the maximum.");
                report["raw"] = extract(*raw, a[5], mode, options.value("quantities").toString(),
                    options.value("steps").toString(), lower, upper, loggedSteps);
            }
            raw->checkIdentity();
        }
        if (operation == "import") {
            QFile output(QDir(a[5]).filePath("result.json"));
            if (!output.open(QIODevice::WriteOnly | QIODevice::NewOnly)) fail("Cannot stage LTspice import receipt.");
            writeAll(output, QJsonDocument(report).toJson(QJsonDocument::Compact));
            if (!output.flush()) fail("Could not finish the LTspice import receipt.");
        } else {
            QByteArray result = QJsonDocument(report).toJson(QJsonDocument::Compact);
            std::cout.write(result.constData(), result.size());
        }
        return 0;
    } catch (const std::exception &error) {
        std::cerr << "LTspice import: " << error.what() << '\n';
        return 1;
    }
}
