# SPDX-License-Identifier: GPL-3.0-or-later
# Private trusted GUI service. Original scientific owners execute in a fixed
# managed worker; no presentation row or private watch becomes a public pin.
source [file join [file dirname [info script]] dataset_scientific_read_state_v1.tcl]
namespace eval ::GX::ScientificRead {
    variable serial 0;variable requests {};variable queue {};variable active {}
    variable starting {};variable diagnostics {};variable qualifying {}
    variable openSerial 0;variable openTasks {};variable awaiting {}
    variable measures {}
    variable destroyHook 0
    variable releaseWaiters {}
}
source [file join [file dirname [info script]] dataset_scientific_read_cleanup_v1.tcl]
proc ::GX::ScientificRead::event {token phase} {
    variable diagnostics
    lappend diagnostics [list [clock milliseconds] $token $phase]
    if {[llength $diagnostics]>128} {set diagnostics [lrange $diagnostics end-127 end]}
}
proc ::GX::ScientificRead::guardSynchronous {session} {
    variable active;variable qualifying;variable requests
    if {$active eq {} || $active eq $qualifying || ![dict exists $requests $active]} return
    if {[::GX::datasetAuthorityActive] || ![llength [info commands winfo]]} return
    if {[file normalize $session] eq [dict get $requests $active session]} {
        set phase [dict get $requests $active phase]
        set description [dict get {queued queued allocating {allocating read resources} running {reading the Dataset} staged {validating the read receipt} done {releasing the Dataset authority}} $phase]
        return -code error -errorcode {GXTXT SCIENTIFIC_READ BUSY} "The current scientific read is $description."
    }
}
proc ::GX::ScientificRead::afterActiveRelease {session callback} {
    variable active;variable requests;variable releaseWaiters
    if {$active eq {} || ![dict exists $requests $active] ||
        [dict get $requests $active session] ne [file normalize $session]} {return 0}
    dict lappend releaseWaiters $active $callback
    return 1
}
proc ::GX::ScientificRead::eligible {{extraNames {}}} {
    variable stateNames;variable inputNames
    if {![llength [info commands winfo]] || ![winfo exists .]} {error {Asynchronous scientific reads require a live trusted GUI}}
    if {[::GX::datasetAuthorityActive]} {error {An active Dataset transaction cannot yield to a GUI read}}
    actorEligible
    foreach command [info procs ::GX::*] {
        set execution [::trace info execution $command]
        if {[::trace info command $command] ne {} ||
            ($execution ne {} && ![originalVariantObserver $command $execution])} {error {Traced scientific commands cannot cross a GUI read yield}}
    }
    noSharedLedgerTargets $extraNames
}
proc ::GX::ScientificRead::originalVariantObserver {command execution} {
    # Fixed Registry/revision reads never create Plot variants. Preserve this
    # unrelated original presentation observer without transferring its effects
    # or accepting arbitrary traces on scientific commands.
    set callback ::GX::PlotDatasetAPIv2::_variantCreateTrace
    if {$command ne {::GX::plotVariantCreate} || $execution ne [list [list leave $callback]] ||
        [info procs $callback] eq {} || [interp alias {} $callback] ne {} ||
        [info args $callback] ne {command code result op}} {return 0}
    foreach argument {command code result op} {if {[info default $callback $argument ignored]} {return 0}}
    # Exact accepted handler body, compared as data, never evaluated here.
    set expected {
    if {$op ne "leave" || $code != 0} { return }
    if {[llength $command] < 3} { return }
    set moduleId [lindex $command 1]
    set graphId [lindex $command 2]
    set sourceVariant [expr {[llength $command] >= 4 ? [lindex $command 3] : ""}]
    if {$moduleId ne "plot.dataset" || $graphId ni [_variantPresentationGraphs]} { return }
    set targetVariant [string trim $result]
    if {$targetVariant eq ""} { return }
    if {[catch {_initializeVariantPresentation $graphId $sourceVariant $targetVariant} err]} {
        # Do not corrupt the CORE variant transaction if provider-state copying
        # fails. The Series Editor build path retries base initialization for a
        # normal New-from-base variant and exposes any later provider error.
        puts stderr "plot.dataset: variant PlotSpec initialization failed for $graphId/$targetVariant: $err"
    }
}
    return [expr {[info body $callback] eq $expected}]
}
proc ::GX::ScientificRead::actorEligible {} {
    foreach name {activeContext publicationActors} {
        if {[info exists ::GX::DatasetPrivate::$name] && [set ::GX::DatasetPrivate::$name] ne {}} {error {An active module actor cannot cross a GUI scientific read yield}}
    }
}
proc ::GX::ScientificRead::aliasProbe {name args} {}
proc ::GX::ScientificRead::noSharedLedgerTargets {{extraNames {}}} {
    variable stateNames;variable inputNames
    set probes {}
    try {
        foreach name [concat $stateNames $inputNames $extraNames] {
            set variable ::GX::$name
            foreach existing [trace info variable $variable] {
                if {$name in $stateNames || {read} in [lindex $existing 0] || {array} in [lindex $existing 0]} {error {Traced scientific state cannot cross a GUI read yield}}
            }
            if {![info exists $variable] && ![array exists $variable]} continue
            set prefix [list ::GX::ScientificRead::aliasProbe $name]
            trace add variable $variable read $prefix
            lappend probes [list $variable $prefix]
        }
        foreach name [concat $stateNames $inputNames $extraNames] {
            set variable ::GX::$name
            set variables [list $variable]
            if {[array exists $variable]} {foreach key [array names $variable] {lappend variables ${variable}($key)}}
            foreach item $variables {
                foreach value [trace info variable $item] {
                    set prefix [lindex $value 1]
                    if {[lindex $prefix 0] eq {::GX::ScientificRead::aliasProbe}} {
                        if {[lindex $prefix 1] ne $name} {error {Scientific ledger variables share an unsupported alias target}}
                    } elseif {$name in $stateNames || {read} in [lindex $value 0] || {array} in [lindex $value 0]} {error {Traced scientific state cannot cross a GUI read yield}}
                }
            }
        }
    } finally {
        foreach probe $probes {lassign $probe variable prefix;trace remove variable $variable read $prefix}
    }
}
proc ::GX::ScientificRead::context {session {operation registry}} {
    variable measures
    set started [clock microseconds]
    set extraNames [expr {$operation eq {document}?$::GX::DocumentMount::inputNames:{}}]
    eligible $extraNames
    set checked [clock microseconds]
    if {$session ne $::GX::currentSession} {error {Scientific read belongs to another Session}}
    if {[llength [info commands ::GX::acquisitionHandlerAuthorityBusy]] && [::GX::acquisitionHandlerAuthorityBusy $session]} {error {Acquisition owns this Session; guarded GUI read deferred}}
    file lstat $session s
    if {$s(type) ne {directory}} {error {Scientific Session is unavailable}}
    set result [dict create session $session session_identity [list $s(dev) $s(ino)] \
        document [::GX::interactiveDocumentSessionToken] state [state] inputs [inputs] owners [owners]]
    if {$operation eq {document}} {
        dict set result document_inputs [values $::GX::DocumentMount::inputNames]
        dict set result document_owners [::GX::DocumentMount::owners]
    }
    lappend measures [dict create eligibility_us [expr {$checked-$started}] context_values_us [expr {[clock microseconds]-$checked}]]
    if {[llength $measures]>128} {set measures [lrange $measures end-127 end]}
    return $result
}
proc ::GX::ScientificRead::isCurrent {entry} {
    if {[dict get $entry operation] eq {document} &&
        ([catch {::GX::DocumentMount::actor [dict get $entry document_capability]} actor] || $actor ne [dict get $entry arguments actor_module])} {return 0}
    if {[catch {uplevel #0 [dict get $entry current]} current] || ![string is boolean -strict $current] || !$current} {return 0}
    if {[catch {context [dict get $entry session] [dict get $entry operation]} now]} {return 0}
    if {[dict get $entry operation] eq {document}} {
        if {![::GX::DocumentMount::sameContext $now [dict get $entry context]]} {return 0}
    } elseif {$now ne [dict get $entry context]} {return 0}
    return 1
}
proc ::GX::ScientificRead::request {operation session arguments currentPrefix completionPrefix} {
    if {$operation eq {revision_pair}} {
        if {[llength $arguments]!=2} {error {Two canonical Dataset IDs are required}}
        foreach id $arguments {if {[string length $id]>512 || [::GX::datasetPublicationV2ValidateId dataset $id] ne $id} {error {Invalid canonical Dataset ID}}}
    } elseif {$operation ni {registry revision} || ($operation eq {registry} && $arguments ne {}) ||
        ($operation eq {revision} && ([llength $arguments]!=1 || [string length [lindex $arguments 0]]>512))} {error {Invalid fixed GUI scientific read}}
    tailcall ::GX::ScientificRead::_requestOwned $operation $session $arguments $currentPrefix $completionPrefix
}
proc ::GX::ScientificRead::documentRequest {capability id mode currentPrefix completionPrefix} {
    # The actual original GUI capability determines the actor before queueing.
    # A request supplies no actor override, write operation or remote capability.
    set actor [::GX::DocumentMount::actor $capability]
    actorEligible
    if {$mode ni {editable read_only}} {error {Invalid prepared Document mode}}
    if {$id eq {} || [string length $id]>512 || [regexp {[\x00\r\n]} $id]} {error {Invalid prepared Document identity}}
    set arguments [dict create dataset_id $id mode $mode actor_module $actor]
    set token [::GX::ScientificRead::_requestOwned document $::GX::currentSession $arguments $currentPrefix $completionPrefix]
    # Host-only original capability; never copied into the worker payload.
    dict set ::GX::ScientificRead::requests $token document_capability $capability
    return $token
}
proc ::GX::ScientificRead::_requestOwned {operation session arguments currentPrefix completionPrefix} {
    variable serial;variable requests;variable queue;variable starting;variable destroyHook
    actorEligible
    if {![llength [info commands winfo]] || ![winfo exists .]} {error {A GUI scientific read requires its live root owner}}
    if {$::GX::ScientificRead::cleanupClosePending} {error {Scientific reads are closing with their original Resource owners}}
    if {[llength $queue]>=32} {error {The guarded scientific read queue is full}}
    if {$currentPrefix eq {} || $completionPrefix eq {}} {error {Trusted scientific callbacks are required}}
    if {!$destroyHook} {bind . <Destroy> +[list ::GX::ScientificRead::guiDestroyed %W];set destroyHook 1}
    set session [file normalize $session]
    set token scientific-read-[pid]-[incr serial]
    dict set requests $token [dict create operation $operation session $session arguments $arguments current $currentPrefix callback $completionPrefix cancelled 0 phase queued]
    lappend queue $token
    event $token queued
    if {$starting eq {}} {set starting [after 0 ::GX::ScientificRead::next]}
    return $token
}
proc ::GX::ScientificRead::next {} {
    variable requests;variable queue;variable active;variable starting
    set starting {}
    if {$active ne {} || $queue eq {}} return
    set token [lindex $queue 0];set queue [lrange $queue 1 end]
    if {![dict exists $requests $token]} {after 0 ::GX::ScientificRead::next;return}
    set active $token
    set entry [dict get $requests $token]
    if {[catch {
        if {![uplevel #0 [dict get $entry current]]} {error {Scientific read intent changed before execution}}
        dict set entry context [context [dict get $entry session] [dict get $entry operation]]
        dict set requests $token $entry
        dict set requests $token phase allocating
        set allocationCommand [::GX::_resourceManagementFreezeCommand [::GX::resourceManagementCommand]]
        ::GX::resourceManagementAsync allocate [list subsystem dataset_scientific_read kind directory lifetime operation \
            session [dict get $entry session] job_id $token descendant_lease 1 expected_bytes 100663296] [list ::GX::ScientificRead::allocated $token $allocationCommand]
    } message]} {finish $token [failure context_changed $message]}
}
proc ::GX::ScientificRead::failure {status message} {
    dict create ok 0 status $status error $message original_code {} options [dict create -code 1 -level 0 -errorcode {GXTXT SCIENTIFIC_READ TRANSPORT}] \
        state_adopted 0 state_revalidated 0 authority_commit_acknowledged 0
}
proc ::GX::ScientificRead::allocated {token allocationCommand code output} {
    variable requests
    if {![dict exists $requests $token]} {
        if {!$code} {cleanupStart $token $output [::GX::_resourceManagementCaptureScope $allocationCommand $output]}
        return
    }
    if {$code} {finish $token [failure unavailable $output];return}
    dict set requests $token resource $output
    dict set requests $token cleanup_scope [::GX::_resourceManagementCaptureScope $allocationCommand $output]
    set entry [dict get $requests $token]
    if {[dict get $entry cancelled]} {finish $token [failure cancelled {Scientific read cancelled before worker startup}];return}
    if {[catch {
        if {![isCurrent $entry]} {error {Scientific read context changed before worker startup}}
        set root [dict get $output path]
        set payload [dict create schema gxtxt.scientific_read_request.v1 request_id $token operation [dict get $entry operation] \
            arguments [dict get $entry arguments] session [dict get $entry session] session_identity [dict get $entry context session_identity] \
            state [dict get $entry context state] inputs [dict get $entry context inputs] owners [dict get $entry context owners] resource $output]
        if {[dict get $entry operation] eq {document}} {
            dict set payload document_owners [dict get $entry context document_owners]
            dict set payload document_inputs [dict get $entry context document_inputs]
        }
        writeData [file join $root request.tcldict] $payload
        set argv [list {*}[auto_execok tclsh] [file join $::GX::scriptDir core tcl dataset_scientific_read_worker.tcl] $::GX::scriptDir [file join $root request.tcldict]]
        set launcher [file join $root launch.txt]
        set f [open $launcher {WRONLY CREAT EXCL} 0600]
        try {
            fconfigure $f -encoding ascii -translation lf
            puts $f GXTXT_PARALLEL_EXEC_V1;puts $f "GROUP\t1"
            foreach argument $argv {puts $f "ARG\t[binary encode base64 -maxlen 0 [encoding convertto utf-8 $argument]]"}
            foreach {key value} [list GXTXT_RESOURCE_ROOT [::GX::resourceManagementRoot] GXTXT_RESOURCE_LEASE [dict get $output id]] {
                puts $f "ENV\t[binary encode base64 -maxlen 0 [encoding convertto utf-8 $key]]\t[binary encode base64 -maxlen 0 [encoding convertto utf-8 $value]]"
            }
        } finally {close $f}
        set command [list [::GX::runtimeToolRequired python] -I -B [file join $::GX::scriptDir core python parallel_process_exec_v1.py] $launcher]
        set request [::GX::scriptJobAsync $command {} [list ::GX::ScientificRead::terminal $token] \
            [dict create duplex 1 timeout_ms 120000 max_bytes 65536 process_group 1 ui_lifetime 1 label {Guarded scientific read}]]
        dict set requests $token request $request
        dict set requests $token phase running
        ::GX::_scriptJobRequestOnMessages $request [list ::GX::ScientificRead::messages $token]
        event $token running
    } message]} {
        if {[dict exists $requests $token request]} {
            dict set requests $token transport_error $message
            ::GX::scriptJobRequestCancel [dict get $requests $token request]
        } else {finish $token [failure unavailable $message]}
    }
}
proc ::GX::ScientificRead::send {request value} {
    set bytes [encoding convertto utf-8 $value]
    if {[string length $bytes]>32768} {error {Scientific read control exceeds32KiB}}
    ::GX::scriptJobRequestSend $request [binary encode base64 -maxlen 0 $bytes]
}
proc ::GX::ScientificRead::readReceipt {entry frame filename schema} {
    set path [file join [dict get $entry resource path] $filename]
    set maximum [dict get $frame bytes]
    if {![string is entier -strict $maximum] || $maximum<0 || $maximum>33554432 ||
        ![regexp {^[a-f0-9]{64}$} [dict get $frame sha256]]} {error {Invalid scientific read receipt}}
    file lstat $path s
    if {$s(size)!=$maximum || [::GX::sha256File $path] ne [dict get $frame sha256]} {error {Scientific read receipt changed}}
    set value [boundedRead $path 33554432]
    if {[dict get $value schema] ne $schema} {error {Unexpected scientific read receipt schema}}
    return $value
}
proc ::GX::ScientificRead::messages {token request} {
    variable requests
    # Always drain the original FIFO, including stale/cancelled consumers.
    set frames [dict get [::GX::scriptJobRequestDrain $request 4] messages]
    if {![dict exists $requests $token]} return
    foreach line $frames {
        if {[catch {
            set entry [dict get $requests $token]
            if {[dict get $entry cancelled]} continue
            if {[string length $line]>65536} {error {Scientific frame exceeds64KiB}}
            set bytes [binary decode base64 -strict $line]
            set frame [encoding convertfrom utf-8 $bytes]
            if {[string length $bytes]>32768 || [encoding convertto utf-8 $frame] ne $bytes ||
                [binary encode base64 -maxlen 0 $bytes] ne $line || [dict get $frame request_id] ne $token} {error {Invalid scientific frame}}
            switch [dict get $frame event] {
                state_ready {
                    if {[dict get $entry phase] ne {running}} {error {Duplicate scientific state}}
                    set value [readReceipt $entry $frame state.tcldict gxtxt.scientific_read_state.v1]
                    if {[dict get $value request_id] ne $token || [dict get $value session] ne [dict get $entry session] ||
                        [dict get $value session_identity] ne [dict get $entry context session_identity] || [dict get $value operation] ne [dict get $entry operation] ||
                        [dict get $value lease] ni {original_authority original_unchanged}} {error {Scientific state identity mismatch}}
                    validateValues [dict get $value state] $::GX::ScientificRead::stateNames
                    dict set requests $token staged $value
                    dict set requests $token state_sha256 [dict get $frame sha256]
                    dict set requests $token phase staged
                    set accept [expr {![dict get $entry cancelled] && [uplevel #0 [dict get $entry current]]}]
                    dict set requests $token accepted $accept
                    send $request [dict create event state_ack request_id $token accept $accept sha256 [dict get $frame sha256]]
                    event $token private_state_staged
                }
                done {
                    if {[dict get $entry phase] ni {running staged}} {error {Unexpected scientific completion}}
                    set outcome [readReceipt $entry $frame outcome.tcldict gxtxt.scientific_read_outcome.v1]
                    if {[dict get $outcome request_id] ne $token} {error {Scientific outcome identity mismatch}}
                    dict set requests $token outcome $outcome
                    dict set requests $token phase done
                    send $request [dict create event close request_id $token]
                    event $token original_owner_done
                }
                failed {error [dict get $frame error]}
                default {error {Unknown scientific worker event}}
            }
        } message]} {
            dict set requests $token transport_error $message
            ::GX::scriptJobRequestCancel $request consumer_error
            return
        }
    }
}
proc ::GX::ScientificRead::terminal {token terminal} {
    variable requests;variable qualifying
    if {![dict exists $requests $token]} return
    set terminalStarted [clock microseconds]
    set entry [dict get $requests $token]
    event $token managed_owner_terminal
    if {[dict get $entry cancelled]} {finish $token [failure cancelled {Scientific read cancelled}];return}
    if {[dict exists $entry transport_error]} {finish $token [failure unavailable [dict get $entry transport_error]];return}
    if {![dict exists $entry outcome]} {finish $token [failure unavailable {Scientific worker ended without a complete original outcome}];return}
    # A valid earlier packet never excuses timeout, cancellation, signal or a
    # nonzero worker exit. The original duplex owner reports normal EOF as
    # closed; require our consumed done/close handshake plus its exact reason.
    if {![dict exists $terminal error_type] || [dict get $terminal error_type] ne {closed}} {finish $token [failure unavailable {Scientific managed owner did not terminate normally}];return}
    if {![dict exists $terminal managed_process_status confirmed] || ![dict get $terminal managed_process_status confirmed] ||
        ![dict exists $terminal managed_close_code] || [dict get $terminal managed_close_code]!=0} {finish $token [failure unavailable {Scientific worker termination is unconfirmed}];return}
    foreach status [dict values [dict get $terminal managed_process_status wait_statuses]] {
        if {$status!=0} {finish $token [failure unavailable {Scientific worker exited unsuccessfully after its outcome}];return}
    }
    set outcome [dict get $entry outcome]
    set response [dict create ok 0 operation [dict get $entry operation] original_code [dict get $outcome original_code] \
        result [dict get $outcome result] options [dict get $outcome options] authority_commit_acknowledged [dict get $outcome authority_commit_acknowledged] \
        state_adopted 0 state_revalidated 0 status unavailable]
    if {![dict exists $entry staged] && [dict get $outcome original_code]==1 && ![dict get $outcome authority_commit_acknowledged]} {
        # An original refusal before any finally hook has no transferred state
        # or scientific success. Preserve its actual error/options, provided
        # this still is the exact original host request/context.
        if {[isCurrent $entry]} {
            dict set response error [dict get $outcome result]
            dict set response status original_error
        } else {set response [failure context_changed {Scientific GUI context changed before an original refusal returned}]}
        finish $token $response
        return
    }
    if {[catch {
        if {([dict get $entry operation] ne {document} || [dict get $outcome original_code]!=0) && ![isCurrent $entry]} {error {Scientific GUI context changed while awaiting the original owner}}
        if {![dict exists $entry accepted] || ![dict get $entry accepted] || [dict get $outcome handoff_error] ne {}} {error {Scientific state handoff was not accepted}}
        if {![dict get $outcome authority_released] || [dict get $outcome state_sha256] ne [dict get $entry state_sha256]} {error {Original scientific Authority release/state is unconfirmed}}
        set value [dict get $entry staged]
        if {[dict get $entry operation] eq {document} && [dict get $outcome original_code]==0} {
            ::GX::DocumentMount::validateSnapshot [dict get $outcome result] [dict get $value state] [dict get $entry arguments]
            # The local read-only Source/resource fence must not execute an
            # unsupported host callback or overwrite intervening pending edits.
            if {![isCurrent $entry]} {error {Document host context changed during final source qualification}}
        }
        if {[dict get $value lease] eq {original_unchanged}} {
            if {[dict get $entry operation] ne {registry} || [dict get $outcome original_code]!=0 ||
                [dict get $value authority_commit_acknowledged] || ![sameValues [dict get $value state] [dict get $entry context state]]} {error {Invalid unchanged scientific read outcome}}
            set qualifying $token
            try {set unchanged [::GX::datasetAuthorityReadUnchanged [dict get $entry session]]} finally {set qualifying {}}
            if {!$unchanged} {error {Original unchanged Registry guard no longer holds}}
            dict set response state_revalidated 1
        } else {
            # No event/yield occurs from this last full context check through
            # complete original value adoption and the owned continuation.
            set installStarted [clock microseconds]
            if {[dict get $entry operation] eq {document} && [sameValues [dict get $value state] [dict get $entry context state]]} {
                # The last full host fingerprint already matched. Exact
                # scientific value equality makes these writes idempotent;
                # unsupported traces/aliases were refused before comparison.
                # This is still the real leased, committed, released outcome.
                dict set response state_values_unchanged 1
                ::GX::DocumentMount::measure original_scientific_state_equal $installStarted
            } else {
                installHostState [dict get $value state]
                if {[dict get $entry operation] eq {document}} {::GX::DocumentMount::measure original_scientific_state_install $installStarted}
            }
            dict set response state_adopted 1
        }
        if {[dict get $entry operation] eq {document} && [dict get $outcome original_code]==0} {
            set hostContext [dict get $entry context]
            if {![dict exists $response state_values_unchanged]} {dict set hostContext state [state]}
            # HOST-ONLY expected post-state. This is never sent to the worker
            # and conveys no process-local capability or public permission.
            dict set response host_context $hostContext
        }
        dict set response ok [expr {[dict get $outcome original_code]==0}]
        dict set response status ready
        if {![dict get $response ok]} {dict set response error [dict get $outcome result]}
    } message]} {
        set response [dict merge $response [failure context_changed $message]]
        dict set response authority_commit_acknowledged [dict get $outcome authority_commit_acknowledged]
    }
    if {[dict get $entry operation] eq {document}} {::GX::DocumentMount::measure terminal_before_owned_completion $terminalStarted}
    finish $token $response
}
proc ::GX::ScientificRead::installHostState {value} {
    variable stateNames
    validateValues $value $stateNames
    # Preserve public Tcl variable links: write through the existing variables,
    # never unset their names. Traced output states were rejected before launch
    # and rechecked immediately above. Array contents retain original semantics.
    foreach name $stateNames {
        set variable ::GX::$name
        lassign [dict get $value $name] kind data
        if {$kind eq {array}} {
            if {[info exists $variable] && ![array exists $variable]} {error {Scientific state type changed}}
        } elseif {$kind eq {scalar} && [array exists $variable]} {error {Scientific state type changed}}
    }
    # This independent host adoption replaces the baseline in place. A
    # process-local proof belongs only to the previously loaded projection.
    set ::GX::datasetAuthorityRegistryReadProof {}
    foreach name $stateNames {
        set variable ::GX::$name
        lassign [dict get $value $name] kind data
        switch $kind {
            array {array unset $variable *;array set $variable $data}
            scalar {set $variable $data}
            absent {unset -nocomplain $variable}
        }
    }
}
proc ::GX::ScientificRead::released {token epoch count code output lifecycle} {
    tailcall ::GX::ScientificRead::cleanupReleased $token $epoch $count $code $output $lifecycle
}
proc ::GX::ScientificRead::finish {token response} {
    variable requests;variable active;variable queue;variable starting
    variable releaseWaiters;variable cleanupTasks
    if {![dict exists $requests $token]} return
    set entry [dict get $requests $token]
    dict unset requests $token
    if {$active eq $token} {set active {}}
    if {[dict exists $entry resource]} {cleanupStart $token [dict get $entry resource] [dict get $entry cleanup_scope]}
    event $token [dict get $response status]
    # The trusted continuation runs DIRECTLY in this adoption event. Deferring
    # it would allow scientific globals to change before saved locals requalify.
    try {
        if {![dict get $entry cancelled]} {uplevel #0 [list {*}[dict get $entry callback] $token $response]}
    } finally {
        if {[dict exists $releaseWaiters $token]} {
            set reason {}
            if {[dict exists $cleanupTasks $token status] &&
                [dict get $cleanupTasks $token status] eq {cleanup_failed}} {
                set reason "Temporary read cleanup could not be confirmed. [dict get $cleanupTasks $token error]"
            }
            foreach callback [dict get $releaseWaiters $token] {after idle [list {*}$callback $reason]}
            dict unset releaseWaiters $token
        }
        if {$queue ne {} && $starting eq {}} {set starting [after 0 ::GX::ScientificRead::next]}
    }
}
proc ::GX::ScientificRead::cancel {token} {
    variable requests;variable queue
    if {![dict exists $requests $token]} {return 0}
    dict set requests $token cancelled 1
    set entry [dict get $requests $token]
    if {[dict exists $entry request]} {
        ::GX::scriptJobRequestCancel [dict get $entry request]
    } elseif {[dict get $entry phase] eq {queued}} {
        set index [lsearch -exact $queue $token]
        if {$index>=0} {set queue [lreplace $queue $index $index]}
        finish $token [failure cancelled {Scientific read cancelled before allocation}]
    }
    # Allocating/active requests retain busy/resource custody until their real
    # allocation or original managed terminal callback, never merely Cancel.
    return 1
}
proc ::GX::ScientificRead::guiDestroyed {actual} {
    if {$actual ne {.}} return
    cleanupOwnerClosed
    cancelOwnedReads {GUI Open lifetime ended}
}
proc ::GX::ScientificRead::cancelOwnedReads {message} {
    variable requests;variable openTasks;variable awaiting
    foreach token [dict keys $requests] {cancel $token}
    # Cancel suppresses worker completion delivery and retains its resources
    # until real terminal drain. Unwind only our suspended GUI Open separately
    # with failure, so its original await/on-error/finally clears owned locals.
    # Deleting a Tcl coroutine would skip finally; an executing one must not
    # be resumed reentrantly from its own nested Tk event processing.
    foreach task [dict keys $openTasks] {
        if {$task eq [info coroutine]} continue
        if {[dict exists $awaiting $task] && [llength [info commands $task]]} {
            $task [failure cancelled $message]
        }
    }
}
proc ::GX::ScientificRead::openCurrent {task} {
    variable openTasks
    if {![dict exists $openTasks $task] || ![llength [info commands $task]] ||
        [catch {winfo exists .} live] || !$live} {return 0}
    set entry [dict get $openTasks $task]
    if {[dict exists $entry function_guard] && [dict get $entry function_guard] &&
        (![dict exists $entry function_intent] || [catch {::GX::FunctionGUIRead::current [dict get $entry function_intent]}])} {return 0}
    expr {$::GX::currentSession eq [dict get $entry session] &&
        [::GX::interactiveDocumentSessionToken] eq [dict get $entry document] &&
        $::GX::variableDatasetChoice eq [dict get $entry choice]}
}
proc ::GX::ScientificRead::previewCurrent {task} {
    expr {[llength [info commands $task]] && [::GX::_datasetPreviewLiveRenderCurrent $task]}
}
proc ::GX::ScientificRead::canAwait {operation session} {
    variable openTasks
    if {![llength [info commands winfo]] || [::GX::datasetAuthorityActive] || [info coroutine] eq {}} {return 0}
    set task [info coroutine]
    if {[dict exists $openTasks $task]} {
        # An admitted Viewer performs nested reads through its original
        # synchronous owner. The outer Open reads still use managed requests.
        return [expr {![catch {actorEligible}]}]
    }
    # Only the original prepared Preview registry boundary is audited here.
    # Generic token yields beneath an already prepared model are not admitted.
    expr {$operation eq {registry} && [info exists ::GX::PreviewLive::renderTasks] &&
        [dict exists $::GX::PreviewLive::renderTasks $task] &&
        [llength [info commands ::GX::_datasetPreviewLiveRenderCurrent]]}
}
proc ::GX::ScientificRead::await {operation session arguments} {
    variable openTasks;variable awaiting
    set task [info coroutine]
    if {$task eq {}} {error {Scientific GUI await has no owned coroutine}}
    if {[dict exists $openTasks $task]} {
        set predicate [list ::GX::ScientificRead::openCurrent $task]
        if {$operation eq {revision} && [lindex $arguments 0] ne [dict get $openTasks $task id]} {error {A GUI Open cannot transfer a different Dataset's saved scientific locals}}
    } else {set predicate [list ::GX::ScientificRead::previewCurrent $task]}
    # Explicitly reject active Module capability wrappers before yielding.
    actorEligible
    set token [request $operation $session $arguments $predicate [list ::GX::ScientificRead::resume $task]]
    dict set awaiting $task $token
    set response [yield]
    dict unset awaiting $task
    if {![dict get $response ok]} {
        if {[dict get $response original_code] eq {1}} {return -options [dict get $response options] [dict get $response result]}
        return -code error -errorcode {GXTXT SCIENTIFIC_READ REFUSED} [dict get $response error]
    }
    if {[dict exists $openTasks $task] && $operation eq {revision}} {
        set pin [dict get $response result]
        if {[dict exists $openTasks $task revision]} {
            if {$pin ne [dict get $openTasks $task revision]} {error {Dataset scientific revision changed while opening; activate the current Dataset and retry}}
        } else {dict set openTasks $task revision $pin}
    }
    return [dict get $response result]
}
proc ::GX::ScientificRead::resume {task token response} {
    variable awaiting
    if {![dict exists $awaiting $task] || [dict get $awaiting $task] ne $token || ![llength [info commands $task]]} return
    # This is the direct same-turn continuation of terminal validation/adoption.
    $task $response
}
proc ::GX::ScientificRead::openDataset {id} {
    return [_beginDatasetOpen $id {}]
}
proc ::GX::ScientificRead::_beginDatasetOpen {id articleRequest} {
    set purpose [expr {$articleRequest eq {} ? {open} : {article}}]
    return [_beginPresentation $id $purpose $articleRequest]
}
proc ::GX::ScientificRead::_beginPresentation {id purpose target} {
    variable openSerial;variable openTasks
    actorEligible
    set task ::GX::ScientificRead::open[incr openSerial]
    dict set openTasks $task [dict create id $id session $::GX::currentSession document [::GX::interactiveDocumentSessionToken] choice $::GX::variableDatasetChoice]
    dict set openTasks $task purpose $purpose
    dict set openTasks $task target $target
    # Capture before the first original managed Registry/revision worker, not
    # after a child Host has already started. Ordinary Dataset Open keeps its
    # original cost and does not depend on Function provider availability.
    dict set openTasks $task function_guard [expr {[::GX::datasetField $id contract {}] eq {mathematical.function}}]
    if {[dict get $openTasks $task function_guard]} {
        if {[catch {::GX::FunctionGUIRead::capture $id $task} token]} {
            dict unset openTasks $task
            if {$purpose ne {open}} {return -code error $token}
            ::GX::setStatus $token 100
            return {}
        }
        dict set openTasks $task function_intent $token
    }
    coroutine $task ::GX::ScientificRead::openRun $task
    return $task
}
proc ::GX::ScientificRead::cancelSnippetOpen {task window} {
    variable openTasks
    variable awaiting
    if {$task eq [info coroutine] || ![dict exists $openTasks $task] || ![dict exists $awaiting $task]} return
    set entry [dict get $openTasks $task]
    if {[dict get $entry purpose] ne {snippet} || [dict get $entry target] ne $window} return
    cancel [dict get $awaiting $task]
    if {[dict exists $awaiting $task] && [llength [info commands $task]]} {
        $task [failure cancelled {Snippet action cancelled}]
    }
}
proc ::GX::ScientificRead::openRun {task} {
    variable openTasks;variable awaiting
    set entry [dict get $openTasks $task]
    try {
        # Refresh the complete original projection, then pin the FULL original
        # public Revision BEFORE Describe/reference/model locals are prepared.
        ::GX::loadDatasetRegistry [dict get $entry session]
        set revision [::GX::datasetRevisionToken [dict get $entry id] [dict get $entry session]]
        if {[::GX::datasetField [dict get $entry id] contract {}] eq {mathematical.function}} {
            if {![dict exists $openTasks $task function_intent]} {error {The Dataset became a mathematical function after Open began; reopen its current catalog entry}}
            dict set openTasks $task function_guard 1
            ::GX::FunctionGUIRead::pinRevision [dict get $openTasks $task function_intent] $revision
        }
        set purpose [dict get $entry purpose]
        set target [dict get $entry target]
        if {$purpose ne {open} && ![dict exists $entry function_intent]} {error {Select a current mathematical Function Dataset}}
        switch -exact -- $purpose {
            open {::GX::datasetViewerOpen [dict get $entry id]}
            article {::GX::TeXFormula::bindRead $target [dict get $entry function_intent] $revision}
            snippet {::GX::FunctionSnippet::bindRead $target [dict get $entry function_intent] $revision}
            formula_preview {
                set id [dict get $entry id]
                ::GX::FunctionSnippet::checkRow $id $target
                set reference [::GX::datasetViewerReference $id]
                ::GX::FunctionSnippet::checkRow $id $target
                ::GX::viewerOpen viewer.mathematics_explorer mathematical_function [dict create dataset_id $id dataset_reference $reference open_role contract_visualizer]
            }
            default {error {Unknown scientific Dataset presentation}}
        }
    } on error {message options} {
        set detail {}
        if {[dict exists $openTasks $task function_intent]} {
            set token [dict get $openTasks $task function_intent]
            if {[dict exists $::GX::FunctionGUIRead::intents $token]} {
                set intent [dict get $::GX::FunctionGUIRead::intents $token]
                foreach key {last_context_changes last_owner_changes diagnostic} {
                    if {[dict exists $intent $key]} {dict set detail $key [dict get $intent $key]}
                }
            }
        }
        switch -exact -- [dict get $entry purpose] {
            article {::GX::TeXFormula::failed [dict get $entry target] $message}
            snippet {::GX::FunctionSnippet::failed [dict get $entry target] $message}
        }
        event $task [list open_failed [string range $message 0 2047] $detail]
        if {[openCurrent $task]} {::GX::setStatus $message 100}
    } finally {
        if {[dict exists $awaiting $task]} {cancel [dict get $awaiting $task];dict unset awaiting $task}
        if {[dict exists $openTasks $task function_intent]} {::GX::FunctionGUIRead::abandonUnbound [dict get $openTasks $task function_intent]}
        dict unset openTasks $task
    }
}
