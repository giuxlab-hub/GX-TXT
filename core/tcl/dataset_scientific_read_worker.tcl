# SPDX-License-Identifier: GPL-3.0-or-later
# Fixed original-owner read operations; all wire fields are data, never code.
namespace eval ::GX {variable catalogProjectionWorker 1}
set framework [lindex $argv 0]
set requestFile [lindex $argv 1]
set argv0 __gxtxt_scientific_read_worker__
rename puts ::scientificReadOriginalPuts
proc puts {args} {
    # Scientific owners retain diagnostics, but cannot inject protocol frames.
    if {[llength $args]==1} {::scientificReadOriginalPuts stderr [string range [lindex $args 0] 0 2047]
    } elseif {[lindex $args 0] eq {-nonewline} && [llength $args]==2} {::scientificReadOriginalPuts -nonewline stderr [string range [lindex $args 1] 0 2047]
    } else {uplevel 1 [list ::scientificReadOriginalPuts {*}$args]}
}
source [file join $framework gxtxt_pipeline.tcl]
source [file join $framework core tcl dataset_scientific_read_state_v1.tcl]
::GX::defaults
::GX::loadModuleCatalog
namespace eval ::GX::ScientificRead::Worker {variable request {};variable handoff {};variable hookError {};variable committed 0;variable released {};variable helperPids {}}
proc ::GX::ScientificRead::Worker::emit {value} {
    variable request
    dict set value request_id [dict get $request request_id]
    set bytes [encoding convertto utf-8 $value]
    if {[string length $bytes]>32768} {error {Scientific control frame exceeds32KiB}}
    ::scientificReadOriginalPuts stdout [binary encode base64 -maxlen 0 $bytes]
    flush stdout
}
proc ::GX::ScientificRead::Worker::control {event} {
    variable request
    set line {}
    while {1} {
        set c [read stdin 1]
        if {$c eq {} && [eof stdin]} {error {Scientific read host closed}}
        if {$c eq "\n"} break
        append line $c
        if {[string length $line]>65536} {error {Scientific read control exceeds64KiB}}
    }
    set bytes [binary decode base64 -strict $line]
    set value [encoding convertfrom utf-8 $bytes]
    if {[string length $bytes]>32768 || [encoding convertto utf-8 $value] ne $bytes ||
        [binary encode base64 -maxlen 0 $bytes] ne $line ||
        [dict get $value request_id] ne [dict get $request request_id] || [dict get $value event] ne $event} {error {Invalid scientific read control}}
    return $value
}
proc ::GX::ScientificRead::Worker::stage {lease committedValue} {
    variable request;variable handoff;variable committed
    set committed $committedValue
    ::GX::ScientificRead::sessionIdentity [dict get $request session] [dict get $request session_identity]
    set value [dict create schema gxtxt.scientific_read_state.v1 request_id [dict get $request request_id] \
        operation [dict get $request operation] session [dict get $request session] session_identity [dict get $request session_identity] \
        state [::GX::ScientificRead::state] lease $lease authority_commit_acknowledged $committed]
    set handoff [::GX::ScientificRead::writeData [file join [dict get $request resource path] state.tcldict] $value]
    emit [dict merge [dict create event state_ready lease $lease authority_commit_acknowledged $committed] $handoff]
    set ack [control state_ack]
    if {[dict get $ack sha256] ne [dict get $handoff sha256] || ![string is boolean -strict [dict get $ack accept]] || ![dict get $ack accept]} {error {Scientific state handoff rejected}}
}
# Called only in this fixed worker, after the ORIGINAL final load and COMMIT or
# original error/ABORT handling. Hook failure never changes that durable outcome.
proc ::GX::_datasetAuthorityScientificReadHandoff {session committed} {
    set ::GX::ScientificRead::Worker::helperPids [pid $::GX::datasetAuthorityChannel]
    if {[catch {::GX::ScientificRead::Worker::stage original_authority $committed} message]} {
        set ::GX::ScientificRead::Worker::hookError $message
    }
}
proc ::GX::_datasetAuthorityScientificReadReleased {session quitCode closeCode} {
    set ::GX::ScientificRead::Worker::released [dict create quit_code $quitCode close_code $closeCode helper_pids $::GX::ScientificRead::Worker::helperPids]
}
set code [catch {
    set ::GX::ScientificRead::Worker::request [::GX::ScientificRead::boundedRead $requestFile 33554432]
    set request $::GX::ScientificRead::Worker::request
    if {[dict get $request schema] ne {gxtxt.scientific_read_request.v1} || [dict get $request operation] ni {registry revision revision_pair document}} {error {Unknown fixed scientific read operation}}
    set allocation [dict get $request resource];set root [dict get $allocation path]
    set owned [::GX::resourceManagementInspect [dict get $allocation id]]
    if {[dict get $owned path] ne $root || [file dirname $requestFile] ne $root || [dict get $owned released] ||
        [dict get $owned subsystem] ne {dataset_scientific_read} || [dict get $owned job_id] ne [dict get $request request_id]} {error {Scientific read resource unavailable}}
    file lstat $root owner
    ::GX::_resourceManagementPathProof $root directory $owner(uid)
    set session [dict get $request session]
    ::GX::ScientificRead::sessionIdentity $session [dict get $request session_identity]
    if {[dict get $request owners] ne [::GX::ScientificRead::owners]} {error {Scientific owner definitions differ between GUI and worker}}
    if {[dict get $request operation] eq {document} && [dict get $request document_owners] ne [::GX::DocumentMount::owners]} {error {Document/Source/resource owner definitions differ between GUI and worker}}
    ::GX::ScientificRead::install [dict get $request inputs] $::GX::ScientificRead::inputNames
    ::GX::ScientificRead::install [dict get $request state] $::GX::ScientificRead::stateNames
    if {[dict get $request operation] eq {document}} {::GX::ScientificRead::install [dict get $request document_inputs] $::GX::DocumentMount::inputNames}
    set ::GX::currentSession $session
    if {[dict get $request operation] eq {registry}} {
        if {[dict get $request arguments] ne {}} {error {Invalid Registry read arguments}}
        set originalCode [catch {::GX::loadDatasetRegistry $session} originalResult originalOptions]
    } elseif {[dict get $request operation] eq {revision_pair}} {
        set pair [dict get $request arguments]
        if {[llength $pair]!=2} {error {Two canonical Dataset IDs are required}}
        foreach id $pair {if {[string length $id]>512 || [::GX::datasetPublicationV2ValidateId dataset $id] ne $id} {error {Invalid canonical Dataset ID}}}
        set originalCode [catch {::GX::datasetAuthorityTransaction $session ::GX::_datasetRevisionPairOwned $session $pair} originalResult originalOptions]
    } elseif {[dict get $request operation] eq {document}} {
        # One REAL outer lease covers the SAME original Describe/Read/final
        # Revision and navigation owners. Only its final state is handed off.
        set originalCode [catch {::GX::datasetAuthorityTransaction $session ::GX::DocumentMount::workerRead [dict get $request arguments]} originalResult originalOptions]
    } else {
        set arguments [dict get $request arguments]
        if {[llength $arguments]!=1 || [string length [lindex $arguments 0]]>512} {error {Invalid Revision read arguments}}
        set originalCode [catch {::GX::datasetRevisionToken [lindex $arguments 0] $session} originalResult originalOptions]
    }
    # Public Registry's exact unchanged branch has no transaction or COMMIT.
    # It is explicitly labelled and never promoted to a fictional lease witness.
    if {$::GX::ScientificRead::Worker::handoff eq {} && !$originalCode && [dict get $request operation] eq {registry}} {
        if {[catch {::GX::ScientificRead::Worker::stage original_unchanged 0} message]} {set ::GX::ScientificRead::Worker::hookError $message}
    }
    if {[::GX::datasetAuthorityActive] || $::GX::datasetAuthorityChannel ne {}} {error {Scientific Authority release is unconfirmed}}
    ::GX::ScientificRead::sessionIdentity $session [dict get $request session_identity]
    set released $::GX::ScientificRead::Worker::released
    set releaseConfirmed [expr {$released ne {} ? [dict get $released close_code]==0 : ($originalCode==0 && [dict get $request operation] eq {registry})}]
    set outcome [dict create schema gxtxt.scientific_read_outcome.v1 request_id [dict get $request request_id] original_code $originalCode \
        result $originalResult options $originalOptions authority_commit_acknowledged $::GX::ScientificRead::Worker::committed \
        authority_released $releaseConfirmed release $released handoff_error $::GX::ScientificRead::Worker::hookError \
        state_sha256 [expr {$::GX::ScientificRead::Worker::handoff ne {} ? [dict get $::GX::ScientificRead::Worker::handoff sha256] : {}}]]
    set receipt [::GX::ScientificRead::writeData [file join $root outcome.tcldict] $outcome]
    ::GX::ScientificRead::Worker::emit [dict merge [dict create event done authority_released $releaseConfirmed] $receipt]
    ::GX::ScientificRead::Worker::control close
} failure options]
if {$code} {
    catch {::GX::ScientificRead::Worker::emit [dict create event failed error [string range $failure 0 2047]]}
    exit 1
}
