# SPDX-License-Identifier: GPL-3.0-or-later
# GUI-only asynchronous projections. No public scientific read uses this cache.
namespace eval ::GX::MetadataUi {variable serial 0;variable requests {};variable cache {};variable pending {};variable deferred {};variable epoch 0;variable revisions {};variable subscription {};variable subscriptionSession {};variable editorRevision {};variable saving {};variable opening {}}
namespace eval ::GX::MetadataUi {variable openingIntent {};variable openingAfter {};variable openingObserved 0;variable editorAdmitting {}}
namespace eval ::GX::MetadataUi {variable openingStatus {};variable openingStatusSerial 0}
namespace eval ::GX::MetadataUi {
    variable closing idle
    variable closeTimer {}
    variable releases {}
    variable pageDeferredByClose 0
}

proc ::GX::MetadataUi::beginApplicationClose {} {
    variable closing;variable requests;variable releases;variable closeTimer
    if {$closing ne {idle}} {return 1}
    if {$requests eq {} && $releases eq {}} {set closing review;return 0}
    set closing waiting
    set closeTimer [after 180000 [list ::GX::MetadataUi::closeWaitFailed {Dataset metadata activity is still pending. The window remains open.}]]
    ::GX::setStatus {Waiting for Dataset metadata and its temporary resources before closing…} 100
    foreach token [dict keys $releases] {
        if {$closing ne {waiting}} break
        if {[dict get $releases $token phase] eq {failed}} {inspectRelease $token}
    }
    return 1
}
proc ::GX::MetadataUi::endApplicationClose {} {
    variable closing;variable closeTimer;variable pageDeferredByClose;variable openingIntent
    if {$closeTimer ne {}} {after cancel $closeTimer;set closeTimer {}}
    set closing idle
    if {$pageDeferredByClose} {
        set pageDeferredByClose 0
        if {![catch {winfo exists .} live] && $live} {after idle ::GX::MetadataUi::refreshPage}
    }
    if {$openingIntent ne {} && ![catch {winfo exists .} live] && $live} {openingChanged}
}
proc ::GX::MetadataUi::closeWaitFailed {message} {
    variable closing
    if {$closing ne {waiting}} return
    endApplicationClose
    ::GX::_workspaceApplicationCloseRefused
    ::GX::setStatus $message 100
}
proc ::GX::MetadataUi::resumeCloseWhenReady {} {
    variable closing;variable closeTimer;variable requests;variable releases
    if {$closing ne {waiting} || $requests ne {} || $releases ne {}} return
    after cancel $closeTimer
    set closing queued
    set closeTimer [after idle ::GX::MetadataUi::resumeApplicationClose]
}
proc ::GX::MetadataUi::resumeApplicationClose {} {
    variable closing;variable closeTimer
    if {$closing ne {queued}} return
    set closing idle
    set closeTimer {}
    ::GX::sessionWorkspaceApplicationClose
}
proc ::GX::MetadataUi::previewReceiptBusy {id} {
    set session $::GX::currentSession
    foreach name {receiptActive receiptCompiledActive} {
        if {![info exists ::GX::PreviewLive::$name]} continue
        set active [set ::GX::PreviewLive::$name]
        if {$active eq {}} continue
        if {$name eq {receiptActive}} {set active [dict get $active entry]}
        if {[dict get $active session] eq $session && [dict get $active id] eq $id} {return 1}
    }
    if {[info exists ::GX::PreviewLive::receiptPending]} {
        dict for {slot entry} $::GX::PreviewLive::receiptPending {
            if {[dict get $entry session] eq $session && [dict get $entry id] eq $id} {return 1}
        }
    }
    if {[info exists ::GX::PreviewLive::renderTasks]} {
        dict for {task entry} $::GX::PreviewLive::renderTasks {
            if {[dict get $entry id] eq $id && [dict get $entry persist] &&
                [dict get $entry token] eq [::GX::interactiveDocumentSessionToken]} {return 1}
        }
    }
    return [::GX::datasetAuthorityActive]
}
proc ::GX::MetadataUi::openingVariables {} {
    return {::GX::PreviewLive::receiptActive ::GX::PreviewLive::receiptCompiledActive
        ::GX::PreviewLive::receiptPending ::GX::PreviewLive::receiptWake
        ::GX::PreviewLive::renderTasks ::GX::PreviewLive::active ::GX::datasetAuthorityChannel}
}
proc ::GX::MetadataUi::forgetOpeningStatus {} {
    variable openingStatus
    if {$openingStatus eq {}} return
    # Unsetting a watched variable can already have removed its Tcl trace.
    foreach {name kind} {::GX::ui(status) overwritten ::GX::currentSession context ::GX::variableDatasetChoice context} {
        catch {trace remove variable $name {write unset} [list ::GX::MetadataUi::openingStatusChanged $kind]}
    }
    set openingStatus {}
}
proc ::GX::MetadataUi::finishOpeningStatus {{ticket {}}} {
    variable openingStatus
    if {$openingStatus eq {} || ($ticket ne {} && $ticket ne [dict get $openingStatus ticket])} return
    forgetOpeningStatus
    if {[info exists ::GX::ui(status)] && $::GX::ui(status) eq {Preparing metadata editor…}} {
        ::GX::setStatus {}
    }
}
proc ::GX::MetadataUi::openingStatusChanged {kind args} {
    variable openingStatus
    if {$openingStatus eq {}} return
    if {$kind eq {overwritten}} {forgetOpeningStatus;return}
    if {![info exists ::GX::currentSession] || ![info exists ::GX::variableDatasetChoice] ||
        $::GX::currentSession ne [dict get $openingStatus session] ||
        $::GX::variableDatasetChoice ne [dict get $openingStatus choice]} {finishOpeningStatus}
}
proc ::GX::MetadataUi::beginOpeningStatus {} {
    variable openingStatus;variable openingStatusSerial
    forgetOpeningStatus
    set ticket [incr openingStatusSerial]
    ::GX::setStatus {Preparing metadata editor…} 100
    if {[info exists ::GX::ui(status)] && $::GX::ui(status) eq {Preparing metadata editor…}} {
        set openingStatus [dict create ticket $ticket session $::GX::currentSession choice $::GX::variableDatasetChoice]
        foreach {name kind} {::GX::ui(status) overwritten ::GX::currentSession context ::GX::variableDatasetChoice context} {
            trace add variable $name {write unset} [list ::GX::MetadataUi::openingStatusChanged $kind]
        }
    }
    return $ticket
}
proc ::GX::MetadataUi::editorReadyStatus {ticket choice entry response} {
    finishOpeningStatus $ticket
    editorReady $choice $entry $response
}
proc ::GX::MetadataUi::stopOpeningWait {{retainStatus 0}} {
    variable openingIntent;variable openingAfter;variable openingObserved
    if {$openingAfter ne {}} {after cancel $openingAfter;set openingAfter {}}
    if {$openingObserved} {
        foreach name [openingVariables] {trace remove variable $name write ::GX::MetadataUi::openingChanged}
        set openingObserved 0
    }
    set openingIntent {}
    if {!$retainStatus} {finishOpeningStatus}
}
proc ::GX::MetadataUi::openingChanged {args} {
    variable openingIntent;variable openingAfter
    if {$openingIntent eq {} || $openingAfter ne {}} return
    # Run after queued presentation completion/receipt callbacks, never poll.
    set openingAfter [after idle ::GX::MetadataUi::startEditorWhenReady]
}
proc ::GX::MetadataUi::startEditorWhenReady {} {
    variable openingIntent;variable openingAfter;variable opening;variable closing
    set openingAfter {}
    if {$openingIntent eq {} || $closing ne {idle}} return
    set intent $openingIntent
    if {[catch {winfo exists .} live] || !$live || [catch {current $intent} active] || !$active ||
        $::GX::variableDatasetChoice ne [dict get $intent choice]} {
        stopOpeningWait;set opening {};return
    }
    set id [dict get $intent dataset_id]
    if {[previewReceiptBusy $id]} {return}
    set choice [dict get $intent choice]
    set ticket [dict get $intent status_ticket]
    stopOpeningWait 1
    if {[catch {start read $id {} {} [list ::GX::MetadataUi::editorReadyStatus $ticket $choice]} message]} {
        set opening {};::GX::setStatus $message 100
    }
}
proc ::GX::MetadataUi::receiptHeld {session id} {
    variable editorAdmitting
    if {[catch {winfo exists .} exists] || !$exists || $session ne $::GX::currentSession} {return 0}
    if {[catch {::GX::interactiveDocumentSessionToken} token]} {return 0}
    set wanted [list $token $session $id]
    if {$editorAdmitting eq $wanted} {return 1}
    expr {[winfo exists .top.nb.channels.metadataEditor] &&
        [dict exists $::GX::datasetPageEditors metadata] &&
        [dict get $::GX::datasetPageEditors metadata] eq $wanted}
}
proc ::GX::MetadataUi::editorClosed {expected actual} {
    if {$expected ne $actual} return
    # The original editor owner has already accepted Save or Cancel. Resume
    # only queued bookkeeping; never retry a User mutation or alter its CAS.
    if {[llength [info commands ::GX::_datasetPreviewReceiptNext]]} {after 0 ::GX::_datasetPreviewReceiptNext}
    openingChanged
}
proc ::GX::MetadataUi::viewGeneration {id} {
    variable epoch;variable revisions
    set key [list [::GX::interactiveDocumentSessionToken] $id]
    return [list $epoch [::GX::datasetPublicationV2DictDefault $revisions $key 0]]
}
proc ::GX::MetadataUi::subscribe {} {
    variable subscription;variable subscriptionSession
    set token [dict get [::GX::datasetCatalogSnapshot] session_token]
    if {$subscription eq {} || $subscriptionSession ne $token} {
        if {$subscription ne {}} {::GX::datasetCatalogUnsubscribe $subscription}
        set subscription [::GX::datasetCatalogSubscribe ::GX::MetadataUi::observe]
        set subscriptionSession $token
    }
}
proc ::GX::MetadataUi::identity {id} {
    set session $::GX::currentSession
    if {$session eq {}} {error {Open a Session before inspecting Dataset metadata}}
    file lstat $session s
    if {$s(type) ne {directory}} {error {Metadata Session directory is unavailable}}
    return [dict create session $session session_identity [list $s(dev) $s(ino)] \
        session_token [::GX::interactiveDocumentSessionToken] dataset_id $id]
}
proc ::GX::MetadataUi::current {entry} {
    if {[catch {winfo exists .} live] || !$live} {return 0}
    if {$::GX::currentSession ne [dict get $entry session] || [::GX::interactiveDocumentSessionToken] ne [dict get $entry session_token]} {return 0}
    if {[catch {file lstat $::GX::currentSession s}]} {return 0}
    expr {[list $s(dev) $s(ino)] eq [dict get $entry session_identity]}
}
proc ::GX::MetadataUi::start {operation id baseline user callback} {
    variable serial;variable requests;variable closing
    if {$closing ne {idle}} {error {GX-TXT is closing. Dataset metadata work has not started.}}
    if {$operation ni {read user_save}} {error {Unknown metadata GUI operation}}
    set entry [identity $id]
    dict set entry resource_command [::GX::resourceManagementCommand]
    subscribe
    dict set entry presentation_generation [viewGeneration $id]
    set token metadata-ui-[pid]-[incr serial]
    dict set entry operation $operation;dict set entry callback $callback
    dict set entry baseline $baseline;dict set entry user $user
    dict set requests $token $entry
    # Resource allocation, Python startup and accounting happen asynchronously.
    set options [list subsystem dataset_metadata_ui kind directory lifetime operation \
        session [dict get $entry session] job_id $token descendant_lease 1 expected_bytes 67108864]
    if {$operation eq {user_save}} {
        # Protect the original request even if the GUI or worker exits before
        # acknowledging the write. A verified reply allows ordinary release.
        lappend options category retained_diagnostic retention_seconds 0 dataset_id $id
    }
    if {[catch {::GX::resourceManagementAsync allocate $options \
        [list ::GX::MetadataUi::allocated $token]} message]} {
        dict unset requests $token;error $message
    }
    return $token
}
proc ::GX::MetadataUi::allocated {token code output} {
    variable requests
    if {![dict exists $requests $token]} return
    if {$code} {finish $token [dict create ok 0 error $output];return}
    set entry [dict get $requests $token]
    if {[catch {
        dict size $output;dict set entry resource $output;dict set requests $token $entry
        if {![current $entry]} {error {Session changed before metadata work started. Draft preserved.}}
        set root [dict get $output path]
        set payload [dict merge $entry [dict create schema gxtxt.metadata_ui_request.v1 operation_id $token]]
        set payload [dict remove $payload callback resource_command]
        set bytes [encoding convertto utf-8 $payload]
        if {[string length $bytes]>33554432} {error {Metadata input exceeds32MiB}}
        set path [file join $root request.tcldict]
        set channel [open $path {WRONLY CREAT EXCL}]
        try {fconfigure $channel -encoding binary -translation binary;puts -nonewline $channel $bytes} finally {close $channel}
        file attributes $path -permissions 0600
        set argv [list {*}[auto_execok tclsh] [file join $::GX::scriptDir core tcl dataset_metadata_ui_worker.tcl] $::GX::scriptDir $path]
        set launcher [file join $root launch.txt]
        set f [open $launcher {WRONLY CREAT EXCL}]
        try {
            fconfigure $f -encoding ascii -translation lf
            puts $f GXTXT_PARALLEL_EXEC_V1;puts $f "GROUP\t1"
            foreach argument $argv {puts $f "ARG\t[binary encode base64 -maxlen 0 [encoding convertto utf-8 $argument]]"}
            foreach {key value} [list GXTXT_RESOURCE_ROOT [::GX::resourceManagementRoot] GXTXT_RESOURCE_LEASE [dict get $output id]] {
                puts $f "ENV\t[binary encode base64 -maxlen 0 [encoding convertto utf-8 $key]]\t[binary encode base64 -maxlen 0 [encoding convertto utf-8 $value]]"
            }
        } finally {close $f}
        file attributes $launcher -permissions 0600
        set command [list [::GX::runtimeToolRequired python] -I -B [file join $::GX::scriptDir core python parallel_process_exec_v1.py] $launcher]
        set request [::GX::scriptJobAsync $command {} [list ::GX::MetadataUi::completed $token] \
            [dict create timeout_ms 120000 max_bytes 32768 process_group 1 ui_lifetime 0 label {Dataset metadata}]]
        dict set requests $token request $request
    } message]} {finish $token [dict create ok 0 error $message]}
}
proc ::GX::MetadataUi::verifyRefusal {token entry response} {
    set proof [dict get $response refusal_receipt]
    set expected [dict create schema gxtxt.metadata_ui_outcome.v1 operation_id $token \
        operation user_save session [dict get $entry session] session_identity [dict get $entry session_identity] \
        dataset_id [dict get $entry dataset_id] resource_id [dict get $entry resource id] \
        original_authority_commit_acknowledged 1 presentation_receipt_complete 0 write_disposition refused_before_mutation]
    dict for {key value} $expected {
        if {[dict get $proof $key] ne $value} {error {Metadata refusal identity differs}}
    }
    set path [file join [dict get $entry resource path] outcome.tcldict]
    set bytes [encoding convertto utf-8 $proof]
    file lstat $path info
    if {$info(type) ne {file} || $info(nlink) != 1 || $info(size) > 32768 || $info(size) != [string length $bytes]} {
        error {Metadata refusal record changed}
    }
    set channel [open $path rb]
    try {
        if {[read $channel 32769] ne $bytes} {error {Metadata refusal record differs from its receipt}}
    } finally {close $channel}
}
proc ::GX::MetadataUi::completed {token response} {
    variable requests
    if {![dict exists $requests $token]} return
    set entry [dict get $requests $token]
    if {[dict get $response ok] && [catch {
        set receipt [dict get $response result]
        if {[dict get $receipt operation_id] ne $token} {error {Metadata worker receipt identity mismatch}}
        set size [dict get $receipt bytes]
        if {![string is entier -strict $size] || $size<0 || $size>33554432} {error {Invalid metadata result size}}
        set path [file join [dict get $entry resource path] result.tcldict]
        file lstat $path s
        if {$s(type) ne {file} || $s(nlink)!=1 || $s(size)!=$size} {error {Metadata result resource changed}}
        set f [open $path rb];try {set bytes [read $f [expr {$size+1}]]} finally {close $f}
        set result [encoding convertfrom utf-8 $bytes]
        if {[string length $bytes]!=$size || [encoding convertto utf-8 $result] ne $bytes} {error {Invalid metadata result encoding}}
        foreach key {groups user contributors record} {dict size [dict get $result $key]}
        set response [dict create ok 1 result $result]
    } message]} {set response [dict create ok 0 error $message error_type receipt_unknown]}
    set refused 0
    if {![dict get $response ok] && [dict get $entry operation] eq {user_save}
        && [dict exists $response error_type] && [dict get $response error_type] eq {metadata_write_refused}} {
        set refused [expr {![catch {verifyRefusal $token $entry $response}]}]
    }
    finish $token $response $refused
}
proc ::GX::MetadataUi::releaseFailed {token message} {
    variable releases
    variable closing
    dict set releases $token phase failed
    set id [dict get $releases $token allocation id]
    set text "Dataset metadata resource $id has no confirmed release. $message"
    if {$closing eq {waiting}} {closeWaitFailed $text} else {::GX::setStatus $text 100}
}
proc ::GX::MetadataUi::submitRelease {token} {
    variable releases
    set entry [dict get $releases $token]
    dict set releases $token phase releasing
    if {[catch {
        if {[::GX::resourceManagementCommand] ne [dict get $entry command]} {error {The Resource owner changed.}}
        ::GX::resourceManagementAsync release [dict get $entry options] [list ::GX::MetadataUi::released $token]
    } reason]} {releaseFailed $token $reason}
}
proc ::GX::MetadataUi::inspectRelease {token} {
    variable releases
    set entry [dict get $releases $token]
    dict set releases $token phase inspecting
    if {[catch {
        if {[::GX::resourceManagementCommand] ne [dict get $entry command]} {error {The Resource owner changed.}}
        ::GX::resourceManagementAsync inspect [list resource_id [dict get $entry allocation id]] [list ::GX::MetadataUi::inspected $token]
    } reason]} {releaseFailed $token $reason}
}
proc ::GX::MetadataUi::sameAllocation {allocation observed} {
    foreach key {id subsystem category kind job_id session owner_pid owner_identity identity path envelope created descendant_lease lifetime managed} {
        if {[dict get $allocation $key] ne [dict get $observed $key]} {return 0}
    }
    return 1
}
proc ::GX::MetadataUi::inspected {token code record} {
    variable releases
    if {![dict exists $releases $token] || [dict get $releases $token phase] ne {inspecting}} return
    if {$code} {releaseFailed $token $record;return}
    set entry [dict get $releases $token]
    if {[catch {
        if {![sameAllocation [dict get $entry allocation] $record]} {error {Resource identity changed.}}
        if {[dict get $record released]} {
            released $token 0 $record
        } else {
            # The original admission category and lease are bound by sameAllocation.
            if {[dict get $record removed] || [dict get $record recovery_required] || ![dict get $record owner_alive] ||
                [dict get $record state] ne {active} || [dict get $record category] ni {temporary retained_diagnostic}} {
                error {Resource disposition changed.}
            }
            submitRelease $token
        }
    } reason]} {releaseFailed $token $reason}
}
proc ::GX::MetadataUi::released {token code record} {
    variable releases
    if {![dict exists $releases $token] || [dict get $releases $token phase] ni {releasing inspecting}} return
    if {$code} {releaseFailed $token $record;return}
    set entry [dict get $releases $token]
    set options [dict get $entry options]
    if {[catch {
        if {![sameAllocation [dict get $entry allocation] $record] || ![dict get $record released] ||
            [dict get $record state] ne [dict get $options state] ||
            ([dict exists $options retention_seconds] && [dict get $record retention_seconds] < [dict get $options retention_seconds])} {
            error {Returned Resource identity or disposition differs.}
        }
    } reason]} {releaseFailed $token $reason;return}
    dict unset releases $token
    resumeCloseWhenReady
}
proc ::GX::MetadataUi::finish {token response {refused 0}} {
    variable requests;variable releases
    set entry [dict get $requests $token];dict unset requests $token
    # A missing receipt cannot prove a write did not commit. Retain its owned
    # files for diagnosis/recovery, and never silently retry the mutation.
    try {
        if {[catch {current $entry} active]} {set active 0}
        set write [expr {[dict get $entry operation] eq {user_save}}]
        if {[dict exists $entry resource] && ([dict get $response ok] || !$write || $refused)} {
            set options [list resource_id [dict get $entry resource id] state verified_orphan]
            if {!$active && [dict get $entry operation] ne {read}} {
                set options [list resource_id [dict get $entry resource id] state retained_diagnostic retention_seconds 86400]
            }
            dict set releases $token [dict create allocation [dict get $entry resource] options $options command [dict get $entry resource_command]]
            submitRelease $token
        }
        if {$write && ![dict get $response ok]} {
            if {$refused} {
                dict set response refused_before_mutation 1
            } elseif {[dict exists $entry resource id]} {
                dict set response diagnostic_resource [dict get $entry resource id]
            }
            closeWaitFailed {Metadata Save needs review. The window remains open.}
        }
        dict set response current_session $active
        uplevel #0 [list {*}[dict get $entry callback] $entry $response]
    } finally {resumeCloseWhenReady}
}

