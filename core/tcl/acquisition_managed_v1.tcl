# Script Bridge operation policy: acquisition_managed_v1.script_bridge_policy.json (exact host GUI contracts).
# SPDX-License-Identifier: GPL-3.0-or-later
# Additive auxiliary execution under Acquisition, existing ScriptJobAsync and
# DatasetAuthority. No new scheduler, Registry, numeric writer or recovery owner.
namespace eval ::GX::AcquisitionManaged {variable requests {};variable worker {};variable uiRequest {};variable presentationWriter {};variable presentationSequence 0}
proc ::GX::acquisitionHandlerAuthorityBusy {session} {
    variable ::GX::AcquisitionManaged::requests
    dict for {token context} $requests {if {[dict get $context session] eq $session && [dict get $context phase] ne {finished}} {return 1}}
    return 0
}
proc ::GX::_acquisitionManagedAtomic {path value} {
    set temporary "$path.[pid].tmp"
    set ch [open $temporary {WRONLY CREAT EXCL}]
    catch {file attributes $temporary -permissions 0600}
    fconfigure $ch -encoding utf-8 -translation lf
    try {puts -nonewline $ch $value} finally {close $ch}
    file rename -force -- $temporary $path
}
proc ::GX::_acquisitionManagedRead {path} {
    if {![file isfile $path]} {return {}}
    if {[file type $path] eq {link} || [file size $path]>65536} {error {Invalid bounded Acquisition control record}}
    set ch [open $path r];fconfigure $ch -encoding utf-8
    try {set value [read $ch]} finally {close $ch}
    if {[catch {dict size $value}]} {error {Invalid Acquisition control dictionary}}
    return $value
}
# Keep sampled display updates in one private, reusable file. Only the
# original atomically published progress record is used for recovery.
proc ::GX::_acquisitionManagedOpenPresentation {directory} {
    set path [file join $directory presentation.frame]
    set channel {}
    if {[catch {
        set channel [open $path {RDWR CREAT EXCL} 0600]
        fconfigure $channel -translation binary -buffering none
    }]} {
        if {$channel ne {}} {catch {close $channel}}
        return {}
    }
    return [list $path $channel]
}
proc ::GX::_acquisitionManagedWritePresentation {worker event} {
    if {![dict exists $worker presentation_path]} {return 0}
    variable ::GX::AcquisitionManaged::presentationWriter
    set frame [binary encode base64 -maxlen 0 [encoding convertto utf-8 $event]]
    if {[string length $frame]>8192} {return 0}
    set path [dict get $worker presentation_path]
    lassign $presentationWriter previous channel
    if {$previous ne $path} {
        if {$channel ne {}} {catch {close $channel}}
        set presentationWriter {}
        if {[catch {file type $path} kind] || $kind ne {file}} {return 0}
        set channel {}
        if {[catch {
            set channel [open $path r+]
            fconfigure $channel -translation binary -buffering none
        }]} {
            if {$channel ne {}} {catch {close $channel}}
            return 0
        }
        set presentationWriter [list $path $channel]
    }
    # The reader uses only the first line. Retaining an older trailing
    # suffix avoids resizing the file for each shorter message.
    if {[catch {
        seek $channel 0
        puts $channel "[format %08x [zlib crc32 $frame]]\t$frame"
    }]} {
        catch {close $channel}
        set presentationWriter {}
        return 0
    }
    return 1
}
proc ::GX::_acquisitionManagedReadPresentation {operation request} {
    variable ::GX::AcquisitionManaged::requests
    set channel [dict get $requests $operation presentation_channel]
    if {$channel eq {} || [catch {seek $channel 0;read $channel 8202} input]} {return {}}
    set end [string first "\n" $input]
    if {$end<9 || $end>8201 || [string index $input 8] ne "\t"} {return {}}
    set frame [string range $input 9 [expr {$end-1}]]
    # Concurrent writes can produce a torn presentation read. The ordinary
    # ownership record is still available and the next tick can read again.
    if {[format %08x [zlib crc32 $frame]] ne [string range $input 0 7]} {return {}}
    if {[catch {
        set event [encoding convertfrom utf-8 [binary decode base64 -strict $frame]]
        set owner [dict get $event operation_id]
        set module [dict get $event module_id]
        set sequence [dict get $event presentation_sequence]
    }] || $module ne [dict get $request module] || ![string is entier -strict $sequence] || $sequence<1} {return {}}
    if {[dict exists $request items]} {
        if {![string match "$operation.*" $owner]} {return {}}
        set item [string range $owner [expr {[string length $operation]+1}] end]
        if {![string is entier -strict $item] || $item<0 || $item>=[llength [dict get $request items]]} {return {}}
        dict set event message "Source [expr {$item+1}] / [llength [dict get $request items]] · [dict get $event message]"
    } elseif {$owner ne $operation} {return {}}
    return $event
}
proc ::GX::_acquisitionManagedWorkerProgress {module event} {
    variable ::GX::AcquisitionManaged::worker
    if {$worker eq {}} {return [acquisitionHandlerProgressCallback $module $event]}
    dict set event module_id $module
    dict set event operation_id [dict get $worker operation_id]
    dict set event owner_pid [pid]
    dict set event staging [datasetPublicationV2DictDefault $worker staging {}]
    dict set event publication_resources [datasetPublicationV2DictDefault $worker publication_resources {}]
    dict set event raw_directory_existed [datasetPublicationV2DictDefault $worker raw_directory_existed 1]
    # Recovery ownership and the final commit phase must be published before
    # returning. The host samples all other presentation changes every 50 ms.
    set now [clock milliseconds]
    set ownership [list [dict get $event operation_id] [dict get $event owner_pid] \
        [dict get $event staging] [dict get $event publication_resources] [dict get $event raw_directory_existed]]
    set phase [datasetPublicationV2DictDefault $event phase {}]
    set changed 1
    if {[dict exists $worker last_progress]} {
        lassign [dict get $worker last_progress] previous last
        set changed [expr {$ownership ne $previous}]
        if {!$changed && $phase ne {commit} && $now >= $last && $now-$last < 50} {return $event}
    }
    dict set event updated_ms $now
    if {[dict exists $worker presentation_path]} {
        dict set event presentation_sequence [incr ::GX::AcquisitionManaged::presentationSequence]
    }
    if {$changed || $phase eq {commit}} {
        _acquisitionManagedAtomic [dict get $worker progress] $event
        _acquisitionManagedWritePresentation $worker $event
    } elseif {![_acquisitionManagedWritePresentation $worker $event]} {
        _acquisitionManagedAtomic [dict get $worker progress] $event
    }
    dict set worker last_progress [list $ownership $now]
    return $event
}
proc ::GX::_acquisitionManagedResourceTrack {allocation} {
    variable ::GX::AcquisitionManaged::worker
    if {$worker eq {}} return
    dict lappend worker publication_resources [dict create id [dict get $allocation id] path [file normalize [dict get $allocation path]]]
    _acquisitionManagedWorkerProgress [dict get $worker module] [dict create phase publication mode indeterminate message {Preparing owned channel publication workspace}]
}
proc ::GX::_acquisitionManagedStageTrack {path} {
    variable ::GX::AcquisitionManaged::worker
    if {$worker eq {}} return
    dict set worker raw_directory_existed [file exists [file join [dict get $worker session] raw [sanitize [dict get $worker module]] [sanitize [dict get $worker dataset_id]]]]
    dict lappend worker staging [file normalize $path]
    _acquisitionManagedWorkerProgress [dict get $worker module] [dict create phase raw mode indeterminate message {Copying and verifying immutable RAW source}]
}
proc ::GX::_acquisitionManagedWorkerCancel {} {
    variable ::GX::AcquisitionManaged::worker
    if {$worker eq {}} {return [acquisitionHandlerCancelRequested]}
    set control [_acquisitionManagedRead [dict get $worker lease]]
    return [expr {$control eq {} || [datasetPublicationV2DictDefault $control cancelled 1] || [datasetPublicationV2DictDefault $control session_token {}] ne [dict get $worker session_token]}]
}
proc ::GX::_acquisitionManagedCheck {} {if {[_acquisitionManagedWorkerCancel]} {error {Acquisition cancelled or Session changed before commit}}}
proc ::GX::_acquisitionManagedWorkerLog {module text} {
    _acquisitionManagedWorkerProgress $module [dict create phase diagnostic mode indeterminate message [string range $text 0 1023]]
}
proc ::GX::_acquisitionManagedExecute {request} {
    set module [dict get $request module];set session [dict get $request session]
    _acquisitionManagedCheck
    foreach source [dict get $request sources] reviewed [dict get $request source_review] {
        if {![file isfile $source] || [list [file size $source] [file mtime $source]] ne $reviewed} {error {Acquisition source changed since review; reopen import}}
    }
    set policy [dict get $request source_storage]
    set sourceStamps [_acquisitionHandlerSourceStamps $module [dict get $request sources] $policy]
    variable ::GX::AcquisitionManaged::worker
    dict set worker source_stamps [list $module $session [dict get $request dataset_id] [dict get $request sources] $policy $sourceStamps]
    try {
        set ids [acquisitionHandlerImportSourcesToSession $module $session [dict get $request sources] [dict get $request dataset_id] [dict get $request contract] [dict get $request variables] [dict get $request options]]
    } finally {dict unset worker source_stamps}
    _acquisitionManagedCheck
    if {[_acquisitionHandlerSourceStamps $module [dict get $request sources] $policy] ne $sourceStamps} {
        error {Acquisition source changed during import; no outputs were committed}
    }
    set result [dict create operation_id [dict get $request operation_id] status completed session $session module_id $module dataset_ids $ids]
    set receipt [dict get $request receipt]
    file mkdir [file dirname $receipt]
    datasetAuthorityEnlist $receipt
    _acquisitionManagedAtomic $receipt $result
    _acquisitionManagedWorkerProgress $module [dict create phase commit mode indeterminate message {Committing complete Acquisition transaction}]
    return $result
}
# Each source keeps its own durable receipt and transaction. The batch shares
# only the immutable worker setup and the cancellation lease.
proc ::GX::_acquisitionManagedItem {request index} {
    set item [lindex [dict get $request items] $index]
    set child [dict merge [dict remove $request items] $item]
    set operation "[dict get $request operation_id].$index"
    dict set child operation_id $operation
    dict set child progress [file join [file dirname [dict get $request progress]] "progress-$index.tcldict"]
    dict set child outcome [file join [file dirname [dict get $request progress]] "outcome-$index.tcldict"]
    dict set child prepared_resource_receipt [file join [file dirname [dict get $request progress]] "prepare-resource-$index.tcldict"]
    dict set child receipt [file join [file dirname [dict get $request receipt]] "${operation}.tcldict"]
    return $child
}
proc ::GX::_acquisitionManagedRunItem {request} {
    set ::GX::AcquisitionManaged::worker [dict replace $request owner_pid [pid]]
    # The first item starts without pending state from configuration load.
    # Later items enter a separate lease and can requalify the last projection.
    if {![info exists ::GX::AcquisitionManaged::registryReady]} {
        set ::GX::datasetAuthorityLoadedSession {}
        set ::GX::AcquisitionManaged::registryReady 1
    }
    set module [dict get $request module]
    if {[sha256File [moduleField $module descriptor {}]] ne [dict get $request module_sha256]} {error {Acquisition module changed since review; reopen import}}
    _acquisitionManagedWorkerProgress $module [dict create phase preflight message {Verifying reviewed source and preparing import} mode indeterminate]
    return [datasetAuthorityTransaction [dict get $request session] ::GX::_acquisitionManagedExecute $request]
}
# Preparation runs the registered importer's existing native parser. Its
# scratch output can be adopted only by that item's ordinary Acquisition.
proc ::GX::_acquisitionManagedPreparedIdentity {module inputs} {
    return [lmap path $inputs {list $path [acquisitionHandlerSourceStamp $module $path reference]}]
}
proc ::GX::_acquisitionManagedPrepareReady {index response} {
    variable ::GX::AcquisitionManaged::prepared
    if {[dict exists $prepared $index]} {
        dict set prepared $index response $response
    }
    set ::GX::AcquisitionManaged::prepareWake [clock clicks]
}
proc ::GX::_acquisitionManagedPreparationRam {child prepare input plan headroom} {
    set bytes [datasetPublicationV2DictDefault $plan scratch_bytes 0]
    if {[dict get $child source_storage] ne {reference} ||
        ![string is entier -strict $bytes] || $bytes < 1048576 ||
        $bytes > $headroom*1048576} {return {}}
    set session [dict get $child session]
    if {[catch {
        set allocation [resourceManagementAllocate acquisition_publication [dict create kind directory \
            session $session lifetime computation expected_bytes $bytes storage_preference memory_preferred]]
    }]} {return {}}
    if {[datasetPublicationV2DictDefault $allocation allocation_medium {}] ne {memory}} {
        resourceManagementCall retire_acquisition resource_id [dict get $allocation id]
        return {}
    }
    try {
        set directory [file join [dict get $allocation path] prepared]
        set candidate [uplevel #0 [list $prepare $input $directory]]
        foreach field {signature inputs ram_mib scratch_bytes} {
            if {[dict get $candidate $field] ne [dict get $plan $field]} {error {Acquisition parser changed its preparation plan}}
        }
        set tracked [dict create id [dict get $allocation id] path [file normalize [dict get $allocation path]]]
        _acquisitionManagedAtomic [dict get $child prepared_resource_receipt] \
            [dict create operation_id [dict get $child operation_id] owner_pid [pid] allocation $tracked]
        dict set candidate directory $directory
        dict set candidate numeric_allocation $allocation
        dict incr candidate ram_mib [expr {($bytes+1048575)/1048576}]
        return $candidate
    } on error {message options} {
        resourceManagementCall retire_acquisition resource_id [dict get $allocation id]
        return {}
    }
}
proc ::GX::_acquisitionManagedFillPreparation {request prepare budget maximum cursorName} {
    upvar 1 $cursorName cursor
    variable ::GX::AcquisitionManaged::prepared
    set module [dict get $request module]
    set used 0
    dict for {key entry} $prepared {incr used [dict get $entry ram_mib]}
    set config {}
    set prefix [expr {[string length $module]+1}]
    dict for {name value} [dict get $request config] {
        dict set config [string range $name $prefix end] $value
    }
    set count [llength [dict get $request items]]
    while {$cursor<$count && [dict size $prepared]<$maximum && ![_acquisitionManagedWorkerCancel]} {
        set index $cursor
        set child [_acquisitionManagedItem $request $index]
        set sources [dict get $child sources]
        set directory [file join [file dirname [dict get $request progress]] "prepared-$index"]
        set input [dict create source_path [lindex $sources 0] source_paths $sources config $config \
            dataset_id [dict get $child dataset_id]]
        if {[catch {
            set plan [uplevel #0 [list $prepare $input $directory]]
            set memory [dict get $plan ram_mib]
            set signature [dict get $plan signature]
            set inputs [dict get $plan inputs]
            set command [dict get $plan command]
            set valid [expr {[llength $command] && $signature ne {} && [llength $inputs]}]
        }] || !$valid} {
            incr cursor
            continue
        }
        if {![string is entier -strict $memory] || $memory<1 || $memory>$budget} {
            incr cursor
            continue
        }
        if {$used+$memory>$budget} {break}
        incr cursor
        set inRam [_acquisitionManagedPreparationRam $child $prepare $input $plan [expr {$budget-$used-$memory}]]
        if {$inRam ne {}} {
            set plan $inRam
            set directory [dict get $plan directory]
            set command [dict get $plan command]
            set memory [dict get $plan ram_mib]
        }
        if {[catch {
            set pins [_acquisitionManagedPreparedIdentity $module $inputs]
            file mkdir $directory
            set owner [list [runtimeToolRequired python] -B \
                [file join $::GX::scriptDir core python acquisition_worker_envelope.py] \
                parser -- {*}$command]
            set job [scriptJobAsync $owner {} [list ::GX::_acquisitionManagedPrepareReady $index] \
                {timeout_ms 3600000 max_bytes 1048576 process_group 0 label {Acquisition parser preparation}}]
        }]} {
            _acquisitionManagedRetirePreparation $child
            continue
        }
        dict set prepared $index [dict merge $plan [dict create directory $directory inputs $pins job $job]]
        incr used $memory
    }
}
proc ::GX::_acquisitionManagedTakePreparation {index child} {
    variable ::GX::AcquisitionManaged::prepared
    if {![dict exists $prepared $index]} {return $child}
    set ::GX::AcquisitionManaged::worker [dict replace $child owner_pid [pid]]
    _acquisitionManagedWorkerProgress [dict get $child module] [dict create phase parser \
        mode indeterminate message {Preparing source in the parser pool}]
    while {![dict exists $prepared $index response] && ![_acquisitionManagedWorkerCancel]} {
        # A completed Script Job and a lease poll both wake this wait.
        set timer [after 50 {set ::GX::AcquisitionManaged::prepareWake [clock clicks]}]
        vwait ::GX::AcquisitionManaged::prepareWake
        after cancel $timer
    }
    if {![dict exists $prepared $index response] || ![dict get $prepared $index response ok]} {return $child}
    return [dict replace $child prepared_worker [dict remove [dict get $prepared $index] response job command]]
}
proc ::GX::_acquisitionManagedAdoptPreparedWorker {signature destination} {
    variable ::GX::AcquisitionManaged::worker
    if {![dict exists $worker prepared_worker]} {return 0}
    set plan [dict get $worker prepared_worker]
    if {$signature ne [dict get $plan signature]} {return 0}
    set inputs [dict get $plan inputs]
    if {[catch {
        set current [_acquisitionManagedPreparedIdentity [dict get $worker module] [lmap item $inputs {lindex $item 0}]]
    }] || $current ne $inputs} {return 0}
    set directory [dict get $plan directory]
    set files [glob -nocomplain -tails -directory $directory *]
    if {{result.json} ni $files} {return 0}
    foreach name $files {
        set source [file join $directory $name]
        if {![regexp {^[A-Za-z0-9_][A-Za-z0-9_.-]*$} $name] ||
            [file type $source] ne {file} || [file exists [file join $destination $name]]} {return 0}
    }
    # Transaction-owned staging takes over the complete result before the
    # standard importer validates and publishes any scientific objects.
    foreach name $files {file rename -- [file join $directory $name] [file join $destination $name]}
    dict unset worker prepared_worker
    return 1
}

proc ::GX::_acquisitionManagedRunBatch {request} {
    variable ::GX::AcquisitionManaged::prepared
    set prepared {}
    set session [dict get $request session]
    set module [dict get $request module]
    set prepare {}
    # Independent parsers share the budget with ordered publication and its
    # provider. A source too large for this lane still uses bounded streaming.
    set budget [expr {[configurationGet acquisition.ram_mib]/2}]
    set maximum [configurationGet acquisition.max_jobs]
    if {$maximum>1 && [sha256File [moduleField $module descriptor {}]] eq [dict get $request module_sha256]} {
        set prepare [acquisitionHandlerSectionField $module prepare_worker_proc {}]
        if {$prepare ne {}} {acquisitionHandlerLoadModule $module}
    }
    set cursor 0
    set ::GX::AcquisitionManaged::profileSeries 1
    set ::GX::AcquisitionManaged::writerSeries {}
    set ::GX::AcquisitionManaged::authoritySeries [list $session {}]
    try {
        for {set index 0} {$index<[llength [dict get $request items]]} {incr index} {
            if {[_acquisitionManagedWorkerCancel]} break
            if {$maximum>1 && $prepare ne {} && [info commands $prepare] ne {}} {
                _acquisitionManagedFillPreparation $request $prepare $budget $maximum cursor
            }
            set child [_acquisitionManagedItem $request $index]
            _acquisitionManagedAtomic [dict get $request progress] [dict create item $index]
            set child [_acquisitionManagedTakePreparation $index $child]
            if {[_acquisitionManagedWorkerCancel]} break
            if {[catch {_acquisitionManagedRunItem $child} reason]} {
                datasetPublicationRecover $session
                _acquisitionManagedRecoverStages $child
                if {[_acquisitionManagedWorkerCancel]} break
                _acquisitionManagedAtomic [dict get $child outcome] [dict create status failed diagnostic [string range $reason 0 2047]]
            }
            _acquisitionManagedRetirePreparation $child
            dict unset prepared $index
        }
    } finally {
        dict for {index item} $prepared {
            if {[dict exists $item response]} {
                catch {_acquisitionManagedRetirePreparation [_acquisitionManagedItem $request $index]}
            } else {
                # Original managed-job recovery retires the receipt after
                # cancellation has stopped the outstanding writer.
                scriptJobRequestCancel [dict get $item job]
            }
        }
        set prepared {}
        _datasetAuthorityInvalidateAcquisitionProjection
        set ::GX::datasetAuthorityAcquisitionSections {}
        if {[info exists ::GX::AcquisitionManaged::authoritySeries]} {
            set channel [lindex $::GX::AcquisitionManaged::authoritySeries 1]
            unset ::GX::AcquisitionManaged::authoritySeries
            if {$channel ne {}} {catch {close $channel}}
        }
        _acquisitionManagedCloseWriterSeries
        unset ::GX::AcquisitionManaged::writerSeries
        _hdf5ProfileSeriesStop
        unset ::GX::AcquisitionManaged::profileSeries
    }
    return [_acquisitionManagedCompletion $request]
}

proc ::GX::_acquisitionManagedCompletion {request} {
    if {[dict exists $request items]} {
        set rows {};set ids {}
        for {set index 0} {$index<[llength [dict get $request items]]} {incr index} {
            set child [_acquisitionManagedItem $request $index]
            set row [_acquisitionManagedCompletion $child]
            if {[dict get $row status] eq {completed}} {
                lappend ids {*}[dict get $row dataset_ids]
            } else {
                set failed [_acquisitionManagedRead [dict get $child outcome]]
                if {$failed ne {}} {
                    set row [dict merge $row $failed]
                } elseif {![file exists [dict get $child progress]]} {
                    dict set row status skipped
                }
            }
            lappend rows $row
        }
        return [dict create operation_id [dict get $request operation_id] session [dict get $request session] \
            module_id [dict get $request module] status completed dataset_ids $ids rows $rows]
    }
    set receipt [_acquisitionManagedRead [dict get $request receipt]]
    if {$receipt ne {}} {
        foreach key {operation_id session} {if {[dict get $receipt $key] ne [dict get $request $key]} {error {Acquisition completion identity differs}}}
        return $receipt
    }
    return [dict create operation_id [dict get $request operation_id] status cancelled session [dict get $request session] module_id [dict get $request module] dataset_ids {}]
}
proc ::GX::_acquisitionManagedRetireOwnedWorkspace {session owner allocation} {
    set id [dict get $allocation id]
    if {![regexp {^resource-[a-f0-9]{32}$} $id]} {error {Invalid Acquisition workspace resource identity}}
    set record [resourceManagementInspect $id]
    if {[dict get $record owner_pid]!=$owner || [dict get $record subsystem] ne {acquisition_publication} ||
        [dict get $record session] ne $session || ![dict get $record managed] || [dict get $record recovery_required] ||
        [file normalize [dict get $record path]] ne [dict get $allocation path]} {
        error {Acquisition workspace ownership differs during recovery}
    }
    if {![dict get $record removed]} {
        set outcome [resourceManagementCall retire_acquisition resource_id $id]
        if {[dict get $outcome result] ni {removed already_removed}} {error {Owned Acquisition workspace cleanup was refused}}
    }
}
proc ::GX::_acquisitionManagedRetirePreparation {request} {
    set path [datasetPublicationV2DictDefault $request prepared_resource_receipt {}]
    if {$path eq {}} return
    set receipt [_acquisitionManagedRead $path]
    if {$receipt eq {}} return
    if {[dict get $receipt operation_id] ne [dict get $request operation_id]} {error {Acquisition preparation ownership differs}}
    _acquisitionManagedRetireOwnedWorkspace [dict get $request session] [dict get $receipt owner_pid] [dict get $receipt allocation]
    file delete -- $path
}
proc ::GX::_acquisitionManagedRecoverStages {request} {
    if {[dict exists $request items]} {
        for {set index 0} {$index<[llength [dict get $request items]]} {incr index} {
            _acquisitionManagedRecoverStages [_acquisitionManagedItem $request $index]
        }
        return
    }
    _acquisitionManagedRetirePreparation $request
    set progress [_acquisitionManagedRead [dict get $request progress]]
    if {$progress eq {}} return
    if {[dict get $progress operation_id] ne [dict get $request operation_id]} {error {Acquisition staging ownership differs}}
    set owner [dict get $progress owner_pid]
    if {![string is integer -strict $owner] || $owner<=1} {error {Invalid Acquisition staging owner}}
    set root [file normalize [file join [dict get $request session] .acquisition-txn]]
    set prefix "[sanitize [dict get $request dataset_id]]-$owner-"
    foreach path [datasetPublicationV2DictDefault $progress staging {}] {
        set path [file normalize $path]
        if {[file dirname $path] ne $root || ![string match "$prefix*" [file tail $path]]} {error {Acquisition staging cleanup identity differs}}
        if {[file exists $path]} {if {[file type $path] eq {link}} {error {Unsafe Acquisition staging link}};file delete -force -- $path}
    }
    foreach allocation [datasetPublicationV2DictDefault $progress publication_resources {}] {
        _acquisitionManagedRetireOwnedWorkspace [dict get $request session] $owner $allocation
    }
    _acquisitionManagedRecoverEmptyRaw $request $progress
}
proc ::GX::_acquisitionManagedRecoverEmptyRaw {request progress} {
    if {[dict get $request source_storage] ne {copy} || [file exists [dict get $request receipt]] || [datasetPublicationV2DictDefault $progress raw_directory_existed 1]} return
    set directory [file join [dict get $request session] raw [sanitize [dict get $request module]] [sanitize [dict get $request dataset_id]]]
    if {![file exists $directory]} return
    if {[file type $directory] ne {directory}} {error {Acquisition RAW cleanup found an unexpected object}}
    set names [glob -nocomplain -tails -directory $directory * .*]
    foreach name $names {if {$name ni {. ..}} {return}}
    # Non-force removal cannot delete a concurrently added file. Never prune
    # shared module/root directories or pre-existing request directories.
    file delete -- $directory
}
proc ::GX::_acquisitionManagedParserPoll {marker id request progress} {
    variable ::GX::AcquisitionManaged::parserResults
    if {![dict exists $::GX::AcquisitionManaged::parserActive $marker] || [dict exists $parserResults $marker]} return
    if {[_acquisitionManagedWorkerCancel]} {scriptJobRequestCancel $id}
    if {[file isfile $progress]} {
        set value [_acquisitionManagedRead $progress]
        if {$value ne {}} {acquisitionHandlerInvokeCallback [dict get $request progress_callback] $value}
    }
    after 50 [list ::GX::_acquisitionManagedParserPoll $marker $id $request $progress]
}
proc ::GX::_acquisitionManagedParserDone {marker response} {dict set ::GX::AcquisitionManaged::parserResults $marker $response;set ::GX::AcquisitionManaged::parserWake [clock clicks]}
proc ::GX::acquisitionHandlerExecuteWorker {command request} {
    variable ::GX::AcquisitionManaged::worker
    if {$worker eq {}} {return [exec {*}$command 2>@1]}
    variable ::GX::AcquisitionManaged::parserResults
    if {![info exists parserResults]} {set parserResults {}}
    set marker parser-[pid]-[clock clicks]
    dict set ::GX::AcquisitionManaged::parserActive $marker 1
    set progress [file join [dict get $request output_dir] .parser-progress]
    acquisitionHandlerInvokeCallback [dict get $request progress_callback] [dict create phase parser mode determinate current 0 total 100 message {Starting source parser}]
    set wrapped [list [runtimeToolRequired python] -B [file join $::GX::scriptDir core python acquisition_worker_envelope.py] parser --progress $progress -- {*}$command]
    set id [scriptJobAsync $wrapped {} [list ::GX::_acquisitionManagedParserDone $marker] {timeout_ms 0 max_bytes 1048576 process_group 0 label {Acquisition parser}}]
    _acquisitionManagedParserPoll $marker $id $request $progress
    while {![dict exists $parserResults $marker]} {vwait ::GX::AcquisitionManaged::parserWake}
    dict unset ::GX::AcquisitionManaged::parserActive $marker
    set response [dict get $parserResults $marker];dict unset parserResults $marker
    if {![dict get $response ok]} {error [dict get $response error]}
    return [dict get $response result diagnostic_tail]
}

proc ::GX::acquisitionHandlerImportSourcesAsync {module session sources datasetId contract variables {options {}} {callback {}}} {
    set plan [dict create sources $sources dataset_id $datasetId contract $contract variables $variables options $options]
    return [_acquisitionManagedStart $module $session [list $plan] $callback]
}
proc ::GX::_acquisitionManagedReviewPlan {module plan} {
    set sources [dict get $plan sources]
    set variables [dict get $plan variables]
    set options [datasetPublicationV2DictDefault $plan options {}]
    acquisitionHandlerValidateDatasetId [dict get $plan dataset_id]
    if {![llength $sources] || [llength $sources]>64 || [string bytelength $variables]>262144 || [string bytelength $options]>65536} {error {Managed Acquisition requires bounded sources, schema and options}}
    set review {};set normalized {}
    foreach source $sources {
        set source [file normalize $source]
        if {![file isfile $source]} {error {Managed Acquisition source is unavailable}}
        lappend normalized $source;lappend review [list [file size $source] [file mtime $source]]
    }
    set optionProvider [acquisitionHandlerSectionField $module review_options_proc {}]
    if {$optionProvider ne {} && ![dict exists $options handler_options]} {
        set reviewed [uplevel #0 [list $optionProvider $normalized]]
        if {$reviewed ne {}} {dict set options handler_options $reviewed}
        if {[string bytelength $options]>65536} {error {Acquisition document review exceeds its options budget}}
    }
    return [dict create sources $normalized source_review $review dataset_id [dict get $plan dataset_id] \
        contract [dict get $plan contract] variables $variables options $options]
}
proc ::GX::_acquisitionManagedReplyBudget {request} {
    # A batch returns per-source receipts and an aggregate ID list. Each
    # individual receipt is already limited by the existing control codec.
    expr {1048576 + 2*65536*[llength [datasetPublicationV2DictDefault $request items {}]]}
}
proc ::GX::_acquisitionManagedStart {module session plans callback} {
    variable ::GX::AcquisitionManaged::requests
    if {[datasetAuthorityActive]} {error {Managed Acquisition must start outside a Dataset transaction}}
    if {$session eq {} || $::GX::currentSession eq {} || [file normalize $session] ne [file normalize $::GX::currentSession]} {error {Managed Acquisition requires the reviewed selected Session}}
    set session [file normalize $session]
    if {![file isdirectory $session] || [acquisitionHandlerAuthorityBusy $session]} {error {The selected Session is unavailable or already importing}}
    if {![llength $plans]} {error {Select at least one source for Acquisition}}
    acquisitionHandlerLoadModule $module
    set items [lmap plan $plans {_acquisitionManagedReviewPlan $module $plan}]
    set token [interactiveDocumentSessionToken]
    set operation "acq-[pid]-[clock clicks]"
    set allocation [resourceManagementAllocate acquisition_request [dict create kind directory session $session lifetime computation]]
    set directory [dict get $allocation path]
    set config {};foreach key [moduleConfigKeys $module] {if {[info exists ::GX::moduleCfg($module,$key)]} {dict set config $module,$key $::GX::moduleCfg($module,$key)}}
    set tools {};foreach tool {python octave} {set executable [runtimeToolResolve $tool];if {$executable ne {}} {dict set tools $tool $executable}}
    set request [dict create operation import operation_id $operation session $session session_token $token module $module \
        config $config source_storage [acquisitionHandlerSourceStoragePolicy $module] tools $tools \
        acquisition_policy [dict create acquisition.ram_mib [configurationGet acquisition.ram_mib] \
            acquisition.max_jobs [configurationGet acquisition.max_jobs] \
            dataset.registry_cache_mib [configurationGet dataset.registry_cache_mib]] \
        workers [configurationGet computation.default_workers] parallel_policy [dict get [parallelExecutionApiInfo] policy] \
        parallel_depth [parallelExecutionContextDepth] module_sha256 [sha256File [moduleField $module descriptor {}]] \
        progress [file join $directory progress.tcldict] lease [file join $directory lease.tcldict] \
        receipt [file join $session logs acquisition "${operation}.tcldict"]]
    if {[llength $items] == 1} {
        set request [dict merge $request [lindex $items 0]]
    } else {
        dict set request items $items
    }
    set requestPath [file join $directory request.tcldict]
    lassign [_acquisitionManagedOpenPresentation $directory] presentationPath presentationChannel
    if {$presentationChannel ne {}} {dict set request presentation_path $presentationPath}
    try {
        if {[string bytelength $request]>1048576} {error {Managed Acquisition request exceeds its transport budget} {} {GXTXT ACQUISITION REQUEST_SIZE}}
        _acquisitionManagedAtomic [dict get $request lease] [dict create cancelled 0 session_token $token]
        _acquisitionManagedAtomic $requestPath $request
        set command [list [runtimeToolRequired python] -B [file join $::GX::scriptDir core python acquisition_worker_envelope.py] bootstrap --framework $::GX::scriptDir --request $requestPath]
    } on error {message options} {
        if {$presentationChannel ne {}} {catch {close $presentationChannel}}
        resourceManagementRelease [dict get $allocation id]
        resourceManagementCleanup [list [dict get $allocation id]]
        return -options $options $message
    }
    set context [dict create session $session request $request callback $callback allocation $allocation phase preparing cancel_reason {} timer {} \
        started [clock milliseconds] progress_stamp {} progress_sequence 0 presentation_channel $presentationChannel]
    dict set requests $operation $context
    if {[catch {set id [scriptJobAsync $command {} [list ::GX::_acquisitionManagedDone $operation] [dict create timeout_ms 3600000 max_bytes [_acquisitionManagedReplyBudget $request] process_group 1 ui_lifetime 1 label {Managed Acquisition}]]} reason options]} {
        dict unset requests $operation
        if {$presentationChannel ne {}} {catch {close $presentationChannel}}
        resourceManagementRelease [dict get $allocation id];resourceManagementCleanup [list [dict get $allocation id]]
        return -options $options $reason
    }
    dict set requests $operation request_id $id
    dict set requests $operation phase running
    _acquisitionManagedTick $operation
    return [dict create operation_id $operation request_id $id session $session state preparing]
}
proc ::GX::acquisitionHandlerCancelAsync {operation {reason {Cancelled by user}}} {
    variable ::GX::AcquisitionManaged::requests
    if {![dict exists $requests $operation] || [dict get $requests $operation phase] in {recovering finished recovery_failed}} {return 0}
    if {[dict get $requests $operation cancel_reason] ne {}} {return 1}
    dict set requests $operation cancel_reason $reason
    set context [dict get $requests $operation]
    _acquisitionManagedAtomic [dict get $context request lease] [dict create cancelled 1 session_token [dict get $context request session_token]]
    scriptJobRequestCancel [dict get $context request_id]
    return 1
}
proc ::GX::_acquisitionManagedTick {operation} {
    variable ::GX::AcquisitionManaged::requests
    variable ::GX::AcquisitionManaged::uiRequest
    if {![dict exists $requests $operation] || [dict get $requests $operation phase] ne {running}} return
    set context [dict get $requests $operation];set request [dict get $context request]
    set actualToken [expr {$::GX::currentSession eq {} ? {} : [interactiveDocumentSessionToken]}]
    if {$actualToken ne [dict get $request session_token]} {acquisitionHandlerCancelAsync $operation {Session changed; original import cancelled}}
    if {$uiRequest eq $operation && $::GX::acquisitionHandlerCancelFlag} {acquisitionHandlerCancelAsync $operation}
    if {![catch {
        set event [_acquisitionManagedReadPresentation $operation $request]
        if {$event eq {} || [dict get $event presentation_sequence]<=[dict get $context progress_sequence]} {
            set event [_acquisitionManagedRead [dict get $request progress]]
            if {[dict exists $request items] && [dict exists $event item]} {
                set item [dict get $event item]
                set child [_acquisitionManagedItem $request $item]
                set event [_acquisitionManagedRead [dict get $child progress]]
                if {$event ne {}} {
                    set summary "Source [expr {$item+1}] / [llength [dict get $request items]]"
                    dict set event message "$summary · [dict get $event message]"
                }
            }
        }
    }] && $event ne {}} {
        set stamp [datasetPublicationV2DictDefault $event updated_ms {}]
        set sequence [datasetPublicationV2DictDefault $event presentation_sequence 0]
        if {$sequence>[dict get $context progress_sequence] ||
            ($sequence==0 && $stamp ne [dict get $context progress_stamp])} {
            dict set requests $operation progress_stamp $stamp
            dict set requests $operation progress_sequence $sequence
            set visible [dict create state running module_id [dict get $request module]]
            foreach key {phase mode current total rows prepared_channels message} {if {[dict exists $event $key]} {dict set visible $key [dict get $event $key]}}
            if {[dict get $requests $operation cancel_reason] ne {}} {dict set visible mode indeterminate;dict set visible message {Cancelling Acquisition and recovering owned resources}}
            acquisitionHandlerProgressCallback [dict get $request module] $visible
            if {$uiRequest eq $operation} {_acquisitionManagedUiProgress $visible}
        }
    }
    dict set requests $operation timer [after 50 [list ::GX::_acquisitionManagedTick $operation]]
}
proc ::GX::_acquisitionManagedCommittedCleanly {request response} {
    if {![dict get $response ok]} {return 0}
    set result [dict get $response result]
    if {[dict get $result status] ne {completed}} {return 0}
    if {[dict exists $request items]} {
        if {[_acquisitionManagedCompletion $request] ne $result} {return 0}
        set index -1
        foreach row [dict get $result rows] {
            set child [_acquisitionManagedItem $request [incr index]]
            if {![_acquisitionManagedCommittedCleanly $child [dict create ok 1 result $row]]} {return 0}
        }
        return 1
    }
    set preparation [datasetPublicationV2DictDefault $request prepared_resource_receipt {}]
    if {$preparation ne {} && [file exists $preparation]} {return 0}
    set receipt [_acquisitionManagedCompletion $request]
    foreach key {operation_id session module_id status dataset_ids} {
        if {[dict get $receipt $key] ne [dict get $result $key]} {return 0}
    }
    set progress [_acquisitionManagedRead [dict get $request progress]]
    if {$progress eq {} || [dict get $progress operation_id] ne [dict get $request operation_id] ||
        [dict get $progress phase] ne {commit}} {return 0}
    # The worker replies after the durable commit. Any remaining journal or
    # owned staging object still requires the regular locked recovery path.
    set journal [file join [dict get $request session] metadata .dataset_transactions]
    if {[glob -nocomplain -directory $journal txn-* stage-*] ne {}} {return 0}
    set paths [dict get $progress staging]
    foreach allocation [dict get $progress publication_resources] {lappend paths [dict get $allocation path]}
    foreach path $paths {
        if {![catch {file lstat $path stat} reason options] ||
            [lrange [dict get $options -errorcode] 0 1] ne {POSIX ENOENT}} {return 0}
    }
    return 1
}
proc ::GX::_acquisitionManagedDone {operation response} {
    variable ::GX::AcquisitionManaged::requests
    if {![dict exists $requests $operation]} return
    set context [dict get $requests $operation]
    if {[dict get $context timer] ne {}} {after cancel [dict get $context timer]}
    dict set requests $operation response $response
    set request [dict get $context request]
    if {![catch {_acquisitionManagedCommittedCleanly $request $response} clean] && $clean} {
        _acquisitionManagedRecovered $operation $response
        return
    }
    dict set requests $operation phase recovering
    dict set request operation recover
    set path [file join [dict get [dict get $context allocation] path] recover.tcldict]
    _acquisitionManagedAtomic $path $request
    set progress [dict create state running phase recovery mode indeterminate message {Reconciling Acquisition transaction and owned resources}]
    acquisitionHandlerProgressCallback [dict get $request module] $progress
    if {$::GX::AcquisitionManaged::uiRequest eq $operation} {_acquisitionManagedUiProgress $progress}
    set command [list [runtimeToolRequired python] -B [file join $::GX::scriptDir core python acquisition_worker_envelope.py] bootstrap --framework $::GX::scriptDir --request $path]
    if {[catch {scriptJobAsync $command {} [list ::GX::_acquisitionManagedRecovered $operation] [dict create timeout_ms 120000 max_bytes [_acquisitionManagedReplyBudget $request] process_group 1 ui_lifetime 0 label {Acquisition recovery}]} reason]} {_acquisitionManagedRecovered $operation [dict create ok 0 error $reason]}
}
proc ::GX::_acquisitionManagedRecovered {operation response} {
    variable ::GX::AcquisitionManaged::requests
    if {![dict exists $requests $operation]} return
    set context [dict get $requests $operation];set request [dict get $context request]
    if {![dict get $response ok]} {
        dict set requests $operation phase recovery_failed
        dict set response recovery_required 1
        acquisitionHandlerProgressCallback [dict get $request module] [dict create state failed phase recovery message {Acquisition recovery requires review; Session remains protected}]
    } else {
        set result [dict get $response result]
        dict set requests $operation phase finished
        if {[dict get $result status] eq {completed}} {
            dict set result request_id [dict get $context request_id]
            if {[dict get $context cancel_reason] ne {} && ![dict exists $result rows]} {dict set result diagnostic {The transaction completed before cancellation took effect}}
            set response [dict create ok 1 result $result]
        } elseif {[dict get $context cancel_reason] ne {}} {
            set response [dict create ok 1 result [dict replace $result diagnostic [dict get $context cancel_reason]]]
        } else {
            set original [dict get $context response]
            set error [datasetPublicationV2DictDefault $original error {Acquisition ended without an authoritative committed receipt}]
            set response [dict create ok 0 error $error recovered 1]
        }
        set session [dict get $request session]
        set selected [expr {$::GX::currentSession ne {} && [file normalize $::GX::currentSession] eq $session &&
            [interactiveDocumentSessionToken] eq [dict get $request session_token]}]
        # Refresh the host once per batch, after every durable source result
        # has been collected. Failed refreshes cannot change commit status.
        if {$selected && [dict get $response ok] && [dict get $response result status] eq {completed} &&
            [llength [dict get $response result dataset_ids]]} {
            if {[llength [info commands winfo]] && ![catch {
                _acquisitionManagedStartRegistryRefresh $operation $session $response
            }]} {return}
            if {[catch {loadDatasetRegistry $session} reason]} {
                guiLog "Acquisition committed. Cannot refresh Dataset Browser: $reason"
            }
        }
        return [_acquisitionManagedDisposeRequest $operation $response]
    }
    if {[dict get $context callback] ne {}} {uplevel #0 [list {*}[dict get $context callback] $response]}
}
proc ::GX::_acquisitionManagedStartRegistryRefresh {operation session response} {
    variable ::GX::AcquisitionManaged::requests
    if {[info commands ::GX::ScientificRead::guardSynchronous] ne {}} {::GX::ScientificRead::guardSynchronous $session}
    set worker [list | [runtimeToolRequired python] -u \
        [file join $::GX::scriptDir core python dataset_authority.py] $session --qualify-read]
    set channel [open $worker r+]
    try {
        fconfigure $channel -blocking 0 -encoding utf-8 -translation lf -buffering line
        fileevent $channel readable [list ::GX::_acquisitionManagedRegistryReady $operation $session $response $channel]
    } on error {reason options} {
        catch {close $channel}
        return -options $options $reason
    }
    dict set requests $operation phase refreshing
}
proc ::GX::_acquisitionManagedRegistryReady {operation session response channel} {
    variable ::GX::AcquisitionManaged::requests
    set received [gets $channel ready]
    if {$received<0 && ![eof $channel]} return
    fileevent $channel readable {}
    set selected 0
    if {[dict exists $requests $operation]} {
        set request [dict get $requests $operation request]
        set selected [expr {$::GX::currentSession ne {} && [file normalize $::GX::currentSession] eq $session &&
            [interactiveDocumentSessionToken] eq [dict get $request session_token]}]
        dict set requests $operation phase finished
    }
    set reason {}
    if {$selected && $ready eq {OK}} {
        set ::GX::datasetAuthorityReadyRegistry [list $session $channel]
        if {[catch {datasetAuthorityTransaction $session ::GX::loadDatasetRegistry $session} failure]} {set reason $failure}
        if {[info exists ::GX::datasetAuthorityReadyRegistry]} {
            unset ::GX::datasetAuthorityReadyRegistry
        } else {
            set channel {}
        }
    } elseif {$selected} {
        set reason {Cannot acquire/recover the Dataset authority}
    }
    if {$channel ne {}} {catch {close $channel}}
    if {$reason ne {}} {guiLog "Acquisition committed. Cannot refresh Dataset Browser: $reason"}
    if {[dict exists $requests $operation]} {_acquisitionManagedDisposeRequest $operation $response}
}
proc ::GX::_acquisitionManagedDisposeRequest {operation response} {
    variable ::GX::AcquisitionManaged::requests
    set context [dict get $requests $operation]
    # The host remains the control allocation's Resource owner. Release it
    # after the final committed results and new Registry have been consumed.
    set resource [dict get $context allocation id]
    set channel [dict get $context presentation_channel]
    if {$channel ne {}} {catch {close $channel}}
    dict unset requests $operation
    if {[catch {resourceManagementAsync retire_acquisition [list resource_id $resource] ::GX::_acquisitionManagedResourceCleaned}]} {
        guiLog {Acquisition temporary resource cleanup remains available in Resource Management}
    }
    if {[dict get $context callback] ne {}} {uplevel #0 [list {*}[dict get $context callback] $response]}
}
proc ::GX::_acquisitionManagedResourceCleaned {code output} {
    if {$code || ![dict exists $output result] || [dict get $output result] ni {removed already_removed}} {
        guiLog {Acquisition temporary resource cleanup remains available in Resource Management}
    }
}

proc ::GX::_acquisitionManagedUiBusy {busy} {
    variable ui
    variable ::GX::AcquisitionManaged::disabled
    if {![llength [info commands winfo]]} return
    if {$busy} {
        set heading .top.nb.acq.heading
        if {[winfo exists $heading] && ![winfo exists $heading.managed]} {
            ttk::frame $heading.managed -padding {0 4}
            ttk::label $heading.managed.label -textvariable ::GX::AcquisitionManaged::uiMessage -wraplength 850
            ttk::progressbar $heading.managed.progress -mode indeterminate
            ttk::button $heading.managed.cancel -text {Cancel import} -command ::GX::stopCurrent
            grid $heading.managed.label -row 0 -column 0 -columnspan 2 -sticky ew
            grid $heading.managed.progress -row 1 -column 0 -sticky ew -padx {0 6}
            grid $heading.managed.cancel -row 1 -column 1 -sticky e
            grid columnconfigure $heading.managed 0 -weight 1
            pack $heading.managed -fill x
            bind $heading.managed <Configure> {%W.label configure -wraplength [expr {max(200,%w-12)}]}
        }
        set ::GX::AcquisitionManaged::uiMessage {Preparing Acquisition…}
        set disabled {}
        set queue {}
        if {[winfo exists .top.nb.acq]} {lappend queue .top.nb.acq}
        foreach key {startButton analysisStart runAllButton} {if {[info exists ui($key)] && [winfo exists $ui($key)]} {lappend queue $ui($key)}}
        while {[llength $queue]} {
            set widget [lindex $queue 0];set queue [lrange $queue 1 end]
            lappend queue {*}[winfo children $widget]
            if {[winfo class $widget] in {TButton TEntry TCombobox TCheckbutton TSpinbox}} {dict set disabled $widget [$widget state];$widget state disabled}
        }
    } elseif {[info exists disabled]} {
        dict for {widget state} $disabled {if {[winfo exists $widget]} {$widget state !disabled;if {{disabled} in $state} {$widget state disabled}}}
        set disabled {}
    }
    set panel .top.nb.acq.heading.managed
    if {[winfo exists $panel]} {
        $panel.cancel state [expr {$busy?{!disabled}:{disabled}}]
        if {$busy} {
            grid $panel.progress;grid $panel.cancel
            $panel.progress configure -mode indeterminate;$panel.progress start 80
        } else {
            # Completion/cleanup already ended before this UI-only branch.
            # Keep the final message and row diagnostics, release idle chrome.
            $panel.progress stop;grid remove $panel.progress;grid remove $panel.cancel
        }
    }
    if {[info exists ui(stopButton)] && [winfo exists $ui(stopButton)]} {$ui(stopButton) configure -state [expr {$busy?{normal}:{disabled}}]}
}
proc ::GX::_acquisitionManagedUiProgress {event} {
    if {![llength [info commands winfo]] || ![winfo exists .top.nb.acq.heading.managed]} return
    set panel .top.nb.acq.heading.managed
    set ::GX::AcquisitionManaged::uiMessage [dict get $event message]
    $panel.progress stop
    if {[datasetPublicationV2DictDefault $event mode indeterminate] eq {determinate} && [dict exists $event total] && [dict get $event total]>0} {
        $panel.progress configure -mode determinate -maximum [dict get $event total] -value [dict get $event current]
    } else {$panel.progress configure -mode indeterminate;$panel.progress start 80}
}
proc ::GX::_acquisitionManagedGuiSessionValid {} {
    variable ::GX::AcquisitionManaged::queueState
    expr {$::GX::currentSession ne {} && [file normalize $::GX::currentSession] eq [dict get $queueState session] && [interactiveDocumentSessionToken] eq [dict get $queueState session_token]}
}
proc ::GX::_acquisitionManagedGuiNext {} {
    variable ::GX::AcquisitionManaged::queueState
    variable ::GX::AcquisitionManaged::uiRequest
    if {![_acquisitionManagedGuiSessionValid] || $::GX::acquisitionHandlerCancelFlag || ![llength [dict get $queueState pending]]} {
        _acquisitionManagedGuiFinish
        return
    }
    set pending [dict get $queueState pending]
    set module [dict get $queueState module]
    set session [dict get $queueState session]
    # Document review may depend on the result of earlier items. Such imports
    # retain per-source setup and review. Bound only a single transport packet.
    if {[acquisitionHandlerSectionField $module review_options_proc {}] eq {}} {
        set window {};set bytes 0
        foreach plan $pending {
            incr bytes [string bytelength $plan]
            if {$bytes>750000 || [llength $window]>=32} break
            lappend window $plan
        }
        if {[llength $window]>1 && ![catch {
            set started [_acquisitionManagedStart $module $session $window ::GX::_acquisitionManagedGuiDone]
        }]} {
            dict set queueState current $window
            dict set queueState pending [lrange $pending [llength $window] end]
            set uiRequest [dict get $started operation_id]
            return
        }
    }
    set plan [lindex $pending 0]
    dict set queueState pending [lrange $pending 1 end]
    dict set queueState current [list $plan]
    if {[catch {
        set started [acquisitionHandlerImportSourcesAsync $module $session [dict get $plan sources] [dict get $plan dataset_id] [dict get $plan contract] [dict get $plan variables] {} ::GX::_acquisitionManagedGuiDone]
        set uiRequest [dict get $started operation_id]
    } reason]} {
        _acquisitionManagedGuiDone [dict create ok 0 error $reason]
    }
}
proc ::GX::_acquisitionManagedGuiDone {response} {
    variable ::GX::AcquisitionManaged::queueState
    variable ::GX::AcquisitionManaged::uiRequest
    set plans [dict get $queueState current]
    if {[dict get $response ok] && [dict exists $response result rows]} {
        foreach plan $plans row [dict get $response result rows] {
            if {[dict get $row status] eq {skipped}} {
                dict incr queueState skipped
                continue
            }
            _acquisitionManagedGuiRecord $plan [dict create ok 1 result $row]
        }
    } else {
        foreach plan $plans {_acquisitionManagedGuiRecord $plan $response}
    }
    if {[dict exists $response recovery_required] && [dict get $response recovery_required]} {
        dict incr queueState skipped [llength [dict get $queueState pending]]
        dict set queueState pending {}
        dict set queueState recovery_required 1
    }
    set uiRequest {}
    after 1 ::GX::_acquisitionManagedGuiNext
}
proc ::GX::_acquisitionManagedGuiRecord {plan response} {
    variable ::GX::AcquisitionManaged::queueState
    set valid [_acquisitionManagedGuiSessionValid]
    set state [expr {[dict get $response ok] ? [dict get $response result status] : {failed}}]
    if {$state eq {completed}} {
        set ids [dict get $response result dataset_ids]
        set message "Imported Dataset(s): [join $ids {, }]"
        dict incr queueState completed
    } else {
        set message [expr {[dict get $response ok] ? [datasetPublicationV2DictDefault [dict get $response result] diagnostic {Acquisition did not complete}] : [dict get $response error]}]
        if {$state eq {cancelled}} {set ::GX::acquisitionHandlerCancelFlag 1} else {dict incr queueState failed}
    }
    dict lappend queueState results [dict create row [dict get $plan row] status $state message $message]
    if {$valid && [dict get $plan row]>0} {
        set row [dict get $plan row]
        if {[info exists ::GX::genericCsvBatch($row,path)] && [info exists ::GX::genericCsvBatch($row,dataset_id)] && [file normalize $::GX::genericCsvBatch($row,path)] eq [dict get $plan source] && $::GX::genericCsvBatch($row,dataset_id) eq [dict get $plan dataset_id]} {
            genericCsvBatchRecord $row [expr {$state eq {completed}?{Imported}:($state eq {cancelled}?{Cancelled}:{Failed})}] $message
        }
    }
}
proc ::GX::_acquisitionManagedGuiFinish {} {
    variable ::GX::AcquisitionManaged::queueState
    variable ::GX::AcquisitionManaged::uiRequest
    set valid [_acquisitionManagedGuiSessionValid]
    set cancelled $::GX::acquisitionHandlerCancelFlag
    set success [expr {!$cancelled && ![dict get $queueState failed]}]
    set module [dict get $queueState module]
    set completed [dict get $queueState completed]
    set failed [dict get $queueState failed]
    set ::GX::acquisitionHandlerBatchLastReport [dict create summary [dict create imported $completed failed $failed skipped [expr {[dict get $queueState skipped]+[llength [dict get $queueState pending]]}]] rows [dict get $queueState results] session [dict get $queueState session]]
    set uiRequest {};set ::GX::acquisitionHandlerAsyncActive 0;set ::GX::acquisitionHandlerCancelFlag 0
    _acquisitionManagedUiBusy 0
    if {$valid} {
        if {[dict get $queueState batch] && [info exists ::GX::interactiveImportQueue] && $::GX::interactiveImportQueue} {importQueuePruneSuccessful 0}
        set refresh {genericCsvBatchRender refreshResults refreshAnalysisStatus refreshGraphs refreshNativeVariablesGui refreshDatasetInspectionChoices updateSessionUi refreshCsvPreview refreshManifestPreview}
        if {$completed>0} {set refresh [linsert $refresh 0 _acquisitionManagedPersistCurrentManifest]}
        after 1 [list ::GX::_acquisitionManagedUiRefresh [dict get $queueState session] [dict get $queueState session_token] $refresh]
    }
    set state [expr {$cancelled?{cancelled}:($success?{completed}:{failed})}]
    acquisitionHandlerProgressCallback $module [dict create state $state mode determinate current 1 total 1 message "Acquisition $state — $completed imported, $failed failed"]
    _acquisitionManagedUiProgress [dict create state $state mode determinate current 1 total 1 message "Acquisition $state — $completed imported, $failed failed"]
    if {[info exists ::GX::runAllPending] && $::GX::runAllPending} {
        set ::GX::runAllPending 0
        if {$success && $valid} {after 100 ::GX::startAnalysis}
    }
}
# No Dataset lock is held here: the owned request and recovery have ended.
# Yield between existing normal projection owners rather than making one long
# completion callback. Each step retains the reviewed Session identity guard.
proc ::GX::_acquisitionManagedPersistCurrentManifest {} {writeManifest [file join $::GX::currentSession metadata manifest.ini] 1}
proc ::GX::_acquisitionManagedUiRefresh {session token commands} {
    if {$::GX::currentSession eq {} || [file normalize $::GX::currentSession] ne $session || [interactiveDocumentSessionToken] ne $token || [acquisitionHandlerAuthorityBusy $session] || ![llength $commands]} return
    if {[catch {::GX::[lindex $commands 0]} reason]} {guiLog "Acquisition view update [lindex $commands 0]: [string range $reason 0 511]"}
    if {[llength $commands]>1} {after 1 [list ::GX::_acquisitionManagedUiRefresh $session $token [lrange $commands 1 end]]}
}
proc ::GX::acquisitionHandlerStartManaged {module {currentOnly 0}} {
    variable cfg
    variable currentSession
    variable ::GX::AcquisitionManaged::queueState
    if {$::GX::acquisitionHandlerAsyncActive} {error {An Acquisition request is already active}}
    set batch [expr {[info exists ::GX::genericCsvBatchEnabled] && $::GX::genericCsvBatchEnabled && [acquisitionHandlerModuleSupportsBatch $module]}]
    if {$currentOnly} {
        if {$currentSession eq {} || ![file isdirectory $currentSession]} {error {Create or open the intended Session before importing}}
        set session [file normalize $currentSession]
    } else {
        set cfg(session_mode) [expr {$batch?{analysis_only}:{measurement}}]
        set session [makeSession]
    }
    set plans {}
    if {$batch} {
        set rows [expr {$currentOnly ? [genericCsvBatchPendingEnabledRows] : [genericCsvBatchEnabledRows]}]
        if {![llength $rows]} {return $session}
        genericCsvBatchPreflightRows $rows $session
        foreach row $rows {
            set source [file normalize $::GX::genericCsvBatch($row,path)]
            set sources [expr {[info exists ::GX::genericCsvBatch($row,source_paths)] && [llength $::GX::genericCsvBatch($row,source_paths)] ? $::GX::genericCsvBatch($row,source_paths) : [list $source]}]
            lappend plans [dict create row $row source $source sources $sources dataset_id $::GX::genericCsvBatch($row,dataset_id) contract [genericCsvBatchResolvedContract $row] variables [acquisitionHandlerBatchVariableMap $row]]
        }
    } else {
        if {$cfg(input_csv) eq {} || ![file isfile $cfg(input_csv)]} {error {Select an acquisition source}}
        set inspection [acquisitionHandlerInspect $module $cfg(input_csv)]
        if {$::GX::sourceVarCount==0} {acquisitionHandlerSeedVariables $inspection}
        lappend plans [dict create row 0 source [file normalize $cfg(input_csv)] sources [list [file normalize $cfg(input_csv)]] dataset_id [acquisitionHandlerDefaultDatasetId $module] contract [acquisitionHandlerDefaultContract $module] variables [acquisitionHandlerVariableMap]]
    }
    set queueState [dict create module $module session $session session_token [interactiveDocumentSessionToken] pending $plans batch $batch completed 0 failed 0 skipped 0 results {}]
    set ::GX::acquisitionHandlerAsyncActive 1;set ::GX::acquisitionHandlerCancelFlag 0
    _acquisitionManagedUiBusy 1
    _acquisitionManagedGuiNext
    return $session
}
# Only GUI-facing wrappers opt into managed requests. Public Sync operations
# and existing cooperative handlers keep their accepted return/dispatch paths.
rename ::GX::acquisitionHandlerStartPlugin ::GX::acquisitionHandlerStartPlugin_before_managed_request
proc ::GX::acquisitionHandlerStartPlugin {module} {
    set hid [acquisitionHandlerLoadModule $module]
    if {[acquisitionHandlerHasCapability $hid managed_request]} {
        if {[catch {acquisitionHandlerStartManaged $module} reason]} {tk_messageBox -icon error -title {Acquisition} -message $reason}
        return
    }
    tailcall ::GX::acquisitionHandlerStartPlugin_before_managed_request $module
}
rename ::GX::genericCsvBatchImportIntoCurrentSession ::GX::genericCsvBatchImportIntoCurrentSession_before_managed_request
proc ::GX::genericCsvBatchImportIntoCurrentSession {} {
    if {[acquisitionHandlerCurrentModuleIsPlugin] && [acquisitionHandlerHasCapability [acquisitionHandlerLoadModule $::GX::cfg(acquisition_module)] managed_request]} {
        if {[catch {acquisitionHandlerStartManaged $::GX::cfg(acquisition_module) 1} reason]} {tk_messageBox -icon error -title {Import Datasets} -message $reason}
        return
    }
    tailcall ::GX::genericCsvBatchImportIntoCurrentSession_before_managed_request
}
