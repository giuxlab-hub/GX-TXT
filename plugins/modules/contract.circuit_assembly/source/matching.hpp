// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <string>
#include <string_view>

namespace assembly {
inline std::string folded(std::string_view text) {
    std::string result;
    for (char c : text) {
        if (c >= 'A' && c <= 'Z') c = char(c - 'A' + 'a');
        if (c != ' ' && c != '\t' && c != '\r' && c != '\n') result.push_back(c);
    }
    return result;
}

// Comparison is deliberately lexical. Domain-specific unit conversion is
// inappropriate unless both records declare the same quantity and units.
inline bool matches(std::string_view a, std::string_view b) {
    return !a.empty() && !b.empty() && folded(a) == folded(b);
}
inline int componentEvidence(bool sameReference, bool uuid, bool footprint, bool conflictingFootprints) {
    if (conflictingFootprints) return 0;
    if (uuid) return 3;
    if (!sameReference) return 0;
    return footprint ? 2 : 1;
}
}
