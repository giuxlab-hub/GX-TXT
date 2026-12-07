// Native2D Plot axis caption measurement shared with the presentation surface.
#ifndef GX2D_PLOT_AXIS_TEXT_H
#define GX2D_PLOT_AXIS_TEXT_H

#include <cairo.h>
#include <string>

struct GxPlotCaptionMetrics {
    cairo_text_extents_t extents{};
    bool usesFallback = false;
};

#if defined(__GNUC__)
__attribute__((visibility("hidden")))
#endif
GxPlotCaptionMetrics gx2dPlotCaptionMetrics(const std::string &tclText, double pixels);
#endif
