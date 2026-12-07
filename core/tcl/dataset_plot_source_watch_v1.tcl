# SPDX-License-Identifier: GPL-3.0-or-later
# Fresh fenced watch captures for the existing Preview renderer. These values
# are not public Dataset revision tokens, dispatch references or scientific data.
namespace eval ::GX::PlotSourceWatch {
    variable serial 0
    variable awaiting {}
    variable refreshing {}
    variable destroyOwners {}
    variable previewFences {}
    variable previewFenceSession {}
}
proc ::GX::PlotSourceWatch::pending {} {
    return -code error -errorcode {GXTXT SOURCE WATCH PENDING} {Verifying Preview source. The previous frame is retained.}
}
proc ::GX::PlotSourceWatch::isPending {options} {
    expr {[dict exists $options -errorcode] && [dict get $options -errorcode] eq {GXTXT SOURCE WATCH PENDING}}
}
proc ::GX::PlotSourceWatch::status {path state} {
    if {[llength [info commands ::GX::datasetPreviewLiveSourceWatchStatus]]} {::GX::datasetPreviewLiveSourceWatchStatus $path $state}
}
proc ::GX::PlotSourceWatch::canonical {value} {
    set result {}
    foreach key [lsort [dict keys $value]] {dict set result $key [dict get $value $key]}
    return $result
}
proc ::GX::PlotSourceWatch::identities {descriptor} {
    set ids {}
    foreach identity [dict get $descriptor source_identities] {
        set id [::GX::datasetPublicationV2ValidateId dataset [dict get $identity dataset_id]]
        if {$id ni $ids} {lappend ids $id}
    }
    return $ids
}
proc ::GX::PlotSourceWatch::local {ids} {
    if {![llength [info commands ::GX::CatalogEvents::sourceWatch]] || [::GX::datasetAuthorityActive]} {return 0}
    foreach id $ids {if {[::GX::datasetField $id storage_provider {}] eq {remote}} {return 0}}
    return 1
}
proc ::GX::PlotSourceWatch::taskCurrent {task} {
    expr {[llength [info commands ::GX::_datasetPreviewLiveRenderCurrent]] &&
        [info exists ::GX::PreviewLive::renderTasks] && [dict exists $::GX::PreviewLive::renderTasks $task] &&
        [::GX::_datasetPreviewLiveRenderCurrent $task]}
}
proc ::GX::PlotSourceWatch::guard {descriptor} {
    set validation [::GX::curveSourceValidateSnapshot $::GX::currentSession $descriptor]
    if {![dict get $validation valid]} {error "Prepared native Plot source is [dict get $validation status]; rebuild from its canonical source explicitly"}
}
proc ::GX::PlotSourceWatch::stamps {packet ids} {
    if {![dict get $packet ok]} {error [dict get $packet error]}
    if {[dict get $packet schema] ne {gxtxt.dataset_source_watch.v1} ||
        [dict get $packet session] ne [file normalize $::GX::currentSession]} {error {Dataset watch belongs to a previous Session}}
    file lstat $::GX::currentSession directory
    set incarnation [dict get $packet session_identity]
    if {$directory(type) ne {directory} || $directory(dev)!=[dict get $incarnation dev] || $directory(ino)!=[dict get $incarnation ino]} {error {Dataset watch Session directory was replaced}}
    set result {}
    foreach id $ids {
        set item [dict get $packet records $id]
        if {[dict get $item dataset_id] ne $id} {error {Dataset watch identity mismatch}}
        set observed [dict get $item metadata_sha256]
        set status [dict get $item metadata_status]
        if {!(($status eq {absent} && $observed eq {}) || ($status eq {present} && [regexp {^[a-f0-9]{64}$} $observed]))} {error {Invalid fenced metadata watch digest}}
        # The worker's original read lease supplied the fence. These fresh
        # original reads detect changes AFTER that capture, not a replacement
        # for the lease or an authority derived from a cached catalog row.
        set record [::GX::sessionInspectionDataset $id]
        if {[canonical $record] ne [canonical [dict get $item record]]} {return -code error -errorcode {GXTXT SOURCE WATCH CHANGED} {Dataset changed after its fenced watch capture}}
        ::GX::_datasetMetadataReadRecord $::GX::currentSession $id $record
        lassign [::GX::_datasetMetadataPath $::GX::currentSession $id $record] relative path
        set hash [expr {[file isfile $path]?[::GX::sha256File $path]:{}}]
        if {$hash ne $observed} {return -code error -errorcode {GXTXT SOURCE WATCH CHANGED} {Dataset metadata changed after its fenced watch capture}}
        dict set result $id [list gxtxt.plot_source_watch.v1 [dict get $packet session] \
            [list $directory(dev) $directory(ino)] $id [canonical $record] $observed]
    }
    return $result
}
proc ::GX::PlotSourceWatch::requestAgain {nonce} {
    variable awaiting
    if {![dict exists $awaiting $nonce]} return
    set entry [dict get $awaiting $nonce]
    dict unset awaiting $nonce retry
    set round [expr {[::GX::datasetPublicationV2DictDefault $entry round 0]+1}]
    dict set awaiting $nonce round $round
    if {![taskCurrent [dict get $entry task]] || [clock milliseconds]>[dict get $entry deadline]} {
        received $nonce $round [dict create ok 0 status cancelled error {Preview source verification expired or was cancelled}]
        return
    }
    if {[catch {set token [::GX::CatalogEvents::sourceWatch [dict get $entry ids] [list ::GX::PlotSourceWatch::received $nonce $round]]} message]} {
        received $nonce $round [dict create ok 0 status unavailable error $message]
    } elseif {[dict exists $awaiting $nonce]} {dict set awaiting $nonce request $token}
}
proc ::GX::PlotSourceWatch::received {nonce round packet} {
    variable awaiting
    if {![dict exists $awaiting $nonce] || [dict get $awaiting $nonce round]!=$round} return
    if {[dict exists $awaiting $nonce result] || [dict exists $awaiting $nonce retry]} return
    dict set awaiting $nonce request {}
    if {![dict get $packet ok] && [::GX::datasetPublicationV2DictDefault $packet status {}] eq {busy} &&
        [taskCurrent [dict get $awaiting $nonce task]] && [clock milliseconds]<[dict get $awaiting $nonce deadline]} {
        dict set awaiting $nonce retry [after 100 [list ::GX::PlotSourceWatch::requestAgain $nonce]]
        return
    }
    dict set awaiting $nonce result $packet
    if {[dict get $awaiting $nonce waiting]} {after 0 [list ::GX::PlotSourceWatch::resume $nonce]}
}
proc ::GX::PlotSourceWatch::resume {nonce} {
    variable awaiting
    if {![dict exists $awaiting $nonce] || ![dict get $awaiting $nonce waiting] || ![dict exists $awaiting $nonce result]} return
    set task [dict get $awaiting $nonce task]
    dict set awaiting $nonce waiting 0
    if {[llength [info commands $task]]} {$task}
}
proc ::GX::PlotSourceWatch::cancelRender {task} {
    variable awaiting
    dict for {nonce entry} $awaiting {
        if {[dict get $entry task] ne $task} continue
        if {[dict exists $entry retry]} {after cancel [dict get $entry retry];dict unset awaiting $nonce retry}
        if {[dict get $entry request] ne {}} {::GX::CatalogEvents::sourceWatchCancel [dict get $entry request];dict set awaiting $nonce request {}}
        dict set awaiting $nonce result [dict create ok 0 status cancelled error {Preview source verification cancelled}]
        if {[dict get $entry waiting]} {after 0 [list ::GX::PlotSourceWatch::resume $nonce]}
    }
}
proc ::GX::PlotSourceWatch::expired {nonce} {
    variable awaiting
    # A terminal reply can be waiting for the render coroutine's next Tk turn.
    if {![dict exists $awaiting $nonce] || [dict exists $awaiting $nonce result]} return
    set entry [dict get $awaiting $nonce]
    if {[dict exists $entry retry]} {after cancel [dict get $entry retry];dict unset awaiting $nonce retry}
    if {[dict get $entry request] ne {}} {::GX::CatalogEvents::sourceWatchCancel [dict get $entry request];dict set awaiting $nonce request {}}
    dict set awaiting $nonce result [dict create ok 0 status unavailable error {Preview source verification timed out; the previous frame is retained}]
    if {[dict get $entry waiting]} {after 0 [list ::GX::PlotSourceWatch::resume $nonce]}
}
proc ::GX::PlotSourceWatch::previewWitness {ids} {
    set session $::GX::currentSession
    set root [file join $session metadata .dataset_transactions]
    if {![file isdirectory $root] ||
        [llength [glob -nocomplain -directory $root txn-* stage-* project-gate-*]]} {return {}}
    set paths [list [::GX::datasetRegistryPath $session] [file join $root authority.lock]]
    foreach id $ids {
        lappend paths [::GX::datasetResolvePath $session $id] [lindex [::GX::_datasetMetadataPath $session $id] 1]
    }
    if {[catch {::GX::_datasetPreviewFileWitness $paths 1} witness]} {return {}}
    return $witness
}
proc ::GX::PlotSourceWatch::currentProjection {packet ids} {
    # The worker just read these exact records under the original Authority.
    # A cached Preview needs the selected records, not another whole Registry
    # projection transfer. Fall back if lazy or concurrent state disagrees.
    foreach id $ids {
        set record [dict get $packet records $id record]
        set inferred {}
        dict for {field value} $record {
            if {![info exists ::GX::datasetRegistry($id,$field)]} {return 0}
            if {$::GX::datasetRegistry($id,$field) eq $value} continue
            # The Registry loader deterministically populates missing legacy
            # semantic roles. Use its same inference owner for those fields.
            if {![regexp {^var([0-9]+)_(semantic_role|semantic_source|semantic_reason)$} $field -> index name] ||
                [::GX::datasetPublicationV2DictDefault $record var${index}_semantic_source {}] ni {{} default inferred}} {return 0}
            if {![dict exists $inferred $index]} {dict set inferred $index [::GX::_datasetSchemaSemanticFields $id $index]}
            if {![dict exists $inferred $index $name] ||
                [dict get $inferred $index $name] ne $::GX::datasetRegistry($id,$field)} {return 0}
        }
    }
    return 1
}
proc ::GX::PlotSourceWatch::captureCached {session ids} {
    if {$session ne $::GX::currentSession} {error {Previous Dataset Preview Session}}
    file lstat $session directory
    set records {}
    foreach id $ids {
        set record [::GX::sessionInspectionDataset $id $session]
        ::GX::_datasetMetadataReadRecord $session $id $record
        lassign [::GX::_datasetMetadataPath $session $id $record] relative path
        set hash [expr {[file isfile $path] ? [::GX::sha256File $path] : {}}]
        dict set records $id [dict create record $record metadata_sha256 $hash]
    }
    if {![currentProjection [dict create records $records] $ids]} {error {Dataset projection requires a refresh}}
    set result {}
    foreach id $ids {
        set item [dict get $records $id]
        dict set result $id [list gxtxt.plot_source_watch.v1 $session [list $directory(dev) $directory(ino)] \
            $id [canonical [dict get $item record]] [dict get $item metadata_sha256]]
    }
    return $result
}
proc ::GX::PlotSourceWatch::admission {descriptor} {
    variable serial;variable awaiting;variable previewFences;variable previewFenceSession
    set task [info coroutine]
    set ids [lmap id [identities $descriptor] {
        if {[::GX::_datasetLockRead $::GX::currentSession $id] ne {}} continue
        set id
    }]
    if {![llength $ids]} {return {}}
    # Public/headless/non-Preview callers retain their original revision owner.
    # No callback or fast-path flag is admitted from model/context data.
    if {$task eq {} || ![taskCurrent $task] || ![local $ids]} {return {}}
    set entry [dict get $::GX::PreviewLive::renderTasks $task]
    if {$task ne $previewFenceSession} {set previewFences {};set previewFenceSession $task}
    set fast [expr {[dict get $entry cache_hit] && [::GX::datasetPublicationV2DictDefault [dict get $entry result] current 1]}]
    set result {}
    for {set offset 0} {$offset<[llength $ids]} {incr offset 64} {
        set batch [lrange $ids $offset [expr {$offset+63}]]
        set witness [previewWitness $batch]
        if {$witness ne {} && [dict exists $previewFences $batch] &&
            [dict get $previewFences $batch witness] eq $witness} {
            guard $descriptor
            if {[previewWitness $batch] eq $witness} {
                set result [dict merge $result [dict get $previewFences $batch stamps]]
                continue
            }
        }
        # A disk hit already owns a verified model. A short shared read of
        # the selected records avoids queuing the Catalog worker to copy
        # the Registry. Conflicting writes and old builds keep the old path.
        if {$fast && $witness ne {} && ![::GX::CatalogEvents::sourceWatchBusy] &&
            ![catch {::GX::NativeDocument::snapshotCache preview_read_fence $::GX::currentSession $batch} captured] &&
            [previewWitness $batch] eq $witness} {
            dict set previewFences $batch [dict create witness $witness stamps $captured]
            set result [dict merge $result $captured]
            continue
        }
        set nonce source-admission-[incr serial]
        dict set awaiting $nonce [dict create task $task ids $batch request {} waiting 0 deadline [expr {[clock milliseconds]+120000}]]
        dict set awaiting $nonce timeout [after 120000 [list ::GX::PlotSourceWatch::expired $nonce]]
        try {
            while {1} {
                requestAgain $nonce
                while {![dict exists $awaiting $nonce result]} {dict set awaiting $nonce waiting 1;yield;dict set awaiting $nonce waiting 0}
                if {![taskCurrent $task]} {error {Preview presentation cancelled}}
                set packet [dict get $awaiting $nonce result]
                if {![dict get $packet ok]} {error [dict get $packet error]}
                # Only the original shared Authority can qualify the GUI's
                # Registry after the worker captured its source watch.
                if {!($fast && [currentProjection $packet $batch]) &&
                    (![::GX::datasetPublicationV2DictDefault $packet registry_indexed 0] ||
                    ![::GX::_datasetAuthorityConfirmCurrentProjection [file normalize $::GX::currentSession]])} {
                    ::GX::loadDatasetRegistry $::GX::currentSession
                }
                set entry [dict get $::GX::PreviewLive::renderTasks $task];set prepared [dict get $entry result]
                if {[::GX::datasetPublicationV2DictDefault $prepared current 1] &&
                    ([dict get $prepared source] ne [::GX::datasetPreviewCacheSource [dict get $entry id]] ||
                     [dict get $prepared key] ne [::GX::datasetPreviewCacheKey [dict get $entry id] [::GX::datasetPreviewLiveOptions [dict get $entry id]]])} {
                    error {Preview source or settings changed during fenced source verification}
                }
                guard $descriptor
                set witness [previewWitness $batch]
                if {![catch {stamps $packet $batch} captured options]} {
                    if {$witness ne {} && [previewWitness $batch] eq $witness} {
                        dict set previewFences $batch [dict create witness $witness stamps $captured]
                    }
                    set result [dict merge $result $captured]
                    break
                }
                # A bookkeeping write can supersede an exact metadata watch
                # while the scientific source and cache key are still current.
                # Obtain a fresh fence within the original request deadline.
                if {[dict get $options -errorcode] ne {GXTXT SOURCE WATCH CHANGED}} {return -options $options $captured}
                dict unset awaiting $nonce result
            }
        } finally {
            if {[dict exists $awaiting $nonce]} {
                set entry [dict get $awaiting $nonce]
                if {[dict exists $entry retry]} {after cancel [dict get $entry retry]}
                if {[dict exists $entry timeout]} {after cancel [dict get $entry timeout]}
                if {[dict get $entry request] ne {}} {::GX::CatalogEvents::sourceWatchCancel [dict get $entry request]}
                dict unset awaiting $nonce
            }
        }
    }
    return $result
}

