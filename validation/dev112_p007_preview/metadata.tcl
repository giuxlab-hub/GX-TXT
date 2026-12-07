lassign $argv framework fixture
foreach key {XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME GXTXT_INSTALLATION_ROOT GXTXT_RESOURCE_ROOT GXTXT_RESOURCE_STORAGE GXTXT_JOB_ROOT} {set ::env($key) [file join $fixture metadata_profile_[pid] $key]}
set argv0 __metadata_profile__
source [file join $framework gxtxt_pipeline.tcl]
::GX::defaults;::GX::loadModuleCatalog
set f [open [file join $fixture fixture.tcldict]];set data [read $f];close $f
set session [dict get $data session]
set ::GX::currentSession $session
::GX::loadDatasetRegistry $session
set expected [::GX::datasetMetadataRead $session SINGLE_50000]
set start [clock microseconds]
for {set i 0} {$i<20} {incr i} {if {[::GX::datasetMetadataRead $session SINGLE_50000] ne $expected} {error {Metadata changed}}}
puts [list 20_reads_ms [expr {([clock microseconds]-$start)/1000.0}]]
