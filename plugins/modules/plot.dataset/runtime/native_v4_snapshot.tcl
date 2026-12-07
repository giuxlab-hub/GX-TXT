# Isolated scientific snapshot worker: canonical Dataset ZIPs are imported only
# into newly owned disposable Session storage, never into the operator Session.
lassign $argv framework directory graph work
set argv0 __gxtxt_native_v4_snapshot__
if {[llength $argv] ni {4 5} || ![file isdirectory $work] || [file type $work] ne {directory}} {error {Native snapshot worker requires its parent-owned operation directory}}
set output $directory
if {[llength $argv]==5} {
    set output [file normalize [lindex $argv 4]]
    if {$output ne [file join [file normalize $work] output]} {error {Native snapshot staging must remain in its parent-owned operation directory}}
    file mkdir $output
}
set private [file join [file normalize $work] native_snapshot]
if {[file exists $private]} {error {Native snapshot work directory is already in use}}
file mkdir [file join $private metadata]
foreach key {XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME GXTXT_RESOURCE_STORAGE GXTXT_JOB_ROOT} {set ::env($key) [file join $private config $key]}
try {
    source [file join $framework gxtxt_pipeline.tcl]
    set fields {}
    foreach {field relative} {storage.cache_dir cache storage.temp_dir tmp scripts.user_root scripts} {
        set path [file join $private $relative];file mkdir $path
        ::GX::configurationRegister $field [dict create group {Native snapshot worker} label $field type path default $path scope user]
        ::GX::configurationSet $field $path;lappend fields $field
    }
    # Disposable scientific import does not need an automatic GUI Preview Job.
    # Such a durable service cannot outlive the parent's operation allocation.
    ::GX::configurationRegister preview.cache_enabled [dict create group Preview label {Prepare Dataset previews after publication} type boolean default 0 scope user]
    ::GX::configurationSet preview.cache_enabled 0;lappend fields preview.cache_enabled
    ::GX::configurationSave $fields 0
    ::GX::defaults;::GX::configurationSave $fields 1;::GX::loadModuleCatalog
    set ::GX::cfg(output_root) [file join $private sessions]
    ::GX::createNewSession native_scientific_snapshot
    ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    set manifest [::GX::PlotDatasetAPIv4::snapshotValidate $directory $graph]
    dict for {id resource} [dict get $manifest datasets] {::GX::portableResourceImport [file join $directory [dict get $resource archive]] [dict create dataset_id $id]}
    set spec [dict get $manifest spec];::GX::PlotDatasetAPIv4::validateSpec $spec
    set artifact [file join $output graph.native.[pid].png]
    if {$graph eq {plot.dataset.xyz}} {
        ::GX::PlotDatasetAPIv4::render3DSpec $spec $artifact presentation
        set backend Native3D
    } else {
        set model [::GX::PlotDatasetAPIv4::modelFromSpec $spec]
        set graphics [::GX::PlotDatasetAPIv4::_get [::GX::PlotDatasetAPIv4::_get $model native_presentation {}] graphics {}]
        set receipt [::GX::PlotDatasetAPIv4::renderModel $model $artifact [::GX::PlotDatasetAPIv4::_get $graphics width_px 1000] [::GX::PlotDatasetAPIv4::_get $graphics height_px 720]]
        set presentation [::GX::PlotDatasetAPIv4::_renderSettingsPresentation $model $receipt]
        set backend Native2D
    }
    set fields [dict create schema {text PLOT_RENDER_PRODUCER_RECEIPT_v1} version {int 1} presentation $presentation \
        renderer_api {text PLOT_DATASET_API_v4} backend [list text $backend] png_sha256 [list text [::GX::sha256File $artifact]] \
        completeness [list text [::GX::PlotDatasetAPIv4::_renderSettingsCompleteness $presentation]]]
    set stream [open [file join $output graph.png.presentation.json] w]
    try {fconfigure $stream -encoding utf-8;puts -nonewline $stream [::GX::nativeWorkspaceJsonEncode [list object $fields]]} finally {close $stream}
    file rename -force -- $artifact [file join $output graph.png]
    set geometry [::GX::plotRegionMetadataPath $artifact];if {[file isfile $geometry]} {file rename -force -- $geometry [::GX::plotRegionMetadataPath [file join $output graph.png]]}
    set xrange [file join [file dirname $geometry] "[file rootname [file tail $artifact]].xrange.ini"];if {[file isfile $xrange]} {file rename -force -- $xrange [file join [file dirname $geometry] graph.xrange.ini]}
} finally {
    # This interpreter owns only its disposable snapshot renderer. Retire it
    # through the original host before deleting its profile or returning the
    # operation lease to the parent; do not depend on interpreter-exit timing.
    if {[llength [info commands ::GX::Engine3D::stopWorker]]} {::GX::Engine3D::stopWorker}
    # Canonical import can start this interpreter's ordinary cache/metadata
    # requests. Close their existing owners and wait for terminal EOF before
    # deleting the private profile; no parent/session requests are visible here.
    if {[llength [info commands ::GX::apiCatalogClose]]} {::GX::apiCatalogClose}
    if {[info exists ::GX::PreviewCache::tasks]} {foreach key [dict keys $::GX::PreviewCache::tasks] {::GX::datasetPreviewCacheCancel $key}}
    if {[info exists ::GX::scriptJobRequests]} {
        foreach request [dict keys $::GX::scriptJobRequests] {::GX::scriptJobRequestCancel $request closed}
        set deadline [expr {[clock milliseconds]+4000}]
        while {[dict size $::GX::scriptJobRequests] && [clock milliseconds]<$deadline} {
            after 10 {set ::nativeSnapshotShutdownTick 1};vwait ::nativeSnapshotShutdownTick
        }
        if {[dict size $::GX::scriptJobRequests]} {error {Native snapshot owned descendants did not reach terminal EOF; operation allocation remains protected}}
    }
    file delete -force -- $private
}
