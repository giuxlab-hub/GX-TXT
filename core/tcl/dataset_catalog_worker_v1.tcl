# SPDX-License-Identifier: GPL-3.0-or-later
# Fixed read-only projection owner, executed solely in the managed native worker.
# Canonical INI/metadata parsing belongs to the existing CORE readers below.
namespace eval ::GX::CatalogProjectionWorker {
    variable session {}
    variable records {}
    variable entries {}
    variable paths {}
    variable generation 0
    variable initialized 0
    variable diagnostics {}
    variable pendingChanges {}
    variable pendingDeleted {}
    variable pendingInitial 0
    variable pendingMembership 0
    variable pendingGroups 0
    variable currentNamespace base
    variable groups {}
    variable createdNamespaces {}
    variable pendingNamespaces 0
    variable prepared {}
    variable providerPaths {}
    variable pendingProviders 0
    variable metadataFingerprints {}
    variable pendingInvalidated {}
    variable registryAdmissionWork {}
}

# Protocol stdout belongs to the native frame owner. Retain only a bounded
# diagnostic tail from ordinary CORE initialization; do not emit partial frames.
rename ::puts ::GX::CatalogProjectionWorker::originalPuts
proc ::puts {args} {
    set rest $args
    if {[lindex $rest 0] eq {-nonewline}} {set rest [lrange $rest 1 end]}
    if {[llength $rest]==1} {set channel stdout;set message [lindex $rest 0]
    } elseif {[llength $rest]==2} {lassign $rest channel message
    } else {tailcall ::GX::CatalogProjectionWorker::originalPuts {*}$args}
    if {$channel ni {stdout stderr}} {tailcall ::GX::CatalogProjectionWorker::originalPuts {*}$args}
    append ::GX::CatalogProjectionWorker::diagnostics $message \n
    if {[string length $::GX::CatalogProjectionWorker::diagnostics]>8192} {
        set ::GX::CatalogProjectionWorker::diagnostics [string range $::GX::CatalogProjectionWorker::diagnostics end-8191 end]
    }
}

proc ::GX::CatalogProjectionWorker::initialize {framework directory} {
    variable session
    set ::argv0 __gxtxt_catalog_projection_worker__
    set ::GX::catalogProjectionWorker 1
    uplevel #0 [list source [file join $framework gxtxt_pipeline.tcl]]
    ::GX::defaults
    ::GX::loadModuleCatalog
    set session [file normalize $directory]
    if {![file isdirectory $session]} {error {Catalog requires an existing Session directory}}
    # Foreign-Session read owners must consult the actual Manifest, rather than
    # treating defaults in this headless process as an opened Session's values.
    set ::GX::currentSession {}
    refreshProviderPaths
}
proc ::GX::CatalogProjectionWorker::refreshProviderPaths {} {
    variable providerPaths
    # Keep last-known admitted assets too, so removal and restoration remain
    # observable. Paths are installed Module declarations, never caller code.
    dict set providerPaths [file join $::GX::scriptDir plugins modules] catalog_root
    foreach id $::GX::moduleOrder {
        if {[::GX::moduleField $id kind {}] ne {preview}} continue
        set descriptor [::GX::moduleField $id descriptor {}]
        if {$descriptor eq {}} continue
        set descriptor [file normalize $descriptor];set root [file dirname $descriptor]
        dict set providerPaths $descriptor descriptor
        set data [::GX::moduleField $id dict {}]
        set api [::GX::descriptorValue $data preview_provider gui_public_api {}]
        foreach relative [list [::GX::descriptorValue $data public_api.PREVIEW_COMPONENT_GUI_API_v1 entrypoint {}] \
            [::GX::descriptorValue $data public_api.$api entrypoint {}] \
            [::GX::descriptorValue $data preview_provider native_library {}] \
            [::GX::descriptorValue $data preview_provider gui_design {}]] {
            if {$relative eq {} || [catch {::GX::_datasetPreviewProviderRelative $relative}]} continue
            set path [file normalize [file join $root $relative]]
            if {[string first $root/ $path]==0} {dict set providerPaths $path asset}
        }
    }
}
proc ::GX::CatalogProjectionWorker::providerChanged {dirty} {
    variable providerPaths
    set catalog [file join $::GX::scriptDir plugins modules]
    foreach path $dirty {
        if {[dict exists $providerPaths $path] || [file dirname $path] eq $catalog} {return 1}
        dict for {asset kind} $providerPaths {if {[string first $path/ $asset]==0} {return 1}}
    }
    return 0
}

