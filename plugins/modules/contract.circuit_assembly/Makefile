# SPDX-License-Identifier: GPL-3.0-only
CXXFLAGS ?= -O2 -g
CPPFLAGS += $(shell pkg-config --cflags Qt6Core Qt6Gui)
LDLIBS += $(shell pkg-config --libs Qt6Core Qt6Gui) -pthread

runtime/circuit-assembly: source/assembly.cpp source/matching.hpp source/scene.hpp ../contract.mechanical_component/source/model.hpp source/mechanical_contract.hpp source/mechanical_scene.hpp source/routed_mechanics.hpp source/interference.hpp source/csv.hpp source/package_scene.hpp ../contract.cable/source/cable.hpp \
	../domain.electronics/native/package.cpp ../domain.electronics/native/ei_package.hpp ../domain.electronics/native/audio_monitor.hpp ../domain.electronics/native/heatsink.hpp ../domain.electronics/native/heatsink_construction.hpp ../domain.electronics/native/heatsink_fan.hpp ../../../core/native/em_transformer/ei_geometry.hpp ../acq.pcb_cam/source/gerber.hpp ../acq.pcb_cam/source/render.hpp
	@set -e; output=$$(mktemp "$@.XXXXXXXX"); \
	trap 'rm -f -- "$$output"' EXIT; \
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++20 -Wall -Wextra -Wpedantic $< -o "$$output" $(LDLIBS); \
	chmod 755 "$$output"; mv -f -- "$$output" "$@"
