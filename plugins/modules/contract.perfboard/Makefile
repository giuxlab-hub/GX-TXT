# SPDX-License-Identifier: GPL-3.0-only
CXXFLAGS ?= -O2
CPPFLAGS += $(shell pkg-config --cflags Qt6Core Qt6Gui)
LDLIBS += $(shell pkg-config --libs Qt6Core Qt6Gui)

runtime/perfboard: source/main.cpp source/model.hpp source/geometry.hpp source/placement.hpp source/movement.hpp source/planar.hpp ../contract.cable/source/cable.hpp ../domain.electronics/native/package.cpp ../domain.electronics/native/perfboard_package.hpp ../domain.electronics/native/ei_package.hpp ../domain.electronics/native/audio_monitor.hpp ../domain.electronics/native/heatsink.hpp
	@mkdir -p runtime
	@set -e; temp=$$(mktemp "$@.XXXXXXXX"); \
	trap 'rm -f -- "$$temp"' EXIT; \
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++20 -Wall -Wextra -Wpedantic $< -o "$$temp" $(LDLIBS); \
	chmod 755 "$$temp"; mv -f -- "$$temp" "$@"
