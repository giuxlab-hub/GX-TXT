# SPDX-License-Identifier: GPL-3.0-only
CXXFLAGS ?= -O2 -g
CPPFLAGS += $(shell pkg-config --cflags Qt6Core Qt6Gui)
LDLIBS += $(shell pkg-config --libs Qt6Core Qt6Gui) -lz

runtime/pcb-cam: source/main.cpp source/gerber.hpp source/render.hpp source/eagle.hpp source/eagle_schematic.hpp source/pcb_sources.hpp source/sexpr.hpp source/kicad_board.hpp source/kicad_netlist.hpp
	@set -e; output=$$(mktemp "$@.XXXXXXXX"); \
	trap 'rm -f -- "$$output"' EXIT; \
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++20 -Wall -Wextra -Wpedantic -fPIC $< -o "$$output" $(LDLIBS); \
	chmod 755 "$$output"; mv -f -- "$$output" "$@"
