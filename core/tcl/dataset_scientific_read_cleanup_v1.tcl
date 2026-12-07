# SPDX-License-Identifier: GPL-3.0-or-later
# Completed reads transfer only their own scratch custody to this independent
# owner. Cleanup never changes scientific state or rewrites the primary result.
namespace eval ::GX::ScientificRead {
    variable cleanupSerial 0
    variable cleanupTasks {}
    variable cleanupHistory {}
    variable cleanupClosePending 0
    variable cleanupCloseStarted {}
}

proc ::GX::ScientificRead::cleanupStart {token allocation scope} {
    variable cleanupSerial;variable cleanupTasks
    if {[dict exists $cleanupTasks $token]} {return}
    set epoch [incr cleanupSerial]
    set task [dict create epoch $epoch allocation $allocation scope $scope scope_snapshot $scope \
        count 0 attempts {} inflight {} timer {} status pending disposition {}]
    dict set cleanupTasks $token $task
    if {[catch {
        set now [::GX::_resourceManagementMonotonicMs]
        dict set cleanupTasks $token started_ms $now
        # Three original11-second CLI caps and100/250ms backoffs share one
        # absolute bound. There is no idle poll or physical Cleanup operation.
        dict set cleanupTasks $token deadline_ms [expr {$now+33350}]
        cleanupGuard $token $epoch
    } reason]} {cleanupFinish $token $epoch 0 $reason;return}
    event $token resource_release_pending
    cleanupDispatch $token $epoch
}

proc ::GX::ScientificRead::cleanupGuard {token epoch {phase release_operation}} {
    variable cleanupTasks
    if {![dict exists $cleanupTasks $token] || [dict get $cleanupTasks $token epoch] ne $epoch} {
        error {Scientific read cleanup identity changed}
    }
    set task [dict get $cleanupTasks $token]
    if {[dict get $task scope] ne [dict get $task scope_snapshot] ||
        ![dict exists $task scope operation_binding_sha256] ||
        [dict get $task allocation id] ne [dict get $task scope allocation_id] ||
        ![dict exists $task allocation operation_binding_sha256] ||
        [dict get $task allocation operation_binding_sha256] ne [dict get $task scope operation_binding_sha256]} {
        error {Original scientific read cleanup binding changed}
    }
    ::GX::_resourceManagementScopeGuard [dict get $task scope] [dict get $task allocation id] $phase
    return $task
}

proc ::GX::ScientificRead::cleanupDispatch {token epoch} {
    variable cleanupTasks
    if {![dict exists $cleanupTasks $token] || [dict get $cleanupTasks $token epoch] ne $epoch} {return}
    if {[catch {set task [cleanupGuard $token $epoch];set now [::GX::_resourceManagementMonotonicMs]} reason]} {
        cleanupFinish $token $epoch 0 $reason;return
    }
    if {[dict get $task inflight] ne {} || [dict get $task status] ne {pending}} {return}
    dict set task timer {}
    if {$now>=[dict get $task deadline_ms] || [dict get $task count]>=3} {
        cleanupFinish $token $epoch 0 {Scientific read Release bound reached};return
    }
    dict incr task count
    set count [dict get $task count]
    dict lappend task attempts [dict create attempt $count started_ms $now]
    dict set cleanupTasks $token $task
    set arguments [list resource_id [dict get $task allocation id] binding_sha256 [dict get $task scope operation_binding_sha256]]
    if {[catch {set request [::GX::_resourceManagementBoundedAsync release_operation $arguments \
            [list ::GX::ScientificRead::released $token $epoch $count] 11000 [dict get $task scope] [dict get $task deadline_ms]]} reason]} {
        cleanupFinish $token $epoch 0 $reason;return
    }
    dict set cleanupTasks $token inflight $request
    if {[catch {cleanupGuard $token $epoch} reason]} {
        ::GX::_resourceManagementBoundedCancel $request ownership_changed
    }
}

