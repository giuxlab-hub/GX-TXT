# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::PerfboardPreview {
    variable designFile [file join [file dirname [info script]] .. source design.gxtxt-viewer]
    variable mounts {}
    variable serial 0
}
proc ::GX::PerfboardPreview::preview {context} {
    return [dict create tabs [list [dict create id perfboard label {Perfboard} kind gui]]]
}
proc ::GX::PerfboardPreview::guiMount {host context} {
    variable mounts
    variable serial
    variable designFile
    ::GX::modulePublicApiActivate contract.perfboard PERFBOARD_DATASET_API_v1
    set id [dict get $context dataset_id]
    set bare [expr {[::GX::datasetField $id contract {}] eq {electronics.perfboard.board}}]
    if {$bare} {
        set row [::GX::Perfboard::boardRead $id]
        set json [::GX::Perfboard::boardModel [dict get $row json]]
        set model [::GX::Perfboard::decode $json]
    } else {
        set row [::GX::Perfboard::read $id]
        set json [dict get $row json];set model [dict get $row model]
    }
    ::GX::viewerGuiDesignPreviewMount [::GX::viewerGuiDesignRead $designFile] $host ::GX::PerfboardPreview::action
    set panel [dict get [::GX::_datasetPreviewGuiControl $host geometry_surface] widget]
    set viewport [::GX::native3DViewportCreate $panel.viewport {width 510 height 350 pick_marker 0 axes_world 0 lighting_ambient .62 camera_up {0;0;1}}]
    pack $panel.viewport -fill both -expand 1
    set generation [incr serial]
    dict set mounts $host [dict create generation $generation viewport $viewport]
    ::GX::datasetPreviewGuiControlSet $host title_line [dict get $model title]
    set rows {}
    foreach board [dict get $model boards] {
        lappend rows [list [dict get $board id] [dict get $board pattern] [dict get $board substrate] \
             "[dict get $board rows] × [dict get $board columns]" [dict get $board pitch_mm] \
             [dict get $board thickness_mm] [dict get $board z_mm]]
    }
    ::GX::datasetPreviewGuiTableSet $host board_rows $rows
    if {$bare} {
        set pages [::GX::datasetPreviewGuiControlConfigure $host pages {}]
        $pages hide [::GX::datasetPreviewGuiControlConfigure $host n {}]
        set board [lindex [dict get $model boards] 0]
        set width [expr {[dict get $board columns]*[dict get $board pitch_mm]}]
        set height [expr {[dict get $board rows]*[dict get $board pitch_mm]}]
        ::GX::datasetPreviewGuiControlSet $host preview_status             "[dict get $board substrate] · [dict get $board color] · [format %.2f $width] × [format %.2f $height] mm"
        ::GX::Perfboard::scene $json [list ::GX::PerfboardPreview::ready $host $generation [dict get $model title]]
        return
    }
    set report [::GX::Perfboard::report $json]
    set nets [lmap n [dict get $report nets] {list [dict get $n name] [llength [dict get $n terminals]] [llength [dict get $n holes]]}]
    ::GX::datasetPreviewGuiTableSet $host net_rows [lrange $nets 0 999]
    set issues [lmap item [dict get $report issues] {list [dict get $item kind] [dict get $item message]}]
    ::GX::datasetPreviewGuiTableSet $host issue_rows [lrange $issues 0 999]
    ::GX::datasetPreviewGuiControlSet $host preview_status "[llength $rows] boards · [llength $nets] nets · [llength $issues] findings"
    ::GX::Perfboard::scene $json [list ::GX::PerfboardPreview::ready $host $generation [dict get $model title]]
}
proc ::GX::PerfboardPreview::ready {host generation title reply} {
    variable mounts
    if {![dict exists $mounts $host] || [dict get $mounts $host generation]!=$generation} return
    if {![dict get $reply ok]} {::GX::datasetPreviewGuiControlSet $host preview_status [dict get $reply error];return}
    set viewport [dict get $mounts $host viewport]
    set canvas [dict get [::GX::native3DViewportInspect $viewport] widget].canvas
    if {![winfo viewable $canvas]} {
        # The Preview notebook mounts panes before selecting a page. Wait for
        # its canvas to have real dimensions before fitting the first frame.
        bind $canvas <Map> [list after idle [list ::GX::PerfboardPreview::ready $host $generation $title $reply]]
        return
    }
    bind $canvas <Map> {}
    if {[catch {
        ::GX::native3DViewportBind $viewport [dict create kind retained_layers \
            directory [dict get $reply directory] layers [dict get $reply scene layers] caption $title]
        set subscription [::GX::native3DViewportSubscribe $viewport ready \
            [list ::GX::PerfboardPreview::fit $host $generation]]
        dict set mounts $host fit_subscription $subscription
    } message]} {
        ::GX::datasetPreviewGuiControlSet $host preview_status $message
    }
}
proc ::GX::PerfboardPreview::fit {host generation viewport event detail} {
    variable mounts
    if {![dict exists $mounts $host] || [dict get $mounts $host generation]!=$generation} return
    ::GX::native3DViewportUnsubscribe $viewport [dict get $mounts $host fit_subscription]
    dict unset mounts $host fit_subscription
    ::GX::native3DViewportCommand $viewport preset fit_scene
}
proc ::GX::PerfboardPreview::action {host command args} {}
proc ::GX::PerfboardPreview::guiDispose {host args} {
    variable mounts
    if {[dict exists $mounts $host]} {
        catch {::GX::native3DViewportRelease [dict get $mounts $host viewport]}
        dict unset mounts $host
    }
}
