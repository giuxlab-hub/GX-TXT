# SPDX-License-Identifier: GPL-3.0-or-later
# Isolated Tcl/VTK process. Standard output is a one-line Tcl-list protocol.
if {[llength $argv] ni {1 2}} {puts stderr "Usage: renderer_worker.tcl <bridge-library> ?readonly?";exit 2}
set readonly [expr {[lindex $argv 1] eq "readonly"}]
load [lindex $argv 0] Gx3deviewer
fconfigure stdin -buffering line -encoding utf-8 -translation lf
fconfigure stdout -buffering line -encoding utf-8 -translation lf
puts "GX3DE_VIEWER_WORKER_READY"
while {[gets stdin line] >= 0} {
    if {[catch {
        set command [lindex $line 0]
        set args [lrange $line 1 end]
        if {$readonly&&$command ni {capabilities frame_transport sketch_resources render graphics_probe focus_logical pick display_objects preset navcube_pick navcube_click navigate navigate_batch camera viewport scientific_axes projection export_png export_vector export_receipt close}} {error {Read-only consultation worker rejects this operation}}
        switch -- $command {
            capabilities {if {[llength $args]} {error "capabilities takes no arguments"};set result [::GX3DEViewer::capabilities]}
            frame_transport {if {[llength $args] ni {1 2}} {error {frame_transport expects png|fast_png with optional destination, or native_x11 with window ID}};set result [::GX3DEViewer::frame_transport {*}$args]}
            sketch_resources {if {[llength $args]!=3} {error {sketch_resources expects operation, changes and PNG}};set result [::GX3DEViewer::sketch_resources {*}$args]}
            projection {if {[llength $args] ni {1 2 4}} {error "projection expects operation, optional query argument or finite plane-fit request"};set result [::GX3DEViewer::projection {*}$args]}
            cad {if {[llength $args]!=3} {error "cad expects owner scope, action and request"};set result [::GX3DEViewer::cad {*}$args]}
            render {if {[llength $args] != 5} {error "render expects scene, PNG, width, height, stage"};set result [::GX3DEViewer::render {*}$args]}
            validate_dataset_layer {
                if {[llength $args] != 1} {error "validate_dataset_layer expects a prepared Dataset layer"}
                set result [::GX3DEViewer::validate_dataset_layer [lindex $args 0]]
            }
            graphics_probe {if {[llength $args] != 1} {error "graphics_probe expects policy"};set result [::GX3DEViewer::graphics_probe {*}$args]}
            focus_logical {if {[llength $args]!=2} {error "focus_logical expects reference PNG"};set result [::GX3DEViewer::focus_logical {*}$args]}
            pick {set result [::GX3DEViewer::pick {*}$args]}
            display_objects {set result [::GX3DEViewer::display_objects {*}$args]}
            texture_anchor {if {[llength $args]!=5} {error "texture_anchor expects x,y,verified PNG,width,height"};set result [::GX3DEViewer::texture_anchor {*}$args]}
            preset {if {[llength $args] != 5} {error "preset expects preset, layer, PNG, width, height"};set result [::GX3DEViewer::preset {*}$args]}
            presentation {if {[llength $args]!=3} {error "presentation expects layer fields PNG"};set result [::GX3DEViewer::presentation {*}$args]}
            camera {if {[llength $args] != 2} {error "camera expects camera dictionary and PNG"};set result [::GX3DEViewer::camera {*}$args]}
            viewport {if {[llength $args]!=3} {error "viewport expects width height PNG"};set result [::GX3DEViewer::viewport {*}$args]}
            scientific_axes {if {[llength $args]!=2} {error "scientific_axes expects visible PNG"};set result [::GX3DEViewer::scientific_axes {*}$args]}
            navcube_pick {if {[llength $args] != 2} {error "navcube_pick expects x,y"};set result [::GX3DEViewer::navcube_pick {*}$args]}
            navcube_click {if {[llength $args] != 3} {error "navcube_click expects x,y,PNG"};set result [::GX3DEViewer::navcube_click {*}$args]}
            navigate {if {[llength $args] != 4} {error "navigate expects mode, delta x, delta y, PNG"};set result [::GX3DEViewer::navigate {*}$args]}
            navigate_batch {if {[llength $args] != 2} {error {navigate_batch expects ordered camera steps and PNG}};set result [::GX3DEViewer::navigate_batch {*}$args]}
            gizmo_select {if {[llength $args] != 7} {error "gizmo_select expects layer, space, families, pivot, marker, size, PNG"};set result [::GX3DEViewer::gizmo_select {*}$args]}
            gizmo_pick {if {[llength $args] != 2} {error "gizmo_pick expects x,y"};set result [::GX3DEViewer::gizmo_pick {*}$args]}
            gizmo_begin {if {[llength $args] != 2} {error "gizmo_begin expects x,y"};set result [::GX3DEViewer::gizmo_begin {*}$args]}
            gizmo_update {if {[llength $args] != 3} {error "gizmo_update expects x,y,PNG"};set result [::GX3DEViewer::gizmo_update {*}$args]}
            gizmo_end {if {[llength $args] != 1} {error "gizmo_end expects accept"};set result [::GX3DEViewer::gizmo_end {*}$args]}
            export_png {if {[llength $args] ni {3 4}} {error "export_png expects path, width, height and optional graphics policy"};set result [::GX3DEViewer::export_png {*}$args]}
            timeline {if {[llength $args] != 3} {error "timeline expects action, value, PNG"};set result [::GX3DEViewer::timeline {*}$args]}
            timeline_capture {if {[llength $args]!=3} {error {timeline_capture expects sample index, source label and PNG}};set result [::GX3DEViewer::timeline_capture {*}$args]}
            plane_begin {if {[llength $args] != 6} {error "plane_begin expects target, action, handle, slot, x, y"};set result [::GX3DEViewer::plane_begin {*}$args]}
            plane_update {if {[llength $args] != 3} {error "plane_update expects x, y, PNG"};set result [::GX3DEViewer::plane_update {*}$args]}
            plane_end {if {[llength $args] != 1} {error "plane_end expects accept"};set result [::GX3DEViewer::plane_end {*}$args]}
            export_vector {if {[llength $args]!=2} {error "export_vector expects path format"};set result [::GX3DEViewer::export_vector {*}$args]}
            export_receipt {if {[llength $args]!=0} {error {export_receipt expects no arguments}};set result [::GX3DEViewer::export_receipt]}
            close {::GX3DEViewer::close;set result closed}
            default {error "Unknown renderer worker command"}
        }
    } error]} {set response [list error $error]} else {set response [list ok $result]}
    # Keep nested values and multiline diagnostics exact in the existing
    # one-physical-line Tcl-list reply, without evaluating their contents.
    set wireWords {}
    foreach word $response {
        if {[regexp {[\r\n]} $word]} {
            lappend wireWords [format {"%s"} [string map [list \\ \\\\ \" \\\" \n \\n \r \\r] $word]]
        } else {lappend wireWords [list $word]}
    }
    puts [join $wireWords { }]
    flush stdout
    if {$command eq "close"} break
}
