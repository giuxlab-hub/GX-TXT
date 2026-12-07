/* SPDX-License-Identifier: GPL-3.0-or-later
 * Numeric ASCII records for the built-in Generic CSV codec.
 */
#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <string>
#include <string_view>
#include <unordered_set>
#include <vector>

namespace {
constexpr std::size_t MaxColumns = 64;
struct PrefixResult {
    std::size_t consumed, written, records, rows;
    std::uint64_t numeric, decimal;
};
enum class Value { unsupported, missing, integer, decimal };
bool digit(char c) { return c >= '0' && c <= '9'; }

bool equivalent(std::string_view word, std::string_view lower) {
    if (word.size() != lower.size()) return false;
    for (std::size_t i = 0; i < word.size(); ++i) {
        char c = word[i];
        if (c >= 'A' && c <= 'Z') c += 'a' - 'A';
        if (c != lower[i]) return false;
    }
    return true;
}

Value classify(std::string_view token) {
    while (!token.empty() && (token.front() == ' ' || token.front() == '\t')) token.remove_prefix(1);
    while (!token.empty() && (token.back() == ' ' || token.back() == '\t')) token.remove_suffix(1);
    if (token.empty()) return Value::missing;
    if (!digit(token.front()) && (equivalent(token, "na") || equivalent(token, "n/a") ||
                                 equivalent(token, "null"))) return Value::missing;

    if (token.front() == '+' || token.front() == '-') token.remove_prefix(1);
    if (token.empty()) return Value::unsupported;
    if (equivalent(token, "nan") || equivalent(token, "inf") ||
        equivalent(token, "infinity")) return Value::integer;

    std::size_t pos = 0;
    while (pos < token.size() && digit(token[pos])) ++pos;
    std::size_t digits = pos;
    bool decimal = pos < token.size() && token[pos] == '.';
    if (decimal) {
        ++pos;
        const auto start = pos;
        while (pos < token.size() && digit(token[pos])) ++pos;
        digits += pos - start;
    }
    if (digits == 0) return Value::unsupported;
    if (pos < token.size() && (token[pos] == 'e' || token[pos] == 'E')) {
        ++pos;
        if (pos < token.size() && (token[pos] == '+' || token[pos] == '-')) ++pos;
        const auto start = pos;
        while (pos < token.size() && digit(token[pos])) ++pos;
        if (pos == start) return Value::unsupported;
    }
    if (pos != token.size()) return Value::unsupported;
    return decimal ? Value::decimal : Value::integer;
}

bool split(const char *begin, const char *end, char delimiter, std::size_t fieldLimit,
           std::array<std::string_view, MaxColumns> &fields, std::size_t &count) {
    count = 0;
    const auto *start = begin;
    for (auto *p = begin; p < end; ++p) {
        const auto ch = static_cast<unsigned char>(*p);
        if (ch > '~' || (ch < ' ' && ch != '\t') || ch == '"') return false;
        if (*p != delimiter) continue;
        const auto length = static_cast<std::size_t>(p - start);
        if (length > fieldLimit) return false;
        if (count < fields.size()) fields[count] = {start, length};
        ++count;
        start = p + 1;
    }
    const auto length = static_cast<std::size_t>(end - start);
    if (length > fieldLimit) return false;
    if (count < fields.size()) fields[count] = {start, length};
    ++count;
    return true;
}
constexpr std::size_t InventoryColumns = 32;
constexpr std::size_t InventoryRows = 100000;
constexpr std::size_t InventoryValues = 1024;
constexpr std::size_t InventoryValueBytes = 24;

struct InventoryColumn {
    std::vector<std::string> values;
    std::unordered_set<std::string_view> seen;
    bool truncated = false;
};

struct Inventory {
    explicit Inventory(std::size_t width) : width(width) {}
    std::array<InventoryColumn, InventoryColumns> columns;
    std::size_t width;
    std::size_t rows = 0;
    bool valid = true;
};

// This subset has exact lexical admission by the canonical CSV reader and
// represents finite doubles in the Graph Series validator. Exclude ambiguous
// leading-zero integers and values outside the bounded decimal grammar.
std::string_view inventoryLexical(std::string_view field) {
    constexpr std::string_view whitespace(" \t");
    const auto first = field.find_first_not_of(whitespace);
    if (first == std::string_view::npos) return {};
    field = field.substr(first, field.find_last_not_of(whitespace) - first + 1);
    if (field.size() > InventoryValueBytes) return {};
    const auto lexical = field;
    if (field.front() == '+' || field.front() == '-') field.remove_prefix(1);
    std::size_t integer = 0;
    while (integer < field.size() && digit(field[integer])) ++integer;
    if (integer == field.size()) {
        return integer && (integer == 1 || field.front() != '0') ? lexical : std::string_view();
    }
    field.remove_prefix(integer);
    std::size_t fraction = 0;
    if (field.front() == '.') {
        field.remove_prefix(1);
        while (fraction < field.size() && digit(field[fraction])) ++fraction;
        field.remove_prefix(fraction);
    }
    if (!integer && !fraction) return {};
    if (field.empty()) return lexical;
    if (field.front() != 'e' && field.front() != 'E') return {};
    field.remove_prefix(1);
    if (!field.empty() && (field.front() == '+' || field.front() == '-')) field.remove_prefix(1);
    if (field.empty() || field.size() > 2 || !std::all_of(field.begin(), field.end(), digit)) return {};
    return lexical;
}

void observe(Inventory &inventory, const std::uint8_t *selection,
             const std::array<std::string_view, MaxColumns> &fields,
             char delimiter, bool quotedEmpty) {
    if (!inventory.valid || inventory.rows == InventoryRows) return;
    if (delimiter == '\t' || inventory.width == 1) {
        bool visible = quotedEmpty;
        for (std::size_t i = 0; i < inventory.width && !visible; ++i)
            visible = fields[selection[i]].find_first_not_of(" \t") != std::string_view::npos;
        // A physically blank record can be omitted by the canonical reader.
        if (!visible) { inventory.valid = false; return; }
    }
    ++inventory.rows;
    for (std::size_t i = 0; i < inventory.width; ++i) {
        auto &column = inventory.columns[i];
        if (column.truncated) continue;
        const auto value = inventoryLexical(fields[selection[i]]);
        if (value.empty()) { inventory.valid = false; return; }
        if (column.seen.find(value) != column.seen.end()) continue;
        if (column.values.size() == InventoryValues) {
            column.truncated = true;
            continue;
        }
        // Keep the storage for indexed lexical views stable.
        if (column.values.empty()) column.values.reserve(InventoryValues);
        column.values.emplace_back(value);
        column.seen.emplace(column.values.back());
    }
}

// Return the maximal complete prefix that the canonical encoder can emit
// without decoding. The caller passes the first exceptional record, intact,
// to the original CSV codec. The masks carry its existing column inference.
int prefix(
    const char *source, std::size_t size, char delimiter,
    const std::uint8_t *columns, std::size_t count, std::size_t width, int headerless,
    std::size_t fieldLimit, char *destination, std::size_t capacity, PrefixResult *result, Inventory *inventory) {
    if (count == 0 || count > MaxColumns || width == 0 || width > MaxColumns ||
        (delimiter != ',' && delimiter != ';' && delimiter != '\t')) return 0;
    std::size_t maximum = 0;
    std::uint64_t seen = 0;
    bool identity = true;
    for (std::size_t i = 0; i < count; ++i) {
        if (columns[i] >= width) return 0;
        const auto bit = std::uint64_t{1} << columns[i];
        if (seen & bit) return 0;
        seen |= bit;
        if (columns[i] > maximum) maximum = columns[i];
        identity &= columns[i] == i;
    }

    *result = {};
    auto *output = destination;
    const auto *end = source + size;
    std::array<std::string_view, MaxColumns> fields;
    for (auto *line = source; line < end;) {
        const auto *newline = static_cast<const char *>(std::memchr(line, '\n', end - line));
        const auto *last = newline ? newline : end;
        const auto *next = newline ? newline + 1 : end;
        // Python's newline='' distinguishes CRLF and LF but strips either
        // physical terminator from an unquoted field.
        if (last > line && last[-1] == '\r') --last;
        if (line != last) {
            std::size_t available = 0;
            if (!split(line, last, delimiter, fieldLimit, fields, available) ||
                available <= maximum || (headerless && available != width)) break;
            std::uint64_t numeric = 0, decimal = 0;
            std::size_t bytes = count; // Delimiters and final newline.
            for (std::size_t i = 0; i < count; ++i) {
                const auto field = fields[columns[i]];
                const auto value = classify(field);
                if (value == Value::unsupported) { bytes = 0; break; }
                if (value != Value::missing) numeric |= std::uint64_t{1} << i;
                if (value == Value::decimal) decimal |= std::uint64_t{1} << i;
                bytes += field.size();
            }
            if (!bytes) break;
            // A one-field empty record needs quoting to distinguish it from
            // an empty record when Python's CSV reader opens the canonical file.
            const bool quotedEmpty = count == 1 && fields[columns[0]].empty();
            if (quotedEmpty) bytes += 2;
            if (bytes > capacity - result->written) break;
            if (inventory) {
                try { observe(*inventory, columns, fields, delimiter, quotedEmpty); }
                catch (...) { inventory->valid = false; }
            }
            if (identity && available == count && last == newline && !quotedEmpty) {
                // All fields already have the exact canonical spelling.
                std::memcpy(output, line, bytes);
                output += bytes;
            } else {
                if (quotedEmpty) { *output++ = '"'; *output++ = '"'; }
                for (std::size_t i = 0; i < count; ++i) {
                    if (i) *output++ = delimiter;
                    const auto field = fields[columns[i]];
                    std::memcpy(output, field.data(), field.size());
                    output += field.size();
                }
                *output++ = '\n';
            }
            result->written += bytes;
            result->numeric |= numeric;
            result->decimal |= decimal;
            ++result->rows;
        }
        ++result->records;
        result->consumed = static_cast<std::size_t>(next - source);
        line = next;
    }
    return 1;
}

} // namespace