proc ::GX::CatalogProjectionWorker::relevant {dirty} {
    variable session;variable paths;variable providerPaths
    set result {}
    set registry [file join $session metadata datasets.ini]
    set fixed [list $registry [file join $session metadata manifest.ini] [::GX::_datasetGroupPath $session]]
    set transactions [file join $session metadata .dataset_transactions]
    foreach path $dirty {
        if {$path eq $registry} {::GX::_sessionInspectionRegistryForget $registry}
        if {$path in $fixed || [dict exists $paths $path] || [providerChanged [list $path]] ||
            ([file dirname $path] eq $transactions && [string match txn-* [file tail $path]])} {
            lappend result $path;continue
        }
        dict for {registered ids} $paths {
            if {[string first $path/ $registered]==0} {lappend result $path;break}
        }
    }
    return $result
}
proc ::GX::CatalogProjectionWorker::sourcePath {record} {
    if {[::GX::_datasetLockHeader $record] ne {}} {return {}}
    variable session
    if {[::GX::datasetPublicationV2DictDefault $record storage_provider {}] eq {remote}} {return {}}
    set path [::GX::datasetPublicationV2DictDefault $record path {}]
    if {$path eq {}} {return {}}
    # Match the existing Dataset resolver's absolute/relative path semantics.
    # Watching an admitted reference never grants scientific read/write rights.
    if {[file pathtype $path] eq {absolute}} {return [file normalize $path]}
    return [file normalize [file join $session $path]]
}

proc ::GX::CatalogProjectionWorker::metadataObservation {id record} {
    variable session
    if {[set lock [::GX::_datasetLockHeader $record]] ne {}} {
        return [list [dict create _gxtxt.framework.dataset_namespace [dict get $lock namespace]] [dict get $lock token]]
    }
    set metadata [::GX::_datasetMetadataReadRecordWithSource $session $id $record source]
    lassign $source kind bytes
    if {$kind eq {local}} {return [list $metadata [digestBytes $bytes]]}
    return [list $metadata $kind]
}

proc ::GX::CatalogProjectionWorker::prepare {dirty force hostRevision} {
    variable session;variable records;variable initialized;variable prepared
    variable providerPaths;variable registryAdmissionWork
    if {![string is entier -strict $hostRevision] || $hostRevision<0} {error {Invalid catalog host revision}}
    set registryPath [file join $session metadata datasets.ini]
    set registryDirty [expr {$force || !$initialized || $registryPath in $dirty}]
    set nextRecords $records
    if {$registryDirty} {
        # A complete refresh after worker/notification uncertainty rebuilds
        # the authenticated decoded source instead of retaining its old copy.
        ::GX::_sessionInspectionRegistryForget $registryPath
        set parsed [::GX::_sessionInspectionDatasetRecords $session {} registryAdmissionWork]
        set nextRecords {}
        foreach id [lsort [dict keys $parsed]] {
            set canonical {}
            foreach key [lsort [dict keys [dict get $parsed $id]]] {
                dict set canonical $key [dict get $parsed $id $key]
            }
            dict set nextRecords $id $canonical
        }
    }
    set providersChanged [providerChanged $dirty]
    # Recovery cannot rely on retained paths: an event naming a changed
    # descriptor may itself have been lost. Re-read original declarations and
    # arm any newly declared asset directories before the full capture.
    if {$providersChanged || $force || !$initialized} {::GX::loadModuleCatalog;refreshProviderPaths}
    set prepared [dict create request [list $dirty $force $hostRevision] records $nextRecords registry_dirty $registryDirty providers_changed $providersChanged]
    set directories [dict create $session 1 [file join $session metadata] 1 \
        [file join $session metadata datasets] 1 [file join $session metadata .dataset_transactions] 1]
    # Discover the original registered paths before any metadata resource read.
    # Parent watches are not recursive, including populated moved directories.
    dict for {id record} $nextRecords {
        if {[::GX::_datasetLockHeader $record] eq {} && [::GX::datasetPublicationV2DictDefault $record storage_provider {}] ne {remote}} {
            lassign [::GX::_datasetMetadataPath $session $id $record] relative path
            dict set directories [file dirname $path] 1
        }
        set path [sourcePath $record]
        if {$path ne {}} {dict set directories [file dirname $path] 1}
    }
    dict for {path kind} $providerPaths {
        dict set directories [expr {$kind eq {catalog_root}?$path:[file dirname $path]}] 1
    }
    return [dict keys $directories]
}

