# SPDX-License-Identifier: GPL-3.0-only
CXX ?= c++
TCL_CFLAGS ?= $(shell pkg-config --cflags tcl)
TCL_STUB_LIB ?= -ltclstub8.6
CXXFLAGS ?= -O2 -Wall -Wextra -Wpedantic
transformer.so: transformer.cpp ei_geometry.hpp
	$(CXX) $(CXXFLAGS) -std=c++17 -fPIC -shared -DUSE_TCL_STUBS $(TCL_CFLAGS) -o $@ $< $(TCL_STUB_LIB)
