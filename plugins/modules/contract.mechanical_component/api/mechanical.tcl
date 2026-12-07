# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::MechanicalComponent {
    variable root [file normalize [file join [file dirname [info script]] ..]]
}

proc ::GX::MechanicalComponent::contents {path} {
    if {$path eq {} || [file size $path]>4194304} {error {Mechanical component JSON exceeds 4 MiB or is unavailable.}}
    set input [open $path rb]
    try {return [encoding convertfrom utf-8 [::read $input 4194305]]} finally {close $input}
}
proc ::GX::MechanicalComponent::write {path json} {
    set channel [open $path {WRONLY CREAT EXCL}]
    try {
        fconfigure $channel -encoding utf-8 -translation lf
        puts -nonewline $channel $json
    } finally {close $channel}
    return $path
}
proc ::GX::MechanicalComponent::decode {json} {
    return [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $json]]
}
proc ::GX::MechanicalComponent::validate {json} {
    variable root
    set utf8 [encoding convertto utf-8 $json]
    if {[string length $utf8]>4194304} {error {Mechanical component JSON exceeds 4 MiB.}}
    exec -- [::GX::runtimeToolRequired python] -I -B [file join $root api schema.py] validate << $json
}
proc ::GX::MechanicalComponent::read {id} {
    set data [::GX::sessionInspectionDatasetPayload $id]
    if {[dict get $data contract] ne {mechanical.component} || [dict get $data format] ne {json}} {
        error {Choose a Mechanical Component Dataset.}
    }
    set json [contents [dict get $data path]]
    if {[::GX::_datasetPreviewDerivedDigest [::GX::sessionInspectionCurrentSession] $json] ne [dict get $data sha256]} {
        error {The Mechanical Component Dataset changed during the read.}
    }
    set json [validate $json]
    return [dict merge $data [dict create json $json model [decode $json] revision [::GX::datasetRevisionToken $id]]]
}
proc ::GX::MechanicalComponent::release {allocation} {
    if {$allocation eq {}} return
    ::GX::resourceManagementRelease $allocation
    ::GX::resourceManagementCleanup [list $allocation]
}
proc ::GX::MechanicalComponent::model {json callback} {
    variable root
    set allocation [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime viewer retention_seconds 0]]
    set path [file join [dict get $allocation path] mechanical.vtp]
    set command [list [file join $root runtime mechanical-model] $path]
    if {[catch {
        ::GX::scriptJobAsync $command $json [list ::GX::MechanicalComponent::modelReady $allocation $path $callback]             {timeout_ms 15000 max_bytes 4096 separate_stderr 1 ui_lifetime 0 label {Mechanical component geometry}}
    } message options]} {
        release [dict get $allocation id]
        return -options $options $message
    }
}
proc ::GX::MechanicalComponent::modelReady {allocation path callback reply} {
    set id [dict get $allocation id]
    if {![dict get $reply ok] || ![file isfile $path]} {
        release $id
        return [{*}$callback {} {The native mechanical model could not be generated.}]
    }
    set sha [::GX::sha256File $path]
    set artifact [dict create path $path sha256 $sha format vtp layer {color_array ComponentColor}         source_identity [dict create api_id MECHANICAL_COMPONENT_API_v1 reference mechanical-component sha256 $sha]]
    set source [dict create kind managed_layers module viewer.engine_3d provider engine_3d                     allocation_id $id layers [dict create component $artifact] caption {Mechanical component} initial_fit 1]
    if {[catch {{*}$callback $source {}} message options]} {
        release $id
        return -options $options $message
    }
}
proc ::GX::MechanicalComponent::save {json {revision {}}} {
    set json [validate $json]
    set id [dict get [decode $json] id]
    set session [::GX::sessionInspectionCurrentSession]
    set resource [::GX::resourceManagementAllocate scientific_library                       [dict create kind directory lifetime operation session $session retention_seconds 0]]
    try {
        set path [write [file join [dict get $resource path] mechanical.json] $json]
        set options {}
        set staging $id
        if {$revision ne {}} {
            if {$revision ne [::GX::datasetRevisionToken $id $session]} {error {The Dataset changed. Reopen it before updating.}}
            set options [dict create handler_options [dict create target_dataset $id target_revision $revision]]
            set staging "mechanical-update-[pid]-[clock clicks]"
        }
        set ids [::GX::acquisitionHandlerImportSourceToSession acq.mechanical_component $session                      $path $staging mechanical.component {} $options]
        if {$ids ne [list $id]} {error {Unexpected Mechanical Component Dataset result.}}
    } finally {release [dict get $resource id]}
    return [read $id]
}
