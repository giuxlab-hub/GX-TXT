# SPDX-License-Identifier: GPL-3.0-or-later
# Fixed trusted-host metadata request. Request contents are data, never Tcl code.
namespace eval ::GX {variable catalogProjectionWorker 1}
set framework [lindex $argv 0]
set requestFile [lindex $argv 1]
set argv0 __gxtxt_metadata_ui_worker__
source [file join $framework gxtxt_pipeline.tcl]
::GX::defaults
::GX::loadModuleCatalog

proc boundedData {path maximum} {
    file lstat $path info
    if {$info(type) ne {file} || $info(nlink)!=1 || $info(size)>$maximum} {error {Invalid metadata request resource}}
    set channel [open $path rb]
    try {set bytes [read $channel [expr {$maximum+1}]]} finally {close $channel}
    if {[string length $bytes]>$maximum} {error {Metadata resource exceeds its budget}}
    set value [encoding convertfrom utf-8 $bytes]
    if {[encoding convertto utf-8 $value] ne $bytes} {error {Metadata resource is not canonical UTF-8}}
    dict size $value
    return $value
}
proc sessionIdentity {path expected} {
    file lstat $path actual
    if {$actual(type) ne {directory} || [list $actual(dev) $actual(ino)] ne $expected} {error {Metadata Session identity changed}}
}
proc metadataOperation {request} {
    set session [dict get $request session];set id [dict get $request dataset_id]
    sessionIdentity $session [dict get $request session_identity]
    if {[dict get $request operation] eq {user_save}} {
        # The baseline comparison and original merge/attribution/write all run
        # under the SAME original exclusive Authority lease and rollback journal.
        set baseline [dict get $request baseline]
        if {[::GX::datasetRevisionToken $id $session] ne [dict get $baseline revision]} {
            return [dict create refusal {Dataset changed since this editor opened. Draft preserved; reopen and review before saving.}]
        }
        set current [::GX::datasetMetadataUserFields $session $id]
        set expected [dict get $baseline user]
        set mismatch [expr {[dict size $current] != [dict size $expected]}]
        dict for {key value} $current {
            if {![dict exists $expected $key] || [dict get $expected $key] ne $value} {
                set mismatch 1
                break
            }
        }
        if {$mismatch} {
            return [dict create refusal {User metadata changed since this editor opened. Draft preserved; reopen and review before saving.}]
        }
        ::GX::_datasetMetadataUserSave $session $id [dict get $request user]
    }
    set result [dict create groups [::GX::datasetMetadataGroups $session $id] \
        user [::GX::datasetMetadataUserFields $session $id] \
        contributors [::GX::datasetMetadataContributors $session $id] \
        revision [::GX::datasetRevisionToken $id $session] \
        record [::GX::sessionInspectionDataset $id $session]]
    sessionIdentity $session [dict get $request session_identity]
    return $result
}

set committed 0
set refused 0
set resourceVerified 0
set code [catch {
    set request [boundedData $requestFile 33554432]
    if {[dict get $request schema] ne {gxtxt.metadata_ui_request.v1} || [dict get $request operation] ni {read user_save}} {error {Unknown fixed metadata operation}}
    set allocation [dict get $request resource]
    set root [dict get $allocation path]
    set owned [::GX::resourceManagementInspect [dict get $allocation id]]
    if {[dict get $owned path] ne $root || [file dirname $requestFile] ne $root || [dict get $owned released] || \
        [dict get $owned subsystem] ne {dataset_metadata_ui} || [dict get $owned job_id] ne [dict get $request operation_id]} {error {Metadata work resource is unavailable}}
    file lstat $root owner
    ::GX::_resourceManagementPathProof $root directory $owner(uid)
    set resourceVerified 1
    # Source the existing configuration only through its original owner. Dataset
    # authority remains explicit and never follows an ambient GUI Session.
    set ::GX::currentSession {}
    set session [dict get $request session]
    sessionIdentity $session [dict get $request session_identity]
    set result [::GX::datasetAuthorityTransaction $session metadataOperation $request]
    set committed 1
    # The exclusive check returned without invoking the setter and its
    # transaction completed. A failed transaction cannot produce this receipt.
    if {[dict get $request operation] eq {user_save} && [dict exists $result refusal]} {
        set refused 1
        error [dict get $result refusal]
    }
    set bytes [encoding convertto utf-8 $result]
    if {[string length $bytes]>33554432} {error {Metadata presentation exceeds32MiB}}
    set output [file join $root result.tcldict]
    set channel [open $output {WRONLY CREAT EXCL}]
    try {fconfigure $channel -translation binary -encoding binary;puts -nonewline $channel $bytes} finally {close $channel}
    file attributes $output -permissions 0600
    dict create ok 1 result [dict create operation_id [dict get $request operation_id] bytes [string length $bytes]]
} response]
if {$resourceVerified} {
    set outcome [dict create schema gxtxt.metadata_ui_outcome.v1 operation_id [dict get $request operation_id] \
        session [dict get $request session] session_identity [dict get $request session_identity] \
        operation [dict get $request operation] original_authority_commit_acknowledged $committed \
        presentation_receipt_complete [expr {!$code}]]
    if {$refused} {
        dict set outcome write_disposition refused_before_mutation
        dict set outcome dataset_id [dict get $request dataset_id]
        dict set outcome resource_id [dict get $allocation id]
    }
    if {[catch {
        set f [open [file join $root outcome.tcldict] {WRONLY CREAT EXCL}]
        try {fconfigure $f -encoding utf-8 -translation lf;puts -nonewline $f $outcome} finally {close $f}
        file attributes [file join $root outcome.tcldict] -permissions 0600
    } reason]} {
        set code 1
        set refused 0
        set response {Metadata outcome could not be retained; review the original Session before retrying}
    }
}
if {$code} {
    set type [expr {$committed ? {committed_receipt_incomplete} : {metadata_operation_unconfirmed}}]
    if {$refused} {set type metadata_write_refused}
    set response [dict create ok 0 error [string range $response 0 2047] error_type $type]
    if {$refused} {dict set response refusal_receipt $outcome}
}
puts $response
