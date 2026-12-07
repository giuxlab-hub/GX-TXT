#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
validation_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
fixtures="$validation_dir/fixtures"
export GX_NETLIST_FRAMEWORK=$(cd -- "$validation_dir/../.." && pwd -P)
work=$(mktemp -d /tmp/main_signal-netlist-regression.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
export GX_NETLIST_REGRESSION="$work"
export XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data" XDG_STATE_HOME="$work/state"
export GXTXT_INSTALLATION_ROOT="$work/installation" GXTXT_JOB_ROOT="$work/jobs" GXTXT_RESOURCE_ROOT="$work/resources" GXTXT_RESOURCE_STORAGE="$work/storage"
if [[ -x "$GX_NETLIST_FRAMEWORK/../venv/bin/python3" ]]; then
    export PATH="$GX_NETLIST_FRAMEWORK/../venv/bin:$PATH"
fi
mkdir "$work/fixtures"
# CRLF and a BOM exercise exact-byte preservation and ordinary source display.
{ printf '\357\273\277'; sed 's/$/\r/' "$fixtures/basic.cir"; } > "$work/fixtures/basic.cir"
cp "$fixtures/hierarchy.cir" "$fixtures/models local.lib" "$work/fixtures/"
tclsh /dev/stdin <<'TCL'
if {[catch {
    source [file join $::env(GX_NETLIST_FRAMEWORK) gxtxt_pipeline.tcl]
    ::GX::defaults
    ::GX::loadModuleCatalog
    ::GX::configurationLoad
    ::GX::moduleSetEnabled preview.netlist 1
    ::GX::configurationSave {preview.module_enabled} 0
    set dir $::env(GX_NETLIST_REGRESSION)
    set ::GX::cfg(output_root) [file join $dir sessions]
    set ::GX::cfg(session_name) qualified
    set ::GX::cfg(input_csv) [file join $dir fixtures basic.cir]
    set session [::GX::makeSession]
    set ::GX::currentSession $session
    ::GX::writeManifest [file join $session metadata manifest.ini]
    proc completed {receipt} {set ::result $receipt}
    foreach id {basic hierarchy} {
        unset -nocomplain ::result
        set path [file join $dir fixtures $id.cir]
        set operation [::GX::acquisitionHandlerImportSourcesAsync acq.spice_netlist $session [list $path] $id circuit.netlist {} {} completed]
        set timeout [after 30000 {set ::result {ok 0 error {Local import timed out}}}]
        vwait ::result
        after cancel $timeout
        if {![dict get $::result ok] || [dict get $::result result dataset_ids] ne $id} {error "Managed import $id failed: $::result"}
        puts "PASS managed import $id"
    }
} problem options]} {puts stderr [dict get $options -errorinfo];exit 1}
TCL
mv "$work/fixtures" "$work/original-oracle"
tclsh /dev/stdin <<'TCL'
proc assert {predicate} {
    if {![uplevel 1 [list expr $predicate]]} {error "Assertion failed: $predicate"}
}
if {[catch {
    source [file join $::env(GX_NETLIST_FRAMEWORK) gxtxt_pipeline.tcl]
    ::GX::defaults
    ::GX::loadModuleCatalog
    ::GX::configurationLoad
    set dir $::env(GX_NETLIST_REGRESSION)
    set session [file join $dir sessions qualified]
    set ::GX::currentSession $session
    ::GX::loadDatasetRegistry $session
    assert {[::GX::contractRegistryKnown circuit.netlist]}
    ::GX::modulePublicApiActivate contract.netlist NETLIST_DATASET_API_v1
    foreach id {basic hierarchy} {
        set saved [::GX::NetlistDataset::read $id]
        set fd [open [file join $dir original-oracle $id.cir] rb]
        set original [read $fd]
        close $fd
        assert {$original eq [dict get $saved original_bytes]}
        set $id [dict get $saved netlist]
        assert {[dict get [lindex [dict get [::GX::datasetPreviewProviderTabs $id] tabs] 0] id] eq "netlist"}
        puts "PASS cold read and exact original bytes $id"
    }
    assert {[dict get $basic summary state] eq "complete"}
    assert {[dict get $basic summary components] == 3 && [dict get $basic summary nodes] == 3}
    set values {}
    foreach p [dict get $basic parameters] {
        assert {[dict get $p scope_id] eq "global" && [dict get $p unit] eq ""}
        dict set values [dict get $p name] [dict get $p number]
    }
    assert {[dict get $values Rval] == 1000 && abs([dict get $values Cval]-1e-7)<1e-18 && [dict get $values Twice] == 2000}
    assert {[dict get $hierarchy summary state] eq "partial"}
    assert {[dict get $hierarchy summary subcircuits] == 2 && [dict get $hierarchy summary missing_dependencies] == 1}
    set taps {}
    foreach node [dict get $hierarchy nodes] {
        if {[dict get $node name] eq {tap}} {lappend taps [dict get $node scope_id]}
    }
    assert {[llength [lsort -unique $taps]] == 2}
    set x [lindex [dict get $hierarchy components] 1]
    assert {[dict get $x type] eq "subcircuit_instance" && [dict get $x reference definition_id] eq "s:10"}
    assert {[dict get [lindex [dict get $x terminals] 0] definition_port_id] eq "s:10:1"}
    lassign [dict get $hierarchy models] diode transistor
    assert {[dict get $diode name] eq "1N4148" && [dict get $diode source last_line] == 16}
    assert {[dict get $transistor name] eq "2N2222" && [llength [dict get $transistor parameters]] == 2}
    foreach device [dict get $hierarchy components] {
        if {[dict get $device identifier] eq "Q1"} {set bjt $device; break}
    }
    assert {[dict get $bjt reference definition_id] eq [dict get $transistor id]}
    set substrate [lindex [dict get $bjt terminals] 3]
    assert {[dict get $substrate role] eq "substrate" && [dict get $substrate node_name] eq "SUB"}
    set external [dict get $hierarchy dependencies]
    assert {[dict get [lindex $external 0] resolution] eq "present_at_import"}
    assert {[dict get [lindex $external 1] resolution] eq "missing_at_import"}
    set unsupported {}
    foreach cmd [dict get $hierarchy commands] {
        if {[dict get $cmd status] eq "preserved"} {lappend unsupported [dict get $cmd name]}
    }
    assert {"run" in $unsupported && ".future" in $unsupported}
    assert {[dict get $hierarchy summary unresolved_parameters] == 1}
    puts "PASS scoped connectivity, parameter math, model continuation, dependencies and inert commands"
} problem options]} {puts stderr [dict get $options -errorinfo];exit 1}
TCL