proc ::GX::MetadataUi::observe {receipt} {
    variable epoch;variable revisions;variable cache;variable pending;variable requests
    if {[dict get $receipt change_kind] eq {session}} {finishOpeningStatus;incr epoch;set revisions {};set cache {};return}
    if {$::GX::currentSession eq {}} return
    set changed [dict get $receipt dataset_ids]
    set tracked {}
    foreach key [dict keys $pending] {dict set tracked [lindex $key 1] 1}
    dict for {token entry} $requests {if {[current $entry]} {dict set tracked [dict get $entry dataset_id] 1}}
    if {$cache ne {}} {dict set tracked [dict get $cache dataset_id] 1}
    if {[dict exists $::GX::datasetPageEditors metadata]} {dict set tracked [lindex [dict get $::GX::datasetPageEditors metadata] 2] 1}
    set token [::GX::interactiveDocumentSessionToken]
    foreach id $changed {
        if {[dict exists $tracked $id]} {dict incr revisions [list $token $id]}
    }
    dict for {key version} $revisions {
        if {[lindex $key 0] ne $token || ![dict exists $tracked [lindex $key 1]]} {dict unset revisions $key}
    }
    if {$cache ne {} && [dict get $cache dataset_id] in $changed} {set cache {}}
}
proc ::GX::MetadataUi::page {id} {
    variable cache;variable pending;variable deferred;variable epoch;variable subscription;variable subscriptionSession
    variable closing;variable pageDeferredByClose
    if {$closing ne {idle}} {set pageDeferredByClose 1;return}
    subscribe
    if {$cache ne {} && [current $cache] && [dict get $cache dataset_id] eq $id} {
        renderPage $id [dict get $cache result];return
    }
    pageStatus "Loading metadata for $id…"
    set key [list [::GX::interactiveDocumentSessionToken] $id]
    if {[dict exists $pending $key]} return
    # Rapid selection changes coalesce to the latest requested row. At most one
    # consultation read and one editor read may run, plus its explicit Save.
    if {[dict size $pending]} {set deferred $id;return}
    dict set pending $key 1
    if {[catch {start read $id {} {} [list ::GX::MetadataUi::pageDone $key [viewGeneration $id]]} message]} {
        dict unset pending $key;pageStatus {Metadata unavailable.};::GX::setStatus $message 100
    }
}
proc ::GX::MetadataUi::pageDone {key expected entry response} {
    variable cache;variable pending;variable deferred;variable epoch
    dict unset pending $key
    if {$deferred ne {}} {set deferred {};after 0 ::GX::MetadataUi::refreshPage}
    if {![current $entry]} return
    if {$expected ne [viewGeneration [dict get $entry dataset_id]]} {after 0 ::GX::MetadataUi::refreshPage;return}
    lassign [::GX::datasetInspectionParseChoice $::GX::variableDatasetChoice] mode selected
    if {$mode ne {imported} || $selected ne [dict get $entry dataset_id]} return
    if {![dict get $response ok]} {pageStatus {Metadata unavailable.};::GX::setStatus "Metadata unavailable: [dict get $response error]" 100;return}
    set cache [dict merge [dict remove $entry baseline user callback] [dict create result [dict get $response result]]]
    renderPage $selected [dict get $response result]
}
proc ::GX::MetadataUi::renderPage {id result} {
    set record [dict get $result record]
    set header "Dataset: $id"
    if {[::GX::datasetPublicationV2DictDefault $record contract {}] eq {circuit.netlist}} {
        set source [::GX::datasetPublicationV2DictDefault $record source {}]
        if {$source ne {}} {append header "\nSource · [::GX::datasetMetadataBoundedValue $source]"}
    }
    pageStatus $header
    ::GX::datasetMetadataPageDisplay $id [dict get $result groups]
    set table .top.nb.channels.views.technical.table
    if {![winfo exists $table]} return
    $table delete [$table children {}]
    dict for {key value} $record {
        if {[::GX::_datasetMetadataReserved $key]} continue
        $table insert {} end -values [list $key $value]
    }
}
proc ::GX::MetadataUi::pageStatus {text} {
    set label .top.nb.channels.metadata.head.status
    if {[winfo exists $label]} {$label configure -text $text -justify left}
}
proc ::GX::MetadataUi::refreshPage {} {
    if {[catch {winfo exists .} live] || !$live} return
    if {$::GX::currentSession eq {}} return
    lassign [::GX::datasetInspectionParseChoice $::GX::variableDatasetChoice] mode id
    if {$mode eq {imported} && $id ne {}} {page $id}
}
proc ::GX::MetadataUi::openEditor {id} {
    variable opening;variable openingIntent;variable openingObserved
    if {$opening ne {}} {return}
    set opening [list [::GX::interactiveDocumentSessionToken] $id]
    if {[catch {set openingIntent [dict merge [identity $id] [dict create choice $::GX::variableDatasetChoice]]} message]} {
        set opening {};::GX::setStatus $message 100;return
    }
    foreach name [openingVariables] {trace add variable $name write ::GX::MetadataUi::openingChanged}
    set openingObserved 1
    dict set openingIntent status_ticket [beginOpeningStatus]
    openingChanged
}
proc ::GX::MetadataUi::editorReady {choice entry response} {
    variable opening;variable editorRevision;variable editorAdmitting
    set opening {}
    if {![winfo exists .] || [catch {current $entry} active] || !$active} return
    if {$::GX::variableDatasetChoice ne $choice} return
    set selected [dict get $entry dataset_id]
    if {[previewReceiptBusy $selected]} {openEditor $selected;return}
    if {[dict get $entry presentation_generation] ne [viewGeneration $selected]} {openEditor $selected;return}
    if {![dict get $response ok]} {::GX::setStatus "Metadata editor unavailable: [dict get $response error]" 100;return}
    if {[dict exists $::GX::datasetPageEditors metadata]} {::GX::setStatus {Finish or cancel the existing metadata editor first.} 100;return}
    set editorRevision [dict get $response result revision]
    set editorAdmitting [list [::GX::interactiveDocumentSessionToken] $::GX::currentSession $selected]
    try {
        ::GX::datasetMetadataEditorBuild $selected [dict get $response result user]
        set window .top.nb.channels.metadataEditor
        if {[winfo exists $window]} {bind $window <Destroy> +[list ::GX::MetadataUi::editorClosed $window %W]}
    } finally {set editorAdmitting {}}
}
proc ::GX::MetadataUi::freeze {root} {
    set states {}
    foreach w [list $root {*}[descendants $root]] {
        if {![catch {$w cget -state} value]} {
            lappend states [list $w configure $value];$w configure -state disabled
        } elseif {![catch {$w instate disabled} value]} {
            lappend states [list $w ttk $value];$w state disabled
        }
    }
    return $states
}
proc ::GX::MetadataUi::thaw {states} {
    foreach row $states {
        lassign $row w kind state
        if {![winfo exists $w]} continue
        if {$kind eq {configure}} {$w configure -state $state
        } else {$w state [expr {$state?{disabled}:{!disabled}}]}
    }
}
proc ::GX::MetadataUi::descendants {root} {
    set result {}
    foreach child [winfo children $root] {lappend result $child {*}[descendants $child]}
    return $result
}
proc ::GX::MetadataUi::saveEditor {} {
    variable saving;variable editorRevision
    if {$saving ne {}} {return 0}
    if {[catch {set id [::GX::datasetPageEditorRequire metadata]} message]} {::GX::setStatus $message 100;return 0}
    set key [string trim $::GX::datasetMetadataEditorKey]
    set value [.top.nb.channels.metadataEditor.edit.value get 1.0 end-1c]
    set data $::GX::datasetMetadataEditorData
    if {($key eq {} && $value ne {}) || ($key ne {} && (![dict exists $data $key] || [dict get $data $key] ne $value))} {
        ::GX::setStatus {Use Add/update field to include the pending field before Save. Input is preserved.} 100;return 0
    }
    set bulk .top.nb.channels.metadataEditor.bulk.text
    if {[winfo exists $bulk] && [string trim [$bulk get 1.0 end-1c]] ne {}} {
        if {[catch {::GX::datasetMetadataParseText [$bulk get 1.0 end-1c]} fields] || ![::GX::datasetPageMetadataEqual $data [dict merge $data $fields]]} {
            ::GX::setStatus {Apply or cancel the pending multiple fields before Save. Input is preserved.} 100;return 0
        }
    }
    set baseline [dict create revision $editorRevision user [dict get $::GX::datasetPageEditorBaselines metadata]]
    set binding [dict get $::GX::datasetPageEditors metadata]
    set states [freeze .top.nb.channels.metadataEditor]
    set saving [list $binding $data]
    if {[catch {start user_save $id $baseline $data [list ::GX::MetadataUi::editorSaved $binding $data $states]} message]} {
        set saving {};thaw $states
        ::GX::setStatus $message 100;return 0
    }
    ::GX::setStatus {Saving Dataset metadata…} 100
    return 1
}
proc ::GX::MetadataUi::editorSaved {binding data states entry response} {
    variable saving;variable cache;variable editorRevision
    set saving {}
    if {![current $entry]} return
    if {![dict exists $::GX::datasetPageEditors metadata] || [dict get $::GX::datasetPageEditors metadata] ne $binding} return
    thaw $states
    if {![dict get $response ok]} {
        set message [dict get $response error]
        if {[dict exists $response diagnostic_resource]} {
            append message " Review the original Session and Resource [dict get $response diagnostic_resource] before retrying. Draft preserved."
        } elseif {![dict exists $response refused_before_mutation]} {
            append message " Review the original Session before retrying. Draft preserved."
        }
        ::GX::setStatus $message 100
        return
    }
    set editorRevision [dict get $response result revision]
    set id [dict get $entry dataset_id]
    # A later commit can be observed through another managed pipe before this
    # successful Save reply arrives. Never replace that newer consultation with
    # the older committed reply; request only this affected Dataset again.
    if {[dict get $entry presentation_generation] eq [viewGeneration $id]} {
        set cache [dict merge [dict remove $entry baseline user callback] [dict create result [dict get $response result]]]
    } elseif {$cache ne {} && [dict get $cache dataset_id] eq $id} {set cache {}}
    # Widget freezing prevents ordinary edits while pending; retain a draft if
    # another trusted action nevertheless changed it during the managed request.
    if {![::GX::datasetPageMetadataEqual $data $::GX::datasetMetadataEditorData]} {
        dict set ::GX::datasetPageEditorBaselines metadata $data
        ::GX::setStatus {Submitted metadata saved. Newer draft input remains open.} 100;return
    }
    ::GX::datasetPageEditorEnd metadata
    ::GX::setStatus "Structured metadata saved for Dataset [dict get $entry dataset_id]." 100
}
