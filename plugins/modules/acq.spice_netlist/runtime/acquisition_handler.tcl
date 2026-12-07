# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::SpiceNetlistImport {
    variable executable [file join [file dirname [info script]] spice-netlist]
}

proc ::GX::SpiceNetlistImport::run {path original request args} {
    variable executable
    if {![file executable $executable]} {
        error {SPICE Netlist Import requires its compiled C++ parser. Build it from the module source.}
    }
    set dialect auto
    if {[dict exists $request config dialect]} {set dialect [string tolower [dict get $request config dialect]]}
    if {$dialect eq {}} {set dialect auto}
    set command [list $executable --dialect $dialect $path $original {*}$args]
    if {[dict exists $request output_dir]} {
        set result [::GX::acquisitionHandlerExecuteWorker $command $request]
    } else {
        # Inspection has no transaction directory for the worker's progress file.
        set result [exec {*}$command 2>@1]
    }
    return [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $result]]
}

proc ::GX::SpiceNetlistImport::inspect {request} {
    set source [dict get $request source_path]
    if {[catch {run $source $source $request} receipt]} {
        return [dict create recognized 0 warnings [list $receipt] variables {} metadata {} preview_rows {}]
    }
    set summary [dict get $receipt summary]
    set metadata [dict create Filename [dict get $receipt source] Format SPICE \
        {Import interpretation} [string totitle [dict get $summary state]] \
        {Component instances} [dict get $summary components] Nodes [dict get $summary nodes] \
        Parameters [dict get $summary parameters] Subcircuits [dict get $summary subcircuits]]
    if {[dict get $receipt dialect] ne {}} {dict set metadata Dialect [dict get $receipt dialect]}
    set warnings {}
    if {[dict get $summary state] eq {partial}} {
        lappend warnings {Partial interpretation. Import and open Dataset Preview to inspect the preserved source and diagnostics.}
    }
    return [dict create recognized 1 format spice.netlist metadata $metadata variables {} \
        preview_rows {} warnings $warnings preview_kind metadata preview_metadata $metadata]
}

proc ::GX::SpiceNetlistImport::import {request} {
    set id [dict get $request dataset_id]
    set relative "$id.netlist.json"
    set receipt [run [dict get $request raw_path] [dict get $request source_path] $request \
        [file join [dict get $request output_dir] $relative]]
    set metadata [dict create netlist.schema gxtxt.electrical_netlist.v1 netlist.format spice \
        netlist.filename [dict get $receipt source] netlist.interpretation [dict get $receipt summary state]]
    set source {SPICE netlist}
    if {[dict get $receipt dialect] ne {}} {
        dict set metadata netlist.dialect [dict get $receipt dialect]
        set source {LTspice netlist}
    }
    return [dict create datasets [list [dict create dataset_id $id contract circuit.netlist \
        format json path $relative storage_kind binary media_type application/vnd.gxtxt.netlist+json \
        variables {} units {} semantic_roles {} source $source \
        provenance {Scoped electrical netlist and exact source bytes. Imported without simulation.} \
        structured_metadata $metadata]]]
}
