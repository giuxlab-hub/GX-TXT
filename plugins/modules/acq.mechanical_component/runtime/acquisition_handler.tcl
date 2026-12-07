# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::MechanicalComponentAcquisition {}

proc ::GX::MechanicalComponentAcquisition::definition {path {id {}}} {
    ::GX::modulePublicApiActivate contract.mechanical_component MECHANICAL_COMPONENT_API_v1
    set json [::GX::MechanicalComponent::contents $path]
    lassign [::GX::nativeWorkspaceJsonDecode $json] type fields
    if {$type ne {object}} {error {Expected a mechanical definition JSON object.}}
    if {[dict exists $fields record_type]} {
        foreach key {record_type content_contract} {
            if {![dict exists $fields $key] || [dict get $fields $key] ne {text mechanical.component}} {
                error {Expected a mechanical component Library record.}
            }
        }
        set record $fields
        lassign [dict get $fields fields] type fields
        if {$type ne {object}} {error {Malformed Library record fields.}}
        lassign [dict get $fields definition] type fields
        if {$type ne {object}} {error {Malformed mechanical component definition.}}
        set pin {}
        foreach key {entry_id revision content_sha256 provenance} {
            if {[dict exists $record $key]} {dict set pin $key [dict get $record $key]}
        }
        dict set fields library_origin [list object $pin]
    }
    if {$id ne {}} {dict set fields id [list text $id]}
    return [::GX::MechanicalComponent::validate [::GX::nativeWorkspaceJsonEncode [list object $fields]]]
}
proc ::GX::MechanicalComponentAcquisition::metadata {definition} {
    set row [::GX::MechanicalComponent::decode $definition]
    return [dict create mechanical.title [dict get $row name] mechanical.category [dict get $row category] units mm]
}
proc ::GX::MechanicalComponentAcquisition::inspect {request} {
    if {[catch {set definition [definition [dict get $request source_path]]} reason]} {
        return [dict create recognized 0 warnings [list $reason] variables {} metadata {} preview_rows {}]
    }
    set metadata [metadata $definition]
    return [dict create recognized 1 format mechanical.component metadata $metadata         preview_kind metadata preview_metadata $metadata variables {} preview_rows {} warnings {}]
}
proc ::GX::MechanicalComponentAcquisition::reviewOptions {sources} {return {}}
proc ::GX::MechanicalComponentAcquisition::import {request} {
    set id [dict get $request dataset_id]
    set options [::GX::datasetPublicationV2DictDefault $request handler_options {}]
    if {$options ne {}} {
        if {[lsort [dict keys $options]] ne {target_dataset target_revision} ||
            [dict get $options target_dataset] eq {} || [dict get $options target_revision] eq {}} {
            error {Replacement requires a reviewed mechanical Dataset and revision.}
        }
        set id [dict get $options target_dataset]
    }
    set definition [definition [dict get $request raw_path] $id]
    set path $id.mechanical.json
    ::GX::MechanicalComponent::write [file join [dict get $request output_dir] $path] $definition
    set result [dict create dataset_id $id contract mechanical.component format json path $path         storage_kind binary media_type application/json variables {} units {} semantic_roles {}         source {Mechanical component} provenance {Validated mechanical component definition.}         structured_metadata [metadata $definition]]
    if {$options ne {}} {dict set result replace_revision [dict get $options target_revision]}
    return [dict create datasets [list $result]]
}
