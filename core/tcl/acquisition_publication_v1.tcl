# SPDX-License-Identifier: GPL-3.0-or-later
# Narrow acquisition staging -> existing Publication v2 numeric writer adapter.
# Staged little-endian arrays are standard binary transport, never canonical
# Datasets. Only Publication chooses storage, validates schema and commits SHA.
proc ::GX::_acquisitionPreparedIds {value} {
    # Native typed arrays decode to Tcl lists; canonical Registry IDs use ';'.
    if {[llength $value]>1 && [string first {;} $value]<0 && [string first , $value]<0} {return $value}
    return [datasetSchemaV3SplitIds $value]
}
proc ::GX::_acquisitionVolatileNumericRoot {session allocation} {
    if {![datasetAuthorityActive $session] || [dict get $allocation allocation_medium] ne {memory} ||
        [dict get $allocation owner_pid] != [pid] || [dict get $allocation session] ne $session ||
        [dict get $allocation subsystem] ne {acquisition_publication} || ![dict get $allocation managed] ||
        [dict get $allocation path] ne [dict get $allocation envelope]} {error {Volatile Acquisition workspace is not owned by this request}}
    set path [dict get $allocation path]
    set tracked [dict create id [dict get $allocation id] path [file normalize $path]]
    if {$tracked ni [datasetPublicationV2DictDefault $::GX::AcquisitionManaged::worker publication_resources {}]} {
        error {Volatile Acquisition workspace is missing from request recovery custody}
    }
    file lstat $path st
    if {[list $st(dev) $st(ino)] ne [dict get $allocation identity] || $st(type) ne {directory}} {
        error {Volatile Acquisition workspace identity changed}
    }
    set root [file join $path arrays]
    if {[file type $root] ne {directory}} {error {Volatile Acquisition buffer directory is unavailable}}
    return $root
}
proc ::GX::acquisitionPreparedPublicationsPreflight {moduleId session outputDir declarations {volatile {}}} {
    if {$volatile ne {} && $outputDir ne [_acquisitionVolatileNumericRoot $session $volatile]} {
        error {Volatile Acquisition buffer directory does not match the admitted workspace}
    }
    if {[llength $declarations]<1 || [llength $declarations]>64} {error {Acquisition must prepare 1..64 actual numeric Datasets}}
    set result {};set definitions {};set ids {}
    set declared [splitList [moduleField $moduleId output_datasets {}]]
    foreach item $declarations {
        if {[lsort [dict keys $item]] ni {{definition row_count variables} {definition dimensions row_count variables}}} {error {Prepared Acquisition requires definition, row_count, variables and optional explicit dimensions}}
        set definition [dict get $item definition]
        # Prepared arrays carry exact dtypes. Use the existing storage policy's
        # capability negotiation, including for small known-size outputs.
        dict set definition capabilities_required [lsort -unique [concat typed_numeric [datasetPublicationV2DictDefault $definition capabilities_required {}]]]
        set id [datasetPublicationV2ValidateId dataset [dict get $definition dataset_id]]
        if {$id in $ids} {error {Duplicate prepared Acquisition Dataset ID}}
        lappend ids $id
        if {[dict get $definition contract] ni $declared} {error {Prepared Acquisition output contract is not declared by the producer}}
        if {[dict exists $definition publication_module] && [dict get $definition publication_module] ne $moduleId} {error {Prepared Acquisition cannot change its producer identity}}
        set rows [dict get $item row_count]
        if {![string is wideinteger -strict $rows] || $rows<1} {error {Prepared Acquisition requires a positive exact row count}}
        set explicit [dict exists $item dimensions]
        set dimensions [expr {$explicit?[dict get $item dimensions]:[dict create row $rows]}]
        if {[catch {dict size $dimensions}] || [dict size $dimensions]<1 || [dict size $dimensions]>16} {error {Prepared Acquisition requires 1..16 dimensions}}
        dict for {dim size} $dimensions {
            datasetPublicationV2ValidateId dimension $dim
            if {![string is wideinteger -strict $size] || $size<1 || $size>536870912} {error {Prepared dimensions require positive bounded integer sizes}}
        }
        set variables [dict get $item variables]
        set maxVariables [expr {[acquisitionHandlerHasCapability [acquisitionHandlerLoadModule $moduleId] wide_prepared_columns] ? 512 : 128}]
        if {[llength $variables]<1 || [llength $variables]>$maxVariables} {error "Prepared Acquisition requires 1..$maxVariables variables"}
        set prepared {};set variableIds {};set usedDimensions {};set actualRows 0;set totalBytes 0;set pins {}
        foreach variable $variables {
            if {[lsort [dict keys $variable]] ni {{path schema variable_id} {path schema sha256 variable_id}}} {error {Prepared Acquisition variable requires path, schema, variable_id and an optional integrity SHA}}
            set vid [datasetPublicationV2ValidateId variable [dict get $variable variable_id]]
            if {$vid in $variableIds} {error {Prepared Acquisition variable IDs must be unique}}
            lappend variableIds $vid
            set schema [dict get $variable schema]
            set dtype [datasetPublicationV2DictDefault $schema dtype {}]
            if {$dtype ni {float32 float64 int8 int16 int32 int64 uint8 uint16 uint32 uint64 bool}} {error {Prepared Acquisition requires a supported typed numeric dtype}}
            set width [datasetBinaryTransportWidth $dtype]
            if {$explicit} {
                set dimIds [_acquisitionPreparedIds [datasetPublicationV2DictDefault $schema dimension_ids {}]]
                if {[llength $dimIds]<1 || [llength $dimIds]>16 || [llength [lsort -unique $dimIds]]!=[llength $dimIds]} {error {Prepared Variable requires 1..16 unique dimension IDs}}
                set shape {}
                foreach dim $dimIds {
                    if {![dict exists $dimensions $dim]} {error {Prepared Variable references an undeclared dimension}}
                    lappend shape [dict get $dimensions $dim]
                }
            } else {set dimIds row;set shape [list $rows]}
            set count [datasetPublicationV2ElementCount $shape]
            set expected [expr {$count*$width}]
            if {$expected>536870912 && [llength $shape]!=1} {error {A shaped prepared variable exceeds the 512 MiB resource bound}}
            if {$expected>33554432 && [llength $shape]==1} {
                dict set definition capabilities_required [lsort -unique [concat range_write [dict get $definition capabilities_required]]]
            }
            set relative [dict get $variable path]
            if {$volatile eq {}} {
                lassign [acquisitionHandlerSafeDatasetPath $session $outputDir $relative] path unused
            } else {
                if {![regexp {^[A-Za-z0-9_][A-Za-z0-9_.-]*[.]bin$} $relative]} {
                    error {Volatile numeric buffer needs a local binary filename}
                }
                set path [file join $outputDir $relative]
                if {[file type $path] ne {file}} {error {Volatile numeric buffer must be a regular file}}
            }
            if {[file size $path]!=$expected} {error {Prepared Acquisition array byte length does not match its typed shape}}
            foreach {key expectedValue} [list variable_id $vid rank [llength $shape] dimension_ids $dimIds shape $shape] {
                if {[dict exists $schema $key]} {
                    set supplied [dict get $schema $key]
                    if {$key eq {shape}} {set supplied [datasetPublicationV2Shape $supplied]}
                    if {$key eq {dimension_ids}} {set supplied [_acquisitionPreparedIds $supplied]}
                    if {$supplied ne $expectedValue} {error "Prepared numeric schema contradicts '$key'"}
                }
                dict set schema $key $expectedValue
            }
            foreach key {dimension_ids coordinate_variable_ids component_ids} {
                if {[dict exists $schema $key]} {dict set schema $key [join [_acquisitionPreparedIds [dict get $schema $key]] {;}]}
            }
            if {[datasetPublicationV2DictDefault $schema order F] ne {F} || [datasetPublicationV2DictDefault $schema endian little] ne {little}} {error {Prepared numeric arrays require little-endian column-major values}}
            foreach dim $dimIds {if {$dim ni $usedDimensions} {lappend usedDimensions $dim}}
            set actualRows [expr {max($actualRows,[lindex $shape 0])}]
            incr totalBytes $expected
            if {[llength $shape]>1} {dict set definition capabilities_required [lsort -unique [concat multidimensional [dict get $definition capabilities_required]]]}
            set pin [datasetPublicationV2DictDefault $variable sha256 {}]
            if {$pin ne {}} {
                if {![regexp {^[0-9a-f]{64}$} $pin] || ([dict exists $pins $path] && [dict get $pins $path] ne $pin)} {
                    error {Prepared Acquisition array SHA differs from the sealed output}
                }
                dict set pins $path $pin
            }
            lappend prepared [dict create variable_id $vid schema $schema path $path dtype $dtype width $width shape $shape count $count byte_count $expected sha256 $pin]
        }
        set hashes [_acquisitionExactHashes [dict keys $pins]]
        dict for {path pin} $pins {
            if {[dict get $hashes $path] ne $pin} {error {Prepared Acquisition array SHA differs from the sealed output}}
        }
        if {[lsort $usedDimensions] ne [lsort [dict keys $dimensions]] || $rows!=$actualRows} {error {Prepared dimensions/row summary do not match the actual Variables}}
        if {[dict get $definition contract] eq {spectrum.scientific}} {
            set qualified [_acquisitionPreparedSpectrumValidate $definition $prepared]
            set definition [dict get $qualified definition];set prepared [dict get $qualified variables]
        }
        dict set definition expected_rows $rows
        dict set definition estimated_numeric_bytes $totalBytes
        lappend definitions $definition
        lappend result [dict create definition $definition row_count $rows dimensions $dimensions variables $prepared]
    }
    datasetPublicationV2BatchPreflight $session $moduleId $definitions
    return $result
}
proc ::GX::_acquisitionPreparedConsumables {session plans callbacks} {
    set root [datasetPublicationV2DictDefault $callbacks prepared_consumable_root {}]
    if {$root eq {}} {return {}}
    set root [file normalize $root]
    set transactionRoot [file normalize [file join $session .acquisition-txn]]
    set volatile [datasetPublicationV2DictDefault $callbacks volatile_workspace {}]
    if {$volatile ne {}} {
        if {$root ne [_acquisitionVolatileNumericRoot $session $volatile]} {
            error {Consumable buffers escaped CORE's volatile Acquisition staging root}
        }
    } elseif {[file tail $root] ne {datasets} || [file dirname [file dirname $root]] ne $transactionRoot ||
        ![regexp {^[A-Za-z0-9_.-]+-[0-9]+-[0-9]+$} [file tail [file dirname $root]]]} {
        error {Consumable buffers require CORE's owned Acquisition staging root}
    }
    set state {}
    foreach plan $plans {
        foreach variable [dict get $plan variables] {
            set path [file normalize [dict get $variable path]]
            if {[string first "$root/" "$path/"]!=0 || ![file isfile $path] || [file type $path] ne {file}} {error {Consumable prepared buffer escaped its admitted staging root}}
            if {[dict exists $state $path]} {dict incr state $path 1} else {dict set state $path 1}
        }
    }
    return $state
}
proc ::GX::_acquisitionPreparedConsumed {stateName path} {
    upvar 1 $stateName state
    if {$state eq {}} return
    set path [file normalize $path]
    if {![dict exists $state $path] || [dict get $state $path]<1} {error {Unknown or already consumed prepared buffer}}
    dict incr state $path -1
    if {[dict get $state $path]==0} {
        if {![file isfile $path] || [file type $path] ne {file}} {error {Consumable buffer changed before its final acknowledgement}}
        file delete -- $path
    }
}
proc ::GX::_acquisitionPreparedMayGroup {session plans} {
    if {[llength $plans]<2 || ![_datasetRegistryMetadataViewActive $session]} {return 0}
    # A producer may need a previously published output as an input.
    foreach plan $plans {
        set definition [dict get $plan definition]
        foreach key {source_dataset_ids expected_source_revisions} {
            if {[datasetPublicationV2DictDefault $definition $key {}] ne {}} {return 0}
        }
    }
    return 1
}
proc ::GX::_acquisitionManagedCloseWriterSeries {} {
    variable ::GX::AcquisitionManaged::writerSeries
    if {![info exists writerSeries] || $writerSeries eq {}} return
    set channel [lindex $writerSeries 0]
    set writerSeries {}
    catch {close $channel}
}
# Preserve each delegated file until its writer acknowledges the complete
# batch. Cancellation and write errors leave the transaction free to abort.
proc ::GX::_acquisitionPreparedFlushHdf5Writes {writer pendingName bytesName consumablesName completedName cancel} {
    upvar 1 $pendingName pending $bytesName pendingBytes $consumablesName consumables $completedName completed
    if {![llength $pending]} {return {}}
    try {
        if {$cancel ne {} && [acquisitionHandlerInvokeCallback $cancel]} {error {Acquisition cancelled during numeric payload transfer}}
        _datasetPublicationV2WriteHdf5Resources $writer [lmap entry $pending {lindex $entry 0}]
        foreach entry $pending {
            lassign $entry command path source sourceKey handoff
            if {$handoff eq {moved}} {
                dict unset consumables $sourceKey
            } else {
                _acquisitionPreparedConsumed consumables $source
            }
            incr completed
        }
        return [lindex [lindex $pending end] 0 0]
    } finally {
        foreach entry $pending {file delete -- [lindex $entry 1]}
        set pending {}
        set pendingBytes 0
    }
}

proc ::GX::acquisitionPublishPreparedSerial {moduleId session plans sourceProvenance {callbacks {}}} {
    if {![datasetAuthorityActive $session]} {error {Prepared Acquisition publication requires the existing outer Dataset authority transaction}}
    variable datasetPublicationWriter
    set grouped [_acquisitionPreparedMayGroup $session $plans]
    set auxiliary [datasetPublicationV2DictDefault $callbacks acquisition_auxiliary_registration {}]
    if {$auxiliary ne {} && !$grouped} {error {Combined Acquisition registration requires grouped numeric publication}}
    set provenance [datasetPublicationV2DictDefault $callbacks acquisition_registry_provenance {}]
    if {!($grouped || $provenance ne {}) || ![datasetPublicationV2DictDefault $callbacks registry_projected 0]} {
        loadDatasetRegistry $session
    }
    set sealed {}
    set consumables [_acquisitionPreparedConsumables $session $plans $callbacks]
    # Reserve room for the HDF5 conversion and staged parser jobs. The
    # existing transport's whole-buffer maximum still applies.
    set contiguousBudget [expr {min(536870912, 262144*[configurationGet acquisition.ram_mib])}]
    set ids {}
    set channel 0
    set totalVariables 0;foreach plan $plans {incr totalVariables [llength [dict get $plan variables]]}
    set completedVariables 0
    set volatile [datasetPublicationV2DictDefault $callbacks volatile_workspace {}]
    set allocation {}
    if {$volatile eq {}} {
        set allocation [resourceManagementAllocate acquisition_publication [dict create kind directory session $session lifetime computation]]
        set groupWorkspace [dict get $allocation path]
    } else {
        _acquisitionVolatileNumericRoot $session $volatile
        set groupWorkspace [file join [dict get $volatile path] publish]
        file mkdir $groupWorkspace
    }
    set hadScope [info exists ::env(GXTXT_BRIDGE_WORKSPACE)]
    if {$hadScope} {set previousScope $::env(GXTXT_BRIDGE_WORKSPACE)}
    set writer {}
    set writerSeries {}
    set sharedWriter [info exists ::GX::AcquisitionManaged::writerSeries]
    set localProfileSeries [expr {$grouped && ![info exists ::GX::AcquisitionManaged::profileSeries]}]
    try {
    if {$localProfileSeries} {set ::GX::AcquisitionManaged::profileSeries 1}
    if {$allocation ne {} && [llength [info commands ::GX::_acquisitionManagedResourceTrack]]} {_acquisitionManagedResourceTrack $allocation}
    if {$sharedWriter} {
        # Each item still closes and seals its own carriers before commit.
        if {$::GX::AcquisitionManaged::writerSeries eq {}} {
            set ::GX::AcquisitionManaged::writerSeries [_datasetPublicationV2Hdf5Start {--series}]
        }
        set writerSeries $::GX::AcquisitionManaged::writerSeries
    } elseif {$grouped} {
        set ::env(GXTXT_BRIDGE_WORKSPACE) $groupWorkspace
        set writerSeries [_datasetPublicationV2Hdf5Start {--series}]
    }
    foreach plan $plans {
        incr channel
        set progress [datasetPublicationV2DictDefault $callbacks progress_callback {}]
        set cancel [datasetPublicationV2DictDefault $callbacks cancel_callback {}]
        if {$cancel ne {} && [acquisitionHandlerInvokeCallback $cancel]} {error {Acquisition cancelled before numeric publication}}
        set definition [dict get $plan definition]
        acquisitionHandlerInvokeCallback $progress [dict create phase publication mode determinate current $completedVariables total $totalVariables prepared_channels [expr {$channel-1}] message "Publishing channel $channel / [llength $plans]"]
        set metadata [datasetPublicationV2DictDefault $definition structured_metadata {}]
        dict for {key value} $sourceProvenance {
            if {[dict exists $metadata $key] && [dict get $metadata $key] ne $value} {error "Conflicting pinned Library source field '$key'"}
            dict set metadata $key $value
        }
        dict set definition structured_metadata $metadata
        set publication [datasetPublicationV2Prepare $session $moduleId $definition]
        set workspace [expr {$grouped ? $groupWorkspace : [file join $groupWorkspace [format channel-%04d $channel]]}]
        file mkdir $workspace
        set pendingWrites {}
        set pendingBytes 0
        try {
            # Reuse the already public managed binary lane. No numeric values
            # cross the Tcl/Base64 control channel and no HDF5 writer is cloned.
            set ::env(GXTXT_BRIDGE_WORKSPACE) $workspace
            # The journal owns each partial carrier. The grouped Acquisition
            # already has one protected Resource allocation and staging receipt.
            if {$writerSeries ne {}} {
                set writer [_datasetPublicationV2OpenWriter $publication 0 $writerSeries]
            } else {
                set writer [datasetPublicationV2OpenWriter $publication]
            }
            if {![datasetPublicationV2DictDefault [datasetPublicationV2WriterCapabilities $writer] managed_binary_write 0]} {error {Prepared numeric Acquisition requires a CORE managed-binary writer; choose HDF5}}
            dict for {dim size} [dict get $plan dimensions] {datasetPublicationV2DeclareDimension $writer $dim $size}
            set variables [dict get $plan variables]
            set batch [expr {$datasetPublicationWriter($writer,provider) eq {hdf5} && [llength $variables]>1}]
            if {$batch} {
                for {set begin 0} {$begin<[llength $variables]} {incr begin 32} {
                    if {$cancel ne {} && [acquisitionHandlerInvokeCallback $cancel]} {error {Acquisition cancelled during numeric publication}}
                    _datasetPublicationV2DeclareHdf5Variables $writer [lrange $variables $begin [expr {$begin+31}]]
                }
            } else {
                foreach variable $variables {
                    if {$cancel ne {} && [acquisitionHandlerInvokeCallback $cancel]} {error {Acquisition cancelled during numeric publication}}
                    datasetPublicationV2DeclareVariable $writer [dict get $variable variable_id] [dict get $variable schema]
                }
            }
            # Bound how much prepared payload can await an acknowledgement.
            # Large or pinned variables retain their existing handling.
            set batchBytes 2097152
            set serial 0
            foreach variable $variables {
                if {$cancel ne {} && [acquisitionHandlerInvokeCallback $cancel]} {error {Acquisition cancelled during numeric payload transfer}}
                set name [format %032x.bin [incr serial]]
                set path [file join $workspace $name]
                set pin [datasetPublicationV2DictDefault $variable sha256 {}]
                if {$pin ne {} && [sha256File [dict get $variable path]] ne $pin} {error {Prepared numeric array changed after admission}}
                set expected [dict get $variable byte_count]
                set shape [dict get $variable shape]
                set vid [dict get $variable variable_id]
                set source [dict get $variable path]
                set ranged [expr {$expected>33554432 && [llength $shape]==1}]
                set queue [expr {$batch && $pin eq {} && $expected<=$batchBytes}]
                if {[llength $pendingWrites] &&
                    (!$queue || [llength $pendingWrites]>=32 || $pendingBytes+$expected>$batchBytes)} {
                    set written [_acquisitionPreparedFlushHdf5Writes $writer pendingWrites pendingBytes consumables completedVariables $cancel]
                    acquisitionHandlerInvokeCallback $progress [dict create phase publication mode determinate current $completedVariables total $totalVariables message "Publishing channel $channel / [llength $plans]: $written"]
                }
                set retained 0
                set handoff copy
                set sourceKey [file normalize $source]
                # The parser has stopped. Within the same volatile Resource,
                # transfer a uniquely consumed buffer by rename so recovery
                # never encounters a second link from an interrupted write.
                if {$consumables ne {} && (!$ranged || $expected<=$contiguousBudget) && [file type $source] eq {file}} {
                    file stat $source owner
                    if {$owner(nlink)==1} {
                        if {$volatile ne {}} {
                            if {[dict get $consumables $sourceKey]==1 && ![catch {file rename -- $source $path}]} {set handoff moved}
                        } elseif {![catch {file link -hard $path $source}]} {
                            set handoff linked
                        }
                    }
                }
                try {
                    if {$ranged && $handoff eq {copy}} {
                        _acquisitionPreparedWriteRanges $writer $variable $workspace $name $cancel
                        if {$pin ne {} && [sha256File $source] ne $pin} {error {Prepared numeric array SHA changed during range publication}}
                    } else {
                        if {$handoff eq {copy}} {file copy -- $source $path}
                        if {[file size $path]!=$expected} {error {Prepared numeric array changed during publication}}
                        if {$pin ne {} && ([sha256File $path] ne $pin || ($handoff eq {copy} && [sha256File $source] ne $pin))} {
                            error {Prepared numeric array SHA changed during publication}
                        }
                        set resource [dict create version 2 dtype [dict get $variable dtype] endian little order F shape [join $shape {;}] count [dict get $variable count] byte_count $expected resource_id $name resource_root $workspace]
                        set payload [dict create __gxtxt_binary_resource 1 shape $shape resource $resource]
                        if {$queue} {
                            lappend pendingWrites [list [list $vid $shape $payload] $path $source $sourceKey $handoff]
                            incr pendingBytes $expected
                            set retained 1
                            continue
                        }
                        datasetPublicationV2WriteVariable $writer $vid $payload $shape
                        if {$pin ne {} && $handoff ne {copy}} {
                            set original [expr {$handoff eq {moved} ? $path : $source}]
                            if {[sha256File $original] ne $pin} {error {Prepared numeric array SHA changed during publication}}
                        }
                    }
                    if {$handoff eq {moved}} {
                        dict unset consumables $sourceKey
                    } else {
                        _acquisitionPreparedConsumed consumables $source
                    }
                    incr completedVariables
                    acquisitionHandlerInvokeCallback $progress [dict create phase publication mode determinate current $completedVariables total $totalVariables message "Publishing channel $channel / [llength $plans]: [dict get $variable variable_id]"]
                } finally {
                    if {!$retained} {file delete -- $path}
                }
            }
            if {[llength $pendingWrites]} {
                _acquisitionPreparedFlushHdf5Writes $writer pendingWrites pendingBytes consumables completedVariables $cancel
            }
            acquisitionHandlerInvokeCallback $progress [dict create phase finalization mode indeterminate message "Validating and finalizing channel $channel / [llength $plans]"]
            if {$cancel ne {} && [acquisitionHandlerInvokeCallback $cancel]} {error {Acquisition cancelled before finalization}}
            if {$grouped} {
                lappend sealed [_datasetPublicationV2Seal $writer]
            } else {
                if {$provenance eq {}} {
                    set result [datasetPublicationV2Finalize $writer]
                } else {
                    set result [_datasetPublicationV2Commit {*}[_datasetPublicationV2Seal $writer] $provenance]
                }
                lappend ids [dict get $result dataset_id]
            }
            set writer {}
            acquisitionHandlerInvokeCallback $progress [dict create phase publication mode determinate current $completedVariables total $totalVariables prepared_channels $channel message "Validated channel $channel / [llength $plans]; Group commit pending"]
        } finally {
            if {$writer ne {}} {catch {datasetPublicationV2Abort $writer};set writer {}}
            foreach entry $pendingWrites {file delete -- [lindex $entry 1]}
        }
    }
    if {$grouped} {
        if {!$sharedWriter} {
            set transport [lindex $writerSeries 0]
            puts $transport QUIT
            flush $transport
            datasetPublicationV2Hdf5Read $transport
            close $transport
            set writerSeries {}
        }
        if {$cancel ne {} && [acquisitionHandlerInvokeCallback $cancel]} {error {Acquisition cancelled before grouped publication}}
        set ids [_datasetPublicationV2CommitNumericCreates $session $sealed $provenance $auxiliary]
    }
    } on error {message options} {
        foreach item $sealed {catch {datasetPublicationV2Abort [lindex $item 0]}}
        if {$sharedWriter} {_acquisitionManagedCloseWriterSeries}
        return -options $options $message
    } finally {
        if {!$sharedWriter && $writerSeries ne {}} {catch {close [lindex $writerSeries 0]}}
        if {$localProfileSeries} {
            _hdf5ProfileSeriesStop
            unset ::GX::AcquisitionManaged::profileSeries
        }
        if {$hadScope} {set ::env(GXTXT_BRIDGE_WORKSPACE) $previousScope} else {unset -nocomplain ::env(GXTXT_BRIDGE_WORKSPACE)}
        if {$allocation ne {}} {
            resourceManagementCall retire_acquisition resource_id [dict get $allocation id]
        }
    }
    return $ids
}

proc ::GX::_acquisitionPreparedWriteRanges {writer variable workspace name cancel} {
    set width [dict get $variable width]
    set count [dict get $variable count]
    set path [file join $workspace $name]
    set input [open [dict get $variable path] rb]
    try {
        fconfigure $input -buffersize 1048576
        for {set at 0} {$at<$count} {incr at $length} {
            if {$cancel ne {} && [acquisitionHandlerInvokeCallback $cancel]} {error {Acquisition cancelled during numeric range publication}}
            set length [expr {min(8388608/$width,$count-$at)}]
            set bytes [expr {$length*$width}]
            set output [open $path wb]
            try {
                fconfigure $output -buffersize 1048576
                if {[fcopy $input $output -size $bytes]!=$bytes} {error {Prepared numeric range ended early}}
            } finally {close $output}
            set resource [dict create version 2 dtype [dict get $variable dtype] endian little order F shape $length count $length byte_count $bytes resource_id $name resource_root $workspace]
            datasetPublicationV2WriteRange $writer [dict get $variable variable_id] $at \
                [dict create __gxtxt_binary_resource 1 shape [list $length] resource $resource]
        }
        if {[read $input 1] ne {}} {error {Prepared numeric array changed length during range publication}}
    } finally {close $input}
}
proc ::GX::acquisitionHandlerDispatchApiInfo {} {
    set nativeContracts [dict create \
        source_info [dict create arguments {source_index:uint32} result {request-scoped immutable source descriptor}] \
        source_read [dict create arguments {source_index:uint32 offset:uint64 count:uint32:1..65536} result {bounded raw slice bytes_base64 with exact offset/count/EOF}] \
        cancelled [dict create arguments {} result {live request cancellation state}] \
        progress [dict create arguments {phase message current?:uint64 total?:uint64} result {owned progress acknowledgement}] \
        prepare_output [dict create arguments {definition (row_count|dimensions:{id:positive-size}) variables:{variable_id,schema}} result {opaque output and typed variable byte counts; dimensions form preserves explicit rank/shape/coordinate IDs}] \
        output_write [dict create arguments {output_id variable_id offset byte_count chunk_sha256?} result {bounded sequential write authorization; bytes remain in trusted worker}] \
        output_finish [dict create arguments {output_id variables:{variable_id,byte_count,sha256}} result {provisional output reference; normal actor closure and CORE SHA checks required}] \
        helper_call [dict create arguments {helper_id args} result {explicitly admitted managed helper typed result; unavailable capability refuses}] \
        scientific_spectrum_parse [dict create arguments {source_index:uint32 format:csv|jcamp options:documented-text-fields} result {request-local parse_token row_count source_index source_sha256 parser_sha256 fields metadata provenance; existing source phase budget applies}] \
        scientific_spectrum_read [dict create arguments {parse_token offset:uint64 count:uint32:1..2048} result {offset row_count total_rows eof x y; bounded source-data vectors only}]]
    return [dict create api_id ACQUISITION_HANDLER_PLUGIN_API_v1 api_version 1 \
        source_dispatch_options {source_provenance destination_namespace} prepared_publication_api 1 dataset_group_api 1 \
        prepared_schema gxtxt.acquisition_prepared_numeric.v1 publication_owner DATASET_PUBLICATION_API_v2 \
        native_protocol gxtxt.native_acquisition_request.v1 native_protocol_version 1 \
        native_operation_contracts $nativeContracts operations [dict keys $nativeContracts] \
        native_runtime_available [expr {[llength [info commands ::GX::acquisitionHandlerNativeInvoke]]>0}] \
        native_context {CORE-admitted module/profile/request/phase capability; catalog presence grants no execution} \
        native_helper_runtime_available [expr {[llength [info commands ::GX::acquisitionHandlerNativeHelperAvailable]]>0 && [acquisitionHandlerNativeHelperAvailable]}] native_prepared_sha256 1 native_replacement_available 0 \
        native_scientific_source_limits {source_bytes 33554432 samples_per_request 1000000 parses_per_request 4 page_rows 2048 metadata_bytes 49152} \
        native_limits {slice_bytes 65536 control_frame_bytes 262144 datasets 64 variables_per_dataset 128 variable_bytes 536870912 rank 16 dimensions 16}]
}

# Selected normal strategy: measurements found no reliable end-to-end benefit
# from more provider processes; the additive API remains available to callers.
proc ::GX::acquisitionPublishPrepared {moduleId session plans sourceProvenance {callbacks {}}} {
    return [acquisitionPublishPreparedSerial $moduleId $session $plans $sourceProvenance $callbacks]
}
source [file join [file dirname [info script]] acquisition_spectrum_validation_v1.tcl]