extern "C" int gxtxt_numeric_csv_prefix_v1(
    const char *source, std::size_t size, char delimiter,
    const std::uint8_t *columns, std::size_t count, std::size_t width, int headerless,
    std::size_t fieldLimit, char *destination, std::size_t capacity, PrefixResult *result) {
    return prefix(source, size, delimiter, columns, count, width, headerless,
                  fieldLimit, destination, capacity, result, nullptr);
}

extern "C" void *gxtxt_numeric_csv_inventory_create_v1(std::size_t columns) {
    if (columns == 0 || columns > InventoryColumns) return nullptr;
    try { return new Inventory(columns); }
    catch (...) { return nullptr; }
}

extern "C" void gxtxt_numeric_csv_inventory_destroy_v1(void *context) {
    delete static_cast<Inventory *>(context);
}

extern "C" int gxtxt_numeric_csv_prefix_inventory_v1(
    const char *source, std::size_t size, char delimiter,
    const std::uint8_t *columns, std::size_t count, std::size_t width, int headerless,
    std::size_t fieldLimit, char *destination, std::size_t capacity, PrefixResult *result,
    void *context) {
    auto *inventory = static_cast<Inventory *>(context);
    if (inventory && inventory->width != count) return 0;
    return prefix(source, size, delimiter, columns, count, width, headerless,
                  fieldLimit, destination, capacity, result, inventory);
}

extern "C" std::size_t gxtxt_numeric_csv_inventory_write_v1(
    const void *context, std::size_t totalRows, char *destination, std::size_t capacity) {
    const auto *inventory = static_cast<const Inventory *>(context);
    if (!inventory || !inventory->valid || inventory->rows != std::min(totalRows, InventoryRows)) return 0;
    try {
        std::string packet = "csv_numeric_inventory_v1\t" + std::to_string(inventory->rows) + "\n";
        for (std::size_t i = 0; i < inventory->width; ++i) {
            const auto &column = inventory->columns[i];
            packet += column.truncated ? '1' : '0';
            for (const auto &value : column.values) {
                packet += '\t';
                packet += value;
            }
            packet += '\n';
        }
        if (packet.size() > capacity) return 0;
        std::memcpy(destination, packet.data(), packet.size());
        return packet.size();
    } catch (...) { return 0; }
}
