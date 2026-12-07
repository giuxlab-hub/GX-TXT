# SPDX-License-Identifier: GPL-3.0-or-later
# Reentrant local transaction extension of the canonical Dataset Catalog.
# Existing Dataset resources remain authoritative; the journal contains undo
# preimages only and must never be treated as reusable cache or age-deleted.
namespace eval ::GX {
    variable datasetAuthorityChannel {}
    variable datasetAuthorityCommandChannel {}
    variable datasetAuthoritySession {}
    variable datasetAuthorityBaseline {}
    variable datasetAuthorityLoadedSession {}
    variable datasetAuthorityNotification {}
    variable datasetAuthorityFailure {}
    variable datasetAuthorityReadSnapshot {}
    variable datasetAuthorityRegistryReadProof {}
    variable datasetAuthorityRegistrySections {}
    variable datasetAuthorityAcquisitionSections {}
    variable datasetAuthorityEnlisted {}
    variable datasetAuthorityObserveQueue {}
    variable datasetAuthorityObserveRequest {}
    variable datasetAuthorityObserveAfter {}
    variable datasetAuthorityObserveError {}
    variable datasetAuthorityObservedResource {}
}
proc ::GX::_datasetAuthorityObservationWitness {session} {
    set witness {}
    foreach {path type} [list [file join $session metadata .dataset_transactions] directory \
            [file join [resourceManagementRoot] registry.sqlite3] file] {
        if {[catch {file lstat $path info}] || $info(type) ne $type} {return {}}
        lappend witness $path $info(dev) $info(ino)
    }
    return $witness
}
proc ::GX::_datasetAuthorityObserveNow {session options witness} {
    if {![catch {resourceManagementObserve [file join $session metadata .dataset_transactions] dataset_publication $options}] &&
        $witness ne {} && $witness eq [_datasetAuthorityObservationWitness $session]} {
        set ::GX::datasetAuthorityObservedResource $witness
    }
}
proc ::GX::_datasetAuthorityObserveResource {session} {
    if {![llength [info commands ::GX::resourceManagementObserve]]} return
    # One acknowledged registration identifies this protected directory for
    # advisory accounting. Dataset Authority still qualifies every own lease.
    set witness [_datasetAuthorityObservationWitness $session]
    if {$witness ne {} && $witness eq $::GX::datasetAuthorityObservedResource} return
    set options [dict create category protected_authoritative session $session recovery_required 1 lifetime recovery owner_pid [pid]]
    if {([info exists ::GX::AcquisitionManaged::worker] && $::GX::AcquisitionManaged::worker ne {}) ||
        ![llength [info commands winfo]] || ![llength [info commands ::GX::resourceManagementAsync]]} {
        _datasetAuthorityObserveNow $session $options $witness
        return
    }
    # Accounting is advisory. Keep recovery/locking synchronous and authoritative;
    # coalesce only the existing protected-resource observation off the Tk path.
    variable datasetAuthorityObserveQueue;variable datasetAuthorityObserveAfter
    if {[dict size $datasetAuthorityObserveQueue]>=128 && ![dict exists $datasetAuthorityObserveQueue $session]} {
        _datasetAuthorityObserveNow $session $options $witness
        return
    }
    dict set datasetAuthorityObserveQueue $session $options
    if {$datasetAuthorityObserveAfter eq {}} {set datasetAuthorityObserveAfter [after 0 ::GX::_datasetAuthorityObserveNext]}
}
proc ::GX::_datasetAuthorityObserveNext {} {
    variable datasetAuthorityObserveQueue;variable datasetAuthorityObserveRequest
    variable datasetAuthorityObserveAfter;variable datasetAuthorityObserveError
    set datasetAuthorityObserveAfter {}
    if {$datasetAuthorityObserveRequest ne {} || $datasetAuthorityObserveQueue eq {}} return
    set session [lindex [dict keys $datasetAuthorityObserveQueue] 0]
    set options [dict get $datasetAuthorityObserveQueue $session];dict unset datasetAuthorityObserveQueue $session
    set witness [_datasetAuthorityObservationWitness $session]
    if {$witness ne {} && $witness eq $::GX::datasetAuthorityObservedResource} {
        if {$datasetAuthorityObserveQueue ne {}} {set datasetAuthorityObserveAfter [after 0 ::GX::_datasetAuthorityObserveNext]}
        return
    }
    set arguments [list path [file join $session metadata .dataset_transactions] subsystem dataset_publication {*}$options]
    set callback [list ::GX::_datasetAuthorityObserveFinished $session $witness]
    if {[catch {set datasetAuthorityObserveRequest [resourceManagementAsync observe $arguments $callback]} reason]} {
        set datasetAuthorityObserveError [string range $reason 0 2047]
        set datasetAuthorityObserveRequest {}
        if {$datasetAuthorityObserveQueue ne {}} {set datasetAuthorityObserveAfter [after 0 ::GX::_datasetAuthorityObserveNext]}
    }
}
proc ::GX::_datasetAuthorityObserveFinished {session witness code output} {
    variable datasetAuthorityObserveRequest;variable datasetAuthorityObserveQueue
    variable datasetAuthorityObserveAfter;variable datasetAuthorityObserveError
    set datasetAuthorityObserveRequest {}
    set datasetAuthorityObserveError [expr {$code?[string range $output 0 2047]:{}}]
    if {!$code && $witness ne {} && $witness eq [_datasetAuthorityObservationWitness $session]} {
        set ::GX::datasetAuthorityObservedResource $witness
    }
    if {$datasetAuthorityObserveQueue ne {} && $datasetAuthorityObserveAfter eq {}} {set datasetAuthorityObserveAfter [after 0 ::GX::_datasetAuthorityObserveNext]}
}
proc ::GX::datasetAuthorityActive {{session {}}} {
    variable datasetAuthorityChannel;variable datasetAuthoritySession
    expr {$datasetAuthorityChannel ne {} && ($session eq {} || [file normalize $session] eq $datasetAuthoritySession)}
}
proc ::GX::_datasetAuthorityCommitWorkers {} {
    # Keep ordinary transactions on the measured serial policy. Grouped
    # acquisition carries its separate worker count on the placement request.
    return 1
}
proc ::GX::_datasetAuthorityChannelRequest {channel command argument} {
    puts $channel "$command\t[binary encode base64 -maxlen 0 [encoding convertto utf-8 $argument]]"
    flush $channel
    if {[gets $channel response]<0} {error {Dataset transaction worker exited unexpectedly; reopen Session to recover}}
    if {$command in {SCRATCH SCRATCH_COPIES VERIFY_COPY_GROUPS} && [string first "OK\t" $response] == 0} {
        return [encoding convertfrom utf-8 [binary decode base64 [string range $response 3 end]]]
    }
    if {$response ne "OK"} {error [encoding convertfrom utf-8 [binary decode base64 [lindex [split $response \t] 1]]]}
}
proc ::GX::datasetAuthorityRequest {command {argument {}}} {
    variable datasetAuthorityChannel
    _datasetAuthorityChannelRequest $datasetAuthorityChannel $command $argument
}
proc ::GX::datasetAuthorityEnlist {path} {
    if {![datasetAuthorityActive]} {error {Dataset mutation requires the CORE transaction authority}}
    set path [file normalize $path]
    _datasetLockAssertPathWritable $path
    variable datasetAuthorityEnlisted
    if {![dict exists $datasetAuthorityEnlisted $path] || ![_datasetAuthorityEnlistedPathCurrent $path]} {
        datasetAuthorityRequest ENLIST $path
        dict set datasetAuthorityEnlisted $path 1
    }
    # The durable original undo entry and exclusive writer lease already
    # retire READ eligibility across processes. Retire our decoded copy too
    # before any original writer replaces the canonical Registry.
    if {$path eq [datasetRegistryPath $::GX::datasetAuthoritySession] &&
        [llength [info commands ::GX::_sessionInspectionRegistryForget]]} {
        _sessionInspectionRegistryForget $path
    }
}
# An acknowledged undo preimage belongs to this lease. Check the current
# path locally before reusing it, leaving unusual paths to the journal owner.
proc ::GX::_datasetAuthorityEnlistedPathCurrent {path} {
    variable datasetAuthoritySession
    set type file
    while {$path ne $datasetAuthoritySession} {
        if {[catch {file lstat $path stat} failure options]} {
            if {[lrange [dict get $options -errorcode] 0 1] ne {POSIX ENOENT}} {return 0}
        } elseif {$stat(type) ne $type} {
            return 0
        }
        set parent [file dirname $path]
        if {$parent eq $path} {return 0}
        set path $parent
        set type directory
    }
    return 1
}
proc ::GX::_datasetAuthorityPathPacket {paths} {
    join [lmap path $paths {binary encode base64 -maxlen 0 [encoding convertto utf-8 $path]}] "\n"
}
# Grouped publication can include its Registry and sidecar preimages in
# the same durable journal update as the new file placements.
proc ::GX::_datasetAuthorityEnlistMany {paths {placements {}} {overlapWriteback 1}} {
    if {![datasetAuthorityActive]} {error {Dataset mutation requires the CORE transaction authority}}
    variable datasetAuthorityEnlisted
    set registry [datasetRegistryPath $::GX::datasetAuthoritySession]
    set invalidateRegistry 0
    set pending {}
    foreach path $paths {
        set path [file normalize $path]
        _datasetLockAssertPathWritable $path
        if {![dict exists $datasetAuthorityEnlisted $path] || ![_datasetAuthorityEnlistedPathCurrent $path]} {
            dict set pending $path 1
        }
        if {$path eq $registry} {set invalidateRegistry 1}
    }
    set packet [_datasetAuthorityPathPacket [dict keys $pending]]
    if {$placements ne {}} {
        set jobs [expr {[configurationGet acquisition.max_jobs] + 0}]
        datasetAuthorityRequest PUBLISH_NEW_ENLIST "group_sync $jobs $overlapWriteback\n$packet\n\n[join $placements \n]"
    } elseif {$pending ne {}} {
        datasetAuthorityRequest ENLIST_MANY $packet
    }
    if {$pending ne {}} {set datasetAuthorityEnlisted [dict merge $datasetAuthorityEnlisted $pending]}
    if {$invalidateRegistry && [llength [info commands ::GX::_sessionInspectionRegistryForget]]} {
        _sessionInspectionRegistryForget $registry
    }
}
proc ::GX::datasetAuthorityRecord {} {
    # One sorted scan preserves the exact canonical ordering while avoiding
    # a complete array scan for every Dataset during read/commit guards.
    set registered {};foreach id [datasetRegistryIds] {dict set registered $id 1}
    set records {}
    foreach key [lsort [array names ::GX::datasetRegistry]] {
        set comma [string first , $key]
        if {$comma<0} continue
        set id [string range $key 0 [expr {$comma-1}]]
        if {[dict exists $registered $id]} {dict set records $id $key $::GX::datasetRegistry($key)}
    }
    return $records
}
# Schema inference also depends on the current ordered registry of active
# semantic definitions. An unobservable or oversized context disables reuse.
proc ::GX::_datasetAuthoritySemanticContext {} {
    if {![array exists ::GX::semanticDefinitions] || [array size ::GX::semanticDefinitions] > 256} {return {}}
    if {[catch {
        set context {}
        set remaining 65536
        foreach id [semanticRegistryList] {
            set definition [semanticRegistryDefinition $id]
            incr remaining -[string length $id]
            # Inspect stored leaves before serializing a definition into
            # the proof. Even an oversized registered value stays un-copied.
            dict for {field value} $definition {
                incr remaining -[string length $field]
                incr remaining -[string length $value]
                if {$remaining < 0} {return {}}
            }
            if {$remaining < 0} {return {}}
            lappend context $id $definition
        }
    }]} {return {}}
    return [list $context]
}
proc ::GX::_datasetAuthorityReusableAcquisitionRows {session records} {
    variable datasetAuthorityAcquisitionRefreshHint
    if {![info exists datasetAuthorityAcquisitionRefreshHint]} {return {}}
    lassign $datasetAuthorityAcquisitionRefreshHint oldSession baseline prior semanticContext priorLegacy
    if {$oldSession ne $session || $semanticContext ne [_datasetAuthoritySemanticContext]} {return {}}
    set dependent {}
    foreach id $priorLegacy {dict set dependent $id 1}
    set reusable {}
    dict for {id fields} $records {
        if {[dict exists $dependent $id] ||
            ![regexp {^[A-Za-z0-9_][A-Za-z0-9_.-]*$} $id] ||
            ![dict exists $baseline $id] || ![dict exists $prior $id] ||
            [dict get $prior $id] ne $fields} continue
        # Exact descriptor equality also qualifies a sealed row. A lock or
        # unlock changes its Registry bytes and follows the original loader.
        dict set reusable $id [dict get $baseline $id]
    }
    return $reusable
}
proc ::GX::_datasetAuthorityIncrementalAcquisitionRecord {session proof witness} {
    variable datasetAuthorityAcquisitionRefreshHint
    variable datasetRegistry
    variable sessionInspectionRegistryCache
    if {![info exists datasetAuthorityAcquisitionRefreshHint] || $witness eq {}} {return {}}
    lassign $datasetAuthorityAcquisitionRefreshHint oldSession baseline prior semanticContext priorLegacy
    if {$oldSession ne $session || $semanticContext ne [lindex $proof 1]} {return {}}
    lassign $witness key generation
    if {![dict exists $sessionInspectionRegistryCache $key generation] ||
        [dict get $sessionInspectionRegistryCache $key generation] ne $generation} {return {}}
    set raw [dict get $sessionInspectionRegistryCache $key raw_records]
    set legacy {}
    foreach id [concat $priorLegacy [lindex $proof 3]] {dict set legacy $id 1}
    set affected {}
    set ids [datasetRegistryIds]
    foreach id $ids {
        # The original compound-key sort is also authoritative for irregular
        # historical identifiers. Neither their ordering nor glob semantics
        # can be inferred from a simple sort of the Dataset IDs.
        if {![regexp {^[A-Za-z0-9_][A-Za-z0-9_.-]*$} $id] || ![dict exists $raw $id id]} {return {}}
        if {[dict exists $legacy $id] || ![dict exists $baseline $id] || ![dict exists $prior $id] ||
            [dict get $prior $id] ne [dict get $raw $id]} {dict set affected $id 1}
    }
    # Rebuild a broadly changed Registry with the existing single-sort path.
    if {2*[dict size $affected]>[llength $ids]} {return {}}
    set result {}
    foreach id $ids {
        if {[dict exists $affected $id]} {
            set row {}
            foreach key [lsort [array names datasetRegistry "$id,*"]] {
                dict set row $key $datasetRegistry($key)
            }
        } else {
            set row [dict get $baseline $id]
        }
        dict set result $id $row
    }
    return $result
}
proc ::GX::datasetAuthorityLoaded {session {registryProof {}} {capturedWitness {}}} {
    variable datasetAuthorityBaseline;variable datasetAuthorityLoadedSession
    variable datasetAuthorityReadSnapshot; variable datasetAuthorityRegistryReadProof
    set datasetAuthorityLoadedSession [file normalize $session]
    set datasetAuthorityBaseline [_datasetAuthorityIncrementalAcquisitionRecord $datasetAuthorityLoadedSession $registryProof $capturedWitness]
    if {$datasetAuthorityBaseline eq {}} {set datasetAuthorityBaseline [datasetAuthorityRecord]}
    # One bounded read hint, never another persistence or recovery authority.
    # Exact registry bytes distinguish same-size edits within one timestamp tick.
    set datasetAuthorityReadSnapshot {}
    set datasetAuthorityRegistryReadProof {}
    set path [datasetRegistryPath $session]
    if {$registryProof ne {}} {
        # This proof is local to the process and its exact loaded baseline.
        # The original transferable byte snapshot keeps its literal shape.
        set datasetAuthorityRegistryReadProof [list $datasetAuthorityLoadedSession {*}$registryProof]
    }
    set limit [expr {min(4194304,[_sessionInspectionRegistryBudget] / 4)}]
    if {$limit == 0} return
    lassign $capturedWitness key generation
    if {[dict exists $::GX::sessionInspectionRegistryCache $key generation] &&
        [dict get $::GX::sessionInspectionRegistryCache $key generation] eq $generation} {
        # The exact read that produced this baseline has already been
        # captured. A later byte read could even see a different Registry.
        set bytes [dict get $::GX::sessionInspectionRegistryCache $key bytes]
        if {[string length $bytes] <= $limit} {
            set datasetAuthorityReadSnapshot [list $datasetAuthorityLoadedSession $bytes]
        }
        return
    }
    if {[file isfile $path] && [file type $path] eq "file" && [file size $path]<=$limit} {
        set fd [open $path rb]
        try {set bytes [read $fd [expr {$limit+1}]]} finally {close $fd}
        if {[string length $bytes]<=$limit} {
            set datasetAuthorityReadSnapshot [list $datasetAuthorityLoadedSession $bytes]
        }
    }
}
proc ::GX::datasetAuthorityReadUnchanged {session} {
    if {[llength [info commands ::GX::ScientificRead::guardSynchronous]]} {::GX::ScientificRead::guardSynchronous $session}
    variable datasetAuthorityBaseline;variable datasetAuthorityLoadedSession
    variable datasetAuthorityReadSnapshot;variable datasetAuthorityRegistryReadProof
    set session [file normalize $session]
    lassign $datasetAuthorityRegistryReadProof proofSession witness semanticContext
    if {$proofSession ne $session || $semanticContext eq {} || $datasetAuthorityReadSnapshot eq {} ||
        $session ne $datasetAuthorityLoadedSession ||
        $session ne [lindex $datasetAuthorityReadSnapshot 0]} {return 0}
    set path [datasetRegistryPath $session]
    set expected [lindex $datasetAuthorityReadSnapshot 1]
    # Appending records changes the size immediately. Avoid sorting the live
    # Registry in this common case; matching size never qualifies reuse.
    if {![file isfile $path] || [file type $path] ne "file" ||
        [file size $path]>4194304 || [file size $path]!=[string length $expected] ||
        [datasetAuthorityRecord] ne $datasetAuthorityBaseline} {return 0}
    set journal [file join $session metadata .dataset_transactions]
    # Recovery/staging always goes through the existing locked authority. Check
    # both sides of the read so an in-progress multi-file commit is never reused.
    if {[glob -nocomplain -directory $journal txn-* stage-*] ne {}} {return 0}
    set fd [open $path rb]
    try {set bytes [read $fd 4194305]} finally {close $fd}
    if {$bytes ne $expected} {return 0}
    if {[glob -nocomplain -directory $journal txn-* stage-*] ne {}} {return 0}
    return [expr {$semanticContext eq [_datasetAuthoritySemanticContext]}]
}
# Qualify only the ordinary Registry import. The lease is the original
# exclusive Authority; it can refuse this hint without changing recovery.
proc ::GX::_datasetAuthorityRegistryReuse {session witness semanticContext} {
    if {$semanticContext ne [_datasetAuthoritySemanticContext]} {return 0}
    if {[catch {
        datasetAuthorityRequest CONFIRM_READ
        set current [_sessionInspectionRegistryWitnessCurrent [datasetRegistryPath $session] $witness]
        if {$current} {datasetAuthorityRequest CONFIRM_READ}
    }]} {return 0}
    return $current
}
namespace eval ::GX::DatasetAuthorityReadFence {}
proc ::GX::DatasetAuthorityReadFence::receive {request deadline closing} {
    # Poll only the original managed transport. Do not run other Tcl events
    # while the current GUI Registry proof or the shared lease is in use.
    while {[::GX::_resourceManagementMonotonicMs] < $deadline} {
        set packet [::GX::scriptJobRequestDrain $request 2]
        if {![dict get $packet active]} {return $closing}
        set frames [dict get $packet messages]
        set cancelled [dict get $packet cancelled]
        if {$closing} {
            if {$frames ne {}} {return 0}
            if {$cancelled eq {closed}} {return 1}
        } elseif {$frames ne {}} {
            return [expr {$cancelled eq {} && $frames eq {OK}}]
        }
        if {$cancelled ne {}} {return 0}
        after 2
    }
    return 0
}
# A current, already-loaded projection needs no bulk GUI state transfer.
# The original Authority supplies a short shared try-lock and direct clean
# journal fence. Every uncertain result retains the existing guarded loader.
proc ::GX::_datasetAuthorityConfirmCurrentProjection {session} {
    variable datasetAuthorityRegistryReadProof;variable datasetAuthorityBaseline
    variable datasetAuthorityLoadedSession;variable scriptDir
    lassign $datasetAuthorityRegistryReadProof proofSession witness semanticContext
    if {$session ne $proofSession || $session ne $datasetAuthorityLoadedSession ||
        [datasetAuthorityActive] || ![_sessionInspectionRegistryWitnessAvailable $witness] ||
        ([llength [info commands ::GX::acquisitionHandlerAuthorityBusy]] && [acquisitionHandlerAuthorityBusy $session]) ||
        [catch {::GX::ScientificRead::guardSynchronous $session;::GX::ScientificRead::eligible}]} {return 0}
    set request {}
    try {
        set start [_resourceManagementMonotonicMs]
        set deadline [expr {$start+1000}]
        # The original shared-read worker expires its own lease after two
        # seconds. Keep one second for transport across all acknowledgements;
        # charge local validation separately, within the worker's hard bound.
        set leaseDeadline [expr {$start+2000}]
        set python [runtimeToolRequired python]
        set command [list $python -u [file join $scriptDir core python dataset_authority.py] $session --shared-read]
        set request [_scriptJobAsyncTracked $command {} {} \
            {duplex 1 timeout_ms 2000 max_bytes 2048 ui_lifetime 1 label {Dataset projection read fence}}]
        if {![DatasetAuthorityReadFence::receive $request $deadline 0]} {return 0}
        set comparisonStart [_resourceManagementMonotonicMs]
        if {[datasetAuthorityRecord] ne $datasetAuthorityBaseline ||
            $semanticContext ne [_datasetAuthoritySemanticContext]} {return 0}
        set now [_resourceManagementMonotonicMs]
        set deadline [expr {min($leaseDeadline, $deadline + $now - $comparisonStart)}]
        if {$now >= $deadline} {return 0}
        scriptJobRequestSend $request CONFIRM_READ
        if {![DatasetAuthorityReadFence::receive $request $deadline 0] ||
            ![_sessionInspectionRegistryWitnessCurrent [datasetRegistryPath $session] $witness]} {return 0}
        scriptJobRequestSend $request CONFIRM_READ
        if {![DatasetAuthorityReadFence::receive $request $deadline 0]} {return 0}
        scriptJobRequestSend $request QUIT
        return [DatasetAuthorityReadFence::receive $request $deadline 1]
    } on error {message options} {
        return 0
    } finally {
        if {$request ne {}} {catch {scriptJobRequestCancel $request}}
    }
}
proc ::GX::_datasetAuthorityPendingRecordUnchanged {id before after} {
    if {[catch {dict size $before}] || [catch {dict size $after}]} {return 0}
    if {$before eq $after} {return 1}
    # The original v2 schema projects a missing source_channel as empty.
    # A read-only projection must not manufacture a pending source edit.
    # No other deletion, default, scientific value or metadata change is ignored.
    foreach record [list $before $after] {
        foreach field {id variable_schema_api_version var_count} {
            if {![dict exists $record "$id,$field"]} {return 0}
        }
        if {[dict get $record "$id,id"] ne $id ||
            [dict get $record "$id,variable_schema_api_version"] ni {2 3}} {return 0}
    }
    set count [dict get $before "$id,var_count"]
    if {![string is integer -strict $count] || $count<1 ||
        [dict get $after "$id,var_count"] ne $count ||
        [dict get $before "$id,variable_schema_api_version"] ne
            [dict get $after "$id,variable_schema_api_version"]} {return 0}
    if {![llength [info commands ::GX::datasetPublicationV2ValidateId]]} {return 0}
    if {[catch {datasetPublicationV2ValidateId dataset $id} canonicalDataset] ||
        $canonicalDataset ne $id} {return 0}
    set prefix "$id,"
    foreach key [lsort -unique [concat [dict keys $before] [dict keys $after]]] {
        set hasBefore [dict exists $before $key]
        set hasAfter [dict exists $after $key]
        if {$hasBefore && $hasAfter && [dict get $before $key] eq [dict get $after $key]} continue
        if {$hasBefore && $hasAfter} {return 0}
        if {[string first $prefix $key]!=0} {return 0}
        set field [string range $key [string length $prefix] end]
        if {![regexp {^var([1-9][0-9]*)_source_channel$} $field -> index] || $index>$count} {return 0}
        if {($hasBefore && [dict get $before $key] ne {}) ||
            ($hasAfter && [dict get $after $key] ne {})} {return 0}
        set identity "$id,var${index}_variable_id"
        if {![dict exists $before $identity] || ![dict exists $after $identity]} {return 0}
        set variable [dict get $before $identity]
        if {$variable ne [dict get $after $identity] ||
            [catch {datasetPublicationV2ValidateId variable $variable} canonical] ||
            $canonical ne $variable} {return 0}
    }
    return 1
}
proc ::GX::_datasetAuthorityRevalidateLegacyProjection {session witness legacy} {
    variable datasetAuthorityBaseline
    variable datasetRegistry
    variable sessionInspectionRegistryCache
    if {![llength $legacy]} {return 1}
    set raw [dict get $sessionInspectionRegistryCache [lindex $witness 0] raw_records]
    foreach id $legacy {
        # The bounded glob is strictly literal for ordinary Dataset IDs.
        # Let the normal loader handle irregular historical Registry keys.
        if {![regexp {^[A-Za-z0-9_][A-Za-z0-9_.-]*$} $id] ||
            ![dict exists $raw $id id] || ![dict exists $datasetAuthorityBaseline $id]} {return 0}
        set saved [dict get $datasetAuthorityBaseline $id]
        unset -nocomplain projectedKeys
        try {
            # The caller already qualified the live Registry against the
            # baseline. Retire those exact keys without scanning other rows.
            foreach key [dict keys $saved] {unset datasetRegistry($key)}
            dict for {key value} [dict get $raw $id] {set datasetRegistry($id,$key) $value}
            datasetSchemaEnsure $session $id
            datasetSchemaEnsureV3 $session $id
            set projectedKeys [array names datasetRegistry "$id,*"]
            if {[llength $projectedKeys]!=[dict size $saved]} {return 0}
            dict for {key value} $saved {
                if {![info exists datasetRegistry($key)] || $datasetRegistry($key) ne $value} {return 0}
            }
        } finally {
            if {[info exists projectedKeys]} {
                foreach key $projectedKeys {unset datasetRegistry($key)}
            } else {
                array unset datasetRegistry "$id,*"
            }
            array set datasetRegistry $saved
        }
    }
    return 1
}
proc ::GX::_datasetAuthorityInvalidateAcquisitionProjection {args} {
    variable datasetAuthorityWatchedProjection
    if {![info exists datasetAuthorityWatchedProjection]} return
    unset datasetAuthorityWatchedProjection
    trace remove variable ::GX::datasetRegistry {write unset} ::GX::_datasetAuthorityInvalidateAcquisitionProjection
    trace remove variable ::GX::datasetAuthorityBaseline {write unset} ::GX::_datasetAuthorityInvalidateAcquisitionProjection
}
proc ::GX::_datasetAuthorityWatchAcquisitionProjection {session} {
    variable datasetAuthorityWatchedProjection
    _datasetAuthorityInvalidateAcquisitionProjection
    set datasetAuthorityWatchedProjection $session
    # Observe only the gap between batch items. The first possible mutation
    # retires this proof, so publication never pays a trace per Registry field.
    trace add variable ::GX::datasetRegistry {write unset} ::GX::_datasetAuthorityInvalidateAcquisitionProjection
    trace add variable ::GX::datasetAuthorityBaseline {write unset} ::GX::_datasetAuthorityInvalidateAcquisitionProjection
}
proc ::GX::_datasetAuthorityAcquireAcquisitionLease {session python} {
    variable ::GX::AcquisitionManaged::authoritySeries
    if {![info exists authoritySeries] || [lindex $authoritySeries 0] ne $session} {return {}}
    set channel [lindex $authoritySeries 1]
    if {[catch {
        if {$channel eq {}} {
            set channel [open [list | $python -u [file join $::GX::scriptDir core python dataset_authority.py] $session --series] r+]
            fconfigure $channel -encoding utf-8 -translation lf -buffering line
            if {[gets $channel ready]<0 || $ready ne {OK}} {error {Cannot start the Dataset authority series}}
        }
        _datasetAuthorityChannelRequest $channel BEGIN_LEASE {}
    }]} {
        if {$channel ne {}} {catch {close $channel}}
        unset authoritySeries
        return {}
    }
    set authoritySeries [list $session $channel]
    return $channel
}
proc ::GX::datasetAuthorityTransaction {session command args} {
    variable datasetAuthorityChannel;variable datasetAuthoritySession
    variable datasetAuthorityBaseline;variable datasetAuthorityLoadedSession
    variable datasetRegistry;variable scriptDir;variable datasetAuthorityNotification;variable datasetAuthorityFailure
    set session [file normalize $session]
    if {[datasetAuthorityActive $session]} {return [uplevel 1 [list $command {*}$args]]}
    if {[datasetAuthorityActive]} {error {A Dataset transaction cannot switch Sessions}}
    if {[llength [info commands ::GX::ScientificRead::guardSynchronous]]} {::GX::ScientificRead::guardSynchronous $session}
    if {[llength [info commands ::GX::acquisitionHandlerAuthorityBusy]] && [acquisitionHandlerAuthorityBusy $session]} {
        return -code error -errorcode {GXTXT ACQUISITION BUSY} {Acquisition is preparing or committing this Session; wait or cancel before accessing mutable Dataset state}
    }
    variable datasetAuthorityRegistryReadProof
    variable datasetAuthorityAcquisitionSections
    set priorSections $datasetAuthorityAcquisitionSections
    set datasetAuthorityAcquisitionSections {}
    lassign $datasetAuthorityRegistryReadProof proofSession witness semanticContext
    set hasBaseline [expr {$datasetAuthorityLoadedSession eq $session}]
    set registryRead [expr {$command eq {::GX::loadDatasetRegistry} && [llength $args] == 1 &&
        [file normalize [lindex $args 0]] eq $session}]
    set revisionRead [expr {[llength $args] == 2 &&
        (($command eq {::GX::datasetRevisionToken} && [file normalize [lindex $args 1]] eq $session) ||
         ($command in {::GX::_datasetRevisionPairOwned ::GX::_datasetRevisionBatchOwned} && [file normalize [lindex $args 0]] eq $session))}]
    # All Group reads retain their original descriptor and membership checks.
    # Full inspection also reads each member's current metadata under this lease.
    set groupRead [expr {(($command eq {::GX::datasetGroupList} && [llength $args]==1) ||
        ($command eq {::GX::_datasetGroupGetSelected} && [llength $args]==3) ||
        ($command in {::GX::datasetGroupForDataset ::GX::datasetGroupGet} && [llength $args]==2)) &&
        [file normalize [lindex $args 0]] eq $session}]
    # A reusable managed importer has no pending user edits. Under a new
    # writer lease its last validated projection can be qualified against
    # the exact Registry witness, just as a read can.
    set acquisitionWrite [expr {$command eq {::GX::_acquisitionManagedExecute} &&
        [info exists ::GX::AcquisitionManaged::worker] &&
        $::GX::AcquisitionManaged::worker ne {}}]
    set legacy {}
    if {$acquisitionWrite && $witness eq {}} {
        lassign [lrange $datasetAuthorityRegistryReadProof 3 4] witness legacy
    }
    set qualifyRead [expr {$hasBaseline && $proofSession eq $session &&
        ($registryRead || $revisionRead || $groupRead || $acquisitionWrite) && [info commands ::GX::_datasetAuthorityScientificReadHandoff] eq {} &&
        [_sessionInspectionRegistryWitnessAvailable $witness]}]
    # An explicit reload discards pending edits. Build the sorted live record
    # only if it can be reused or compared with a mutation's original view.
    variable datasetAuthorityWatchedProjection
    set useWatched [expr {$acquisitionWrite && $hasBaseline &&
        [info exists datasetAuthorityWatchedProjection] && $datasetAuthorityWatchedProjection eq $session}]
    _datasetAuthorityInvalidateAcquisitionProjection
    set baseline $datasetAuthorityBaseline
    if {$useWatched} {
        set pending $baseline
    } else {
        set pending [expr {$hasBaseline && !$registryRead ? [datasetAuthorityRecord] : {}}]
    }
    set python [runtimeToolRequired python]
    set worker [list | $python -u [file join $scriptDir core python dataset_authority.py] $session]
    # Namespace import holds its profile's original Project journal before
    # entering this Dataset owner. Refuse contention rather than invert locks.
    if {$command eq {::GX::PortableNamespace::adopt}} {lappend worker --try-write}
    if {$qualifyRead || $revisionRead} {lappend worker --qualify-read}
    set seriesChannel {}
    if {$acquisitionWrite} {
        set seriesChannel [_datasetAuthorityAcquireAcquisitionLease $session $python]
    }
    if {$seriesChannel ne {}} {
        set channel $seriesChannel
    } elseif {$registryRead && [info exists ::GX::datasetAuthorityReadyRegistry] &&
        [lindex $::GX::datasetAuthorityReadyRegistry 0] eq $session} {
        # The GUI awaited this exact original Authority's READY outside Tk's
        # synchronous stack. From this point the usual read lease owns it.
        set channel [lindex $::GX::datasetAuthorityReadyRegistry 1]
        unset ::GX::datasetAuthorityReadyRegistry
        fconfigure $channel -blocking 1
    } else {
        set channel [open $worker r+]
        fconfigure $channel -encoding utf-8 -translation lf -buffering line
        if {[gets $channel ready]<0 || $ready ne "OK"} {
            catch {close $channel}
            error {Cannot acquire/recover the Dataset authority}
        }
    }
    set datasetAuthorityChannel $channel;set datasetAuthoritySession $session
    set ::GX::datasetAuthorityEnlisted {}
    _datasetAuthorityObserveResource $session
    set datasetAuthorityNotification {};set datasetAuthorityFailure {};set committed 0
    set refreshHint {}
    try {
        set reuse [expr {$qualifyRead && ($registryRead || $pending eq $baseline) &&
            [_datasetAuthorityRegistryReuse $session $witness $semanticContext] &&
            (!$acquisitionWrite || [_datasetAuthorityRevalidateLegacyProjection $session $witness $legacy]) &&
            (!$registryRead || [datasetAuthorityRecord] eq $baseline)}]
        if {$reuse && $seriesChannel ne {} && [lindex $priorSections 0] eq $session} {
            set snapshot [lindex $priorSections 1]
            set cached [dict get $::GX::sessionInspectionRegistryCache [lindex $witness 0] bytes]
            if {[dict get $snapshot bytes] eq $cached} {
                set ::GX::datasetAuthorityRegistrySections [dict replace $snapshot channel $channel]
                set refreshHint [list $session $baseline [dict get $snapshot raw_records] $semanticContext $legacy]
            }
        }
        if {!$reuse} {
            if {$revisionRead} {
                loadDatasetRegistry_before_catalog $session 1
            } else {
                loadDatasetRegistry_before_catalog $session
            }
            # Legacy callers intentionally edit the in-memory registry before Save.
            # Merge only their changed records, and CAS against their last disk read.
            if {$hasBaseline && !$registryRead && $pending ne $baseline} {
                set disk [datasetAuthorityRecord]
                foreach id [lsort -unique [concat [dict keys $baseline] [dict keys $pending]]] {
                    set before [expr {[dict exists $baseline $id] ? [dict get $baseline $id] : {}}]
                    set after [expr {[dict exists $pending $id] ? [dict get $pending $id] : {}}]
                    if {[_datasetAuthorityPendingRecordUnchanged $id $before $after]} continue
                    set current [expr {[dict exists $disk $id] ? [dict get $disk $id] : {}}]
                    if {$current ne $before} {error "Dataset '$id' changed concurrently; reload before saving"}
                    foreach key [array names datasetRegistry "$id,*"] {unset datasetRegistry($key)}
                    array set datasetRegistry $after
                }
            }
        }
        if {[llength [info commands ::GX::datasetCatalogAuthorityBegin]] &&
            [catch {datasetCatalogAuthorityBegin $session} catalogError]} {
            set ::GX::datasetCatalogAuthorityHookError [dict create phase begin message [string range $catalogError 0 2047]]
        }
        # Optional advisory attribution has no command data or scientific grant.
        # Existing Catalog hooks remain compatible with historical owners.
        if {[llength [info commands ::GX::datasetCatalogAuthorityOwner]] &&
            [catch {datasetCatalogAuthorityOwner $session [expr {[llength $command]==1?[namespace which -command $command]:{}}]} catalogError]} {
            set ::GX::datasetCatalogAuthorityHookError [dict create phase owner message [string range $catalogError 0 2047]]
        }
        # Metadata owners may reuse this SAME freshly loaded/CAS-validated
        # Registry during the original command. Initial/final guard loads and
        # scientific Source admission remain outside this narrow context.
        set ::GX::datasetAuthorityCommandChannel $channel
        try {
            if {$registryRead} {
                # The initial load already installed the disk projection, or
                # an owned witness authenticated the existing one. An explicit
                # reload discards pending edits and performs no mutations.
                datasetCatalogObserve [lindex $args 0]
                set result [datasetRegistryIds]
            } else {
                set result [uplevel 1 [list $command {*}$args]]
            }
        } finally {set ::GX::datasetAuthorityCommandChannel {}}
        if {$datasetAuthorityFailure ne {}} {error "Dataset transaction aborted after a nested failure: $datasetAuthorityFailure"}
        # Lazy read adapters may add projection-only fields to memory. The CAS
        # baseline must describe the actual registry as the acquisition loader
        # sees it, not those unsaved fields. Preserve the caller's pending view
        # while refreshing the baseline under the same lock. Do this before the
        # durable marker so a loader failure can still abort the transaction.
        set refresh [expr {$acquisitionWrite || (!$reuse && !$registryRead && !$groupRead)}]
        if {$refresh && $revisionRead} {
            # A fixed read did not write the Registry. A fresh authenticated
            # projection from this SAME still-held lease can be requalified
            # instead of importing it again for the baseline/handoff.
            lassign $datasetAuthorityRegistryReadProof proofSession witness semanticContext
            if {$proofSession eq $session &&
                [_datasetAuthorityRegistryReuse $session $witness $semanticContext]} {set refresh 0}
        }
        if {$acquisitionWrite} {
            # Retain this fresh projection in the worker for the next source.
            # The normal loader still validates and installs the current rows.
            if {$refreshHint ne {}} {set ::GX::datasetAuthorityAcquisitionRefreshHint $refreshHint}
            try {
                loadDatasetRegistry_before_catalog $session
            } finally {unset -nocomplain ::GX::datasetAuthorityAcquisitionRefreshHint}
            if {[info exists ::GX::AcquisitionManaged::authoritySeries]} {
                _datasetAuthorityWatchAcquisitionProjection $session
            }
        } elseif {$refresh} {
            set pendingAfter [array get datasetRegistry]
            try {
                loadDatasetRegistry_before_catalog $session
            } finally {
                array unset datasetRegistry *
                array set datasetRegistry $pendingAfter
            }
        }
        datasetAuthorityRequest COMMIT [_datasetAuthorityCommitWorkers]
        set committed 1
        return $result
    } on error {message options} {
        _datasetAuthorityInvalidateAcquisitionProjection
        if {[catch {datasetAuthorityRequest ABORT} rollback]} {
            return -options $options "$message; Dataset recovery remains pending: $rollback"
        }
        catch {loadDatasetRegistry_before_catalog $session}
        return -options $options $message
    } finally {
        set ::GX::datasetAuthorityCommandChannel {}
        if {$committed && $seriesChannel ne {} && [dict exists $::GX::datasetAuthorityRegistrySections raw_records]} {
            # Retain exactly one published projection in the batch worker.
            # The next lease must qualify its complete bytes before reuse.
            set datasetAuthorityAcquisitionSections [list $session $::GX::datasetAuthorityRegistrySections]
        }
        set ::GX::datasetAuthorityRegistrySections {}
        set ::GX::datasetAuthorityEnlisted {}
        # Only the fixed scientific read worker installs this private hook.
        # Final original guards/COMMIT (or ABORT) have already completed. A
        # failed transport is advisory and must never manufacture a rollback.
        if {[llength [info commands ::GX::_datasetAuthorityScientificReadHandoff]] &&
            [catch {::GX::_datasetAuthorityScientificReadHandoff $session $committed} readError]} {
            set ::GX::datasetAuthorityScientificReadError [string range $readError 0 2047]
        }
        if {$seriesChannel ne {}} {
            set readQuitCode [catch {datasetAuthorityRequest END_LEASE}]
            set readCloseCode 0
            if {$readQuitCode} {
                unset -nocomplain ::GX::AcquisitionManaged::authoritySeries
                set readCloseCode [catch {close $channel}]
            }
        } else {
            set readQuitCode [catch {datasetAuthorityRequest QUIT}]
            set readCloseCode [catch {close $channel}]
        }
        if {[llength [info commands ::GX::_datasetAuthorityScientificReadReleased]]} {
            catch {::GX::_datasetAuthorityScientificReadReleased $session $readQuitCode $readCloseCode}
        }
        set notification $datasetAuthorityNotification;set datasetAuthorityNotification {}
        set datasetAuthorityChannel {};set datasetAuthoritySession {}
        if {[llength [info commands ::GX::datasetCatalogAuthorityFinished]]} {
            # Presentation failure cannot turn an already durable scientific
            # commit into a reported rollback. Abort also clears queued hints.
            if {[catch {datasetCatalogAuthorityFinished $session $committed $notification} catalogError]} {
                set ::GX::datasetCatalogAuthorityHookError [dict create phase finish message [string range $catalogError 0 2047]]
            }
        } elseif {$committed && $notification ne {}} {datasetCatalogObserve {*}$notification}
    }
}
# Selected persisted rows use the original parser and the original literal
# record ordering. Legacy array-key ambiguities retain the original raw path.
proc ::GX::_datasetRevisionLookupRecord {session datasetId {all 0}} {
    if {[info commands ::GX::_sessionInspectionRegistryRawRecords] eq {}} {return {}}
    set records [_sessionInspectionRegistryRawRecords $session]
    dict for {id fields} $records {
        if {![dict exists $fields id]} continue
        if {[string first , $id] >= 0 || [dict get $fields id] ne $id} {return {}}
    }
    if {$all} {return $records}
    if {![dict exists $records $datasetId id]} {return {}}
    return [dict get $records $datasetId]
}
proc ::GX::_datasetRevisionSelectedToken {session datasetId raw} {
    set record {}
    foreach key [lsort [dict keys $raw]] {
        dict set record $datasetId,$key [dict get $raw $key]
    }
    lassign [_datasetMetadataPath $session $datasetId $raw] relative path
    set hash [expr {[file isfile $path] ? [sha256File $path] : {}}]
    return [list dataset-revision-v1 [file normalize $session] $datasetId $record $hash]
}
proc ::GX::datasetRevisionToken {datasetId {session {}}} {
    variable currentSession
    if {$session eq {}} {set session $currentSession}
    if {[set lock [_datasetLockRead $session $datasetId]] ne {}} {
        return [list dataset-revision-v1 $session $datasetId [dict get $lock revision_record] [dict get $lock metadata_sha256]]
    }
    if {[llength [info commands ::GX::ScientificRead::canAwait]] && [::GX::ScientificRead::canAwait revision $session]} {
        return [::GX::ScientificRead::await revision $session [list $datasetId]]
    }
    if {![datasetAuthorityActive $session]} {return [datasetAuthorityTransaction $session ::GX::datasetRevisionToken $datasetId $session]}
    set raw [_datasetRevisionLookupRecord $session $datasetId]
    if {$raw ne {}} {return [_datasetRevisionSelectedToken $session $datasetId $raw]}
    variable datasetRegistry
    # Read the persisted canonical descriptor, not its mutable lazy projection.
    # The v2/v3 access adapters can enrich in-memory schema during a read; those
    # derived defaults are not a new scientific Dataset revision. Reuse CORE's
    # raw registry loader and restore the caller's pending state unconditionally.
    set pending [array get datasetRegistry]
    try {
        loadDatasetRegistry_v1_before_schema $session
        if {[datasetField $datasetId id {}] eq {}} {error "Unknown Dataset '$datasetId'"}
        set record [dict get [datasetAuthorityRecord] $datasetId]
        lassign [_datasetMetadataPath $session $datasetId] rel path
        set hash [expr {[file isfile $path] ? [sha256File $path] : {}}]
    } finally {
        array unset datasetRegistry *
        array set datasetRegistry $pending
    }
    # Persisted namespace/schema-only changes still invalidate a binding even
    # when payload SHA-256 stays unchanged.
    return [list dataset-revision-v1 [file normalize $session] $datasetId $record $hash]
}
proc ::GX::_datasetRevisionPairOwned {session ids} {
    if {![datasetAuthorityActive $session]} {error {Paired Dataset Revision requires the original held Authority}}
    set revisions {}
    foreach id $ids {lappend revisions [datasetRevisionToken $id $session]}
    return $revisions
}
proc ::GX::datasetRevisionTokens {ids {session {}}} {
    if {![llength $ids]} {return {}}
    if {$session eq {}} {set session $::GX::currentSession}
    set revisions {}
    foreach id $ids {
        if {[_datasetLockRead $session $id] eq {}} {
            # One original read lease captures all mutable revisions together.
            return [datasetAuthorityTransaction $session ::GX::_datasetRevisionBatchOwned $session $ids]
        }
        dict set revisions $id [datasetRevisionToken $id $session]
    }
    return $revisions
}
proc ::GX::_datasetRevisionBatchOwned {session ids} {
    if {![datasetAuthorityActive $session]} {error {Batch Dataset Revision requires the original held Authority}}
    set records [_datasetRevisionLookupRecord $session {} 1]
    set revisions {}
    foreach id $ids {
        if {[dict exists $revisions $id]} continue
        if {[_datasetLockRead $session $id] ne {} || ![dict exists $records $id id]} {
            dict set revisions $id [datasetRevisionToken $id $session]
        } else {
            dict set revisions $id [_datasetRevisionSelectedToken $session $id [dict get $records $id]]
        }
    }
    return $revisions
}
# Bridge admissions need persisted revisions only. One confirmed read fence
# suffices for the selected Registry rows and their current metadata.
proc ::GX::_datasetBridgeRevisionTokens {session ids} {
    variable scriptDir
    if {[llength [info commands ::GX::ScientificRead::guardSynchronous]]} {
        ::GX::ScientificRead::guardSynchronous $session
    }
    set locked {}
    set mutable {}
    foreach id [lsort -unique $ids] {
        if {[set lock [_datasetLockRead $session $id]] eq {}} {
            lappend mutable $id
        } else {
            dict set locked $id [list dataset-revision-v1 $session $id [dict get $lock revision_record] [dict get $lock metadata_sha256]]
        }
    }
    if {$mutable eq {}} {return $locked}
    if {[datasetAuthorityActive] ||
        ([llength [info commands ::GX::acquisitionHandlerAuthorityBusy]] && [acquisitionHandlerAuthorityBusy $session])} {
        return [datasetRevisionTokens $ids $session]
    }
    set channel {}
    try {
        set worker [list | [runtimeToolRequired python] -u \
            [file join $scriptDir core python dataset_authority.py] $session --shared-read]
        set channel [open $worker r+]
        fconfigure $channel -encoding utf-8 -translation lf -buffering line
        if {[gets $channel ready]>=0 && $ready eq {OK}} {
            set records [_datasetRevisionLookupRecord $session {} 1]
            set checked {}
            foreach id $mutable {
                if {![dict exists $records $id id]} break
                dict set checked $id [_datasetRevisionSelectedToken $session $id [dict get $records $id]]
            }
            if {[dict size $checked]==[llength $mutable]} {
                _datasetAuthorityChannelRequest $channel CONFIRM_READ {}
                return [dict merge $locked $checked]
            }
        }
    } on error {message options} {
        # An unavailable or uncertain read fence keeps the original path,
        # including its transaction recovery and legacy Registry behavior.
    } finally {
        if {$channel ne {}} {
            catch {puts $channel QUIT;flush $channel}
            catch {close $channel}
        }
    }
    return [datasetRevisionTokens $ids $session]
}
proc ::GX::datasetRevisionPortableToken {datasetId {session {}}} {
    # The authority alone interprets its opaque token. A persistent read pin
    # excludes the carrier path while retaining the complete canonical record.
    return [_datasetRevisionPortableFromToken [datasetRevisionToken $datasetId $session]]
}
proc ::GX::_datasetRevisionPortableFromToken {token} {
    if {[llength $token]!=5 || [lindex $token 0] ne {dataset-revision-v1}} {
        error {Invalid canonical Dataset revision}
    }
    return [list dataset-portable-revision-v1 {*}[lrange $token 2 end]]
}
proc ::GX::_datasetRevisionPortableIdentifies {token dataset {contentSha {}}} {
    # Read the same portable shape produced above, including historical records
    # without a companion metadata digest.
    if {[llength $token] != 4} {return 0}
    lassign $token schema id record metadataHash
    if {$contentSha ne {}} {
        if {![regexp {^[a-f0-9]{64}$} $contentSha] ||
            ![dict exists $record ${id},sha256] || [dict get $record ${id},sha256] ne $contentSha} {return 0}
        if {[dict exists $record ${id},canonical_sha256] &&
            [dict get $record ${id},canonical_sha256] ni [list {} $contentSha]} {return 0}
    }
    expr {$schema eq {dataset-portable-revision-v1} && $id eq $dataset &&
        [dict exists $record ${id},id] && [dict get $record ${id},id] eq $id &&
        ($metadataHash eq {} || [regexp {^[a-f0-9]{64}$} $metadataHash])}
}
proc ::GX::_datasetRevisionPortableEqual {current saved} {
    # Persistent results travel with their canonical Dataset and Document. The
    # carrier directory is not a scientific revision. Interpret the opaque token
    # only here, in its owner; retain every identity/schema/metadata field.
    # This comparison is for revalidating saved results, never live CAS guards.
    foreach token [list $current $saved] {
        if {[catch {llength $token} size] || $size!=5 ||
            [lindex $token 0] ne {dataset-revision-v1} ||
            [lindex $token 1] eq {} || [lindex $token 2] eq {}} {return 0}
    }
    expr {[lindex $current 2] eq [lindex $saved 2] &&
        [lindex $current 3] eq [lindex $saved 3] &&
        [lindex $current 4] eq [lindex $saved 4]}
}
proc ::GX::datasetAuthorityFault {point} {
    # Fault injection is an explicit process-local validation hook, never set
    # by runtime/script requests or persisted configuration.
    if {[info exists ::GX::datasetAuthorityTestFault] && $::GX::datasetAuthorityTestFault eq $point} {
        # Kill the lock/journal helper too, proving restart recovery rather than
        # relying on its graceful parent-EOF rollback.
        catch {exec kill -KILL {*}[pid $::GX::datasetAuthorityChannel]}
        exec kill -KILL [pid]
    }
}

# Explicit idempotent recovery for supervisor cancellation/restart reconciliation.
# The same lock excludes live commits; no filename-age or arbitrary cleanup.
proc ::GX::datasetPublicationRecover {session} {
    return [datasetAuthorityTransaction $session ::GX::_datasetPublicationRecovered $session]
}
proc ::GX::_datasetPublicationRecovered {session} {
    datasetAuthorityRequest RECOVER
    loadDatasetRegistry $session
    return [dict create session [file normalize $session] recovered 1 dataset_ids [datasetRegistryIds]]
}

proc ::GX::datasetPublicationStageTrack {session path {worker {}} {remove 0}} {
    if {![datasetAuthorityActive $session]} {return [datasetAuthorityTransaction $session ::GX::datasetPublicationStageTrack $session $path $worker $remove]}
    datasetAuthorityRequest [expr {$remove ? "UNSTAGE" : "STAGE"}] "$path\t$worker"
}
source [file join [file dirname [info script]] dataset_lock_v1.tcl]
