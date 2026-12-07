# SPDX-License-Identifier: GPL-3.0-only
# Changed unit-binding tests with synthetic exact-byte resource and public stubs.
namespace eval ::GX {variable currentSession synthetic}
proc ::GX::nativeWorkspaceShapeRegister {args} {}
proc ::GX::scientificExecutionRegister {args} {}
proc ::GX::modulePublicApiActivate {args} {}
proc ::GX::viewerBackendRegister {args} {}
proc ::GX::datasetPublicationV2DictDefault {d key fallback} {if {[dict exists $d $key]} {return [dict get $d $key]};return $fallback}
proc ::GX::datasetMetadataRead {session id} {return $::metadata}
source [file join [file dirname [info script]] .. api host.tcl]
set checks {}
proc assert {name condition} {if {![uplevel 1 [list expr $condition]]} {error $name};lappend ::checks $name}
proc refuse {name script} {if {![catch {uplevel 1 $script}]} {error "$name unexpectedly accepted"};lappend ::checks $name}
set metadata [dict create geometry.working_unit m]
assert native_metres {[dict get [::ELEC::SurfaceCheck::sourceUnits mesh {} {}] source_unit] eq {m}}
refuse conflicting_override {::ELEC::SurfaceCheck::sourceUnits mesh mm {unit guessing}}
set metadata [dict create geometry.working_unit cm]
refuse unsupported_native_unit {::ELEC::SurfaceCheck::sourceUnits mesh {} {}}
set metadata {}
refuse no_unit_guess {::ELEC::SurfaceCheck::sourceUnits mesh {} {}}
refuse no_unproven_declaration {::ELEC::SurfaceCheck::sourceUnits mesh m {}}
assert retained_explicit {[dict get [::ELEC::SurfaceCheck::sourceUnits mesh mm {Original maker declares coordinates in mm}] unit_basis] eq {explicit_declaration}}
set sha [string repeat a 64]
proc ::GX::datasetField {id field} {if {$field eq {contract}} {return geometry.mesh};return stl}
proc ::GX::native3DGeometryOpen {id} {return synthetic-scene}
proc ::GX::native3DGeometryClose {scene} {}
proc ::GX::native3DGeometryImportDataset {scene dataset working assumed} {
    set ::intake [list $working $assumed]
    set declared [::GX::datasetPublicationV2DictDefault $::metadata geometry.working_unit {}]
    return [dict create dataset_binding [dict create source_format stl input_unit $working dataset_declared_unit $declared working_unit $working assumed_input_unit [expr {$declared eq {}}] coordinate_factor 1 source_sha256 $::sha source_resource [dict create sha256 $::sha size_bytes 134]]]
}
proc ::GX::interactiveDocumentResourceInfo {ref} {return $ref}
proc ::GX::interactiveDocumentResourceReadChunk {reference offset size} {
    return [binary format a80i [string repeat x 80] 1]
}

proc ::GX::datasetRevisionToken {id} {return source-rev}
proc ::GX::sessionWorkspaceUpdate {id state held} {set ::saved $state}
proc ::GX::interactiveDocumentMetadata {id} {return [dict create id $id generation gen revision 2 sha256 $::sha]}
proc ::GX::interactiveDocumentRead {id} {return [dict create payload $::saved]}
set ::ELEC::SurfaceCheck::document synthetic-owner
set ::ELEC::SurfaceCheck::dataset mesh
set ::ELEC::SurfaceCheck::exportSHA $sha
foreach unit {m mm} {
    set metadata [dict create geometry.working_unit $unit]
    set ::ELEC::SurfaceCheck::state [dict create record_kind source_task]
    set ::ELEC::SurfaceCheck::inputUnit {};set ::ELEC::SurfaceCheck::unitDeclaration {}
    ::ELEC::SurfaceCheck::bindSource
    assert same_unit_intake_$unit {$intake eq [list $unit {}]}
    assert factor_one_$unit {[dict get $saved coordinate_factor]==1 && [dict get $saved source_unit] eq $unit && [dict get $saved assumed_input_unit]==0}
    assert exact_resource_$unit {[dict get $saved source_resource sha256] eq $sha && [dict get $saved canonical_sha256] eq $sha}
}
set metadata {};set ::ELEC::SurfaceCheck::inputUnit m;set ::ELEC::SurfaceCheck::unitDeclaration {Original native geometry export states m; absent from legacy import metadata}
set ::ELEC::SurfaceCheck::state [dict create record_kind source_task]
::ELEC::SurfaceCheck::bindSource
assert explicit_intake {$intake eq {m m}}
assert explicit_provenance {[dict get $saved assumed_input_unit]==1 && [dict get $saved unit_basis] eq {explicit_declaration} && [dict get $saved unit_declaration] eq $::ELEC::SurfaceCheck::unitDeclaration}
set malformed $saved;dict set malformed coordinate_factor 1000
refuse no_scaling {::ELEC::SurfaceCheck::validate $malformed}
dict set malformed coordinate_factor 1;dict set malformed unit_declaration {}
refuse declaration_required_on_reopen {::ELEC::SurfaceCheck::validate $malformed}
set legacy $saved;dict set legacy source_unit mm;dict set legacy assumed_input_unit 0;dict unset legacy unit_basis;dict unset legacy unit_declaration
assert historical_mm_compatibility {[::ELEC::SurfaceCheck::validate $legacy]==1}
puts [dict create status PASS checks $checks scope {synthetic source metadata and exact resource lineage; no Native3D/tool/Job}]
