# SPDX-License-Identifier: GPL-3.0-only
CXX ?= c++
CXXFLAGS ?= -O2 -Wall -Wextra -Wpedantic
TCL_CFLAGS := $(shell pkg-config --cflags tcl)
TCL_STUBS := $(shell pkg-config --libs-only-L tcl) -ltclstub8.6

libgxmagneticpreview.so: section.cpp
	$(CXX) $(CXXFLAGS) $(TCL_CFLAGS) -std=c++17 -DUSE_TCL_STUBS -fPIC -shared -o $@ $< $(TCL_STUBS)
