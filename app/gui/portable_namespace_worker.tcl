# SPDX-License-Identifier: GPL-3.0-or-later
# Fixed Namespace GUI worker: request is data, never executable Tcl.
set framework [file normalize [lindex $argv 0]]
if {$framework ne [file normalize [file join [file dirname [info script]] .. ..]]} {error {Framework identity mismatch}}
set argv0 __gxtxt_portable_namespace_worker__
source [file join $framework gxtxt_pipeline.tcl]
::GX::defaults
::GX::loadModuleCatalog
namespace eval ::GX::NamespaceGuiWorker {}
proc ::GX::NamespaceGuiWorker::run {request} {
    set session [dict get $request session]
    file lstat $session identity
    if {$identity(type) ne {directory} || [list $identity(dev) $identity(ino)] ne [dict get $request identity]} {error {Session identity changed}}
    # The Dataset writer lease encloses both the fresh Manifest and the original
    # owners; empty Namespace declarations and concurrent edits stay coherent.
    ::GX::loadManifest [file join $session metadata manifest.ini]
    switch -- [dict get $request operation] {
        list {set result [::GX::datasetNamespaceList $session]}
        export_review {set result [::GX::portableNamespaceExportReview [dict get $request namespaces]]}
        export {set result [::GX::portableResourceExportNamespaces [dict get $request namespaces] [dict get $request archive] [dict get $request review]]}
        import_review {set result [::GX::portableNamespaceImportReview [dict get $request archive]]}
        import {set result [::GX::portableNamespaceImport [dict get $request archive] [dict get $request review] [dict get $request decisions]]}
        default {error {Unknown Namespace operation}}
    }
    return $result
}
fconfigure stdin -encoding utf-8 -translation lf
set code [catch {
    set request [read stdin 1048577]
    if {[string bytelength $request]>1048576 || ![eof stdin]} {error {Namespace request exceeds its limit}}
    dict size $request
    if {[dict get $request schema] ne {gxtxt.namespace_gui.v1}} {error {Invalid Namespace request}}
    set session [dict get $request session]
    file lstat $session identity
    if {$identity(type) ne {directory} || [list $identity(dev) $identity(ino)] ne [dict get $request identity]} {error {Session identity changed}}
    set ::GX::currentSession $session
    if {[dict get $request operation] eq {import}} {
        # Import owns its Project/Session transaction boundary itself. Its
        # fresh review and Manifest adoption occur inside the Dataset lease.
        set result [::GX::NamespaceGuiWorker::run $request]
    } else {
        set result [::GX::datasetAuthorityTransaction $session ::GX::NamespaceGuiWorker::run $request]
    }
    dict create ok 1 result $result
} response]
if {$code} {set response [dict create ok 0 error $response]}
puts $response