proc ::GX::CatalogProjectionWorker::capture {dirty force hostRevision} {
    variable session; variable records; variable entries; variable paths
    variable generation; variable initialized;variable prepared
    variable pendingChanges;variable pendingDeleted;variable pendingInitial;variable pendingMembership;variable pendingGroups
    variable currentNamespace;variable groups;variable createdNamespaces;variable pendingNamespaces
    variable pendingProviders
    variable metadataFingerprints;variable pendingInvalidated
    if {[dict get $prepared request] ne [list $dirty $force $hostRevision]} {error {Catalog capture was not prepared under its read lease}}
    set nextRecords [dict get $prepared records]
    set registryDirty [dict get $prepared registry_dirty]
    set affected {}
    set deleted {}
    dict for {id record} $nextRecords {
        if {$force || !$initialized || ![dict exists $records $id] || $record ne [dict get $records $id]} {
            dict set affected $id 1
        }
    }
    foreach path $dirty {
        if {[dict exists $paths $path]} {
            foreach id [dict get $paths $path] {if {[dict exists $nextRecords $id]} {dict set affected $id 1}}
        } else {
            # A moved/replaced directory can contain registered resources at
            # greater depth. Keep that invalidation even if row labels agree.
            dict for {registered ids} $paths {
                if {[string first $path/ $registered]!=0} continue
                foreach id $ids {if {[dict exists $nextRecords $id]} {dict set affected $id 1}}
            }
        }
    }
    foreach id [dict keys $records] {if {![dict exists $nextRecords $id]} {lappend deleted $id}}
    set nextEntries $entries
    foreach id $deleted {dict unset nextEntries $id}
    set changed {};set invalidated {};set nextFingerprints $metadataFingerprints
    foreach id [lsort [dict keys $affected]] {
        set record [dict get $nextRecords $id]
        set item [dict create dataset_id $id]
        foreach key {kind display_name storage_provider storage_kind canonical_sha256 row_count} {
            dict set item $key [::GX::datasetPublicationV2DictDefault $record $key {}]
        }
        dict set item lock_state [::GX::_datasetLockMode $record]
        if {[dict exists $record metadata_display_name] && [dict get $record metadata_display_name] ne {}} {
            dict set item display_name [dict get $record metadata_display_name]
        }
        lassign [metadataObservation $id $record] metadata fingerprint
        set sourceChanged [expr {![dict exists $records $id] || [dict get $records $id] ne $record || \
            ![dict exists $metadataFingerprints $id] || [dict get $metadataFingerprints $id] ne $fingerprint}]
        # Physical payload events still invalidate the original Source guard.
        # Exact restored metadata bytes do not create a scientific revision.
        set source [sourcePath $record]
        if {$source ne {} && $source in $dirty} {set sourceChanged 1}
        if {$source ne {}} {
            foreach path $dirty {if {[string first $path/ $source]==0} {set sourceChanged 1;break}}
        }
        if {$sourceChanged} {dict set invalidated $id 1}
        dict set nextFingerprints $id $fingerprint
        dict set item namespace [::GX::_datasetNamespaceFromMetadata $session $metadata]
        dict set nextEntries $id $item
        dict set changed $id $item
    }
    set nextPaths {}
    dict for {id record} $nextRecords {
        if {[::GX::_datasetLockHeader $record] eq {} && [::GX::datasetPublicationV2DictDefault $record storage_provider {}] ne {remote}} {
            lassign [::GX::_datasetMetadataPath $session $id $record] relative metadataPath
            dict lappend nextPaths $metadataPath $id
        }
        # Source file events invalidate presentation; original scientific reads
        # still perform their existing exact source/hash/authority checks.
        set path [sourcePath $record]
        if {$path ne {}} {dict lappend nextPaths $path $id}
    }
    set current $currentNamespace
    set nextNamespaces $createdNamespaces
    if {$force || !$initialized || [file join $session metadata manifest.ini] in $dirty} {
        set manifest [file join $session metadata manifest.ini]
        set parsed [expr {[file isfile $manifest] ? [::GX::parseIni $manifest] : {}}]
        set current [::GX::datasetNamespaceNormalize [::GX::datasetPublicationV2DictDefault $parsed dataset_organization.current_namespace base]]
        set count [::GX::datasetPublicationV2DictDefault $parsed dataset_organization.namespace_count 0]
        if {![string is integer -strict $count] || $count<0 || $count>10000} {error {Invalid Dataset namespace count in Session Manifest}}
        set nextNamespaces {}
        for {set i 1} {$i<=$count} {incr i} {
            set key dataset_namespace.$i.name
            if {![dict exists $parsed $key]} {error "Missing $key in Session Manifest"}
            lappend nextNamespaces [::GX::datasetNamespaceNormalize [dict get $parsed $key]]
        }
    }
    set nextGroups $groups
    if {$force || !$initialized || [::GX::_datasetGroupPath $session] in $dirty} {
        set nextGroups [dict get [::GX::_datasetGroupStoreRead $session] groups]
    }
    set membership [expr {!$initialized || $force || [dict keys $records] ne [dict keys $nextRecords]}]
    # Commit only a complete projection in this worker. The native controller
    # discards the returned batch if its watched capture became uncertain.
    set groupsChanged [expr {!$initialized || $force || $groups ne $nextGroups}]
    set namespacesChanged [expr {!$initialized || $force || $createdNamespaces ne $nextNamespaces}]
    set records $nextRecords;set entries $nextEntries;set paths $nextPaths
    foreach id $deleted {dict unset nextFingerprints $id}
    set metadataFingerprints $nextFingerprints
    set currentNamespace $current;set groups $nextGroups
    set createdNamespaces $nextNamespaces
    set initial [expr {!$initialized || $force}]
    set initialized 1
    incr generation
    if {$initial} {set pendingInitial $generation}
    if {$membership} {set pendingMembership $generation}
    if {$groupsChanged} {set pendingGroups $generation}
    if {$namespacesChanged} {set pendingNamespaces $generation}
    if {[dict get $prepared providers_changed]} {set pendingProviders $generation}
    dict for {id item} $changed {
        dict set pendingChanges $id [list $generation $item]
        dict unset pendingDeleted $id
    }
    foreach id [dict keys $invalidated] {dict set pendingInvalidated $id $generation}
    foreach id $deleted {dict unset pendingChanges $id;dict unset pendingInvalidated $id;dict set pendingDeleted $id $generation}
    set retained {}
    dict for {id versioned} $pendingChanges {dict set retained $id [lindex $versioned 1]}
    # Retain unacknowledged changes across host-revision races. A newer local
    # commit can reject an older envelope and request a current envelope without
    # losing that delta or rereading every unchanged metadata resource.
    return [dict create schema gxtxt.dataset_catalog_projection.v1 generation $generation \
        host_revision $hostRevision initial [expr {$pendingInitial!=0}] membership_changed [expr {$pendingMembership!=0}] groups_changed [expr {$pendingGroups!=0}] namespaces_changed [expr {$pendingNamespaces!=0}] providers_changed [expr {$pendingProviders!=0}] \
        changed $retained invalidated [dict keys $pendingInvalidated] deleted [dict keys $pendingDeleted] \
        dataset_ids [dict keys $records] current_namespace $current created_namespaces $createdNamespaces groups [dict values $groups] \
        read_calls [dict create registry [expr {$registryDirty?1:0}] metadata [dict size $affected]]]
}

