# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::NetlistDataset {}

proc ::GX::NetlistDataset::apiInfo {} {
    return [dict create api_id NETLIST_DATASET_API_v1 api_version 1 contract circuit.netlist \
        schema gxtxt.electrical_netlist.v1 operations {read} maximum_payload_bytes 16777216]
}

proc ::GX::NetlistDataset::read {datasetId {session {}}} {
    set payload [::GX::sessionInspectionDatasetPayload $datasetId $session]
    if {[dict get $payload contract] ne {circuit.netlist} || [dict get $payload format] ne {json} ||
        [dict get $payload path] eq {}} {
        error {Select a local canonical Netlist Dataset in the JSON representation.}
    }
    # Reuse the canonical path authority and capture a single verified
    # representation, including its original-source digest.
    set capture [::GX::_datasetBinaryObjectCapture [dict get $payload path] 16777216]
    set bytes [dict get $capture bytes]
    if {[::GX::NativeDocument::snapshotCache digest $bytes] ne [dict get $payload sha256]} {
        error {Netlist Dataset payload changed during read.}
    }
    set netlist [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 $bytes]]]
    if {[dict get $netlist schema] ne {gxtxt.electrical_netlist.v1} || [dict get $netlist version] ne {1}} {
        error {Unsupported Netlist Dataset schema version.}
    }
    foreach field {source title scopes nodes components parameters models commands dependencies dataset_references statements diagnostics summary} {
        if {![dict exists $netlist $field]} {error "Netlist Dataset is missing '$field'."}
    }
    set original [binary decode base64 -strict [dict get $netlist source original_base64]]
    set sourceLimit [expr {[dict get $netlist source format] in {eagle_schematic kicadxml kicadsexpr perfboard_connectivity} ? 8388608 : 1048576}]
    if {[string length $original]>$sourceLimit ||
        [::GX::NativeDocument::snapshotCache digest $original] ne [dict get $netlist source sha256]} {
        error {Netlist Dataset original source differs from its stored identity.}
    }
    return [dict create dataset_id $datasetId canonical_sha256 [dict get $payload sha256] \
        netlist $netlist original_bytes $original canonical_bytes $bytes]
}

proc ::GX::NetlistDataset::exportJson {request} {
    set record [read [dict get $request dataset_id]]
    return [dict create status ok format json bytes [dict get $record canonical_bytes]]
}
