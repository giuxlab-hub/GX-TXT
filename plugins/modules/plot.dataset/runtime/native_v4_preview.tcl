# Read-only native preparation worker, used by the existing shared scientific
# consultation host. It writes only the caller-owned output directory.
lassign $argv framework session reference output snapshot snapshotSha legendInput legendSha
set argv0 __native_plot_v4_prepare__
source [file join $framework gxtxt_pipeline.tcl]
::GX::defaults;::GX::loadModuleCatalog
set ::GX::currentSession $session
::GX::loadDatasetRegistry $session
::GX::loadManifest [file join $session metadata manifest.ini]
::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
if {$snapshot eq {}} {
    ::GX::PlotDatasetAPIv4::prepare3DPreview $reference $output
} else {
    if {[file dirname [file normalize $snapshot]] ne [file normalize $output] ||
        ![file exists $snapshot] || [file type $snapshot] ne {file} || [file size $snapshot]>8388608 ||
        [::GX::sha256File $snapshot] ne $snapshotSha} {error {Native Plot preparation input changed or is outside its output directory}}
    set channel [open $snapshot r]
    try {fconfigure $channel -encoding utf-8;set spec [read $channel 8388609]} finally {close $channel}
    if {[string bytelength $spec]>8388608 || [dict get $spec graph_id] ne [dict get $reference graph_id]} {error {Native Plot preparation input has an invalid graph identity or size}}
    set guardedCommand {}
    if {$legendInput ne {}} {
        if {[file dirname [file normalize $legendInput]] ne [file normalize $output] ||
            ![file exists $legendInput] || [file type $legendInput] ne {file} || [file size $legendInput]>8388608 ||
            [::GX::sha256File $legendInput] ne $legendSha} {error {Original Source legend preparation input changed or is outside its output directory}}
        set channel [open $legendInput r]
        try {fconfigure $channel -encoding utf-8;set guardedCommand [read $channel 8388609]} finally {close $channel}
        if {![llength $guardedCommand]} {error {Original Source legend preparation input is empty}}
    }
    ::GX::PlotDatasetAPIv4::_prepare3DPreviewSpec $spec $output [expr {$guardedCommand eq {}?{}:$reference}] $guardedCommand
}
puts NATIVE3D_PREPARED
