# SPDX-License-Identifier: GPL-3.0-or-later
lassign $argv framework fixture out profileDataset
if {$profileDataset eq {}} {set profileDataset MULTI_50000}
if {[file exists $out]} {error {A fresh GUI output directory is required}}
file mkdir $out
foreach key {XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME GXTXT_INSTALLATION_ROOT GXTXT_RESOURCE_ROOT GXTXT_RESOURCE_STORAGE GXTXT_JOB_ROOT} {set ::env($key) [file join $out $key]}
set argv0 __p007_preview_gui__
source [file join $framework gxtxt_pipeline.tcl]
set argv {};::GX::main
wm geometry . 1500x1000
set f [open [file join $fixture fixture.tcldict]];set data [read $f];close $f
set ::bgerrors {};set ::latencies {};set ::lastBeat [clock milliseconds];set ::starts {};set ::readySerial 0
proc bgerror {message} {lappend ::bgerrors [list $message $::errorInfo];log background_error [list $message $::errorInfo]}
proc beat {} {set now [clock milliseconds];lappend ::latencies [expr {$now-$::lastBeat}];set ::lastBeat $now;after 20 beat}
proc log {kind value} {set f [open [file join $::out events.tcldict] a];puts $f [list [clock milliseconds] $kind $value];close $f}
proc timing {cmd args} {
    set op [lindex $args end];set name [lindex $cmd 0]
    if {$op eq {enter}} {dict lappend ::starts $name [clock microseconds]} else {
        set stack [dict get $::starts $name];set start [lindex $stack end];dict set ::starts $name [lrange $stack 0 end-1]
        log duration_ms [list $name [expr {([clock microseconds]-$start)/1000.0}]]
        if {[namespace tail $name] eq {_datasetPreviewLiveReady} && [dict get [lindex $cmd end] status] ne {preparing}} {incr ::readySerial}
    }
}
foreach name {datasetPreviewLiveAdopt _datasetPreviewLiveReady _datasetPreviewCacheValidateCompletion _datasetPreviewLivePersistReceipt datasetPreviewLiveExtensionTabs datasetPreviewLiveStandardTabs datasetDigitizerPreviewRender datasetDigitizerPreviewAttachNative datasetAuthorityTransaction _datasetPrivateUpdate _datasetMetadataWriteAll _datasetMetadataWriteAll_before_catalog saveDatasetRegistry saveDatasetRegistry_before_catalog datasetCatalogObserve datasetRevisionToken sessionInspectionDatasetPayload datasetPreviewCacheKey datasetPreviewCacheSource datasetPreviewLiveCatalogChanged _datasetPreviewGuiChanged _datasetPreviewGuiRequire _datasetPreviewLiveRenderResume _datasetPreviewGuiCachedCurvesDeliver _datasetPreviewGuiCacheDeliver} {
    if {[llength [info commands ::GX::$name]]} {trace add execution ::GX::$name {enter leave} timing}
}
proc pause {ms} {after $ms {set ::awake 1};vwait ::awake}
proc check {name expression} {set pass [uplevel 1 [list expr $expression]];log check [list $name $pass];if {!$pass} {error "Preview check failed: $name"}}
proc capture {name} {update idletasks;exec import -window [winfo id .] [file join $::out $name.png]}
proc renderCase {label id explicit} {
    pause 50
    set ::latencies {};set ::lastBeat [clock milliseconds]
    set start [clock milliseconds];set ready $::readySerial
    log render_start [list $label $id]
    if {$explicit} {::GX::datasetPreviewLiveActivate $id 1} else {::GX::datasetBrowserActivate $id}
    log activation_return [list $label [expr {[clock milliseconds]-$start}]]
    set deadline [expr {[clock milliseconds]+90000}]
    set complete 0
    while {[clock milliseconds]<$deadline} {
        if {[dict exists $::GX::PreviewLive::active rendered_key] && [dict get $::GX::PreviewLive::active id] eq $id &&
            [dict exists $::GX::PreviewLive::active representation current] && [dict get $::GX::PreviewLive::active representation current] &&
            [dict exists $::GX::PreviewLive::active key] && [dict get $::GX::PreviewLive::active key] eq [dict get $::GX::PreviewLive::active rendered_key] &&
            ![dict exists $::GX::PreviewLive::active render_task] &&
            ![string match {Preparing*} [::GX::datasetPublicationV2DictDefault $::GX::PreviewLive::active status_2d {}]] &&
            ![string match {Preview unavailable*} [::GX::datasetPublicationV2DictDefault $::GX::PreviewLive::active status_2d {}]]} {set complete 1;break}
        pause 20
    }
    set usable [expr {[clock milliseconds]-$start}]
    pause 25
    check ${label}_usable {$complete}
    log usable [list $label $id total_ms $usable]
    log heartbeat_ms [list $label $::latencies]
    set rep [dict get $::GX::PreviewLive::active representation]
    log extensions [list $label mounts [dict keys $::GX::PreviewGui::mounts] diagnostics [::GX::datasetPublicationV2DictDefault $::GX::PreviewLive::active extension_diagnostics {}]]
    log representation [list $label key [dict get $rep key] kind [dict get $rep kind] source_verification [dict get $rep digitizer host_source_verification] preparation_ms [::GX::datasetPublicationV2DictDefault $rep preparation_ms unavailable]]
    check ${label}_verified_source {[dict get $rep digitizer host_source_verification status] eq {verified}}
    check ${label}_complete_rows {[dict get $rep row_count]==50000 && [dict get $rep digitizer unique_point_count]==50000}
    capture ${label}_first
    pause 150
}
proc windowClosed {actual} {if {$actual eq {.}} {log window_destroyed {}}}
bind . <Destroy> +[list windowClosed %W]
set failed [catch {
    log native_digest_available [expr {[llength [info commands ::GX::apiCatalogNative]]>0}]
    ::GX::openSessionPath [dict get $data session]
    ::GX::datasetPreviewCacheInit;::GX::configurationSet preview.cache_enabled 0
    .top.nb select .top.nb.channels
    .top.nb.channels.views select .top.nb.channels.views.preview
    pause 300;beat
    foreach sidecar {1} {
        ::GX::moduleSetEnabled preview.curve_digitizer $sidecar
        log sidecar [list enabled [::GX::moduleIsEnabled preview.curve_digitizer]]
        foreach id [list $profileDataset] {
            ::GX::datasetPreviewStop
            ::GX::datasetPreviewCacheClear $::GX::currentSession
            renderCase sidecar${sidecar}_${id}_cold $id 0
            renderCase sidecar${sidecar}_${id}_warm $id 1
            renderCase sidecar${sidecar}_${id}_repeat $id 1
            if {$sidecar} {
                set found 0
                dict for {host record} $::GX::PreviewGui::mounts {
                    if {[dict get $record dataset] ne $id || ![dict exists $record controls load]} continue
                    set button [dict get $record controls load widget]
                    .top.nb.preview.live.panes select [dict get $record root]
                    pause 50
                    update idletasks
                    set begin [clock milliseconds];set ::latencies {};set ::lastBeat $begin
                    foreach traceName {::GX::DigitizerFamilyPreview::_cachedCurvesReady ::GX::DigitizerFamilyPreview::_displayCachedCurves ::GX::DigitizerFamilyPreview::_cachedCurvesMountReady ::GX::DigitizerFamilyPreview::_prepareCachedCurves ::GX::DigitizerFamilyPreview::_mountCachedCurves ::GX::DigitizerFamilyPreview::_schema ::GX::CurveDigitizerDataset::read ::GX::PlotDatasetAPIv4::widgetCreate ::GX::PlotDatasetAPIv4::widgetConfigure ::GX::PlotDatasetAPIv4::_modelChecks ::GX::PlotDatasetAPIv4::widgetDraw} {
                        if {[llength [info commands $traceName]]} {trace add execution $traceName {enter leave} timing}
                    }
                    $button invoke
                    set limit [expr {[clock milliseconds]+30000}]
                    while {[clock milliseconds]<$limit && ![dict exists $::GX::DigitizerFamilyPreview::state $host plot]} {pause 20}
                    pause 25
                    check companion_curves_loaded {[dict exists $::GX::DigitizerFamilyPreview::state $host plot]}
                    update idletasks
                    check companion_plot_mapped {[winfo ismapped [dict get $::GX::DigitizerFamilyPreview::state $host plot]]}
                    set companionUsable [expr {[clock milliseconds]-$begin}]
                    pause 25
                    log companion_load [list $id total_ms $companionUsable heartbeat_ms $::latencies]
                    capture sidecar${sidecar}_${id}_companion_curves
                    set found 1;break
                }
                check companion_mounted {$found}
            }
            capture sidecar${sidecar}_$id
        }
    }
    ::GX::datasetPreviewStop;::GX::datasetPreviewCacheClear $::GX::currentSession
    ::GX::datasetPreviewLiveActivate SINGLE_50000 1
    pause 75
    .top.nb.preview.live.actions.cancel invoke
    pause 300
    check cancel_visible {[string match {Preparation cancelled*} [dict get $::GX::PreviewLive::active status_2d]]}
    ::GX::datasetPreviewLiveRelease
    pause 100
    renderCase reopened SINGLE_50000 1
    check no_background_errors {![llength $::bgerrors]}
} message options]
log result [dict create pass [expr {!$failed}] message $message options $options]
::GX::datasetPreviewStop
pause 500
log close_start {}
destroy .
log receipt_drain_complete [list active $::GX::PreviewLive::receiptActive pending [dict size $::GX::PreviewLive::receiptPending]]
if {[llength $::bgerrors]} {set failed 1;log closure_background_errors $::bgerrors}
exit $failed
