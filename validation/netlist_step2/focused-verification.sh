#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail

framework=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
workspace=$(dirname -- "$framework")
generator="$workspace/state/data/gxtxt_pipeline/session_generators/org.giuxlab.gxtxt.signal_showcase/generators/netlist_showcase"
work=$(mktemp -d /tmp/gxtxt-ltspice-verification.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
export GX_STEP2_FRAMEWORK="$framework" GX_STEP2_DECKS="$generator/decks" GX_STEP2_WORK="$work"
export GX_STEP2_SESSION="${1:-$workspace/sessions/netlist-showcase-step-2}"
export XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data" XDG_STATE_HOME="$work/state"
export GXTXT_INSTALLATION_ROOT="$work/installation" GXTXT_JOB_ROOT="$work/jobs" GXTXT_RESOURCE_ROOT="$work/resources" GXTXT_RESOURCE_STORAGE="$work/storage"
if [[ -x "$workspace/venv/bin/python3" ]]; then
    export PATH="$workspace/venv/bin:$PATH"
fi

tclsh /dev/stdin <<'TCL'
proc assert {predicate} {
    if {![uplevel 1 [list expr $predicate]]} {error "Assertion failed: $predicate"}
}
proc bytes {path} {
    set fd [open $path rb]
    try {return [read $fd]} finally {close $fd}
}
proc named {rows field name} {
    foreach row $rows {
        if {[dict get $row $field] eq $name} {return $row}
    }
    error "No record found for $field '$name'."
}
if {[catch {
    source [file join $::env(GX_STEP2_FRAMEWORK) gxtxt_pipeline.tcl]
    ::GX::defaults
    ::GX::loadModuleCatalog
    ::GX::configurationLoad
    ::GX::moduleSetEnabled preview.netlist 1
    ::GX::modulePublicApiActivate contract.netlist NETLIST_DATASET_API_v1

    set session [file normalize $::env(GX_STEP2_SESSION)]
    set ::GX::currentSession $session
    ::GX::loadDatasetRegistry $session
    set expected {01_rc_low_pass 02_series_rlc 03_hierarchical_amplifier 04_dependency_diagnostics 05_ltspice_rc 06_ltspice_step 07_ltspice_hierarchy 08_ltspice_behavioral}
    assert {[lsort [::GX::datasetRegistryIds]] eq $expected}
    set decks $::env(GX_STEP2_DECKS)
    set found {}
    foreach id $expected {
        set saved [::GX::NetlistDataset::read $id]
        if {[string match ??_ltspice_* $id]} {
            set fixture [file join $decks ltspice $id.net]
            assert {[dict get $saved netlist source dialect] eq {LTspice}}
            assert {[dict get $saved netlist source dialect_origin] eq {netlister_stamp}}
            assert {[dict get $saved netlist source generator name] eq {LTspice}}
            assert {[dict get [named [dict get $saved netlist commands] name .backanno] status] eq {recognized}}
        } else {
            set fixture [file join $decks $id.cir]
            assert {[dict get $saved netlist source dialect] eq {}}
        }
        assert {[dict get $saved original_bytes] eq [bytes $fixture]}
        assert {[dict get [::GX::datasetPreviewProviderTabs $id] selection default_component] eq {preview.netlist}}
        dict set found $id [dict get $saved netlist]
    }
    puts {PASS cold showcase reopen, eight canonical netlists, dialect and exact original bytes}

    set rc [dict get $found 05_ltspice_rc]
    set r1 [named [dict get $rc components] identifier R1]
    assert {[dict get $rc summary state] eq {complete} && [dict get $rc summary nodes] == 3}
    assert {[dict get $r1 value number] == 1000 && [dict get $r1 value unit] eq "Ω"}
    assert {[lmap terminal [dict get $r1 terminals] {dict get $terminal node_name}] eq {IN OUT}}
    set stepped [dict get $found 06_ltspice_step]
    set step [named [dict get $stepped commands] name .step]
    assert {[dict get $step arguments] eq {param Rbase list 1k 2.2k 4.7k}}
    assert {[dict get [named [dict get $stepped components] identifier R1] value number] == 2000}

    set hierarchy [dict get $found 07_ltspice_hierarchy]
    set definition [named [dict get $hierarchy scopes] name ShowcaseStage]
    set instances [lmap part [dict get $hierarchy components] {
        if {[dict get $part type] ne {subcircuit_instance}} continue
        set part
    }]
    assert {[llength $instances] == 2 && [dict get $hierarchy summary subcircuits] == 1}
    set first [lindex $instances 0]
    set second [lindex $instances 1]
    assert {[dict get $first identifier] eq "X§X1" && [dict get $second identifier] eq "X§X2"}
    assert {[dict get $first reference definition_id] eq [dict get $definition id]}
    assert {[lmap pin [dict get $second terminals] {dict get $pin definition_port_id}] eq [lmap pin [dict get $definition ports] {dict get $pin id}]}
    set diode [named [dict get $hierarchy components] identifier D1]
    set model [named [dict get $hierarchy models] name LocalDiode]
    assert {[dict get $diode reference definition_id] eq [dict get $model id]}
    set local [named [dict get $hierarchy parameters] name localGain]
    assert {[dict get $local scope_id] eq [dict get $definition id] && [dict get $local number] == 2}
    set deps {}
    foreach dependency [dict get $hierarchy dependencies] {lappend deps [dict get $dependency resolution]}
    assert {[lsort $deps] eq {present_at_import unresolved}}
    set modelFile [named [dict get $hierarchy dependencies] relative_path models/showcase-models.lib]
    assert {[string first {models\showcase-models.lib} [dict get $modelFile reference]] >= 0}

    set behavior [dict get $found 08_ltspice_behavioral]
    foreach {id form} {B1 voltage_expression B2 current_expression} {
        set device [named [dict get $behavior components] identifier $id]
        assert {[dict get $device value form] eq $form && [dict get $device value number] eq {}}
        assert {[dict get $device value evaluation] eq {opaque}}
        assert {[lmap pin [dict get $device terminals] {dict get $pin node_name}] eq {OUT 0}}
    }
    set parameter [named [dict get $behavior parameters] name Threshold]
    assert {[dict get $parameter expression] eq "{if(2>1,1,0.5)}" && [dict get $parameter number] eq {}}
    assert {[dict get [named [dict get $behavior commands] name .func] status] eq {recognized}}
    assert {[dict get [named [dict get $behavior commands] name .wave] status] eq {preserved}}
    assert {[dict get $behavior summary state] eq {partial}}
    puts {PASS LTspice topology, sweep, model, hierarchy, file references and preserved expressions}

    # Exercise the .cir entry point with a byte-identical copy of a real
    # LTspice export. This import uses a fresh, isolated test Session.
    set path [file join $::env(GX_STEP2_WORK) 05_ltspice_rc.cir]
    file copy -- [file join $decks ltspice 05_ltspice_rc.net] $path
    ::GX::datasetRegistryClear
    set ::GX::currentSession {}
    set ::GX::cfg(output_root) [file join $::env(GX_STEP2_WORK) sessions]
    set ::GX::cfg(session_name) qualification
    set ::GX::cfg(input_csv) $path
    set session [::GX::makeSession]
    set ::GX::currentSession $session
    set ::GX::moduleCfg(acq.spice_netlist,dialect) LTspice
    ::GX::writeManifest [file join $session metadata manifest.ini]
    proc completed {result} {set ::acquisitionResult $result}
    ::GX::acquisitionHandlerImportSourcesAsync acq.spice_netlist $session [list $path] lt_cir circuit.netlist {} {} completed
    set timeout [after 30000 {set ::acquisitionResult {ok 0 error {Local import timed out}}}]
    vwait ::acquisitionResult
    after cancel $timeout
    if {![dict get $::acquisitionResult ok]} {error "Managed .cir import failed: $::acquisitionResult"}
    assert {[dict get $::acquisitionResult result dataset_ids] eq {lt_cir}}
    set imported [::GX::NetlistDataset::read lt_cir]
    assert {[dict get $imported netlist source filename] eq {05_ltspice_rc.cir}}
    assert {[dict get $imported netlist source dialect] eq {LTspice}}
    assert {[dict get $imported original_bytes] eq [bytes $path]}
    puts {PASS managed .cir import using unmodified LTspice-generated bytes}
} problem options]} {puts stderr [dict get $options -errorinfo];exit 1}
TCL