proc ::GX::CatalogProjectionWorker::acknowledge {accepted} {
    variable generation;variable pendingChanges;variable pendingDeleted
    variable pendingInitial;variable pendingMembership;variable pendingGroups;variable pendingNamespaces
    variable pendingProviders
    variable pendingInvalidated
    if {![string is entier -strict $accepted] || $accepted<0 || $accepted>$generation} {error {Invalid catalog generation acknowledgment}}
    dict for {id versioned} $pendingChanges {if {[lindex $versioned 0]<=$accepted} {dict unset pendingChanges $id}}
    dict for {id version} $pendingDeleted {if {$version<=$accepted} {dict unset pendingDeleted $id}}
    dict for {id version} $pendingInvalidated {if {$version<=$accepted} {dict unset pendingInvalidated $id}}
    if {$pendingInitial<=$accepted} {set pendingInitial 0}
    if {$pendingMembership<=$accepted} {set pendingMembership 0}
    if {$pendingGroups<=$accepted} {set pendingGroups 0}
    if {$pendingNamespaces<=$accepted} {set pendingNamespaces 0}
    if {$pendingProviders<=$accepted} {set pendingProviders 0}
}

proc ::GX::CatalogProjectionWorker::watchDirectories {} {
    variable session;variable paths
    set result [dict create $session 1 [file join $session metadata] 1 \
        [file join $session metadata datasets] 1 [file join $session metadata .dataset_transactions] 1]
    foreach path [dict keys $paths] {dict set result [file dirname $path] 1}
    return [dict keys $result]
}

