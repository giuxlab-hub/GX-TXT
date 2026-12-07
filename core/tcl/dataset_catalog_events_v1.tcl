# SPDX-License-Identifier: GPL-3.0-or-later
# Ephemeral presentation only. Original Registry, Metadata and Authority owners
# remain the sole admission and persistence authorities.
namespace eval ::GX::CatalogEvents {
    variable session {}; variable epoch 0; variable request {}; variable demanded 0
    variable status dormant; variable snapshot {}; variable items {}; variable ids {}
    variable groups {}; variable created {}; variable current base; variable batch {}
    variable buffers; array set buffers {}
    variable mutation {}; variable delivery {}; variable delivering 0; variable startAfter {}
    variable metadataQualifier {}; variable skipPreparation {}; variable placementOwner 0
    variable generation 0; variable lastError {}; variable uncertainCount 0; variable incarnation 0
}
proc ::GX::CatalogEvents::workerContext {} {
    expr {[info exists ::GX::catalogProjectionWorker] && $::GX::catalogProjectionWorker}
}
proc ::GX::CatalogEvents::publishSnapshot {} {
    variable snapshot; variable items; variable ids; variable groups; variable created
    variable current; variable status
    set rows {};foreach id $ids {if {[dict exists $items $id]} {lappend rows [dict get $items $id]}}
    set snapshot [dict create session_token [dict get $::GX::datasetCatalogState session_token] \
        revision $::GX::datasetCatalogCounter current_namespace $current dataset_ids $ids \
        datasets $rows dataset_groups $groups created_namespaces $created \
        projection_status $status projection_ready [expr {$status eq {ready}}]]
}
proc ::GX::CatalogEvents::setProjectionStatus {next} {
    variable status;variable delivery
    if {$status eq $next} return
    set status $next
    publishSnapshot
    # Status qualifies the already-published rows; it is not another scientific
    # content revision and must not invalidate a capture's host revision.
    receipt status {} {} {} {} 0
}
proc ::GX::CatalogEvents::ensure {{directory {}}} {
    variable session;variable epoch;variable request;variable demanded;variable status
    variable items;variable ids;variable groups;variable created;variable current
    variable batch;variable buffers;variable startAfter;variable generation;variable skipPreparation
    if {[workerContext]} {error {Read-only projection workers cannot start catalog consumers}}
    if {$directory eq {}} {set directory $::GX::currentSession}
    set demanded 1
    # The unchanged fast path does not stat, normalize, read or schedule work.
    if {$directory eq $session && [dict size $::GX::datasetCatalogState]} {return}
    sourceWatchRetire
    if {$request ne {}} {catch {::GX::scriptJobRequestCancel $request cancelled};set request {}}
    if {$startAfter ne {}} {after cancel $startAfter;set startAfter {}}
    set skipPreparation {}
    incr epoch;set session $directory;set items {};set ids {};set groups {};set created {}
    set current base;set batch {};array unset buffers *;set generation 0
    set status [expr {$session eq {}?{empty}:{loading}}]
    set ::GX::datasetCatalogState [dict create session_path $session \
        session_token "catalog-session#[pid]-$epoch-[clock clicks]" history {}]
    receipt session {} {} {} {}
    publishSnapshot
    if {$session ne {}} {set startAfter [after 0 [list ::GX::CatalogEvents::start $epoch]]}
}
proc ::GX::CatalogEvents::start {expected} {
    variable epoch;variable session;variable request;variable status;variable startAfter
    variable incarnation;variable generation;variable batch;variable buffers
    if {$expected!=$epoch || $session eq {}} return
    # An explicit first Refresh may start before ensure's queued callback.
    # Retire that timer before creating its one original managed request.
    if {$startAfter ne {}} {after cancel $startAfter}
    set startAfter {}
    if {$request ne {}} return
    # Capture generations belong to ONE native process, not the Session. Retain
    # the last complete rows while the replacement performs its initial resync.
    set worker [incr incarnation];set generation 0;set batch {};array unset buffers *
    set ::GX::CatalogEvents::sourceNative {};set ::GX::CatalogEvents::sourceIdentity {}
    set ::GX::CatalogEvents::sourceCapability unknown
    set ::GX::CatalogEvents::uncertainCount 0
    setProjectionStatus loading
    set root $::GX::scriptDir
    set executable [file join $root core dataset_catalog bin gxtxt-catalog-worker]
    if {[catch {
        if {![file executable $executable]} {error {The installed Dataset catalog worker is unavailable}}
        set request [::GX::scriptJobAsync [list $executable $root $session] {} \
            [list ::GX::CatalogEvents::closed $expected $worker] \
            {duplex 1 timeout_ms 0 max_bytes 65536 send_pending_bytes 2097152 process_group 1 ui_lifetime 1 label {Dataset catalog projection}}]
        ::GX::_scriptJobRequestOnMessages $request [list ::GX::CatalogEvents::messagesFor $expected $worker]
        send refresh
    } message]} {fail $message}
}
proc ::GX::CatalogEvents::send {operation args} {
    variable request
    if {$request eq {}} return
    ::GX::scriptJobRequestSend $request [dict create operation $operation \
        host_revision $::GX::datasetCatalogCounter {*}$args]
}
proc ::GX::CatalogEvents::closed {expected worker response} {
    variable epoch;variable request;variable incarnation
    if {$expected!=$epoch || $worker!=$incarnation} return
    set request {}
    fail {Dataset catalog worker closed; use Refresh to retry}
}
proc ::GX::CatalogEvents::fail {message} {
    variable status;variable lastError;variable batch;variable buffers;variable request
    set lastError [string range $message 0 2047]
    sourceWatchFailed $lastError
    set batch {};array unset buffers *
    if {$request ne {}} {set old $request;set request {};catch {::GX::scriptJobRequestCancel $old cancelled}}
    setProjectionStatus unavailable
}
proc ::GX::CatalogEvents::decode {value maximum} {
    if {[string length $value]>4*(($maximum+2)/3)} {error {Catalog frame exceeds its budget}}
    set bytes [binary decode base64 -strict $value]
    if {[string length $bytes]>$maximum || [binary encode base64 -maxlen 0 $bytes] ne $value} {error {Invalid catalog base64 frame}}
    return $bytes
}
proc ::GX::CatalogEvents::utf8 {bytes} {
    set text [encoding convertfrom utf-8 $bytes]
    if {[encoding convertto utf-8 $text] ne $bytes} {error {Invalid catalog UTF-8}}
    return $text
}
proc ::GX::CatalogEvents::messagesFor {expected worker id} {messages $expected $id $worker}
proc ::GX::CatalogEvents::messages {expected id {worker {}}} {
    variable epoch;variable request;variable incarnation
    # Always drain the original bounded FIFO, including retired consumers.
    set frames [dict get [::GX::scriptJobRequestDrain $id 4] messages]
    if {$expected!=$epoch || $id ne $request || ($worker ne {} && $worker!=$incarnation)} return
    foreach wire $frames {
        if {[catch {
            if {![dict get $wire ok] && (![dict exists $wire event] || [dict get $wire event] ni {busy uncertain needs_recovery})} {
                error "Catalog worker refused its projection: [::GX::datasetPublicationV2DictDefault $wire message {}]"
            }
            if {[dict exists $wire payload]} {set frame [utf8 [decode [dict get $wire payload] 32768]]
            } else {set frame $wire}
            accept $frame
        } message]} {fail $message;return}
    }
}
proc ::GX::CatalogEvents::entry {item} {
    foreach key {dataset_id kind display_name storage_provider storage_kind canonical_sha256 row_count namespace} {
        if {![dict exists $item $key]} {error {Incomplete catalog row}}
    }
    if {[dict get $item dataset_id] eq {}} {error {Empty catalog Dataset identity}}
    return $item
}
proc ::GX::CatalogEvents::accept {frame} {
    variable batch;variable buffers;variable status;variable generation;variable uncertainCount
    set event [dict get $frame event]
    if {[string match source_watch_* $event]} {sourceWatchAccept $frame;return}
    switch -- $event {
        ready {sourceWatchReady $frame;return}
        acknowledged {return}
        busy {setProjectionStatus busy;return}
        uncertain {
            set batch {};array unset buffers *;setProjectionStatus refreshing
            if {[incr uncertainCount]>3} {error {Catalog capture remained uncertain; use Refresh to retry}}
            send refresh;publishSnapshot;return
        }
        needs_recovery {set batch {};array unset buffers *;setProjectionStatus needs_recovery;return}
        begin {
            if {$batch ne {}} {error {Overlapping catalog capture}}
            foreach key {generation host_revision initial membership_changed groups_changed current_namespace field_sizes field_kinds} {
                if {![dict exists $frame $key]} {error {Incomplete catalog capture}}
            }
            if {[dict get $frame schema] ne {gxtxt.dataset_catalog_projection.v1}} {error {Unknown catalog schema}}
            foreach key {generation host_revision} {
                if {![string is entier -strict [dict get $frame $key]] || [dict get $frame $key]<0} {error {Invalid catalog generation}}
            }
            foreach key {initial membership_changed groups_changed providers_changed} {
                if {[dict exists $frame $key] && ![string is boolean -strict [dict get $frame $key]]} {error {Invalid catalog flag}}
            }
            set total 0;array unset buffers *
            dict for {key size} [dict get $frame field_sizes] {
                if {![string is entier -strict $size] || $size<0 || $size>33554432} {error {Invalid catalog collection size}}
                set kind [dict get $frame field_kinds $key]
                if {!(($key in {deleted invalidated dataset_ids groups created_namespaces} && $kind eq {list}) || ([regexp {^entry[1-9][0-9]*$} $key] && $kind eq {entry}))} {error {Unknown catalog collection}}
                incr total $size;if {$total>134217728} {error {Catalog capture exceeds128MiB}}
                set buffers($key) {}
            }
            set batch [dict create header $frame entries {} bytes $total]
            setProjectionStatus refreshing
        }
        batch {
            if {$batch eq {}} {error {Catalog rows outside a capture}}
            set entries [dict get $frame entries]
            if {[llength $entries]>32 || [string bytelength $entries]>32768} {error {Catalog row batch exceeds its budget}}
            foreach item $entries {
                entry $item;set id [dict get $item dataset_id]
                if {[dict exists $batch entries $id]} {error {Duplicate catalog row}}
                dict set batch entries $id $item
                dict incr batch bytes [string bytelength $item]
            }
            if {[dict get $batch bytes]>134217728} {error {Catalog capture exceeds128MiB}}
        }
        field_chunk {
            if {$batch eq {}} {error {Catalog collection outside a capture}}
            set key [dict get $frame field];set offset [dict get $frame offset]
            if {![info exists buffers($key)] || ![string is entier -strict $offset] || $offset!=[string length $buffers($key)]} {error {Invalid catalog fragment offset}}
            set bytes [decode [dict get $frame data] 16384]
            if {$bytes eq {} || $offset+[string length $bytes]>[dict get $batch header field_sizes $key]} {error {Invalid catalog fragment size}}
            append buffers($key) $bytes
        }
        end {
            if {$batch eq {}} {error {Catalog end outside a capture}}
            foreach key {generation host_revision} {if {[dict get $frame $key] ne [dict get $batch header $key]} {error {Catalog capture context changed}}}
            set complete $batch;set batch {}
            dict for {key size} [dict get $complete header field_sizes] {
                if {[string length $buffers($key)]!=$size} {error {Incomplete catalog collection}}
                set text [utf8 $buffers($key)];unset buffers($key)
                if {[dict get $complete header field_kinds $key] eq {entry}} {
                    entry $text;set id [dict get $text dataset_id]
                    if {[dict exists $complete entries $id]} {error {Duplicate catalog row}}
                    dict set complete entries $id $text
                } else {llength $text;dict set complete fields $key $text}
            }
            if {[dict get $complete header host_revision]!=$::GX::datasetCatalogCounter} {send refresh;return}
            if {[dict get $complete header generation]<$generation} {error {Catalog generation moved backwards}}
            adopt $complete
        }
        default {error {Unknown catalog event}}
    }
}
proc ::GX::CatalogEvents::adopt {capture} {
    variable items;variable ids;variable groups;variable created;variable current
    variable status;variable generation
    set header [dict get $capture header]
    set next $items
    if {[dict get $header initial]} {set next {}}
    set deleted [dict get $capture fields deleted]
    foreach id $deleted {dict unset next $id}
    set added {};set changed {}
    set invalidated [::GX::datasetPublicationV2DictDefault [dict get $capture fields] invalidated [dict keys [dict get $capture entries]]]
    set seenInvalidated {}
    foreach id $invalidated {
        if {![dict exists $capture entries $id] || [dict exists $seenInvalidated $id]} {error {Invalid catalog affected identity}}
        dict set seenInvalidated $id 1
    }
    dict for {id item} [dict get $capture entries] {
        if {![dict exists $items $id]} {lappend added $id
        } elseif {$id in $invalidated || $item ne [dict get $items $id]} {lappend changed $id}
        # Equal display fields still invalidate sources/metadata-derived views.
        dict set next $id $item
    }
    set nextIds $ids
    if {[dict get $header membership_changed]} {set nextIds [dict get $capture fields dataset_ids]}
    if {[llength $nextIds]!=[dict size $next]} {error {Catalog membership is incomplete}}
    set seen {};foreach id $nextIds {if {![dict exists $next $id] || [dict exists $seen $id]} {error {Invalid catalog membership}};dict set seen $id 1}
    set nextGroups $groups
    if {[dict get $header groups_changed]} {set nextGroups [dict get $capture fields groups]}
    set nextCreated $created
    if {[dict exists $capture fields created_namespaces]} {set nextCreated [dict get $capture fields created_namespaces]}
    set providersChanged [::GX::datasetPublicationV2DictDefault $header providers_changed 0]
    set previousStatus $status
    set modified [expr {$items ne $next || $ids ne $nextIds || $groups ne $nextGroups || $created ne $nextCreated || $current ne [dict get $header current_namespace] || [llength $changed]}]
    # Everything above validates private staging. Publish one complete value.
    set items $next;set ids $nextIds;set groups $nextGroups;set created $nextCreated
    set current [dict get $header current_namespace];set status ready
    set generation [dict get $header generation]
    set ::GX::CatalogEvents::uncertainCount 0
    if {$modified} {receipt [expr {[dict get $header initial]?{resync}:{external}}] $added $deleted $changed {}
    } elseif {[dict get $header initial]} {
        # Lost filesystem events can hide a payload-only change while every
        # Registry/metadata row remains equal. Revalidate retained Sources on
        # a full capture without inventing a scientific content revision.
        receipt resync {} {} {} {} 0
    } elseif {$previousStatus ne {ready}} {receipt status {} {} {} {} 0}
    if {$providersChanged} {receipt providers {} {} {} {} 0}
    publishSnapshot
    send ack generation $generation
}
proc ::GX::CatalogEvents::receipt {kind added deleted changed renames {advance 1} {prepare 1}} {
    variable delivery;variable skipPreparation
    set before $::GX::datasetCatalogCounter
    set receipt [dict create session_token [dict get $::GX::datasetCatalogState session_token] \
        revision_before $before revision_after [expr {$advance?[incr ::GX::datasetCatalogCounter]:$before}] change_kind $kind \
        added $added deleted $deleted changed $changed renames $renames dataset_ids [lsort -unique [concat $added $deleted $changed]]]
    if {$advance} {
        set history [dict get $::GX::datasetCatalogState history];lappend history $receipt
        dict set ::GX::datasetCatalogState history [lrange $history end-127 end]
    }
    # The public notification and revision remain identical. This private hint
    # controls only publication-triggered speculative work, never admission.
    if {!$prepare && $advance} {dict set skipPreparation [list [dict get $receipt session_token] [dict get $receipt revision_after]] 1}
    lappend delivery $receipt
    if {!$::GX::CatalogEvents::delivering && [llength $delivery]==1} {after 0 ::GX::CatalogEvents::deliver}
}
proc ::GX::CatalogEvents::deliver {} {
    variable delivery;variable delivering;variable skipPreparation
    if {$delivering} return
    set delivering 1
    try {
        set receipts $delivery;set delivery {}
        foreach receipt $receipts {
            set prepare 1
            set preparationKey [list [dict get $receipt session_token] [dict get $receipt revision_after]]
            if {[dict get $receipt change_kind] in {committed rename} && [dict exists $skipPreparation $preparationKey]} {
                dict unset skipPreparation $preparationKey
                set prepare 0
            }
            if {[dict get $receipt session_token] ne [dict get $::GX::datasetCatalogState session_token]} continue
            dict for {token spec} $::GX::datasetCatalogSubscribers {
                if {[dict get $receipt session_token] ne [dict get $::GX::datasetCatalogState session_token]} break
                if {[dict get $spec session_token] ne [dict get $receipt session_token] && [dict get $receipt change_kind] ne {session}} continue
                catch {uplevel #0 [list {*}[dict get $spec callback] $receipt]}
            }
            # Preserve original post-COMMIT advisory preparation for affected
            # local rows. Initial/external projections never prewarm a Session.
            if {$prepare && [dict get $receipt session_token] eq [dict get $::GX::datasetCatalogState session_token] && [dict get $receipt change_kind] in {committed rename} && [llength [info commands ::GX::datasetPreviewCachePublished]]} {
                catch {::GX::datasetPreviewCachePublished $::GX::CatalogEvents::session $receipt}
            }
        }
    } finally {
        set delivering 0
        # A subscriber can run a nested Tk event loop. Deliver receipts queued
        # by that loop after the current subscriber batch has finished.
        if {[llength $delivery]} {after 0 ::GX::CatalogEvents::deliver}
    }
}
# The original private metadata owner supplies its already-normalized keys.
# No second read, cache identity or public authorization is introduced here.
proc ::GX::CatalogEvents::privateMetadataWrite {directory id metadata updated removed} {
    variable metadataQualifier
    set prior $metadataQualifier
    set metadataQualifier {}
    set keys [concat $updated $removed]
    if {[llength $keys] && [::GX::datasetAuthorityActive $directory]} {
        set placement 1
        foreach key $keys {if {$key ne {_gxtxt.framework.dataset_namespace}} {set placement 0;break}}
        if {$placement} {
            set metadataQualifier [list $directory $id $metadata $::GX::datasetAuthorityChannel]
        }
    }
    try {
        return [::GX::_datasetMetadataWriteAll $directory $id $metadata]
    } finally {set metadataQualifier $prior}
}
# Extend the existing transaction hint with actual rewritten dependency IDs.
# Delivery still belongs to the original durable commit and worker ACK.
proc ::GX::CatalogEvents::touchRecords {ids} {
    variable mutation
    if {[workerContext] || ![::GX::datasetAuthorityActive]} return
    foreach id $ids {dict set mutation ids $id 1}
}
proc ::GX::CatalogEvents::touch {command arguments} {
    variable mutation;variable metadataQualifier
    if {[workerContext] || ![::GX::datasetAuthorityActive]} return
    dict set mutation touched 1
    switch -glob -- $command {
        *_datasetMetadataWriteAll_before_catalog {
            dict set mutation ids [lindex $arguments 1] 1
            if {$metadataQualifier ne {} &&
                [lrange $metadataQualifier 0 2] eq $arguments &&
                [lindex $metadataQualifier 3] eq $::GX::datasetAuthorityChannel} {
                dict set mutation placement 1
            } else {dict set mutation scientific 1}
        }
        *datasetDelete_before_catalog {
            dict set mutation ids [lindex $arguments 1] 1
            dict set mutation scientific 1
        }
        *datasetVariableSchemaUpdate_before_catalog {
            dict set mutation ids [lindex $arguments 0] 1
            dict set mutation scientific 1
        }
        *datasetRename_before_catalog {
            dict set mutation scientific 1
            lassign $arguments directory before after
            dict set mutation ids $before 1;dict set mutation ids $after 1
            if {$before ne $after} {dict lappend mutation renames [list $before $after]}
        }
        *saveDatasetRegistry_before_catalog {
            dict set mutation registry 1
            # A full public save can contain additional legacy mutations even
            # when another owner reported a specific ID in this transaction.
            if {$::GX::datasetRegistryWriteScope eq {}} {dict set mutation unknown 1} else {
                lassign $::GX::datasetRegistryWriteScope channel ids fields
                if {$channel ne $::GX::datasetAuthorityChannel || ![llength $fields]} {dict set mutation scientific 1}
                foreach field $fields {
                    if {$field ni {structured_metadata_file structured_metadata_api_version structured_metadata_updated_at structured_metadata_revision metadata_display_name}} {dict set mutation scientific 1}
                }
            }
        }
        *datasetPublication* - *datasetFilePublication* - *acquisitionHandlerImport* -
        *genericCsvBatchImport* {dict set mutation scientific 1}
        *_datasetNamespaceMigrateApply - *_datasetGroup* {dict set mutation container 1}
        default {dict set mutation unknown 1}
    }
}
proc ::GX::datasetCatalogAuthorityBegin {session} {
    set ::GX::CatalogEvents::mutation {}
    set ::GX::CatalogEvents::placementOwner 0
}
# The original transaction supplies only its resolved command name, never data.
# Historical Authorities without this hook retain speculative preparation.
proc ::GX::datasetCatalogAuthorityOwner {session owner} {
    if {[datasetAuthorityActive $session]} {
        set ::GX::CatalogEvents::placementOwner [expr {$owner in {::GX::datasetGroupMove ::GX::datasetNamespaceSet}}]
    }
}
proc ::GX::datasetCatalogAuthorityFinished {session committed notification} {
    set changes $::GX::CatalogEvents::mutation;set ::GX::CatalogEvents::mutation {}
    set placementOwner $::GX::CatalogEvents::placementOwner;set ::GX::CatalogEvents::placementOwner 0
    if {[::GX::CatalogEvents::workerContext] || !$committed} return
    if {$changes eq {} && ($notification eq {} || [lindex $notification 1] ni {namespace groups})} return
    if {!$::GX::CatalogEvents::demanded || $session ne $::GX::CatalogEvents::session} return
    set ids [expr {[dict exists $changes ids]?[dict keys [dict get $changes ids]]:{}}]
    set renames [expr {[dict exists $changes renames]?[dict get $changes renames]:{}}]
    if {$notification ne {}} {foreach pair [lindex $notification 2] {if {$pair ni $renames} {lappend renames $pair}}}
    set ::GX::CatalogEvents::status refreshing
    # Every mixed or unqualified writer retains the original preparation path.
    # Namespace-only writes still publish their complete committed invalidation.
    set prepare [expr {!$placementOwner || ![dict exists $changes placement] || [dict exists $changes scientific] || [dict exists $changes unknown] || [llength $renames]}]
    ::GX::CatalogEvents::receipt [expr {[llength $renames]?{rename}:{committed}}] {} {} $ids $renames 1 $prepare
    ::GX::CatalogEvents::publishSnapshot
    # The original worker's armed inotify set sees the committed resources.
    # Unknown/global owners conservatively request a complete managed capture.
    ::GX::CatalogEvents::send [expr {[dict exists $changes unknown] || ([dict exists $changes touched] && ![llength $ids])?{resync}:{refresh}}]
}
proc ::GX::datasetCatalogObserve {session {kind changed} {renames {}}} {
    if {[::GX::CatalogEvents::workerContext]} return
    if {[datasetAuthorityActive]} {
        # Nested read observations must not erase a mutation notification.
        if {$kind in {namespace groups rename committed} || $::GX::datasetAuthorityNotification eq {}} {set ::GX::datasetAuthorityNotification [list $session $kind $renames]}
    } elseif {$kind in {namespace groups} && $::GX::CatalogEvents::demanded && $session eq $::GX::CatalogEvents::session} {
        # Namespace Manifest commits use their own original persistence owner.
        set ::GX::CatalogEvents::status refreshing
        ::GX::CatalogEvents::receipt $kind {} {} {} $renames
        ::GX::CatalogEvents::publishSnapshot
        ::GX::CatalogEvents::send refresh
    }
    # Ordinary reads never create demand or restart a presentation worker.
}
proc ::GX::datasetCatalogRevision {{session {}}} {
    ::GX::CatalogEvents::ensure $session
    if {![llength [info commands winfo]] && ![datasetAuthorityActive]} {::GX::CatalogEvents::requireHeadlessProjection}
    return $::GX::datasetCatalogCounter
}
proc ::GX::datasetCatalogSnapshot {{session {}}} {
    ::GX::CatalogEvents::ensure $session
    if {[datasetAuthorityActive]} {return [::GX::CatalogEvents::lockedSnapshot]}
    if {![llength [info commands winfo]]} {::GX::CatalogEvents::requireHeadlessProjection}
    return $::GX::CatalogEvents::snapshot
}
proc ::GX::CatalogEvents::requireHeadlessProjection {} {
    variable session;variable request;variable epoch;variable startAfter;variable status;variable batch
    if {$session eq {}} return
    if {[::GX::datasetAuthorityActive]} {error {A managed catalog projection cannot wait on its caller's Dataset lease}}
    if {$startAfter ne {}} {after cancel $startAfter;set startAfter {};start $epoch}
    set deadline [expr {[clock milliseconds]+120000}]
    while {1} {
        if {$request ne {}} {messages $epoch $request}
        if {$status eq {ready} && $batch eq {}} return
        if {$status in {unavailable needs_recovery} || $request eq {}} {error "Dataset catalog projection is $status; resynchronize or recover the original Session"}
        if {[clock milliseconds]>=$deadline} {fail {Dataset catalog initial projection timed out};error {Dataset catalog initial projection timed out}}
        # This compatibility wait is outside Tk, uses the original bounded
        # request owner, and never dispatches unrelated callbacks or user code.
        after 1
    }
}
proc ::GX::CatalogEvents::lockedSnapshot {} {
    variable session
    if {![::GX::datasetAuthorityActive $session]} {error {Locked catalog inspection requires its original Dataset Authority}}
    set rows {};set ids [::GX::datasetRegistryIds]
    foreach id $ids {
        set item [dict create dataset_id $id]
        foreach key {kind display_name storage_provider storage_kind canonical_sha256 row_count} {dict set item $key [::GX::datasetField $id $key {}]}
        set lockFields {}
        foreach key {path storage_provider immutable dataset_user_lock} {dict set lockFields $key [::GX::datasetField $id $key {}]}
        dict set item lock_state [::GX::_datasetLockMode $lockFields]
        set label [::GX::datasetField $id metadata_display_name {}]
        if {$label ne {}} {dict set item display_name $label}
        dict set item namespace [::GX::_datasetNamespaceFromMetadata $session [::GX::_datasetMetadataReadRegistered $session $id]]
        lappend rows $item
    }
    # An explicit query inside an uncommitted original transaction is an
    # uncertain state, not cached committed presentation. Preserve its original
    # locked read semantics without starting a worker that waits on this lease.
    return [dict create session_token [dict get $::GX::datasetCatalogState session_token] \
        revision $::GX::datasetCatalogCounter dataset_ids $ids datasets $rows \
        current_namespace [::GX::datasetNamespaceCurrentGet $session] \
        dataset_groups [dict values [dict get [::GX::_datasetGroupStoreRead $session] groups]] \
        created_namespaces {} projection_status locked_transaction projection_ready 1]
}
proc ::GX::datasetCatalogResync {} {
    ::GX::CatalogEvents::ensure
    if {$::GX::CatalogEvents::request eq {}} {::GX::CatalogEvents::start $::GX::CatalogEvents::epoch
    } else {::GX::CatalogEvents::setProjectionStatus refreshing;::GX::CatalogEvents::send resync}
}
proc ::GX::datasetCatalogPresentationNamespaces {{snapshot {}}} {
    if {$snapshot eq {}} {set snapshot [datasetCatalogSnapshot]}
    set names [dict create base 1 pending 1 [dict get $snapshot current_namespace] 1]
    foreach namespace [dict get $snapshot created_namespaces] {dict set names $namespace 1}
    foreach item [dict get $snapshot datasets] {dict set names [dict get $item namespace] 1}
    foreach item [dict get $snapshot dataset_groups] {dict set names [dict get $item namespace] 1}
    foreach namespace [dict keys $names] {
        set parts {};foreach part [split $namespace /] {lappend parts $part;dict set names [join $parts /] 1}
    }
    return [lsort -dictionary [dict keys $names]]
}
# This helper is presentation-only. Keep imported historical selections visible
# while an asynchronous projection is loading or a source has disappeared.
rename ::GX::datasetInspectionChoices ::GX::datasetInspectionChoices_before_events
proc ::GX::datasetInspectionChoices {} {
    if {[::GX::CatalogEvents::workerContext] || ![llength [info commands winfo]]} {tailcall datasetInspectionChoices_before_events}
    set imported [dict get [datasetCatalogSnapshot] dataset_ids]
    set out [list [datasetInspectionSingleChoice]]
    for {set i 1} {$i<=$::GX::genericCsvBatchCount} {incr i} {
        if {![info exists ::GX::genericCsvBatch($i,path)]} continue
        set id [expr {[info exists ::GX::genericCsvBatch($i,dataset_id)]?$::GX::genericCsvBatch($i,dataset_id):{}}]
        if {$id ne {} && $id in $imported} continue
        lappend out [datasetInspectionPendingChoice $i]
    }
    foreach id $imported {lappend out [datasetInspectionImportedChoice $id]}
    foreach name {variableDatasetChoice csvPreviewDatasetChoice} {
        if {[info exists ::GX::$name]} {set choice [set ::GX::$name];if {[string match {Imported: *} $choice] && $choice ni $out} {lappend out $choice}}
    }
    return $out
}
proc ::GX::CatalogEvents::sessionWritten {args} {
    variable demanded;variable session
    if {![workerContext] && $demanded && $::GX::currentSession ne $session} {ensure $::GX::currentSession}
}
trace add variable ::GX::currentSession write ::GX::CatalogEvents::sessionWritten

# Private, one-shot requested watch snapshots. Callback prefixes live only in
# this trusted host map; no worker-provided text can select executable code.
namespace eval ::GX::CatalogEvents {
    variable sourceRequests {};variable sourceSerial 0;variable sourceNative {}
    variable sourceIdentity {};variable sourceLastGeneration 0;variable sourceCapability unknown
}
proc ::GX::CatalogEvents::sourceWatchError {token status message} {
    return [dict create ok 0 schema gxtxt.dataset_source_watch.v1 request_id $token status $status error [string range $message 0 2047]]
}
proc ::GX::CatalogEvents::sourceWatchBusy {} {
    variable session
    if {[::GX::datasetAuthorityActive]} {return 1}
    expr {[llength [info commands ::GX::acquisitionHandlerAuthorityBusy]] && [::GX::acquisitionHandlerAuthorityBusy $session]}
}
proc ::GX::CatalogEvents::sourceWatch {datasetIds callback} {
    variable sourceRequests;variable sourceSerial;variable session;variable epoch
    variable incarnation;variable request;variable sourceNative;variable status
    variable sourceCapability
    if {[workerContext]} {error {Read-only projection workers cannot request SourceWatch consumers}}
    if {![llength $callback]} {error {SourceWatch requires a trusted callback prefix}}
    ensure
    set token sw_[pid]_[incr sourceSerial]_[clock clicks]
    set nonce nonce_[pid]_${sourceSerial}_[clock clicks]
    if {[dict size $sourceRequests]>=8} {error {SourceWatch pending request budget exceeded}}
    dict set sourceRequests $token [dict create callback $callback ids $datasetIds epoch $epoch session $session worker $incarnation nonce $nonce native {} state queued timer {} delivery {}]
    if {[catch {
        set seen {}
        if {[llength $datasetIds]<1 || [llength $datasetIds]>64} {error {SourceWatch requires1..64 unique Dataset IDs}}
        foreach id $datasetIds {
            if {$id eq {} || [regexp {[\x00\r\n]} $id] || [string length [encoding convertto utf-8 $id]]>512 || [dict exists $seen $id]} {error {Invalid or duplicate SourceWatch Dataset identity}}
            dict set seen $id 1
        }
        if {$session eq {}} {error {SourceWatch requires an existing current Session}}
        if {[string length [encoding convertto utf-8 $datasetIds]]>131072} {error {SourceWatch identity list exceeds its transport budget}}
    } message]} {
        sourceWatchComplete $token [sourceWatchError $token unsupported $message]
        return $token
    }
    if {[sourceWatchBusy]} {
        sourceWatchComplete $token [sourceWatchError $token busy {Original Dataset Authority or acquisition preparation is active}]
        return $token
    }
    if {$request ne {} && $sourceCapability eq {unsupported}} {
        sourceWatchComplete $token [sourceWatchError $token unsupported {Installed Dataset worker does not support SourceWatch}]
        return $token
    }
    dict set sourceRequests $token timer [after 120000 [list ::GX::CatalogEvents::sourceWatchTimeout $token]]
    if {$request eq {}} {start $epoch}
    if {[dict exists $sourceRequests $token]} {
        dict set sourceRequests $token worker $incarnation
        if {$sourceNative ne {}} {sourceWatchDispatch $token}
    }
    return $token
}
proc ::GX::CatalogEvents::sourceWatchReady {frame} {
    variable sourceNative;variable sourceIdentity;variable sourceRequests;variable session
    variable incarnation;variable sourceLastGeneration
    variable sourceCapability
    if {![dict exists $frame source_watch_schema] || [dict get $frame source_watch_schema] ne {gxtxt.dataset_source_watch.v1}} {
        set sourceCapability unsupported
        sourceWatchFailed {Installed Dataset worker does not support SourceWatch} unsupported
        return
    }
    set native [dict get $frame native_instance]
    if {![regexp {^[a-zA-Z0-9_-]{1,128}$} $native] || [dict get $frame session] ne [file normalize $session]} {error {SourceWatch ready context differs}}
    set identity [dict get $frame session_identity]
    foreach key {dev ino} {
        if {![string is entier -strict [dict get $identity $key]] || [dict get $identity $key]<0} {error {Invalid SourceWatch Session identity}}
    }
    file stat $session actual
    if {$actual(dev) ne [dict get $identity dev] || $actual(ino) ne [dict get $identity ino]} {error {SourceWatch Session incarnation differs}}
    set sourceNative $native;set sourceIdentity $identity;set sourceLastGeneration 0
    set sourceCapability supported
    foreach token [dict keys $sourceRequests] {
        if {[dict get $sourceRequests $token state] eq {queued}} {
            dict set sourceRequests $token worker $incarnation
            sourceWatchDispatch $token
        }
    }
}
proc ::GX::CatalogEvents::sourceWatchDispatch {token} {
    variable sourceRequests;variable sourceNative;variable sourceIdentity
    variable session;variable epoch;variable incarnation
    if {![dict exists $sourceRequests $token] || [dict get $sourceRequests $token state] ne {queued}} return
    set item [dict get $sourceRequests $token]
    if {[dict get $item epoch]!=$epoch || [dict get $item session] ne $session || [dict get $item worker]!=$incarnation} {sourceWatchCancel $token;return}
    if {[sourceWatchBusy]} {sourceWatchComplete $token [sourceWatchError $token busy {Original Dataset Authority or acquisition preparation is active}];return}
    dict set sourceRequests $token native $sourceNative
    dict set sourceRequests $token identity $sourceIdentity
    dict set sourceRequests $token state sent
    set context [list request_id $token nonce [dict get $item nonce] native_instance $sourceNative]
    set bytes [encoding convertto utf-8 [dict get $item ids]]
    if {[catch {
        send source_watch_begin {*}$context byte_count [string length $bytes]
        for {set offset 0} {$offset<[string length $bytes]} {incr offset 16384} {
            send source_watch_chunk {*}$context offset $offset data [binary encode base64 -maxlen 0 [string range $bytes $offset [expr {$offset+16383}]]]
        }
        send source_watch_end {*}$context
    } message]} {sourceWatchComplete $token [sourceWatchError $token unavailable $message]}
}
proc ::GX::CatalogEvents::sourceWatchCancel {token} {
    variable sourceRequests;variable sourceNative;variable request
    if {![dict exists $sourceRequests $token]} {return 0}
    set item [dict get $sourceRequests $token]
    foreach key {timer delivery} {if {[dict get $item $key] ne {}} {after cancel [dict get $item $key]}}
    dict unset sourceRequests $token
    if {$request ne {} && [dict get $item native] ne {} && [dict get $item native] eq $sourceNative} {
        catch {send source_watch_cancel request_id $token nonce [dict get $item nonce] native_instance $sourceNative}
    }
    return 1
}
proc ::GX::CatalogEvents::sourceWatchRetire {} {
    variable sourceRequests;variable sourceNative;variable sourceIdentity
    foreach token [dict keys $sourceRequests] {sourceWatchCancel $token}
    set sourceNative {};set sourceIdentity {}
}
proc ::GX::CatalogEvents::sourceWatchFailed {message {status unavailable}} {
    variable sourceRequests;variable sourceNative;variable sourceIdentity
    set sourceNative {};set sourceIdentity {}
    foreach token [dict keys $sourceRequests] {sourceWatchComplete $token [sourceWatchError $token $status $message]}
}
proc ::GX::CatalogEvents::sourceWatchTimeout {token} {
    sourceWatchComplete $token [sourceWatchError $token unavailable {SourceWatch request timed out}]
}
proc ::GX::CatalogEvents::sourceWatchComplete {token response} {
    variable sourceRequests
    if {![dict exists $sourceRequests $token] || [dict get $sourceRequests $token state] eq {complete}} return
    set item [dict get $sourceRequests $token]
    if {[dict get $item timer] ne {}} {after cancel [dict get $item timer]}
    dict set sourceRequests $token timer {}
    dict set sourceRequests $token state complete
    dict set sourceRequests $token response $response
    dict unset sourceRequests $token capture
    dict set sourceRequests $token delivery [after 0 [list ::GX::CatalogEvents::sourceWatchDeliver $token]]
}
proc ::GX::CatalogEvents::sourceWatchDeliver {token} {
    variable sourceRequests;variable session;variable epoch;variable incarnation;variable sourceNative
    if {![dict exists $sourceRequests $token]} return
    set item [dict get $sourceRequests $token];dict unset sourceRequests $token
    # Session retirement ends callback ownership. A completed failure remains
    # deliverable when only its native worker was replaced in the same Session.
    if {[dict get $item session] ne $session || [dict get $item epoch]!=$epoch} return
    set response [dict get $item response]
    if {[dict get $response ok]} {
        if {[dict get $item worker]!=$incarnation || [dict get $item native] ne $sourceNative || [dict get $item native] eq {} ||
            [catch {file stat $session observed}] || $observed(dev) ne [dict get $item identity dev] || $observed(ino) ne [dict get $item identity ino]} {
            set response [sourceWatchError $token uncertain {SourceWatch Session or native incarnation changed before delivery}]
        } elseif {[sourceWatchBusy]} {set response [sourceWatchError $token busy {Original Dataset Authority or acquisition preparation became active}]}
    }
    catch {uplevel #0 [list {*}[dict get $item callback] $response]}
}
proc ::GX::CatalogEvents::sourceWatchAccept {frame} {
    variable sourceRequests;variable sourceNative;variable sourceIdentity;variable session
    variable sourceLastGeneration
    set token [dict get $frame request_id]
    if {![dict exists $sourceRequests $token] || [dict get $sourceRequests $token state] eq {complete}} return
    set item [dict get $sourceRequests $token]
    foreach key {nonce native_instance} {
        set expected [expr {$key eq {nonce}?[dict get $item nonce]:[dict get $item native]}]
        if {[dict get $frame $key] ne $expected} {error {SourceWatch response context changed}}
    }
    if {[dict get $item native] ne $sourceNative} {error {SourceWatch response belongs to a retired native instance}}
    set event [dict get $frame event]
    if {$event eq {source_watch_error}} {
        if {[dict get $frame schema] ne {gxtxt.dataset_source_watch.v1} || [dict get $frame status] ni {busy needs_recovery uncertain unsupported unavailable}} {error {Invalid SourceWatch refusal}}
        sourceWatchComplete $token [sourceWatchError $token [dict get $frame status] [dict get $frame error]]
        return
    }
    if {$event eq {source_watch_begin}} {
        if {[dict exists $item capture] || [dict get $frame schema] ne {gxtxt.dataset_source_watch.v1} ||
            [dict get $frame session] ne [file normalize $session] || [dict get $frame session_identity] ne $sourceIdentity} {error {Invalid SourceWatch capture context}}
        set generation [dict get $frame watch_generation]
        if {![string is entier -strict $generation] || $generation<1 || $generation<=$sourceLastGeneration} {error {Invalid SourceWatch generation}}
        set fields [dict get $frame field_sizes]
        if {[dict size $fields]!=[llength [dict get $item ids]]} {error {Incomplete SourceWatch field declaration}}
        set buffers {};set total 0;set index 0
        dict for {field size} $fields {
            if {$field ne "entry[incr index]" || ![string is entier -strict $size] || $size<1 || $size>33554432} {error {Invalid SourceWatch collection}}
            incr total $size;if {$total>134217728} {error {SourceWatch capture exceeds128MiB}}
            dict set buffers $field {}
        }
        dict set sourceRequests $token capture [dict create header $frame buffers $buffers]
        return
    }
    if {![dict exists $item capture]} {error {SourceWatch fragment outside a capture}}
    set capture [dict get $item capture];set header [dict get $capture header]
    if {[dict get $frame watch_generation] ne [dict get $header watch_generation]} {error {SourceWatch generation changed}}
    if {$event eq {source_watch_chunk}} {
        set field [dict get $frame field];set offset [dict get $frame offset]
        if {![dict exists $capture buffers $field] || ![string is entier -strict $offset] || $offset!=[string length [dict get $capture buffers $field]]} {error {Invalid SourceWatch fragment offset}}
        set bytes [decode [dict get $frame data] 16384]
        if {$bytes eq {} || $offset+[string length $bytes]>[dict get $header field_sizes $field]} {error {Invalid SourceWatch fragment size}}
        set buffer [dict get $capture buffers $field];append buffer $bytes
        dict set sourceRequests $token capture buffers $field $buffer
        return
    }
    if {$event ne {source_watch_end}} {error {Unknown SourceWatch event}}
    set records {}
    dict for {field size} [dict get $header field_sizes] {
        set bytes [dict get $capture buffers $field]
        if {[string length $bytes]!=$size} {error {Incomplete SourceWatch collection}}
        set row [utf8 $bytes];set id [dict get $row dataset_id]
        if {$id ni [dict get $item ids] || [dict exists $records $id] || [dict get $row record id] ne $id} {error {SourceWatch Dataset identity changed}}
        set status [dict get $row metadata_status];set hash [dict get $row metadata_sha256]
        if {!(($status eq {present} && [regexp {^[0-9a-f]{64}$} $hash]) || ($status eq {absent} && $hash eq {}))} {error {Invalid SourceWatch metadata identity}}
        dict set records $id $row
    }
    if {[dict size $records]!=[llength [dict get $item ids]]} {error {Incomplete SourceWatch requested identities}}
    set sourceLastGeneration [dict get $header watch_generation]
    set response [dict create ok 1 schema gxtxt.dataset_source_watch.v1 request_id $token session [dict get $header session] \
        session_identity [dict get $header session_identity] watch_generation $sourceLastGeneration records $records native_instance $sourceNative]
    if {[dict exists $header registry_indexed]} {
        set indexed [dict get $header registry_indexed]
        if {![string is boolean -strict $indexed]} {error {Invalid native Registry observation}}
        set admission [dict get $header registry_admission]
        if {![string is entier -strict $admission] || ($indexed && $admission<1) || (!$indexed && $admission!=0)} {
            error {Invalid native Registry admission}
        }
        dict set response registry_indexed $indexed
        dict set response registry_admission $admission
        foreach field {registry_work registry_admission_work} {
            if {![dict exists $header $field]} continue
            set observed [dict get $header $field]
            foreach key [dict keys $observed] {
                if {$key ni {bytes_read records_validated requested} ||
                    ![string is entier -strict [dict get $observed $key]] || [dict get $observed $key]<0} {
                    error {Invalid native Registry work observation}
                }
            }
            dict set response $field $observed
        }
    }
    sourceWatchComplete $token $response
}
