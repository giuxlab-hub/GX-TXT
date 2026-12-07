# SPDX-License-Identifier: GPL-3.0-or-later
# Pure source identities for the mathematical object owner. These hashes are
# neither source permissions nor mathematical/provider/notation admission.
namespace eval ::GX::MathematicalSource {
    variable definitionProjection urn:gxtxt:mathematics:source-projection:definition:v1
    variable metadataProjection urn:gxtxt:mathematics:source-projection:metadata:v1
    variable completeProjection urn:gxtxt:mathematics:source-projection:complete:v1
}

proc ::GX::MathematicalSource::_fail {kind message} {
    return -code error -errorcode [list GXTXT MathematicalSourceProjection $kind] $message
}
proc ::GX::MathematicalSource::_object {typed description} {
    if {[llength $typed]!=2 || [lindex $typed 0] ne {object}} {_fail Type "$description must be a typed object"}
    set fields [lindex $typed 1]
    if {[catch {dict size $fields}]} {_fail Type "$description fields must be a typed dictionary"}
    return $fields
}
proc ::GX::MathematicalSource::_array {typed description} {
    if {[llength $typed]!=2 || [lindex $typed 0] ne {array}} {_fail Type "$description must be a typed array"}
    return [lindex $typed 1]
}
proc ::GX::MathematicalSource::_text {typed description} {
    if {[llength $typed]!=2 || [lindex $typed 0] ne {text}} {_fail Type "$description must be typed text"}
    return [lindex $typed 1]
}
proc ::GX::MathematicalSource::_wrap {projection objectSchema sourceSchema value} {
    return [list object [dict create projection_id [list text $projection] object_schema_id [list text $objectSchema] source_schema [list text $sourceSchema] value $value]]
}
proc ::GX::MathematicalSource::_hash {typed} {
    # The original native writer bounds and encodes the typed value; the one
    # mathematical codec supplies exact canonicalization and SHA256.
    set json [::GX::workspaceNative json_encode $typed]
    return [::GX::workspaceNative mathematical_json_sha256 [encoding convertto utf-8 $json]]
}
proc ::GX::MathematicalSource::project {jsonBytes objectSchema} {
    variable definitionProjection
    variable metadataProjection
    variable completeProjection
    if {![llength [info commands ::GX::workspaceNative]]} {
        if {![llength [info commands ::GX::_nativeWorkspaceLibraryRequire]]} {_fail Unavailable {The original native CORE JSON/carrier owner is not loaded}}
        # Only the original trusted framework loader selects a native library.
        # No source document can provide a path or replacement implementation.
        ::GX::_nativeWorkspaceLibraryRequire
    }
    if {$objectSchema eq {} || [string length $objectSchema]>256} {_fail Contract {An exact admitted object schema identity is required}}
    # The caller holds the original source/Resource lease and selects its
    # schema. No path, callback, registry entry or authority is read from data.
    set canonical [::GX::workspaceNative mathematical_json_canonical $jsonBytes]
    set source [::GX::workspaceNative json_decode $canonical]
    set fields [_object $source {Mathematical source}]
    foreach key {schema identity provider definition symbols constants parameters domains scientific_status evaluation_policy convergence unit_context inference scientific_assumptions provenance metadata notation presentation} {
        if {![dict exists $fields $key]} {_fail MissingField "Mathematical source requires $key before source projection"}
    }
    set sourceSchema [_text [dict get $fields schema] {Source schema}]
    set symbols [_array [dict get $fields symbols] Symbols]
    set definitionFields {}
    foreach key {provider definition symbols constants parameters domains unit_context scientific_status evaluation_policy scientific_assumptions} {
        dict set definitionFields $key [dict get $fields $key]
    }
    set unlabeledSymbols {}
    set symbolLabels {}
    foreach symbol $symbols {
        set declaration [_object $symbol Symbol]
        foreach key {id label} {if {![dict exists $declaration $key]} {_fail MissingField "Symbol requires $key before source projection"}}
        _text [dict get $declaration id] {Symbol identity}
        _text [dict get $declaration label] {Symbol label}
        lappend symbolLabels [list object [dict create symbol_id [dict get $declaration id] label [dict get $declaration label]]]
        # Omit ONLY each root Symbol's direct label. Nested scientific labels,
        # origins, enum meanings and all declaration/array ordering survive.
        lappend unlabeledSymbols [list object [dict remove $declaration label]]
    }
    dict set definitionFields symbols [list array $unlabeledSymbols]
    set sections {}
    foreach key {scientific_status evaluation_policy convergence inference scientific_assumptions provenance metadata unit_context} {
        dict set sections $key [dict get $fields $key]
    }
    set metadataValue [list object [dict create sections [list object $sections] symbol_labels [list array $symbolLabels]]]
    set completeValue [list object [dict remove $fields notation]]
    return [dict create \
        source_definition_sha256 [_hash [_wrap $definitionProjection $objectSchema $sourceSchema [list object $definitionFields]]] \
        source_metadata_sha256 [_hash [_wrap $metadataProjection $objectSchema $sourceSchema $metadataValue]] \
        source_view_sha256 [_hash [_wrap $completeProjection $objectSchema $sourceSchema $completeValue]] \
        source_projection_id $completeProjection \
        object_schema_id $objectSchema \
        mathematical_admission 0]
}
