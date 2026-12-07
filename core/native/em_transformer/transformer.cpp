// SPDX-License-Identifier: GPL-3.0-only
#include <tcl.h>
#include "ei_geometry.hpp"
#include <array>
#include <algorithm>
#include <cmath>
#include <initializer_list>
#include <stdexcept>
#include <string>
#include <string_view>

namespace {

using Point = std::array<double, 2>;
using Vector = std::array<double, 3>;

Tcl_Obj* word(std::string_view text) {
    return Tcl_NewStringObj(text.data(), static_cast<int>(text.size()));
}

void put(Tcl_Interp* interp, Tcl_Obj* mapping, std::string_view key, Tcl_Obj* value) {
    Tcl_DictObjPut(interp, mapping, word(key), value);
}

double get(Tcl_Interp* interp, Tcl_Obj* input, const char* key, bool allowZero = false) {
    Tcl_Obj* value = nullptr;
    auto* name = word(key);
    Tcl_IncrRefCount(name);
    const int status = Tcl_DictObjGet(interp, input, name, &value);
    Tcl_DecrRefCount(name);
    double result = 0;
    if (status != TCL_OK || value == nullptr || Tcl_GetDoubleFromObj(interp, value, &result) != TCL_OK ||
        !std::isfinite(result) || result < 0 || (!allowZero && result == 0) || result > 1e5) {
        throw std::invalid_argument(std::string(key) + (allowZero ?
            " must be a finite nonnegative number no greater than 100000." :
            " must be a finite positive number no greater than 100000."));
    }
    return result;
}

Tcl_Obj* numericList(std::initializer_list<double> numbers) {
    Tcl_Obj* result = Tcl_NewListObj(0, nullptr);
    for (double number : numbers) {
        Tcl_ListObjAppendElement(nullptr, result, Tcl_NewDoubleObj(number));
    }
    return result;
}

Tcl_Obj* vectorObject(const Vector& value) {
    return numericList({value[0], value[1], value[2]});
}

Tcl_Obj* contour(std::initializer_list<Point> points) {
    Tcl_Obj* result = Tcl_NewListObj(0, nullptr);
    for (const Point& point : points) {
        for (double value : point) {
            Tcl_ListObjAppendElement(nullptr, result, Tcl_NewDoubleObj(value));
        }
    }
    return result;
}

Tcl_Obj* rectangle(double ymin, double ymax, double zmin, double zmax) {
    return contour({{ymin,zmin},{ymax,zmin},{ymax,zmax},{ymin,zmax}});
}

Tcl_Obj* solid(Tcl_Interp* interp, std::string_view name, Vector origin, Vector normal, Vector u,
              double distance, std::initializer_list<Tcl_Obj*> outlines) {
    Tcl_Obj* geometry = Tcl_NewDictObj();
    Tcl_Obj* plane = Tcl_NewDictObj();
    put(interp, plane, "origin", vectorObject(origin));
    put(interp, plane, "normal", vectorObject(normal));
    put(interp, plane, "u_axis", vectorObject(u));
    put(interp, geometry, "plane", plane);
    put(interp, geometry, "distance", Tcl_NewDoubleObj(distance));
    Tcl_Obj* contours = Tcl_NewListObj(0, nullptr);
    for (Tcl_Obj* outline : outlines) {
        Tcl_ListObjAppendElement(interp, contours, outline);
    }
    put(interp, geometry, "contours", contours);
    put(interp, geometry, "role", word(name));
    return geometry;
}

int geometry(ClientData, Tcl_Interp* interp, int argc, Tcl_Obj* const argv[]) {
    if (argc != 2) {
        Tcl_WrongNumArgs(interp, 1, argv, "parameters");
        return TCL_ERROR;
    }
    try {
        Tcl_Obj* p = argv[1];
        const double center = get(interp, p, "center_limb_mm");
        const double outer = get(interp, p, "outer_limb_mm");
        const double window = get(interp, p, "window_mm");
        const double length = get(interp, p, "window_length_mm");
        const double yoke = get(interp, p, "yoke_mm");
        const double stack = get(interp, p, "stack_mm");
        const double gap = get(interp, p, "gap_mm", true);
        const double first = get(interp, p, "primary_length_mm");
        const double second = get(interp, p, "secondary_length_mm");
        const double separation = get(interp, p, "coil_separation_mm");
        const double clearance = get(interp, p, "clearance_mm");
        const double bobbin = get(interp, p, "bobbin_wall_mm");
        const double firstBuild = get(interp, p, "primary_build_mm");
        const double secondBuild = get(interp, p, "secondary_build_mm");
        const double stacking = get(interp, p, "stacking_factor");
        const double turns = get(interp, p, "reference_primary_turns", true);
        const double volts = get(interp, p, "reference_voltage_rms", true);
        const double frequency = get(interp, p, "reference_frequency_hz", true);

        if (stacking > 1 || turns != std::floor(turns)) {
            throw std::invalid_argument("The stacking factor must be at most one and the primary turn count must be an integer.");
        }
        const GXEI::Geometry layout{center,outer,window,length,yoke,stack,gap,
            first,second,separation,clearance,bobbin,firstBuild,secondBuild};
        layout.validate();

        // The package model uses the same dimensions, with its own mounting datum.
        const double inner=layout.inner(),windowEnd=layout.windowEnd(),half=layout.halfWidth(),open=layout.openEnd();
        auto* body = Tcl_NewListObj(0, nullptr);
        auto add = [&](Tcl_Obj* item) { Tcl_ListObjAppendElement(interp, body, item); };
        add(solid(interp, "E laminations", {0,0,-stack/2}, {0,0,1}, {1,0,0}, stack,
            {contour({{0,-half},{open,-half},{open,-windowEnd},{yoke,-windowEnd},{yoke,-inner},
                      {open,-inner},{open,inner},{yoke,inner},{yoke,windowEnd},{open,windowEnd},{open,half},{0,half}})}));
        add(solid(interp, "I laminations", {0,0,-stack/2}, {0,0,1}, {1,0,0}, stack,
            {rectangle(open+gap,open+gap+yoke,-half,half)}));
        const double start=layout.windingStart(),coilY=layout.coilY(),coilZ=layout.coilZ();
        auto ring = [&](std::string_view role, double x, double step, double y, double z, double build) {
            return solid(interp, role, {x,0,0}, {1,0,0}, {0,1,0}, step,
                {rectangle(-y-build,y+build,-z-build,z+build), rectangle(-y,y,-z,z)});
        };
        add(ring("Insulating bobbin", start, first+second+separation, coilY-bobbin, coilZ-bobbin, bobbin));
        add(ring("Primary winding region", start, first, coilY, coilZ, firstBuild));
        add(ring("Secondary winding region", start+first+separation, second, coilY, coilZ, secondBuild));
        auto* result = Tcl_NewDictObj();
        put(interp, result, "solids", body);
        put(interp, result, "core_width_mm", Tcl_NewDoubleObj(2*half));
        put(interp, result, "core_length_mm", Tcl_NewDoubleObj(layout.coreLength()));
        const double effective = center * stack * stacking;
        put(interp, result, "center_area_mm2", Tcl_NewDoubleObj(effective));
        if (turns > 0 && volts > 0 && frequency > 0) {
            // Integrate an ideal sinusoidal voltage over one quarter cycle.
            // This is the linked mean section flux density, with no B-H inference.
            const double b = volts/(std::sqrt(2.0)*std::acos(-1.0)*frequency*turns*effective*1e-6);
            put(interp, result, "sinusoidal_peak_flux_t", Tcl_NewDoubleObj(b));
        }
        Tcl_SetObjResult(interp, result);
        return TCL_OK;
    } catch (const std::exception& error) {
        Tcl_SetObjResult(interp, word(error.what()));
        return TCL_ERROR;
    }
}

}  // namespace

extern "C" int Emtransformer_Init(Tcl_Interp* interp) {
    if (Tcl_InitStubs(interp, "8.6", 0) == nullptr) return TCL_ERROR;
    Tcl_CreateObjCommand(interp, "::GX::EMTransformer::geometry", geometry, nullptr, nullptr);
    return Tcl_PkgProvide(interp, "GXEMTransformer", "1.0");
}
