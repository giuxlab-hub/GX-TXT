# SPDX-License-Identifier: GPL-3.0-only
CXXFLAGS ?= -O2
QT := $(shell pkg-config --cflags --libs Qt6Core Qt6Gui)

runtime/mechanical-model: source/model.cpp source/model.hpp
	mkdir -p runtime
	$(CXX) $(CXXFLAGS) -std=c++20 -Wall -Wextra -o $@ source/model.cpp $(QT)
