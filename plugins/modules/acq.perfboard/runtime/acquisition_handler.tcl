# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::BarePerfboardAcquisition {}

proc ::GX::BarePerfboardAcquisition::definition {path {id {}}} {
    ::GX::modulePublicApiActivate contract.perfboard PERFBOARD_DATASET_API_v1
    set original [::GX::nativeWorkspaceJsonDecode [::GX::Perfboard::contents $path]]
    lassign $original type fields
    if {$type ne {object}} {error {Expected a bare Perfboard JSON object.}}
    if {[dict exists $fields record_type]} {
        if {[dict get $fields record_type] ne {text electronics.perfboard.board} ||
            [dict get $fields content_contract] ne {text electronics.perfboard.board}} {
            error {Expected a bare Perfboard Library record.}
        }
        lassign [dict get $fields fields] type record
        if {$type ne {object}} {error {The Library record has no board definition.}}
        lassign [dict get $record definition] type fields
        if {$type ne {object}} {error {The Library board definition must be an object.}}
    }
    if {$id ne {}} {dict set fields id [list text $id]}
    return [::GX::Perfboard::native board_validate [::GX::nativeWorkspaceJsonEncode [list object $fields]]]
}

proc ::GX::BarePerfboardAcquisition::inspect {request} {
    if {[catch {set definition [definition [dict get $request source_path]]} reason]} {
        return [dict create recognized 0 warnings [list $reason] variables {} metadata {} preview_rows {}]
    }
    set row [::GX::Perfboard::decode $definition]
    set metadata [dict create title [dict get $row title] units mm]
    foreach key {pattern substrate rows columns pitch_mm thickness_mm} {
        dict set metadata $key [dict get $row board $key]
    }
    return [dict create recognized 1 format electronics.perfboard.board metadata $metadata \
                preview_kind metadata preview_metadata $metadata variables {} preview_rows {} warnings {}]
}

proc ::GX::BarePerfboardAcquisition::import {request} {
    set id [dict get $request dataset_id]
    set definition [definition [dict get $request raw_path] $id]
    set path $id.perfboard.json
    set file [open [file join [dict get $request output_dir] $path] {WRONLY CREAT EXCL}]
    try {
        fconfigure $file -encoding utf-8 -translation lf
        puts -nonewline $file $definition
    } finally {close $file}
    set row [::GX::Perfboard::decode $definition]
    return [dict create datasets [list [dict create dataset_id $id contract electronics.perfboard.board \
        format json path $path storage_kind binary media_type application/json variables {} units {} \
        semantic_roles {} source {Bare Perfboard} provenance {Validated stock board definition.} \
        structured_metadata [dict create perfboard.title [dict get $row title] perfboard.boards 1]]]]
}
