# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::MechanicalComponentPreview {
    variable designFile [file join [file dirname [info script]] .. source design.gxtxt-viewer]
    variable mounts {}
    variable serial 0
}

proc ::GX::MechanicalComponentPreview::preview {context} {
    return [dict create tabs [list [dict create id mechanical_component label {Mechanical Component} kind gui]]]
}
proc ::GX::MechanicalComponentPreview::guiLibraryLoad {artifact} {
    ::GX::acquisitionHandlerLoadModule acq.mechanical_component
    set json [::GX::MechanicalComponentAcquisition::definition [dict get $artifact source_path]]
    set model [::GX::MechanicalComponent::decode $json]
    return [dict create json $json model $model label [dict get $model name]]
}
proc ::GX::MechanicalComponentPreview::guiMount {host context {row {}}} {
    variable designFile
    variable mounts
    variable serial
    if {$row eq {}} {
        ::GX::modulePublicApiActivate contract.mechanical_component MECHANICAL_COMPONENT_API_v1
        set row [::GX::MechanicalComponent::read [dict get $context dataset_id]]
    }
    set data [dict get $row model]
    ::GX::viewerGuiDesignPreviewMount [::GX::viewerGuiDesignRead $designFile] $host ::GX::MechanicalComponentPreview::action
    set parent [dict get [::GX::_datasetPreviewGuiControl $host surface] widget]
    set viewport [::GX::native3DViewportCreate $parent.model {width 510 height 350 pick_marker 0 axes_world 0 camera_up {0;0;1} lighting_ambient .62 background_rgb {.29;.33;.39}}]
    pack $parent.model -fill both -expand 1
    set generation [incr serial]
    dict set mounts $host [dict create generation $generation viewport $viewport allocation {} source {}]
    ::GX::datasetPreviewGuiControlSet $host component_title "[dict get $data name] · [dict get $data category]"
    set info {}
    foreach axis {Length Width Height} size [dict get $data dimensions_mm] {
        lappend info [list Dimensions $axis $size mm Nominal]
    }
    dict for {material spec} [dict get $data materials] {
        lappend info [list Materials $material [dict get $spec name] {} {}]
        foreach {key label} {color Color finish Finish} {
            if {[dict exists $spec $key]} {lappend info [list $material $label [dict get $spec $key] {} {}]}
        }
        foreach property [get $spec properties] {lappend info [propertyRow $property $material]}
    }
    foreach property [get $data properties] {lappend info [propertyRow $property [dict get $property domain]]}
    foreach {key label} {kind Type attribution Attribution limitations Limitations} {
        if {[dict exists $data source $key]} {lappend info [list Provenance $label [dict get $data source $key] {} {}]}
    }
    ::GX::datasetPreviewGuiTableSet $host component_info $info
    set mounting [get $data mounting]
    set rows {}
    if {[dict exists $mounting mode]} {lappend rows [list Mounting {} {} {} {} [dict get $mounting mode]]}
    foreach {kind objects dimensions axis} [list Surface [get $mounting surfaces] size_mm normal \
               Fixing [get $mounting fixings] diameter_mm axis Passage [get $data passages] diameter_mm axis \
               Attachment [get $data attachments] none none] {
        foreach item $objects {
            lappend rows [list $kind [dict get $item id] [join [dict get $item position_mm] {, }] \
                       [join [get $item $axis] {, }] [join [get $item $dimensions] { × }] [get $item kind]]
        }
    }
    ::GX::datasetPreviewGuiTableSet $host component_mounting $rows
    ::GX::MechanicalComponent::model [dict get $row json] [list ::GX::MechanicalComponentPreview::ready $host $generation]
}
proc ::GX::MechanicalComponentPreview::get {row key} {::GX::datasetPublicationV2DictDefault $row $key {}}
proc ::GX::MechanicalComponentPreview::propertyRow {prop section} {
    return [list $section [dict get $prop name] [dict get $prop value] [get $prop unit] [get $prop source]]
}
proc ::GX::MechanicalComponentPreview::ready {host generation source message} {
    variable mounts
    if {![dict exists $mounts $host] || [dict get $mounts $host generation]!=$generation} {
        if {$source ne {}} {::GX::MechanicalComponent::release [dict get $source allocation_id]}
        return
    }
    if {$source eq {}} {return [::GX::datasetPreviewGuiControlSet $host preview_status $message]}
    dict set mounts $host source $source
    dict set mounts $host allocation [dict get $source allocation_id]
    set viewport [dict get $mounts $host viewport]
    set widget [dict get [::GX::native3DViewportInspect $viewport] widget]
    if {![winfo viewable $widget]} {
        bind $widget <Map> +[list after idle [list ::GX::MechanicalComponentPreview::mountModel $host $generation]]
    } else {mountModel $host $generation}
}
proc ::GX::MechanicalComponentPreview::mountModel {host generation} {
    variable mounts
    if {![dict exists $mounts $host] || [dict get $mounts $host generation]!=$generation} return
    set source [dict get $mounts $host source]
    if {$source eq {}} return
    dict set mounts $host source {}
    set viewport [dict get $mounts $host viewport]
    if {[catch {
        ::GX::native3DViewportBind $viewport $source
        ::GX::native3DViewportSubscribe $viewport error [list ::GX::MechanicalComponentPreview::renderError $host]
        ::GX::datasetPreviewGuiControlSet $host preview_status {Read-only · right-handed coordinates in mm}
    } reason]} {::GX::datasetPreviewGuiControlSet $host preview_status $reason}
}
proc ::GX::MechanicalComponentPreview::renderError {host viewport event detail} {
    catch {::GX::datasetPreviewGuiControlSet $host preview_status [dict get $detail message]}
}
proc ::GX::MechanicalComponentPreview::action {host command args} {}
proc ::GX::MechanicalComponentPreview::guiDispose {host args} {
    variable mounts
    if {![dict exists $mounts $host]} return
    set state [dict get $mounts $host]
    dict unset mounts $host
    catch {::GX::native3DViewportRelease [dict get $state viewport]}
    ::GX::MechanicalComponent::release [dict get $state allocation]
}