proc ::GX::ScientificRead::cleanupReleased {token epoch count code output lifecycle} {
    variable cleanupTasks
    if {![dict exists $cleanupTasks $token]} {return}
    set task [dict get $cleanupTasks $token]
    if {[dict get $task epoch] ne $epoch || [dict get $task count]!=$count ||
        [dict get $task inflight] ne [dict get $lifecycle request] || [dict get $task status] ne {pending}} {return}
    if {[dict get $lifecycle operation] ne {release_operation} ||
        [dict get $lifecycle resource_id] ne [dict get $task allocation id] ||
        [dict get $lifecycle admission_deadline_ms] ne [dict get $task deadline_ms]} {
        cleanupFinish $token $epoch 0 {Scientific read cleanup helper binding changed};return
    }
    set attempts [dict get $task attempts]
    set row [lindex $attempts end]
    dict set row code $code;dict set row output $output;dict set row lifecycle $lifecycle
    dict set task attempts [lreplace $attempts end end $row]
    set retired [expr {[dict get $lifecycle terminal_verified] && [dict get $lifecycle retirement_verified]}]
    if {$retired} {dict set task inflight {}}
    dict set cleanupTasks $token $task
    set confirmed 0;set disposition {}
    if {!$code && $retired && ![dict get $lifecycle protected]} {
        if {![catch {
            if {[dict size $output]!=3 || [llength $output]!=6} {error {Invalid operation Release result}}
            set record [dict get $output resource];set disposition [dict get $output disposition]
            if {[dict get $output operation_binding_sha256] ne [dict get $task scope operation_binding_sha256] ||
                [dict get $record id] ne [dict get $task allocation id] ||
                [dict get $record owner_pid] ne [dict get $task scope owner_pid] ||
                [dict get $record owner_identity] ne [dict get $task scope owner_identity] ||
                [dict get $record path] ne [dict get $task scope envelope] ||
                [dict get $record envelope] ne [dict get $task scope envelope] ||
                [dict get $record identity] ne [dict get $task scope allocation_identity] ||
                [dict get $record managed] ne {1} || [dict get $record recovery_required] ne {0} ||
                [dict get $record released] ne {1}} {error {Operation Release receipt differs from its original allocation}}
            if {$disposition eq {already_removed}} {
                if {[dict get $record removed] ne {1}} {error {Original removal is unconfirmed}}
            } elseif {$disposition eq {owner_retained}} {
                if {[dict get $record removed] ne {0} || [dict get $record state] ni {cache_reusable retained_diagnostic}} {error {Original retention is unconfirmed}}
            } elseif {$disposition in {released already_released}} {
                if {[dict get $record removed] ne {0} || [dict get $record state] ne {verified_orphan}} {error {Original Release is unconfirmed}}
            } else {error {Unknown original operation Release disposition}}
            cleanupGuard $token $epoch [expr {$disposition eq {already_removed}?{removed}:{release_operation}}]
        } reason]} {set confirmed 1}
    }
    if {$confirmed} {
        dict set cleanupTasks $token disposition $disposition
        cleanupFinish $token $epoch 1 {};return
    }
    # An ambiguous or unretired helper retains its original bounded owner.
    # Never overlap it with another attempt or infer a false lease result.
    if {!$retired || [dict get $lifecycle protected]} {
        cleanupFinish $token $epoch 0 {Scientific read Release helper remains unconfirmed};return
    }
    if {[catch {cleanupGuard $token $epoch;set now [::GX::_resourceManagementMonotonicMs]} reason]} {
        cleanupFinish $token $epoch 0 $reason;return
    }
    set delay [expr {$count==1?100:250}]
    if {$count>=3 || $now+$delay>=[dict get $task deadline_ms]} {
        cleanupFinish $token $epoch 0 {Original Resource authority did not confirm scientific read Release};return
    }
    dict set cleanupTasks $token timer [after $delay [list ::GX::ScientificRead::cleanupDispatch $token $epoch]]
}

proc ::GX::ScientificRead::cleanupFinish {token epoch ok reason} {
    variable cleanupTasks;variable cleanupHistory
    if {![dict exists $cleanupTasks $token] || [dict get $cleanupTasks $token epoch] ne $epoch} {return}
    set task [dict get $cleanupTasks $token]
    if {[dict get $task timer] ne {}} {after cancel [dict get $task timer];dict set task timer {}}
    dict set task status [expr {$ok?{confirmed}:{cleanup_failed}}]
    dict set task error $reason
    dict set task token $token
    if {$ok && [dict get $task inflight] eq {}} {dict unset cleanupTasks $token} else {dict set cleanupTasks $token $task}
    lappend cleanupHistory [dict remove $task scope scope_snapshot]
    if {[llength $cleanupHistory]>128} {set cleanupHistory [lrange $cleanupHistory end-127 end]}
    event $token [expr {$ok?{resource_release_confirmed}:{resource_release_failed}}]
    if {!$ok} {puts stderr "Scientific read temporary cleanup remains unconfirmed: $reason"}
}

