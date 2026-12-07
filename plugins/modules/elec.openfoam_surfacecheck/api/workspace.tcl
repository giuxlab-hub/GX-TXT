# Typed public owner contract, no opaque text substitute for Resource kind.
namespace eval ::ELEC::SurfaceCheck {}
::GX::nativeWorkspaceShapeRegister elec_surfacecheck_state {record {
    version int record_kind text dataset_id text source_unit text unit_basis text unit_declaration text expected_export_sha256 text
    canonical_sha256 text dataset_revision text coordinate_factor real assumed_input_unit bool
    source_resource {resource {named resource_metadata}} input_binding {map text}
    source_task_id text source_task_revision int source_task_generation text source_task_sha256 text job_id text provider_id text submission_state text execution_node_id text remote_session_id text compute_profile_id text
}}
proc ::ELEC::SurfaceCheck::encode {payload} {
    tailcall ::GX::nativeWorkspaceShapePayloadEncode [dict get $::GX::WorkspaceScientificCodec::shapes elec_surfacecheck_state] $payload
}
proc ::ELEC::SurfaceCheck::decode {typed} {
    tailcall ::GX::nativeWorkspaceShapeDecode [list named elec_surfacecheck_state] $typed
}
proc ::ELEC::SurfaceCheck::validate {p} {
    foreach key {version record_kind dataset_id source_unit} {if {![dict exists $p $key]} {error "Task document requires $key"}}
    if {[dict get $p version] != 1 || [dict get $p source_unit] ni {m mm}} {error {Only schema1 and explicit m/mm are admitted}}
    if {[dict get $p record_kind] ni {source_task job_receipt}} {error {Unknown task/receipt kind}}
    if {[dict get $p record_kind] eq {job_receipt}} {foreach key {job_id source_task_id source_task_revision source_task_generation source_task_sha256 provider_id submission_state} {if {![dict exists $p $key]} {error "Receipt requires $key"}}}
    if {[dict get $p dataset_id] ne {}} {
        foreach key {source_resource expected_export_sha256 canonical_sha256 dataset_revision coordinate_factor assumed_input_unit} {if {![dict exists $p $key]} {error "Bound task needs $key"}}
        if {[dict get $p coordinate_factor] != 1} {error {Coordinate scaling is not admitted}}
        set basis [::GX::datasetPublicationV2DictDefault $p unit_basis metadata]
        if {$basis ni {metadata explicit_declaration}} {error {Unknown source unit evidence}}
        if {[dict get $p assumed_input_unit] != [expr {$basis eq {explicit_declaration}}]} {error {Unit evidence/assumption flag mismatch}}
        if {$basis eq {explicit_declaration} && (![dict exists $p unit_declaration] || [string trim [dict get $p unit_declaration]] eq {} || [string length [dict get $p unit_declaration]]>2048)} {error {Missing retained explicit unit declaration}}
        set sha [dict get $p canonical_sha256]
        if {![regexp {^[0-9a-f]{64}$} $sha] || $sha ne [dict get $p expected_export_sha256] || $sha ne [dict get $p source_resource sha256]} {error {Canonical/resource/export SHA mismatch}}
    }
    return 1
}
proc ::ELEC::SurfaceCheck::workspaceOpen {id} {
    ::GX::viewerOpen elec.openfoam_surfacecheck surfacecheck [dict create workspace_id $id]
}
# SPDX-License-Identifier: GPL-3.0-only
