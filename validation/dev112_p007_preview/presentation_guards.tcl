# Focused host-callback guard regression; no scientific API/reader substitution claim.
lassign $argv root out
if {[file exists $out]} {error {A fresh output directory is required}}
file mkdir $out
package require Tk
namespace eval ::GX {variable pluginRuntimePending {};variable checks 0;variable current 1;variable token session1}
source [file join $root core tcl dataset_preview_gui_v1.tcl]
proc ::GX::moduleIsEnabled {id} {return 1}
proc ::GX::moduleField {id field args} {return descriptor}
proc ::GX::sha256File {path} {return exact_descriptor}
proc ::GX::interactiveDocumentSessionToken {} {return $::GX::token}
proc ::GX::_datasetPreviewProviderContextCurrent {id context identity} {incr ::GX::checks;return $::GX::current}
proc ::GX::datasetPublicationV2DictDefault {d key fallback} {if {[dict exists $d $key]} {return [dict get $d $key]};return $fallback}
namespace eval ::GX::GuardFixture {}
proc ::GX::GuardFixture::guiDispose {args} {}
proc ::GX::_datasetPrivateWithModule {id command} {uplevel #0 $command}
proc mount {} {
    if {[winfo exists .fixture]} {destroy .fixture}
    ttk::frame .fixture
    dict set ::GX::PreviewGui::mounts fixture [dict create root .fixture window_id [winfo id .fixture] module fixture dataset ds context {token session1} identity source descriptor_sha256 exact_descriptor guard {expr 1} controls {} panels {} namespace ::GX::GuardFixture]
}
set assertions {}
proc check {name condition} {set passed [uplevel 1 [list expr $condition]];dict set ::assertions $name $passed;if {!$passed} {error "Guard assertion failed: $name"}}
mount
set ::GX::checks 0
::GX::_datasetPreviewGuiPresentationCall fixture {
    set start $::GX::checks
    for {set i 0} {$i<20} {incr i} {::GX::_datasetPreviewGuiPresentationRequire fixture}
    check repeated_control_reads_reuse_admitted_context {$::GX::checks==$start}
}
check full_validation_at_both_callback_boundaries {$::GX::checks==2}
check presentation_scope_removed {![dict exists $::GX::PreviewGui::mounts fixture presentation_turn]}
::GX::_datasetPreviewGuiPresentationCall fixture {
    set start $::GX::checks
    update idletasks
    ::GX::_datasetPreviewGuiPresentationRequire fixture
    check idle_reentry_revalidates {$::GX::checks>$start}
}
::GX::_datasetPreviewGuiPresentationCall fixture {
    set start $::GX::checks
    update
    ::GX::_datasetPreviewGuiPresentationRequire fixture
    check event_reentry_revalidates {$::GX::checks>$start}
}
set result [catch {::GX::_datasetPreviewGuiPresentationCall fixture {
    set ::GX::current 0
    ::GX::_datasetPreviewGuiPresentationRequire fixture
}} reason]
check changed_source_refused_at_callback_end {$result && ![dict exists $::GX::PreviewGui::mounts fixture]}
set ::GX::current 1
mount
set result [catch {::GX::_datasetPreviewGuiPresentationCall fixture {
    set ::GX::token session2
    ::GX::_datasetPreviewGuiPresentationRequire fixture
}} reason]
check session_change_refused_inside_presentation {$result}
set ::GX::token session1;set ::GX::current 1
mount
set queuedGeneration [incr ::GX::PreviewGui::cacheSerial]
dict set ::GX::PreviewGui::mounts fixture curve_generation $queuedGeneration
dict set ::GX::PreviewGui::mounts fixture curve_subscription queued-ticket
set ::delivered 0
proc ::GX::GuardFixture::callback {receipt} {incr ::delivered}
proc ::GX::datasetPreviewCacheUnsubscribe {ticket} {return 1}
::GX::_datasetPreviewGuiCachedCurvesPrepared fixture $queuedGeneration ::GX::GuardFixture::callback {status error message {Synthetic completed request}}
check queued_delivery_retains_cancel_ticket {[dict get $::GX::PreviewGui::mounts fixture curve_subscription] eq {queued-ticket}}
check queued_delivery_cancel_accepted {[::GX::datasetPreviewGuiCacheCancel fixture queued-ticket]}
update
check cancelled_queued_callback_suppressed {$::delivered==0}
set f [open [file join $out result.tcldict] w];puts $f $assertions;close $f
puts [list PASS [dict size $assertions]]
destroy .
exit
