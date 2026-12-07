# SPDX-License-Identifier: GPL-3.0-only
CXXFLAGS ?= -O2 -g
CPPFLAGS += $(shell pkg-config --cflags Qt6Core)
LDLIBS += $(shell pkg-config --libs Qt6Core)

component-package: package.cpp perfboard_package.hpp ei_package.hpp audio_monitor.hpp heatsink.hpp heatsink_construction.hpp heatsink_fan.hpp ../../../../core/native/em_transformer/ei_geometry.hpp
	@set -e; output=$$(mktemp "$@.XXXXXXXX"); \
	trap 'rm -f -- "$$output"' EXIT; \
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++20 -Wall -Wextra -Wpedantic -fPIC $< -o "$$output" $(LDLIBS); \
	chmod 755 "$$output"; mv -f -- "$$output" "$@"
