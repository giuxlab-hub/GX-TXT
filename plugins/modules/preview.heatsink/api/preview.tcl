# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::HeatsinkPreview {
    variable root [file dirname [file dirname [info script]]]
    variable mounts {}
    variable serial 0
}
proc ::GX::HeatsinkPreview::preview {context} {
    return [dict create tabs {{id heatsink_properties label Properties kind gui} {id heatsink_model label {3D Model} kind gui}}]
}
proc ::GX::HeatsinkPreview::guiLibraryLoad {artifact} {
    ::GX::modulePublicApiActivate contract.heatsink_workbench HEATSINK_DATASET_API_v1
    set json [::GX::Heatsink::readFile [dict get $artifact source_path] [dict get $artifact sha256]]
    set record [::GX::Heatsink::decode $json]
    return [dict create json $json record $record label [dict get $record label]]
}
proc ::GX::HeatsinkPreview::guiMount {host context {data {}}} {
    variable root
    variable mounts
    variable serial
    if {$data eq {}} {
        ::GX::modulePublicApiActivate contract.heatsink_workbench HEATSINK_DATASET_API_v1
        set data [::GX::Heatsink::read [dict get $context dataset_id]]
    }
    set json [dict get $data json]
    set mode [expr {[dict get $context tab_id] eq {heatsink_model} ? {model} : {properties}}]
    ::GX::viewerGuiDesignPreviewMount [::GX::viewerGuiDesignRead [file join $root source ${mode}.gxtxt-viewer]] $host ::GX::HeatsinkPreview::action
    ::GX::datasetPreviewGuiControlSet $host heading [dict get $data record label]
    if {$mode eq {properties}} {
        ::GX::datasetPreviewGuiTableSet $host property_table [::GX::Heatsink::properties $json]
        return
    }
    set panel [dict get [::GX::_datasetPreviewGuiControl $host surface] widget]
    set viewport [::GX::native3DViewportCreate $panel.model {width 510 height 350 pick_marker 0 axes_world 0 camera_up {0;0;1} lighting_ambient .66 background_rgb {.24;.27;.32}}]
    pack $panel.model -fill both -expand 1
    set generation [incr serial]
    dict set mounts $host [dict create generation $generation viewport $viewport allocation {} source {}]
    ::GX::datasetPreviewGuiControlSet $host state {Preparing heatsink model…}
    if {[catch {::GX::Heatsink::prepare $json [list ::GX::HeatsinkPreview::ready $host $generation]} reason]} {
        ::GX::datasetPreviewGuiControlSet $host state $reason
    }
}
proc ::GX::HeatsinkPreview::ready {host generation source message} {
    variable mounts
    set allocation [::GX::Heatsink::get $source allocation_id]
    if {![dict exists $mounts $host] || [dict get $mounts $host generation] != $generation} {
        ::GX::Heatsink::release $allocation
        return
    }
    if {$source eq {}} {return [::GX::datasetPreviewGuiControlSet $host state $message]}
    dict set mounts $host source $source
    dict set mounts $host allocation $allocation
    set viewport [dict get $mounts $host viewport]
    set widget [dict get [::GX::native3DViewportInspect $viewport] widget]
    if {![winfo viewable $widget]} {
        bind $widget <Map> +[list after idle [list ::GX::HeatsinkPreview::show $host $generation]]
    } else {show $host $generation}
}
proc ::GX::HeatsinkPreview::show {host generation} {
    variable mounts
    if {![dict exists $mounts $host] || [dict get $mounts $host generation] != $generation} return
    set source [dict get $mounts $host source]
    if {$source eq {}} return
    dict set mounts $host source {}
    set viewport [dict get $mounts $host viewport]
    if {[catch {
        ::GX::native3DViewportBind $viewport $source
        ::GX::native3DViewportSubscribe $viewport error [list ::GX::HeatsinkPreview::renderError $host]
        ::GX::datasetPreviewGuiControlSet $host state {Read-only model}
    } reason]} {::GX::datasetPreviewGuiControlSet $host state $reason}
}
proc ::GX::HeatsinkPreview::renderError {host viewport event detail} {
    catch {::GX::datasetPreviewGuiControlSet $host state [dict get $detail message]}
}
proc ::GX::HeatsinkPreview::action {args} {}
proc ::GX::HeatsinkPreview::guiDispose {host args} {
    variable mounts
    if {![dict exists $mounts $host]} return
    set instance [dict get $mounts $host]
    dict unset mounts $host
    catch {::GX::native3DViewportRelease [dict get $instance viewport]}
    ::GX::Heatsink::release [dict get $instance allocation]
}
