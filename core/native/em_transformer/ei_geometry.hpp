// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <algorithm>
#include <stdexcept>

namespace GXEI {
struct Geometry {
    double center, outer, window, length, yoke, stack, gap;
    double primaryLength, secondaryLength, separation, clearance, bobbin;
    double primaryBuild, secondaryBuild;

    void validate() const {
        if (gap>=length)
            throw std::invalid_argument("The mating gap must be smaller than the window length.");
        if (clearance+bobbin+std::max(primaryBuild,secondaryBuild)>=window)
            throw std::invalid_argument("Winding build, bobbin and clearance must fit inside the window width.");
        if (primaryLength+secondaryLength+separation+2*clearance>=length)
            throw std::invalid_argument("Both windings and their separation and clearances must fit inside the window length.");
    }
    double inner() const { return center/2; }
    double windowEnd() const { return inner()+window; }
    double halfWidth() const { return windowEnd()+outer; }
    double openEnd() const { return yoke+length; }
    double coreLength() const { return openEnd()+gap+yoke; }
    double windingStart() const { return yoke+(length-primaryLength-secondaryLength-separation)/2; }
    double coilY() const { return inner()+clearance+bobbin; }
    double coilZ() const { return stack/2+clearance+bobbin; }
};
}