proc ::GX::CatalogProjectionWorker::frames {capture} {
    set changed [dict get $capture changed]
    set header [dict remove $capture changed invalidated deleted dataset_ids groups created_namespaces]
    set keys {deleted invalidated}
    if {[dict get $capture membership_changed]} {lappend keys dataset_ids}
    if {[dict get $capture groups_changed]} {lappend keys groups}
    if {[dict get $capture namespaces_changed]} {lappend keys created_namespaces}
    set fields {};set kinds {}
    foreach key $keys {
        set bytes [encoding convertto utf-8 [dict get $capture $key]]
        if {[string length $bytes]>33554432} {error {Catalog collection exceeds its32MiB transport budget}}
        dict set fields $key $bytes
        dict set kinds $key list
    }
    set frames {}
    set batch {};set bytes 0;set large 0
    dict for {id item} $changed {
        set size [string bytelength [list $id $item]]
        if {$size>24576} {
            set key entry[incr large]
            set encoded [encoding convertto utf-8 $item]
            if {[string length $encoded]>33554432} {error {Dataset display entry exceeds its32MiB transport budget}}
            dict set fields $key $encoded
            dict set kinds $key entry
            continue
        }
        if {[llength $batch]>=32 || $bytes+$size>24576} {
            lappend frames [dict create event batch entries $batch]
            set batch {};set bytes 0
        }
        lappend batch $item;incr bytes $size
    }
    if {$batch ne {}} {lappend frames [dict create event batch entries $batch]}
    dict for {key value} $fields {
        dict set header field_sizes $key [string length $value]
        dict set header field_kinds $key [dict get $kinds $key]
    }
    set frames [linsert $frames 0 [dict merge $header {event begin}]]
    dict for {key bytes} $fields {
        for {set offset 0} {$offset<[string length $bytes]} {incr offset 16384} {
            lappend frames [dict create event field_chunk field $key offset $offset \
                data [binary encode base64 -maxlen 0 [string range $bytes $offset [expr {$offset+16383}]]]]
        }
    }
    lappend frames [dict create event end generation [dict get $capture generation] host_revision [dict get $capture host_revision]]
    set result {}
    foreach frame $frames {
        set bytes [encoding convertto utf-8 $frame]
        if {[string length $bytes]>32768} {error {Catalog control frame exceeds32KiB}}
        lappend result [binary encode base64 -maxlen 0 $bytes]
    }
    return $result
}

