<!-- SPDX-License-Identifier: GPL-3.0-only -->

# SPICE Netlist Import

In **Acquisition**, select **SPICE Netlist Import**. Browse for a SPICE or LTspice deck, set the Dataset ID as needed, and import through the ordinary Acquisition workflow. In the Dataset Browser, open **Preview** for the imported Dataset. The importer accepts `.cir`, `.sp`, `.spi`, `.spice`, `.net`, and `.ckt` through the file chooser.

The parser supports common R/C/L, independent voltage and current sources, diodes, BJT, MOSFET, JFET, basic controlled sources and switches, mutual inductance, behavioral source terminal lists, and subcircuit instances. Model or subcircuit references are linked only when a unique visible definition was interpreted in the deck. Dot directives and inert control commands appear in source order.

## LTspice

The original parser already interpreted the structure of the LTspice RC, stepped, and hierarchical decks, including `.step` arguments, scoped parameters, and subcircuit connections. It kept behavioral source expressions as text. The LTspice extension uses that same parser and `circuit.netlist` contract.

With **Netlist dialect** set to **Auto**, a leading LTspice netlister stamp identifies the dialect and captures the reported version and platform. An opening schematic path paired with `.backanno` identifies older exports. The filename extension alone has no bearing on the dialect. Select **LTspice** explicitly for decks that lack a recognized header.

The Dataset **Metadata** tab shows **Source · LTspice netlist** for an LTspice import. The importer metadata group also records `netlist.dialect`, and the Netlist Dataset Preview header shows the available version.

The importer recognizes `.backanno`, `.func`, `.net`, and `.fra` as inert commands. It identifies behavioral voltage, current, power, and resistance forms and keeps their expressions intact. Runtime-dependent expressions, LTspice function calls, and `.step` sweeps are retained without execution. For example, an expression using `if` or `table` can appear in the preview without a numerical result. Unsupported directives such as `.wave` appear as **Preserved only**.

Identifiers match case-insensitively while retaining their spelling. Ground `0` and names declared using `.global` have global scope. Formal ports and local nodes retain their definition scope. The importer accepts common titleless decks whose first instance identifier contains a digit or underscore. For other ambiguous first lines use an explicit title. It accepts logical continuations beginning with `+`. The version 1 importer accepts at most 1 MiB and 12,000 physical lines. UTF-8 is used when valid, and an ISO-8859-1 display fallback is reported for other text. The original bytes remain exact.

Static scalar evaluation supports engineering suffixes, decimal exponents, unambiguous parameter references, parentheses, unary signs, and arithmetic with `+`, `-`, `*`, and `/`. SPICE suffixes are interpreted in the usual case-insensitive convention with `m` for milli and `meg` for mega. Unresolved expressions retain their text and an empty numerical value. Generic parameters have no inferred unit. Simple component values may carry the unit specified by their electrical role. Values within subcircuit definitions evaluate against definition defaults, independently of any instance overrides.

File directives retain their original reference tokens and library sections. The importer checks whether a regular file is present within the source directory at import time. LTspice relative paths can use Windows separators. Machine-specific Windows absolute paths, paths outside the source directory, broken or escaping links, and dynamic paths report unresolved. Existing referenced files and library sections are reported without opening or interpreting their contents. Missing files stay visible after reopening through the retained dependency record. `.control` commands, conditional and inline library blocks, unknown devices, and unsupported directives remain inert source material.

The C++ parser produces the same bounded file representation for both inspection and import. The existing managed Acquisition Handler owns the staged RAW/payload transfer, cancellation and canonical registration. The C++ Builder's native Acquisition protocol exposes prepared numeric outputs, so this file-shaped Dataset uses the ordinary file callback and a compiled C++ worker.

To rebuild from this module's directory, run `make`. The build requires a C++20 compiler, Make, pkg-config, and Qt 6 Core headers and library. Import requires the compiled worker and Qt 6 Core runtime. There is no simulator dependency.

Run `validation/netlist_step1/focused-regression.sh` from the framework root to check managed import and cold reopening with two representative decks.
