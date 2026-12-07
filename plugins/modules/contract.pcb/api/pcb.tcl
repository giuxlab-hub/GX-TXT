# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::PCBDataset {
    variable executable [file normalize [file join [file dirname [info script]] .. .. acq.pcb_cam runtime pcb-cam]]
}

proc ::GX::PCBDataset::apiInfo {} {
    return [dict create api_id PCB_DATASET_API_v1 api_version 1 contract geometry.pcb \
        schema gxtxt.pcb.v1 operations {read describe page source sourceBytes} \
        whole_read_capture_bytes 16777280 maximum_payload_bytes 134217728]
}

proc ::GX::PCBDataset::payload {datasetId {session {}}} {
    set payload [::GX::sessionInspectionDatasetPayload $datasetId $session]
    if {[dict get $payload contract] ne {geometry.pcb} || [dict get $payload format] ne {json} ||
        [dict get $payload path] eq {}} {
        error {Select a local canonical PCB Dataset in the JSON representation.}
    }
    return $payload
}

proc ::GX::PCBDataset::read {datasetId {session {}}} {
    set payload [payload $datasetId $session]
    set capture [::GX::_datasetBinaryObjectCapture [dict get $payload path] 16777280]
    set bytes [dict get $capture bytes]
    if {[::GX::NativeDocument::snapshotCache digest $bytes] ne [dict get $payload sha256]} {
        error {PCB Dataset payload changed during read.}
    }
    set pcb [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 $bytes]]]
    if {[dict get $pcb schema] ne {gxtxt.pcb.v1} || [dict get $pcb version] ne {1}} {
        error {Unsupported PCB Dataset schema version.}
    }
    foreach field {board coordinate_system documents layers stackup materials drills components nets dataset_references diagnostics summary} {
        if {![dict exists $pcb $field]} {error "PCB Dataset is missing '$field'."}
    }
    return [dict create dataset_id $datasetId canonical_sha256 [dict get $payload sha256] pcb $pcb]
}

proc ::GX::PCBDataset::source {pcb documentId} {
    foreach document [dict get $pcb documents] {
        if {[dict get $document id] ne $documentId} continue
        set bytes [binary decode base64 -strict [dict get $document original_base64]]
        if {[string length $bytes] != [dict get $document size] ||
            [::GX::NativeDocument::snapshotCache digest $bytes] ne [dict get $document sha256]} {
            error {PCB source document differs from its stored identity.}
        }
        return $bytes
    }
    error "Unknown PCB source document '$documentId'."
}


proc ::GX::PCBDataset::describe {datasetId {session {}}} {
    variable executable
    set payload [payload $datasetId $session]
    set result [exec $executable describe [dict get $payload path] [dict get $payload sha256]]
    return [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $result]]
}

proc ::GX::PCBDataset::page {datasetId collection offset count {layerId {}} {session {}}} {
    variable executable
    if {$collection ni {documents layers operations outlines stackup materials drills components nets dataset_references diagnostics
        footprints pads design_vias design_zones coordinate_registrations board_designs design_annotations ipc_contacts ipc_sources contact_associations
        component_claims net_declarations} ||
        ![string is integer -strict $offset] || $offset<0 || ![string is integer -strict $count] || $count<1 || $count>100} {
        error {Choose a PCB collection, a nonnegative offset and a page size from 1 to 100.}
    }
    set payload [payload $datasetId $session]
    set result [exec $executable page [dict get $payload path] [dict get $payload sha256] $collection $offset $count $layerId]
    return [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $result]]
}

proc ::GX::PCBDataset::sourceBytes {datasetId documentId {session {}}} {
    variable executable
    set payload [payload $datasetId $session]
    set pipe [open [list | $executable source [dict get $payload path] [dict get $payload sha256] $documentId -] r]
    try {
        fconfigure $pipe -translation binary -encoding binary
        set bytes [::read $pipe 33554433]
    } finally {close $pipe}
    if {[string length $bytes]>33554432} {error {Source exceeds the PCB document budget.}}
    return $bytes
}