# Private requested snapshots. These are freshly read under the native original
# shared Authority lease; projection rows are never a scientific read source.
namespace eval ::GX::CatalogProjectionWorker {
    variable sourceWatchInput {}
    variable sourceWatchRecords {}
    variable sourceWatchPaths {}
    variable sourceWatchWork {}
}
proc ::GX::CatalogProjectionWorker::sourceWatchControl {frame nativeInstance} {
    variable sourceWatchInput
    set operation [dict get $frame operation]
    foreach key {request_id nonce native_instance} {
        set value [dict get $frame $key]
        if {![regexp {^[a-zA-Z0-9_-]{1,128}$} $value]} {error {Invalid SourceWatch control identity}}
    }
    if {[dict get $frame native_instance] ne $nativeInstance} {error {Retired SourceWatch native instance}}
    set context [dict create request_id [dict get $frame request_id] nonce [dict get $frame nonce] native_instance $nativeInstance]
    if {$operation eq {source_watch_cancel}} {
        if {$sourceWatchInput ne {} && [dict get $sourceWatchInput request_id] eq [dict get $context request_id]} {set sourceWatchInput {}}
        return {}
    }
    if {$operation eq {source_watch_begin}} {
        if {$sourceWatchInput ne {}} {error {Overlapping SourceWatch control}}
        set size [dict get $frame byte_count]
        if {![string is entier -strict $size] || $size<1 || $size>131072} {error {SourceWatch identity list exceeds its budget}}
        set sourceWatchInput [dict merge $context [dict create size $size bytes {}]]
        return {}
    }
    if {$sourceWatchInput eq {} || $context ne [dict remove $sourceWatchInput size bytes]} {error {SourceWatch control context changed}}
    if {$operation eq {source_watch_chunk}} {
        set offset [dict get $frame offset]
        set encoded [dict get $frame data]
        if {![string is entier -strict $offset] || $offset!=[string length [dict get $sourceWatchInput bytes]] || [string length $encoded]>21848} {error {Invalid SourceWatch identity fragment}}
        set bytes [binary decode base64 -strict $encoded]
        if {$bytes eq {} || [string length $bytes]>16384 || [binary encode base64 -maxlen 0 $bytes] ne $encoded || $offset+[string length $bytes]>[dict get $sourceWatchInput size]} {error {Invalid SourceWatch identity fragment size}}
        dict append sourceWatchInput bytes $bytes
        return {}
    }
    if {$operation ne {source_watch_end}} {error {Unknown SourceWatch control}}
    set complete $sourceWatchInput;set sourceWatchInput {}
    set bytes [dict get $complete bytes]
    if {[string length $bytes]!=[dict get $complete size]} {error {Incomplete SourceWatch identity list}}
    set ids [encoding convertfrom utf-8 $bytes]
    if {[encoding convertto utf-8 $ids] ne $bytes || [llength $ids]<1 || [llength $ids]>64} {error {Invalid SourceWatch identity list}}
    set seen {}
    foreach id $ids {
        if {$id eq {} || [regexp {[\x00\r\n]} $id] || [string length [encoding convertto utf-8 $id]]>512 || [dict exists $seen $id]} {error {Invalid SourceWatch Dataset identity}}
        dict set seen $id 1
    }
    return [dict merge $context [dict create ids $ids]]
}
proc ::GX::CatalogProjectionWorker::sourceWatchPrepare {ids {indexed 0}} {
    variable session;variable records;variable sourceWatchRecords;variable sourceWatchPaths;variable sourceWatchWork
    ::GX::_sessionInspectionRequire $session
    # Only the native owner can select its already validated current Registry
    # generation. This is persisted raw data, separate from presentation rows.
    if {$indexed} {
        set fresh $records
        set sourceWatchWork [dict create bytes_read 0 records_validated 0]
    } else {
        set fresh [::GX::_sessionInspectionDatasetRecords $session $ids sourceWatchWork]
    }
    dict set sourceWatchWork requested [llength $ids]
    set sourceWatchRecords {};set sourceWatchPaths {};set selectedBytes 0
    set directories [dict create $session 1 [file join $session metadata] 1]
    foreach id $ids {
        if {![dict exists $fresh $id]} {return -code error -errorcode {SOURCEWATCH unavailable} {Requested Dataset is not registered}}
        set record [dict get $fresh $id]
        if {[::GX::datasetPublicationV2DictDefault $record storage_provider {}] eq {remote}} {return -code error -errorcode {SOURCEWATCH unsupported} {Remote SourceWatch requires the original public read route}}
        set canonical {};foreach key [lsort [dict keys $record]] {dict set canonical $key [dict get $record $key]}
        if {[string length [encoding convertto utf-8 $canonical]]>33553408} {return -code error -errorcode {SOURCEWATCH unsupported} {SourceWatch record exceeds its transport budget}}
        incr selectedBytes [string length [encoding convertto utf-8 $canonical]]
        if {$selectedBytes>134217728} {return -code error -errorcode {SOURCEWATCH unsupported} {SourceWatch selected records exceed their capture budget}}
        dict set sourceWatchRecords $id $canonical
        if {[::GX::_datasetLockHeader $record] ne {}} continue
        lassign [::GX::_datasetMetadataPath $session $id $canonical] relative metadata
        dict set sourceWatchPaths $metadata 1
        set source [sourcePath $canonical]
        if {$source ne {}} {dict set sourceWatchPaths $source 1}
        foreach path [list $metadata $source] {
            if {$path eq {}} continue
            set parent [file dirname $path]
            # Arm existing ancestors too, so a newly created metadata directory
            # cannot hide a concurrent atomic replacement.
            while {1} {
                dict set directories $parent 1
                if {[file isdirectory $parent]} break
                set next [file dirname $parent];if {$next eq $parent} break
                set parent $next
            }
        }
    }
    return [dict keys $directories]
}
proc ::GX::CatalogProjectionWorker::sourceWatchRelevant {dirty} {
    variable session;variable sourceWatchPaths
    foreach path $dirty {
        if {$path in [list [file join $session metadata datasets.ini] [file join $session metadata manifest.ini]]} {return 1}
        dict for {resource ignored} $sourceWatchPaths {
            if {$path eq $resource || [string first $path/ $resource]==0} {return 1}
        }
    }
    return 0
}
proc ::GX::CatalogProjectionWorker::sourceWatchCapture {} {
    variable session;variable sourceWatchRecords
    set result {};set total 0
    dict for {id record} $sourceWatchRecords {
        if {[set lock [::GX::_datasetLockHeader $record]] ne {}} {
            set hash [dict get $lock metadata_sha256]
            set present [expr {$hash ne {}}]
        } else {
            lassign [::GX::_datasetMetadataPath $session $id $record] relative path
            set present [file isfile $path]
            if {$present && [file size $path]>33554432} {return -code error -errorcode {SOURCEWATCH unsupported} {SourceWatch metadata exceeds its bounded read budget}}
            # Decode every field before hashing a mutable metadata resource.
            ::GX::_datasetMetadataReadRecord $session $id $record
            set hash [expr {$present?[string tolower [::GX::sha256File $path]]:{}}]
        }
        set item [dict create dataset_id $id record $record metadata_sha256 $hash metadata_status [expr {$present?{present}:{absent}}]]
        set bytes [encoding convertto utf-8 $item]
        if {[string length $bytes]>33554432} {return -code error -errorcode {SOURCEWATCH unsupported} {SourceWatch entry exceeds its transport budget}}
        incr total [string length $bytes]
        if {$total>134217728} {return -code error -errorcode {SOURCEWATCH unsupported} {SourceWatch capture exceeds its transport budget}}
        dict set result $id $item
    }
    return $result
}
proc ::GX::CatalogProjectionWorker::sourceWatchFrames {context records} {
    variable sourceWatchWork;variable registryAdmissionWork
    if {[dict exists $context registry_indexed]} {
        dict set context registry_work $sourceWatchWork
        if {[dict get $context registry_indexed]} {dict set context registry_admission_work $registryAdmissionWork}
    }
    set sizes {};set fields {};set index 0
    dict for {id item} $records {
        set field entry[incr index];set bytes [encoding convertto utf-8 $item]
        dict set sizes $field [string length $bytes];dict set fields $field $bytes
    }
    set frames [list [dict merge $context [dict create event source_watch_begin schema gxtxt.dataset_source_watch.v1 field_sizes $sizes]]]
    dict for {field bytes} $fields {
        for {set offset 0} {$offset<[string length $bytes]} {incr offset 16384} {
            lappend frames [dict merge [dict remove $context session session_identity] [dict create event source_watch_chunk field $field offset $offset data [binary encode base64 -maxlen 0 [string range $bytes $offset [expr {$offset+16383}]]]]]
        }
    }
    lappend frames [dict merge [dict remove $context session session_identity] {event source_watch_end}]
    set result {}
    foreach frame $frames {
        set bytes [encoding convertto utf-8 $frame]
        if {[string length $bytes]>32768} {error {SourceWatch frame exceeds32KiB}}
        lappend result [binary encode base64 -maxlen 0 $bytes]
    }
    return $result
}
proc ::GX::CatalogProjectionWorker::sourceWatchEnvelope {frame} {
    set bytes [encoding convertto utf-8 $frame]
    if {[string length $bytes]>32768} {error {SourceWatch envelope exceeds32KiB}}
    return [binary encode base64 -maxlen 0 $bytes]
}