# A dirty retained widget requests a NEW fenced capture. It never treats the
# previous capture as perpetual currentness. Pending input keeps its old frame.
proc ::GX::PlotSourceWatch::fenced {checks} {
    foreach check $checks {
        if {[lindex [lindex [dict get $check stamp] 1] 0] eq {gxtxt.plot_source_watch.v1}} {return 1}
    }
    return 0
}
proc ::GX::PlotSourceWatch::cancelWidget {path token args} {
    variable refreshing
    if {![dict exists $refreshing $path] || [dict get $refreshing $path token] ne $token} return
    set entry [dict get $refreshing $path];dict unset refreshing $path
    if {[dict exists $entry retry]} {after cancel [dict get $entry retry]}
    if {[dict exists $entry timeout]} {after cancel [dict get $entry timeout]}
    if {[dict exists $entry registry_request]} {::GX::ScientificRead::cancel [dict get $entry registry_request]}
    foreach request [dict get $entry requests] {::GX::CatalogEvents::sourceWatchCancel $request}
}
proc ::GX::PlotSourceWatch::changed {path} {
    variable refreshing
    if {![dict exists $refreshing $path]} return
    cancelWidget $path [dict get $refreshing $path token]
}
proc ::GX::PlotSourceWatch::destroyed {path token actual} {
    variable destroyOwners
    if {$actual ne $path || ![dict exists $destroyOwners $path] || [dict get $destroyOwners $path] ne $token} return
    dict unset destroyOwners $path
    cancelWidget $path $token
}
proc ::GX::PlotSourceWatch::widgetCurrent {path entry} {
    if {[catch {expr {[dict exists $::GX::PlotDatasetAPIv4::widgets $path] && [winfo exists $path] &&
        [dict get $::GX::PlotDatasetAPIv4::widgets $path token] eq [dict get $entry token] &&
        [dict get $::GX::PlotDatasetAPIv4::widgets $path session_token] eq [dict get $entry session_token] &&
        [::GX::interactiveDocumentSessionToken] eq [dict get $entry session_token] &&
        [dict get $::GX::PlotDatasetAPIv4::widgets $path source_checks] eq [dict get $entry checks]}} current]} {return 0}
    return $current
}
proc ::GX::PlotSourceWatch::widgetRegistryCurrent {path serial round} {
    variable refreshing
    expr {[dict exists $refreshing $path] &&
        [dict get $refreshing $path serial] eq $serial &&
        [dict get $refreshing $path round] eq $round &&
        ![dict exists $refreshing $path error] && ![dict exists $refreshing $path retry] &&
        [widgetCurrent $path [dict get $refreshing $path]]}
}
proc ::GX::PlotSourceWatch::widgetRegistryReceived {path serial round token response} {
    variable refreshing
    if {![widgetRegistryCurrent $path $serial $round] ||
        ![dict exists $refreshing $path registry_request] ||
        [dict get $refreshing $path registry_request] ne $token} return
    dict unset refreshing $path registry_request
    if {![dict get $response ok] ||
        !([dict get $response state_adopted] || [::GX::datasetPublicationV2DictDefault $response state_revalidated 0])} {
        dict set refreshing $path error [dict get $response error]
        set state [dict get $response status]
        if {$state in {busy context_changed cancelled unavailable}} {
            dict set refreshing $path error_status unavailable
            status $path deferred
        } elseif {[dict exists $response options] && [dict get $response original_code]==1} {
            dict set refreshing $path error_options [dict get $response options]
            status $path failed
        } else {
            status $path failed
        }
        if {[dict exists $refreshing $path timeout]} {after cancel [dict get $refreshing $path timeout];dict unset refreshing $path timeout}
    } else {
        # This completion follows actual lease release and original Registry
        # adoption, or the original unchanged-read guard on unchanged host
        # state. That no-lease path is revalidation, not a transfer or COMMIT.
        # Neither outcome substitutes a presentation row/watch pin.
        # Qualify through the unchanged original owner in THIS GUI turn, before
        # another event could change its saved schema/source context. Only
        # painting is scheduled afterward; pending/error never consumes a pin.
        dict set refreshing $path ready 1
        if {[catch {::GX::PlotDatasetAPIv4::_widget $path} message options]} {
            if {[isPending $options]} {
                status $path pending
            } else {
                status $path failed
                if {[dict exists $::GX::PlotDatasetAPIv4::widgets $path]} {dict set ::GX::PlotDatasetAPIv4::widgets $path last_error $message}
            }
            return
        }
    }
    ::GX::PlotDatasetAPIv4::_schedule $path
}
proc ::GX::PlotSourceWatch::widgetRegistryRequest {path serial round} {
    variable refreshing
    if {![widgetRegistryCurrent $path $serial $round]} return
    if {[catch {
        set request [::GX::ScientificRead::request registry $::GX::currentSession {} \
            [list ::GX::PlotSourceWatch::widgetRegistryCurrent $path $serial $round] \
            [list ::GX::PlotSourceWatch::widgetRegistryReceived $path $serial $round]]
    } message options]} {
        if {![widgetRegistryCurrent $path $serial $round]} return
        dict set refreshing $path error $message
        dict set refreshing $path error_options $options
        if {[dict exists $refreshing $path timeout]} {after cancel [dict get $refreshing $path timeout];dict unset refreshing $path timeout}
        status $path failed
        ::GX::PlotDatasetAPIv4::_schedule $path
    } elseif {[widgetRegistryCurrent $path $serial $round]} {
        dict set refreshing $path registry_request $request
    } else {
        ::GX::ScientificRead::cancel $request
    }
}
proc ::GX::PlotSourceWatch::widgetRequest {path serial} {
    variable refreshing
    if {![dict exists $refreshing $path] || [dict get $refreshing $path serial] ne $serial} return
    set entry [dict get $refreshing $path]
    if {[dict exists $entry retry]} {dict unset refreshing $path retry}
    if {![widgetCurrent $path $entry]} {cancelWidget $path [dict get $entry token];return}
    set round [expr {[::GX::datasetPublicationV2DictDefault $entry round 0]+1}]
    dict set refreshing $path round $round
    if {[catch {
        foreach check [dict get $entry checks] {guard [dict get $check descriptor]}
        set requests {};set batches {}
        set ids [dict get $entry ids]
        for {set offset 0} {$offset<[llength $ids]} {incr offset 64} {lappend batches [lrange $ids $offset [expr {$offset+63}]]}
        dict set refreshing $path packets {};dict set refreshing $path remaining [llength $batches]
        foreach ids $batches {lappend requests [::GX::CatalogEvents::sourceWatch $ids [list ::GX::PlotSourceWatch::widgetReceived $path $serial $round $ids]]}
        if {[dict exists $refreshing $path] && [dict get $refreshing $path serial]==$serial} {dict set refreshing $path requests $requests}
    } message options]} {
        if {[dict exists $refreshing $path] && [dict get $refreshing $path serial]==$serial} {
            if {[info exists requests]} {foreach request $requests {::GX::CatalogEvents::sourceWatchCancel $request}}
            if {[dict exists $refreshing $path timeout]} {after cancel [dict get $refreshing $path timeout];dict unset refreshing $path timeout}
            dict set refreshing $path error $message;dict set refreshing $path error_options $options
            status $path failed
            ::GX::PlotDatasetAPIv4::_schedule $path
        }
    }
}
proc ::GX::PlotSourceWatch::widgetReceived {path serial round ids packet} {
    variable refreshing
    if {![dict exists $refreshing $path] || [dict get $refreshing $path serial] ne $serial || [dict get $refreshing $path round]!=$round} return
    set entry [dict get $refreshing $path]
    if {![widgetCurrent $path $entry]} {cancelWidget $path [dict get $entry token];return}
    if {[dict exists $entry error] || [dict exists $entry retry]} return
    if {![dict get $packet ok]} {
        if {[::GX::datasetPublicationV2DictDefault $packet status {}] eq {busy} && [clock milliseconds]<[dict get $entry deadline]} {
            foreach request [dict get $entry requests] {::GX::CatalogEvents::sourceWatchCancel $request}
            dict set refreshing $path requests {}
            if {![dict exists $refreshing $path retry]} {dict set refreshing $path retry [after 100 [list ::GX::PlotSourceWatch::widgetRequest $path $serial]]}
            return
        }
        dict set refreshing $path error [dict get $packet error]
        dict set refreshing $path error_status [::GX::datasetPublicationV2DictDefault $packet status unavailable]
        if {[dict exists $refreshing $path timeout]} {after cancel [dict get $refreshing $path timeout];dict unset refreshing $path timeout}
        status $path deferred
    } else {
        set updated [dict get $refreshing $path]
        dict lappend updated packets [list $ids $packet]
        dict incr updated remaining -1
        dict set refreshing $path $updated
        if {[dict get $updated remaining]>0} return
        # The native capture and GUI scientific projection have separate
        # owners. Refresh through the original full Registry owner outside Tk
        # before consuming either; never pair old schema with a new capture.
        widgetRegistryRequest $path $serial $round
        return
    }
    ::GX::PlotDatasetAPIv4::_schedule $path
}
proc ::GX::PlotSourceWatch::widgetExpired {path serial} {
    variable refreshing
    if {![dict exists $refreshing $path] || [dict get $refreshing $path serial] ne $serial} return
    set entry [dict get $refreshing $path]
    if {![widgetCurrent $path $entry]} {cancelWidget $path [dict get $entry token];return}
    if {[dict exists $entry retry]} {after cancel [dict get $entry retry];dict unset refreshing $path retry}
    if {[dict exists $entry registry_request]} {::GX::ScientificRead::cancel [dict get $entry registry_request];dict unset refreshing $path registry_request}
    foreach request [dict get $entry requests] {::GX::CatalogEvents::sourceWatchCancel $request}
    dict set refreshing $path requests {};dict set refreshing $path packets {}
    dict set refreshing $path error {Source verification timed out; use Refresh to retry}
    dict set refreshing $path error_status unavailable
    status $path deferred
    ::GX::PlotDatasetAPIv4::_schedule $path
}
proc ::GX::PlotSourceWatch::prepare {path record} {
    variable refreshing;variable serial;variable destroyOwners
    set checks [dict get $record source_checks]
    if {![fenced $checks] || [::GX::datasetAuthorityActive]} {return {}}
    if {[dict exists $refreshing $path] && ![widgetCurrent $path [dict get $refreshing $path]]} {changed $path}
    if {![dict exists $refreshing $path]} {
        set ids {};set before {}
        foreach check $checks {
            set id [dict get $check dataset_id]
            if {[::GX::_datasetLockRead $::GX::currentSession $id] ne {}} continue
            if {$id ni $ids} {lappend ids $id}
            dict set before $id [::GX::datasetViewerStamp $id [::GX::datasetResolvePath $::GX::currentSession $id]]
        }
        if {![llength $ids]} {return {}}
        set generation [incr serial]
        dict set refreshing $path [dict create serial $generation token [dict get $record token] session_token [dict get $record session_token] \
            checks $checks ids $ids before $before requests {} deadline [expr {[clock milliseconds]+120000}]]
        dict set refreshing $path timeout [after 120000 [list ::GX::PlotSourceWatch::widgetExpired $path $generation]]
        # One weak cleanup binding belongs to the widget lifetime, rather than
        # appending another callback for every fresh verification request.
        set token [dict get $record token]
        if {![dict exists $destroyOwners $path] || [dict get $destroyOwners $path] ne $token} {
            dict set destroyOwners $path $token
            bind $path <Destroy> +[list ::GX::PlotSourceWatch::destroyed $path $token %W]
        }
        status $path pending
        after 0 [list ::GX::PlotSourceWatch::widgetRequest $path $generation]
        pending
    }
    set entry [dict get $refreshing $path]
    if {[dict exists $entry error]} {
        if {[dict exists $entry error_options]} {return -options [dict get $entry error_options] [dict get $entry error]}
        if {[::GX::datasetPublicationV2DictDefault $entry error_status {}] in {busy uncertain needs_recovery unavailable}} {
            return -code error -errorcode {GXTXT SOURCE WATCH PENDING} {Source verification is deferred. Use Refresh; the previous frame is retained.}
        }
        status $path failed
        error [dict get $entry error]
    }
    if {![dict exists $entry ready]} {pending}
    set result {}
    if {[catch {
        foreach pair [dict get $entry packets] {lassign $pair ids packet;set result [dict merge $result [stamps $packet $ids]]}
    } message options]} {
        if {[dict exists $options -errorcode] && [dict get $options -errorcode] eq {GXTXT SOURCE WATCH CHANGED}} {
            changed $path
            after 0 [list ::GX::PlotDatasetAPIv4::_schedule $path]
            pending
        }
        status $path failed
        return -options $options $message
    }
    foreach check $checks {
        set id [dict get $check dataset_id]
        if {[::GX::_datasetLockRead $::GX::currentSession $id] ne {}} continue
        if {[::GX::datasetViewerStamp $id [::GX::datasetResolvePath $::GX::currentSession $id]] ne [dict get $entry before $id]} {
            changed $path
            after 0 [list ::GX::PlotDatasetAPIv4::_schedule $path]
            pending
        }
        if {[catch {guard [dict get $check descriptor]} message options]} {status $path failed;return -options $options $message}
    }
    return $result
}
proc ::GX::PlotSourceWatch::consumed {path} {
    variable refreshing
    if {[dict exists $refreshing $path]} {cancelWidget $path [dict get $refreshing $path token]}
    status $path ready
}
