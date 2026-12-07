# SPDX-License-Identifier: GPL-3.0-or-later
# Read a disposable prior-renderer Session; never edit its scientific contents.
lassign $argv framework fixture out
if {[file exists $out]} {error {A fresh output directory is required}}
file mkdir $out
foreach key {XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME GXTXT_INSTALLATION_ROOT GXTXT_RESOURCE_ROOT GXTXT_RESOURCE_STORAGE GXTXT_JOB_ROOT} {set ::env($key) [file join $out $key]}
set argv0 __p007_preview_cache_upgrade__
source [file join $framework gxtxt_pipeline.tcl]
::GX::defaults;::GX::loadModuleCatalog
set f [open [file join $fixture fixture.tcldict]];set fixtureRecord [read $f];close $f
set ::GX::currentSession [dict get $fixtureRecord session]
::GX::loadManifest [file join $::GX::currentSession metadata manifest.ini]
::GX::loadDatasetRegistry $::GX::currentSession
set id SINGLE_50000
set saved [::GX::datasetPreviewConfigurationRead $id]
set key [dict get $saved last_render key]
set result [::GX::datasetPreviewCacheRead $id $key 1]
if {$result eq {} || [dict get $result current]} {error {Expected an authenticated prior-renderer cache, marked noncurrent}}
if {[dict get $result source] ne [::GX::datasetPreviewCacheSource $id]} {error {Fixture scientific source is not identical}}
if {[::GX::datasetPreviewCacheRead $id $key] ne {}} {error {Prior renderer must not be served as a current cache hit}}
set next [::GX::datasetPreviewCacheKey $id [dict get $result options]]
if {$next eq $key} {error {Fixture renderer key did not change}}
set record [dict create pass 1 old_key $key current_key $next source_unchanged 1 old_cache_current [dict get $result current] invalidation_reason [dict get $result invalidation_reason]]
set f [open [file join $out RESULT.tcldict] w];puts $f $record;close $f
puts $record