proc ::GX::ScientificRead::cleanupStatus {} {
    variable cleanupTasks;variable cleanupHistory
    set pending {}
    dict for {token task} $cleanupTasks {dict set pending $token [dict remove $task scope scope_snapshot]}
    return [dict create pending $pending history $cleanupHistory]
}

proc ::GX::ScientificRead::cleanupOwnerClosed {} {
    variable cleanupTasks
    # Cleanup is independent of Tk widgets and of scientific delivery. Existing
    # helpers retain their own finite drain; no live helper is forgotten here.
    dict for {token task} $cleanupTasks {
        dict set cleanupTasks $token gui_closed 1
        event $token resource_release_owner_gui_closed
    }
}

proc ::GX::ScientificRead::cleanupRetryOwned {token} {
    variable cleanupTasks;variable cleanupHistory
    if {![dict exists $cleanupTasks $token]} {return}
    set task [dict get $cleanupTasks $token]
    if {[dict get $task status] ne {cleanup_failed}} {return}
    if {[dict get $task inflight] ne {}} {
        set receipt [::GX::_resourceManagementOperationRetirement [dict get $task inflight] [dict get $task allocation id]]
        dict lappend task retirement_observations $receipt
        if {![dict get $receipt confirmed]} {dict set cleanupTasks $token $task;return}
        dict set task inflight {}
        dict set cleanupTasks $token $task
        lappend cleanupHistory [dict remove $task scope scope_snapshot]
        if {[llength $cleanupHistory]>128} {set cleanupHistory [lrange $cleanupHistory end-127 end]}
    }
    # An explicit application-close retry uses only the saved original scope,
    # never replacement metadata or a newly asserted actor/Resource identity.
    cleanupGuard $token [dict get $task epoch]
    set allocation [dict get $task allocation];set scope [dict get $task scope]
    dict unset cleanupTasks $token
    cleanupStart $token $allocation $scope
}

proc ::GX::ScientificRead::beginApplicationClose {} {
    variable requests;variable cleanupTasks;variable cleanupClosePending;variable cleanupCloseStarted
    if {$cleanupClosePending} {return 1}
    if {$requests eq {} && $cleanupTasks eq {}} {return 0}
    set cleanupClosePending 1
    if {[catch {::GX::_resourceManagementMonotonicMs} cleanupCloseStarted]} {
        set cleanupClosePending 0
        ::GX::_workspaceApplicationCloseRefused
        ::GX::setStatus {Scientific read temporary cleanup clock is unavailable. GX-TXT remains open with its original Resource custody retained.} 100
        return 1
    }
    cancelOwnedReads {GX-TXT is closing}
    foreach token [dict keys $cleanupTasks] {
        if {[catch {cleanupRetryOwned $token} reason]} {
            event $token resource_release_close_retry_refused
            dict set cleanupTasks $token close_retry_error $reason
        }
    }
    after 0 ::GX::ScientificRead::cleanupClosePoll
    return 1
}

proc ::GX::ScientificRead::cleanupClosePoll {} {
    variable requests;variable cleanupTasks;variable cleanupClosePending;variable cleanupCloseStarted
    if {!$cleanupClosePending || [catch {winfo exists .} live] || !$live} {return}
    if {$requests eq {} && $cleanupTasks eq {}} {
        set cleanupClosePending 0
        ::GX::sessionWorkspaceApplicationClose
        return
    }
    set failed 0
    dict for {token task} $cleanupTasks {if {[dict get $task status] eq {cleanup_failed}} {set failed 1}}
    if {$failed || [catch {::GX::_resourceManagementMonotonicMs} now] || $now-$cleanupCloseStarted>300000} {
        set cleanupClosePending 0
        ::GX::_workspaceApplicationCloseRefused
        ::GX::setStatus {Scientific read temporary cleanup is unresolved. GX-TXT remains open with its original Resource custody retained.} 100
        return
    }
    ::GX::setStatus {Closing scientific reads and waiting for their original temporary Resource owners...} 100
    after 100 ::GX::ScientificRead::cleanupClosePoll
}
