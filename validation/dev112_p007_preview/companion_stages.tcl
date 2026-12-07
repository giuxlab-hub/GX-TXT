# SPDX-License-Identifier: GPL-3.0-or-later
lassign $argv framework out
if {[file exists $out]} {error {A fresh output directory is required}}
file mkdir $out
namespace eval ::GX {variable moduleScope {};variable notices {}}
set ::hostContext [dict create dataset_id fixture token session canonical_identity science]
set ::requests {};set ::serial 0;set ::mounts 0;set ::checks 0
proc ::GX::datasetPreviewGuiContext {host} {return $::hostContext}
proc ::GX::datasetPreviewGuiControlSet {host control value} {dict set ::GX::notices $control $value}
proc ::GX::datasetPreviewGuiCachedCurvesRequest {host callback} {
    set ticket ticket[incr ::serial]
    dict set ::requests $ticket $callback
    return [dict create status ready key key1 cache_hit 1 ticket $ticket]
}
proc ::GX::datasetPreviewGuiCacheCancel {host ticket} {
    if {[dict exists $::requests $ticket]} {dict unset ::requests $ticket;return 1}
    return 0
}
source [file join $framework plugins modules preview.curve_digitizer api preview.tcl]
rename ::GX::DigitizerFamilyPreview::_prepareCachedCurves ::GX::DigitizerFamilyPreview::_prepareCachedCurves_original
proc ::GX::DigitizerFamilyPreview::_prepareCachedCurves {host response} {
    return [dict create context [::GX::datasetPreviewGuiContext $host] model prepared_model]
}
rename ::GX::DigitizerFamilyPreview::_mountCachedCurves ::GX::DigitizerFamilyPreview::_mountCachedCurves_original
proc ::GX::DigitizerFamilyPreview::_mountCachedCurves {host prepared response} {
    if {$::GX::moduleScope ne {preview.curve_digitizer}} {error {Mount escaped admitted module scope}}
    incr ::mounts
}
proc deliver {ticket {key key1}} {
    if {![dict exists $::requests $ticket]} return
    set callback [dict get $::requests $ticket];dict unset ::requests $ticket
    set ::GX::moduleScope preview.curve_digitizer
    try {{*}$callback [dict create status ready key $key dataset_id fixture model model total_rows 5 cache_hit 1]} finally {set ::GX::moduleScope {}}
}
proc check {expression} {if {![uplevel 1 [list expr $expression]]} {error "Companion stage check failed: $expression"};incr ::checks}
proc first {} {set r [::GX::DigitizerFamilyPreview::load host];deliver [dict get $r ticket];return $r}
first
check {$::mounts==0 && [dict exists $::GX::DigitizerFamilyPreview::pending host prepared] && $::GX::moduleScope eq {}}
::GX::DigitizerFamilyPreview::_stopPending host
update
check {$::mounts==0 && ![dict exists $::GX::DigitizerFamilyPreview::pending host]}
first
update
set ticket [dict get $::GX::DigitizerFamilyPreview::pending host ticket]
::GX::DigitizerFamilyPreview::guiDispose host $::hostContext closed
deliver $ticket
check {$::mounts==0 && ![dict exists $::GX::DigitizerFamilyPreview::pending host]}
first
update
set ticket [dict get $::GX::DigitizerFamilyPreview::pending host ticket]
dict set ::hostContext canonical_identity changed
deliver $ticket
check {$::mounts==0 && ![dict exists $::GX::DigitizerFamilyPreview::pending host]}
dict set ::hostContext canonical_identity science
first
update
set ticket [dict get $::GX::DigitizerFamilyPreview::pending host ticket]
deliver $ticket key2
check {$::mounts==0 && ![dict exists $::GX::DigitizerFamilyPreview::pending host]}
set old [::GX::DigitizerFamilyPreview::load host]
set newer [::GX::DigitizerFamilyPreview::load host]
deliver [dict get $old ticket]
check {![dict exists $::GX::DigitizerFamilyPreview::pending host prepared]}
deliver [dict get $newer ticket]
update
set ticket [dict get $::GX::DigitizerFamilyPreview::pending host ticket]
deliver $ticket
check {$::mounts==1 && ![dict exists $::GX::DigitizerFamilyPreview::pending host] && $::GX::moduleScope eq {}}
set f [open [file join $out result.tcldict] w];puts $f [dict create pass 1 checks $::checks];close $f
puts "PASS $::checks"
