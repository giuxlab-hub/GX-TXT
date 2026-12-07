# SPDX-License-Identifier: GPL-3.0-or-later
# Disposable representations owned by Dataset Preview. Dataset Authority,
# Configuration, Resource Management and Script Jobs keep their existing roles.
namespace eval ::GX::PreviewCache {variable tasks {};variable remoteVerified {};variable outcomes {};variable renderer {};variable worker 0;variable hits 0;variable misses 0;variable watches {};variable watchSerial 0;variable watchCalling 0;variable managedSerial 0}
namespace eval ::GX::PreviewCache {variable decoded {};variable sourceIdentity {};variable tableHits 0;variable tableMisses 0}
namespace eval ::GX::PreviewCache {variable lockedDecoded {};variable lockedPages {}}
proc ::GX::datasetPreviewCacheInit {} {
    foreach {id type default label} {preview.cache_enabled boolean 1 {Prepare Dataset previews after publication} preview.cache_mib integer 0 {Session Preview cache limit (MiB, 0 = unlimited)}} {
        if {![dict exists [configurationFields] $id]} {configurationRegister $id [dict create group Viewers label $label type $type default $default scope user]}
    }
}
proc ::GX::datasetPreviewCacheRoot {session} {
    set session [_sessionInspectionRequire $session]
    set root $session
    foreach part {cache dataset_previews} {
        set root [file join $root $part]
        if {![catch {file lstat $root status}] && $status(type) eq "link"} {error {Preview cache symlinks are forbidden}}
    }
    return $root
}
proc ::GX::datasetPreviewCacheSource {id} {
    variable ::GX::PreviewCache::sourceIdentity
    if {[set lock [_datasetLockRead $::GX::currentSession $id]] ne {}} {
        return [_datasetLockPreviewIdentity $::GX::currentSession $lock preview_source]
    }
    if {[datasetProviderFor $id] eq {remote}} {return [datasetViewerScientificIdentity $id]}
    set session $::GX::currentSession
    set slot [list $session $id]
    set witness {}
    if {![datasetAuthorityActive $session] && ![catch {
        set paths [list [datasetResolvePath $session $id] [datasetRegistryPath $session] [lindex [_datasetMetadataPath $session $id] 1]]
        set witness [_datasetPreviewFileWitness $paths 1]
    }] && $witness ne {} && [dict exists $sourceIdentity $slot] &&
        [dict get $sourceIdentity $slot witness] eq $witness} {
        set saved [dict get $sourceIdentity $slot identity]
        if {[lindex $saved 2] eq [datasetVariableSchemaV3 $id]} {return $saved}
    }
    # File timestamps and inode numbers are verification witnesses, not
    # scientific input. Authenticate the bytes before projecting a stable
    # cache identity so a touch or identical replacement can reuse the view.
    set identity [datasetViewerScientificIdentity $id]
    set payload [sessionInspectionDatasetPayload $id $session]
    lset identity 1 [dict get $payload sha256]
    set identity [lreplace $identity 5 5 [list local [dict get $payload relative_path] [dict get $payload format]]]
    if {[llength $identity] == 6 && $witness ne {} &&
        ![catch {_datasetPreviewFileWitness $paths 1} after] && $after eq $witness} {
        dict set sourceIdentity $slot [dict create witness $witness identity $identity]
    }
    return $identity
}
proc ::GX::_datasetPreviewCacheParameterTable {id} {
    # This public Dataset contract describes one typed invocation record, not
    # observations of a curve. Numeric/boolean parameters are not X/Y axes.
    return [expr {[datasetField $id contract {}] eq {gxtxt.script_parameters.v1}}]
}
proc ::GX::_datasetPreviewDefaultAxes {id} {
    if {[_datasetPreviewCacheParameterTable $id] || [catch {scientificDatasetAxes $id} axes]} {
        return {numeric {} x {} y {}}
    }
    set numeric [dict get $axes numeric]
    if {[dict get $axes x] eq {} && [llength $numeric] >= 2} {
        # A two-column fallback requires a shared row domain.
        lassign $numeric x y
        set first [datasetVariableV3ById $id $x]
        set second [datasetVariableV3ById $id $y]
        if {[datasetSchemaV3SplitIds [dict get $first dimension_ids]] eq [datasetSchemaV3SplitIds [dict get $second dimension_ids]] &&
            [datasetSchemaV3SplitIds [dict get $first shape]] eq [datasetSchemaV3SplitIds [dict get $second shape]]} {
            dict set axes x $x
            dict set axes y $y
        }
    }
    return $axes
}
proc ::GX::_datasetPreviewDefaultGroups {dimensions} {
    set groups {}
    foreach dimension $dimensions {
        if {[dict get $dimension type] in {family curve calibration trace replicate}} {
            lappend groups [dict get $dimension variable_id]
        }
    }
    return $groups
}
proc ::GX::_datasetPreviewCacheScientificOptions {id options} {
    # Retained preparation keeps all curves; visibility only changes the
    # presentation of that geometry. Preserve every scientific selection and
    # reject malformed maps rather than masking them with an empty default.
    if {[dict exists $options selections]} {
        set selections [dict remove [dict get $options selections] @hidden_filters]
        if {[dict exists $selections @predicates]} {
            # Predicate order is preserved. Only map member ordering is irrelevant.
            dict set selections @predicates [lmap predicate [dict get $selections @predicates] {_datasetPreviewOrderedMap $predicate}]
        }
        dict set options selections [_datasetPreviewOrderedMap $selections]
        if {$selections eq {} || ([datasetProviderFor $id] ne {remote} &&
            [dict keys [dict get $options selections]] eq {@grouping @predicates @single_series} &&
            [dict get $selections @predicates] eq {} && [dict get $selections @single_series] eq {0} &&
            ![datasetDigitizerPreviewHasRecord $id] &&
            [dict get $selections @grouping] eq [_datasetPreviewDefaultGroups [_datasetScientificProfileDimensions $id]])} {
            dict unset options selections
        }
    }
    if {[datasetProviderFor $id] ne {remote} && ![dict exists $options source_window] &&
        ([dict exists $options x] || [dict exists $options y] || [dict exists $options z])} {
        set axes [_datasetPreviewDefaultAxes $id]
        foreach axis {x y z} {
            if {[dict exists $options $axis] && [dict get $options $axis] eq [datasetPublicationV2DictDefault $axes $axis {}]} {dict unset options $axis}
        }
    }
    foreach field {source_window processed_image} {
        if {[dict exists $options $field]} {dict set options $field [_datasetPreviewOrderedMap [dict get $options $field]]}
    }
    return [_datasetPreviewOrderedMap $options]
}
proc ::GX::_datasetPreviewOrderedMap {data} {
    set result {}
    foreach key [lsort [dict keys $data]] {dict set result $key [dict get $data $key]}
    return $result
}
proc ::GX::datasetPreviewCacheKey {id {options {}}} {
    return [_datasetPreviewPreparedKey $id [dict merge [_datasetPreviewConfiguredOptions $id] $options]]
}
proc ::GX::_datasetPreviewPreparedKey {id options {source {}}} {
    variable ::GX::PreviewCache::renderer
    # Each resolved set of options is its own representation. Changing the
    # current selection must not invalidate earlier choices for the same source.
    set options [_datasetPreviewCacheScientificOptions $id $options]
    if {$renderer eq {}} {
        set renderer gxtxt.preview.retained.v2
        foreach relative {
            core/tcl/dataset_preview_cache.tcl core/tcl/dataset_preview_worker_v1.tcl core/tcl/dataset_preview_source_request_v1.tcl core/tcl/scientific_dataset_filters_v1.tcl
            core/tcl/dataset_digitizer_preview_v1.tcl core/python/dataset_digitizer_quality_summary_v1.py
            core/tcl/dataset_preview_api_v1.tcl core/tcl/scientific_dataset_preview_v1.tcl
            core/tcl/dataset_preview_provider_v1.tcl core/tcl/dataset_preview_native_v1.tcl core/tcl/preview_descriptor_api_v1.tcl
            core/tcl/scientific_dataset_filter_configuration_v1.tcl core/tcl/dataset_viewer_api_v1.tcl
            core/tcl/curve_source_api_v1.tcl core/tcl/dataset_coordinate_context_v1.tcl
            core/tcl/scientific_dataset_coordinates_v1.tcl
            core/tcl/mesh_dataset_viewer_v1.tcl core/native2d/bin/gx2dtcl.so
            core/tcl/native2d_presentation_v1.tcl core/tcl/native2d_axis_presentation_v1.tcl
            core/native3d/renderer_worker.tcl core/native3d/bin/libgx3de_viewer_tcl.so
            plugins/modules/plot.dataset/api/plot_dataset_api_v4.tcl
            plugins/modules/plot.dataset/api/plot_dataset_v4_consultation.tcl
            plugins/modules/viewer.curve_digitizer/api/curve_digitizer_quality_api_v2.tcl
            plugins/modules/viewer.curve_digitizer/api/curve_digitizer_image_processing_api_v1.tcl
        } {
            set digest [sha256File [file join $::GX::scriptDir $relative]]
            lappend renderer $relative [_datasetLockCompatibleRendererDigest $relative $digest]
        }
    }
    set settings {}
    foreach name [dict keys [previewSettingsDefaults]] {if {![string match *open* $name]} {lappend settings $name [previewSetting $name]}}
    if {[string tolower [datasetField $id format]] in {stl obj step stp vtp vtu vti}} {lappend settings native3d [native3dGraphicsPolicy]}
    set linked {}
    if {[dict exists $options processed_image dataset_id]} {
        set linked [datasetViewerLinkedSourceIdentity $::GX::currentSession [dict get $options processed_image dataset_id]]
    }
    if {$source eq {}} {set source [datasetPreviewCacheSource $id]}
    set lock [_datasetLockRead $::GX::currentSession $id]
    set origin [expr {$lock eq {} ? [sessionOriginRead $::GX::currentSession] : [dict get $lock session_origin]}]
    return [_datasetPreviewDerivedDigest $::GX::currentSession [list $origin $source $options $linked $renderer $settings [datasetPreviewProviderIdentity $id]]]
}
proc ::GX::datasetPreviewCachePath {session key} {
    if {![regexp {^[0-9a-f]{64}$} $key]} {error {Invalid Preview cache key}}
    set path [file join [datasetPreviewCacheRoot $session] $key]
    if {![catch {file lstat $path status}] && $status(type) eq "link"} {error {Preview cache entry symlinks are forbidden}}
    return $path
}
# Provider-specific derivatives share Preview cache inventory, limits and
# cleanup. Callers must verify the Dataset binding and include every scientific
# input and representation version in the identity before using this cache.
proc ::GX::_datasetPreviewDerivedDigest {session text} {
    if {[_interactiveDocumentCacheEnsure] &&
        ![catch {::GX::NativeDocument::snapshotCache digest [encoding convertto utf-8 $text]} digest]} {
        return $digest
    }
    return [datasetStorageSha256Text $session $text]
}
proc ::GX::_datasetPreviewDerivedHeader {channel key} {
    set header [read $channel 4096]
    set lineEnd [string first "\n" $header]
    if {$lineEnd<0} {error {Invalid derived Preview cache header}}
    seek $channel [expr {$lineEnd+1}]
    lassign [encoding convertfrom utf-8 [string range $header 0 $lineEnd-1]] schema owner id storedKey generated digest
    if {$schema ne {gxtxt.session_preview.derived.v1} || $storedKey ne $key ||
        ![string is entier -strict $generated] || ![regexp {^[0-9a-f]{64}$} $digest]} {
        error {Invalid derived Preview cache identity}
    }
    return [dict create owner $owner dataset_id $id generated_at $generated digest $digest]
}
proc ::GX::_datasetPreviewFileWitness {paths {allowAbsent 0}} {
    if {![_interactiveDocumentCacheEnsure]} {return {}}
    set witness {}
    foreach path $paths {
        if {$allowAbsent && [catch {file lstat $path unused} reason options] &&
            [lrange [dict get $options -errorcode] 0 1] eq {POSIX ENOENT}} {
            lappend witness [list $path absent]
        } else {
            lappend witness [list $path [::GX::NativeDocument::snapshotCache identity $path]]
        }
    }
    return $witness
}
proc ::GX::_datasetPreviewDerivedRead {session path key owner id {slot {}}} {
    variable ::GX::PreviewCache::decoded
    variable ::GX::PreviewCache::lockedDecoded
    try {
        if {[file type $path] ne {file}} {error {Invalid derived Preview cache file}}
        set witness [_datasetPreviewFileWitness [list $path]]
        if {$witness ne {} && [dict exists $decoded $path] && [dict get $decoded $path witness] eq $witness} {
            set result [dict get $decoded $path value]
            if {$slot ne {}} {dict set lockedDecoded $slot $result}
            return $result
        }
        set channel [open $path rb]
        try {
            set header [_datasetPreviewDerivedHeader $channel $key]
            if {[dict get $header owner] ne $owner || [dict get $header dataset_id] ne $id} {error {Foreign derived Preview cache}}
            set bytes [read $channel]
        } finally {close $channel}
        set data [encoding convertfrom utf-8 $bytes]
        if {[_datasetPreviewDerivedDigest $session $data] ne [dict get $header digest] || ![dict size $data]} {error {Invalid derived Preview cache contents}}
        if {$witness ne {}} {
            if {[_datasetPreviewFileWitness [list $path]] ne $witness} {error {Derived Preview cache changed while reading}}
            dict set decoded $path [dict create witness $witness value $data]
        }
    } on error {} {
        dict unset decoded $path
        return {}
    }
    if {$slot ne {}} {dict set lockedDecoded $slot $data}
    return $data
}
proc ::GX::datasetPreviewDerivedCache {session owner id identity prepare} {
    # Session path separates copied workspaces whose renderer descriptors can
    # contain local addresses. Reopening the same Session keeps the same key.
    variable ::GX::PreviewCache::lockedDecoded
    set path {};set key {};set slot {}
    catch {
        set lock [_datasetLockRead $session $id]
        if {$lock eq {}} {set session [_sessionInspectionRequire $session]}
        set key [_datasetPreviewDerivedDigest $session [list gxtxt.session_preview.derived.v1 $session $owner $id $identity]]
        if {$lock ne {}} {set slot [list $session $key [dict get $lock token] derivative $owner]}
    }
    if {$slot ne {} && [dict exists $lockedDecoded $slot]} {
        return [dict get $lockedDecoded $slot]
    }
    if {$key ne {}} {catch {
        set path [file join [datasetPreviewCachePath $session $key] derived.cache]
    }}
    if {$path ne {}} {
        set hit [_datasetPreviewDerivedRead $session $path $key $owner $id $slot]
        if {$hit ne {}} {return $hit}
    }
    set data [uplevel 1 $prepare]
    if {$path ne {}} {
        # Publish one atomically replaced file. A cache or quota failure must
        # not invalidate a successfully prepared representation.
        catch {
            set bytes [encoding convertto utf-8 $data]
            set directory [datasetPreviewCachePath $session $key]
            file mkdir $directory
            set header [list gxtxt.session_preview.derived.v1 $owner $id $key [clock seconds] [_datasetPreviewDerivedDigest $session $data]]
            resourceLifecycleWriteBytes $path "[encoding convertto utf-8 $header]\n$bytes"
            set resource [dict create path $directory subsystem dataset_preview category cache_reusable session $session]
            if {[llength [info commands ::tk]]} {
                # The derived file is already atomically visible to Preview.
                # Resource accounting can complete independently of the frame.
                catch {resourceManagementAsync observe $resource [list apply {{code result} {}}]}
            } else {
                catch {resourceManagementObserve $directory dataset_preview [dict create category cache_reusable session $session]}
            }
            datasetPreviewCacheEvict $session $key
        }
    }
    return $data
}
proc ::GX::datasetPreviewCacheRead {id key {allowStale 0}} {
    variable ::GX::PreviewCache::hits;variable ::GX::PreviewCache::decoded
    variable ::GX::PreviewCache::lockedDecoded
    set lock [_datasetLockRead $::GX::currentSession $id]
    if {$lock ne {}} {
        set slot [list $::GX::currentSession $key [dict get $lock token] representation]
        if {[dict exists $lockedDecoded $slot]} {
            set result [dict get $lockedDecoded $slot]
            set source [datasetPreviewCacheSource $id]
            if {[dict get $result source] eq $source && $key eq [_datasetPreviewPreparedKey $id [dict get $result options] $source]} {
                incr hits
                return $result
            }
        }
    }
    set dir [datasetPreviewCachePath $::GX::currentSession $key]
    set path [file join $dir representation.tcldict]
    if {![file isfile $path] || [file type $path] ne {file}} {dict unset decoded $path;return {}}
    set digest [file join $dir SHA256]
    if {![file isfile $digest] || [file type $digest] eq "link"} {return {}}
    if {[catch {set witness [_datasetPreviewFileWitness [list $path $digest]]}]} {return {}}
    if {$witness ne {} && [dict exists $decoded $path] && [dict get $decoded $path witness] eq $witness} {
        set result [dict get $decoded $path value]
    } else {
        if {[catch {
            set f [open $digest r];try {set expected [string trim [read $f 128]]} finally {close $f}
            set f [open $path rb];try {set bytes [read $f]} finally {close $f}
            set result [encoding convertfrom utf-8 $bytes]
            if {[string length $bytes] > 67108864} {set actual [sha256File $path]
            } else {set actual [_datasetPreviewDerivedDigest $::GX::currentSession $result]}
            if {$actual ne $expected ||
                ($witness ne {} && [_datasetPreviewFileWitness [list $path $digest]] ne $witness)} {error {Preview cache checksum changed}}
        }]} {dict unset decoded $path;return {}}
    }
    # A matching digest verifies bytes, not the representation's structure.
    # Disposable cache damage/unsupported records must be a cache miss, never a
    # missing-dictionary-key error that prevents normal Preview preparation.
    if {[catch {dict size $result}]} {return {}}
    foreach field {schema dataset_id key source options} {
        if {![dict exists $result $field]} {return {}}
    }
    if {[dict get $result schema] ne {gxtxt.session_preview.v1} ||
        [dict get $result dataset_id] ne $id || [dict get $result key] ne $key ||
        [catch {dict size [dict get $result options]}]} {return {}}
    # The native consumer needs both the prepared model envelope and its row
    # counts. Admit neither a partial native record nor invalid count text as a
    # hit: preparation must get a chance to replace the disposable record.
    set native [dict exists $result native_model]
    if {[dict exists $result kind] && [dict get $result kind] eq {native2d}} {set native 1}
    if {$native} {
        foreach field {native_model row_count displayed_points} {
            if {![dict exists $result $field]} {return {}}
        }
        set model [dict get $result native_model]
        if {[catch {dict size $model}] || ![dict exists $model panels] ||
            [catch {llength [dict get $model panels]}]} {return {}}
        foreach field {row_count displayed_points} {
            set value [dict get $result $field]
            if {![string is entier -strict $value] || $value<0} {return {}}
        }
    }
    if {[dict exists $result artifacts]} {
        if {[catch {dict size [dict get $result artifacts]}]} {return {}}
        dict for {name expected} [dict get $result artifacts] {
            if {[file tail $name] ne $name} {return {}}
            set artifact [file join $dir $name]
            if {![file isfile $artifact] || [file type $artifact] ne {file} ||
                [_sessionInspectionVerifiedDigest $::GX::currentSession $artifact $expected] ne $expected} {return {}}
        }
    }
    if {[dict exists $result media_artifact]} {
        # A copied Session retains the old absolute derivative path. Resolve
        # only an authenticated local artifact from this cache entry; never
        # follow the recorded path into the source Session. The ordinary
        # descriptor authority still admits the resulting local file.
        if {[catch {
            set artifact [dict get $result media_artifact]
            set name [file tail [dict get $artifact path]]
            if {![dict exists $result artifacts $name]} {error {Unlisted cached media artifact}}
            dict set artifact path [file join $dir $name]
            previewDescriptorSafeArtifact $artifact $dir
        }]} {return {}}
        dict set result media_artifact $artifact
    }
    if {$witness ne {}} {dict set decoded $path [dict create witness $witness value $result]}
    set source [datasetPreviewCacheSource $id]
    set currentKey [_datasetPreviewPreparedKey $id [dict get $result options] $source]
    set current [expr {[dict get $result source] eq $source && $key eq $currentKey}]
    if {!$current && !$allowStale} {return {}}
    if {[datasetField $id storage_provider {}] eq "remote"} {
        if {![llength [info commands ::winfo]]} {datasetRemoteVerify $id} elseif {![dict exists $::GX::PreviewCache::remoteVerified $key] || [dict get $::GX::PreviewCache::remoteVerified $key] ne [interactiveDocumentSessionToken]} {
            set current 0;dict set result remote_unverified 1
        }
    }
    dict set result current $current
    if {$lock ne {} && $current} {dict set lockedDecoded $slot $result}
    if {$key ne $currentKey} {dict set result invalidation_reason {Scientific source, render options, renderer implementation or configured preparation settings changed}}
    incr hits
    return $result
}
# A mismatched key alone cannot distinguish a superseded scientific binding
# from missing or damaged storage. Keep the original payload owner's failures.
proc ::GX::_datasetPreviewSuperseded {id options message} {
    set session $::GX::currentSession
    sessionInspectionDatasetPayload $id $session
    set metadata [datasetMetadataRead $session $id]
    set source [datasetPublicationV2DictDefault $metadata curve_digitizer.source_dataset_id {}]
    if {$source ne {}} {
        set linked [sessionInspectionDatasetPayload $source $session]
        set expected [datasetPublicationV2DictDefault $metadata curve_digitizer.source_sha256 {}]
        if {![string equal -nocase [dict get $linked sha256] $expected]} {
            error {Preview source raster does not match its published SHA-256}
        }
    }
    if {[dict exists $options processed_image dataset_id]} {
        sessionInspectionDatasetPayload [dict get $options processed_image dataset_id] $session
    }
    foreach origin [splitList [datasetField $id source_dataset_ids {}]] {
        # The provider's key uses these registered contracts, not their bytes.
        sessionInspectionDataset $origin $session
    }
    return -code error -errorcode {GXTXT PREVIEW SOURCE_SUPERSEDED} $message
}
proc ::GX::datasetPreviewCacheGenerate {id options {expectedKey {}}} {
    variable ::GX::PreviewCache::worker
    set prior $worker;set worker 1
    try {
        loadDatasetRegistry $::GX::currentSession
        set bound [regexp {^[0-9a-f]{64}$} $expectedKey]
        if {$bound && [datasetField $id id {}] eq {} && [file isfile [datasetRegistryPath $::GX::currentSession]]} {
            return -code error -errorcode {GXTXT PREVIEW SOURCE_SUPERSEDED} "Dataset '$id' is not registered in the Session."
        }
        set options [dict merge [_datasetPreviewConfiguredOptions $id] $options]
        set key [datasetPreviewCacheKey $id $options]
        if {$expectedKey ne {} && $key ne $expectedKey} {
            if {$bound} {_datasetPreviewSuperseded $id $options {Preview source changed before preparation}}
            error {Preview source changed before preparation}
        }
        set cached [datasetPreviewCacheRead $id $key]
        if {$cached ne {}} {return $cached}
        set source [datasetPreviewCacheSource $id]
        set dir [datasetPreviewCachePath $::GX::currentSession $key];file mkdir $dir
        file delete -force [file join $dir PREPARE_ERROR.tcldict]
        set result [_datasetPreviewCachePrepare $id $options $key $source $dir]
        set bytes [encoding convertto utf-8 $result]
        set path [file join $dir representation.tcldict]
        resourceLifecycleWriteBytes $path $bytes
        resourceLifecycleWriteBytes [file join $dir SHA256] [encoding convertto utf-8 [sha256File $path]]
        resourceManagementObserve $dir dataset_preview [dict create category cache_reusable session $::GX::currentSession]
        datasetPreviewCacheEvict $::GX::currentSession $key
        return $result
    } finally {set worker $prior}
}
# One preparation body for the normal cache writer and the reviewed future
# managed-worker publication owner. The caller owns the destination and captures
# source/options/key; this helper neither publishes a representation nor grants
# native admission. No worker request can select a destination through this API.
proc ::GX::_datasetPreviewCachePrepare {id options key source dir} {
    set preparationStarted [clock microseconds]
    variable ::GX::PreviewCache::worker
    set prior $worker;set worker 1
    try {
        set result [dict create schema gxtxt.session_preview.v1 dataset_id $id key $key source $source options $options generated_at [clock format [clock seconds] -gmt 1 -format %Y-%m-%dT%H:%M:%SZ] kind descriptive status ready]
        set tableFallback 0
        if {[datasetProviderFor $id] eq "remote"} {
            set remote [scientificExecutionRemoteCall [datasetField $id remote_node_id] [datasetField $id remote_session_id] dataset.preview $id [datasetField $id remote_revision] $options $dir]
            foreach field {native_model axes dimensions selections row_count displayed_points digitizer media_artifact description curve_status table_available} {if {[dict exists $remote $field]} {dict set result $field [dict get $remote $field]}}
            dict set result kind [dict get $remote kind]
        } else {
            set payload [sessionInspectionDatasetPayload $id $::GX::currentSession]
            set mesh [expr {[string tolower [dict get $payload format]] in {stl obj step stp vtp vtu vti}}]
            set artifact {}
            if {$mesh} {
                if {[catch {set artifact [meshDatasetPreviewArtifact $id $dir]} reason]} {dict set result description "Native3D standard frame unavailable: $reason. Canonical geometry remains available for explicit live consultation."}
            } else {set artifact [datasetPreviewMediaArtifact [dict get $payload path] [datasetField $id media_type] [datasetField $id format] [datasetField $id contract [datasetField $id kind]] $dir]}
            if {$artifact ne {}} {dict set result media_artifact $artifact;dict set result kind [expr {$mesh?"native3d":"media"}]}
            set axes [_datasetPreviewDefaultAxes $id]
            if {[_datasetPreviewCacheParameterTable $id]} {
                dict set result description {Typed Script parameter preset. Inspect its canonical parameter names, types and values in the Dataset table; this contract has no curve axes.}
            }
            foreach axis {x y z} {if {[dict exists $options $axis]} {dict set axes $axis [dict get $options $axis]}}
            dict set result axes $axes
            set dimensions {}
            set curveReady 1
            if {[dict get $axes x] ne {} && [dict get $axes y] ne {}} {
                puts "Preparing canonical Preview: $id"
                set renderOptions $options
                set hasWindow [dict exists $options source_window]
                set curveOnly [expr {$hasWindow && [datasetPublicationV2DictDefault $options explicit_curve_only 0]}]
                if {!$curveOnly} {set dimensions [scientificDatasetFilterDimensions $id]}
                if {$hasWindow} {
                    set window [_datasetPreviewSourceRequestNormalize $id [dict get $options source_window]]
                    dict set axes x [dict get $window x_variable_id];dict set axes y [dict get $window y_variable_id]
                    dict set result axes $axes
                    # One explicit source request always uses the existing bounded
                    # individual Curve Source, including a full >2M time interval.
                    # No grouped retained-row collector, new reader or reducer.
                    set filters {}
                    if {[dict get $window mode] eq {time}} {lappend filters [dict create filter_variable_id [dict get $window x_variable_id] predicate between_inclusive lower [dict get $window time_min] upper [dict get $window time_max]]}
                    set requests [list $filters]
                    dict unset renderOptions batch_plan
                    dict set renderOptions ordering {}
                    set selections [dict create @grouping {} @predicates $filters @single_series 1]
                } else {
                    set selections [datasetPublicationV2DictDefault $options selections {}]
                    if {$selections eq {}} {
                        set selections [dict create @grouping [_datasetPreviewDefaultGroups $dimensions] @predicates {} @single_series 0]
                    }
                    # A missing curve partition does not make the canonical table
                    # invalid. Catch only that owner-defined refusal; actual source,
                    # filter and renderer errors retain their ordinary error path.
                    if {[catch {
                        set plan [_scientificDatasetFilterPlan $dimensions [dict remove $selections @hidden_filters] 1]
                    } reason details]} {
                        if {[dict get $details -errorcode] ne {GXTXT SCIENTIFIC_DATASET CURVE_MEMBERSHIP_AMBIGUOUS}} {
                            return -options $details $reason
                        }
                        if {[datasetPublicationV2DictDefault $options explicit_curve_only 0]} {
                            return -options $details $reason
                        }
                        set numeric [dict get $axes numeric]
                        set x [dict get $axes x];set y [dict get $axes y]
                        if {$x eq $y || $x ni $numeric || $y ni $numeric} {
                            error {Preview needs distinct enabled rank-one numeric X/Y Variables.}
                        }
                        set projection [list $x $y]
                        set ordering [datasetPublicationV2DictDefault $options ordering {}]
                        if {$ordering ne {}} {
                            if {$ordering ni $numeric} {error {Preview ordering requires an enabled rank-one numeric Variable.}}
                            if {$ordering ni $projection} {lappend projection $ordering}
                        }
                        set filters [graphSeriesNormalizeFilters $id [scientificDatasetFilterSelectionPredicates $dimensions [dict remove $selections @hidden_filters]]]
                        foreach filter $filters {
                            set vid [dict get $filter filter_variable_id]
                            if {$vid ni $projection} {lappend projection $vid}
                        }
                        # Reuse table admission for shared row dimensions/counts;
                        # a zero-row range validates the projection without a scan.
                        set stream [tableStreamOpenDataset $::GX::currentSession $id $projection 1 {start 0 count 0}]
                        tableStreamClose $stream
                        set curveReady 0
                        set tableFallback 1
                        dict set result curve_status grouping_required
                        dict set result description {Canonical table Preview. No curve was prepared because its grouping is not defined. The table shows original rows without applying plot filters. Configure independent grouping variables or explicitly confirm a single scientific series to draw a graph.}
                    }
                    if {$curveReady} {
                        native2DEnsure
                        if {[llength [info commands ::gx::native2d::_preview_batch]]} {
                            dict set plan dataset_id $id
                            # A single unfiltered signal already has a bounded native
                            # Curve Source display owner. Batch retains selected rows
                            # for sorting/grouping and deliberately caps them at 2M;
                            # do not send an ordinary full-resolution waveform there.
                            set continuity [datasetPublicationV2DictDefault [datasetMetadataRead $::GX::currentSession $id] curve_source.continuity_policy {}]
                            if {[dict get $plan group_variable_ids] eq {} && [dict get $plan filters] eq {} &&
                                [datasetPublicationV2DictDefault $options ordering {}] eq {} && $continuity eq {}} {
                                set requests [list {}]
                            } else {
                                dict set renderOptions batch_plan $plan
                                set requests {}
                            }
                        } else {
                            set requests [scientificDatasetFilterRequests $dimensions [dict remove $selections @hidden_filters] 1]
                        }
                    }
                }
                dict set result selections $selections
                dict set result dimensions $dimensions
                if {[dict exists $options ordering]} {dict set result ordering [dict get $options ordering]}
                if {$curveReady} {
                    set receipt [scientificDatasetPreviewFiltered $id [dict get $axes x] [dict get $axes y] [file join $dir standard.png] $requests $renderOptions]
                    dict set result kind native2d
                    foreach field {native_model row_count displayed_points} {dict set result $field [dict get $receipt $field]}
                    if {[dict exists $receipt native_provider]} {dict set result native_provider [dict get $receipt native_provider]}
                    if {!$curveOnly} {
                        set nativeOverlay [datasetPublicationV2DictDefault $receipt native_overlay {}]
                        if {$nativeOverlay ne {} && ([catch {dict get $nativeOverlay native_provider receipt source_receipt cache_key} overlayKey] || $overlayKey ne $key)} {set nativeOverlay {}}
                        if {![catch {set digitizer [datasetDigitizerPreviewPrepare $id $selections $dimensions $dir [datasetPublicationV2DictDefault $options processed_image {}] $nativeOverlay]} message]} {if {$digitizer ne {}} {dict set result digitizer $digitizer}} else {dict set result description "Source raster/Quality unavailable: $message"}
                    }
                }
            } else {
                if {!$mesh && ![dict exists $result media_artifact] && ![_datasetPreviewCacheParameterTable $id]} {
                    set arrayPath [file join $dir array-standard.png]
                    if {![catch {set arrayDescription [scientificDatasetArrayPreview $id $arrayPath nativeReceipt $options]}] && $arrayDescription ne {}} {
                        dict set result media_artifact [dict create path $arrayPath media_type image/png label {Bounded original array cells}]
                        dict set result kind array;dict set result description $arrayDescription
                        if {$nativeReceipt ne {}} {dict set result native_provider $nativeReceipt}
                    }
                }
                if {![dict exists $result media_artifact] && ![dict exists $result description]} {dict set result description "Dataset $id: [datasetField $id kind]. Use Open Dataset for supported media, geometry or explicit multidimensional selection."}
            }
            # The first canonical table page is independent of every plot
            # setting. Prepare it once for all representations of this source.
            if {$tableFallback} {
                # This page is the accepted representation, not an optional
                # companion. Do not mask an unreadable or unsupported table.
                set page [_datasetPreviewTableCached $::GX::currentSession $id {start 0 count 100 variable_ids {}}]
                if {![dict get $page available]} {
                    error [datasetPublicationV2DictDefault $page reason {Canonical table Preview is unavailable.}]
                }
                dict set result table_available 1
            } elseif {![datasetPublicationV2DictDefault $options explicit_curve_only 0] &&
                ![catch {_datasetPreviewTableCached $::GX::currentSession $id {start 0 count 100 variable_ids {}}} page]} {
                dict set result table_available [dict get $page available]
            }
        }
        if {[datasetPreviewCacheSource $id] ne $source || [datasetPreviewCacheKey $id $options] ne $key} {
            _datasetPreviewSuperseded $id $options {Preview source or linked image changed during preparation}
        }
        set artifacts {}
        foreach path [glob -nocomplain -type f -directory $dir *] {
            if {[file tail $path] in {representation.tcldict SHA256}} continue
            if {[file type $path] eq "link"} {error {Derived Preview artifacts must not be symlinks}}
            dict set artifacts [file tail $path] [sha256File $path]
        }
        dict set result artifacts $artifacts
        dict set result preparation_ms [expr {([clock microseconds]-$preparationStarted)/1000.0}]
        return $result
    } finally {set worker $prior}
}
proc ::GX::datasetPreviewCacheRequest {id {options {}} {callback {}}} {
    tailcall ::GX::_datasetPreviewCacheRequest $id $options $callback {}
}
proc ::GX::_datasetPreviewBrowserSubmit {key parameters options browser callback} {
    if {$browser eq {}} {
        tailcall ::GX::_scriptJobSubmitCore dataset-preview $parameters $options $callback
    }
    set session [dict get $options session]
    set token [dict get $browser token]
    if {![_datasetPreviewAdvisoryCurrent [list $session $token]]} {error {Original Browser Preview Session changed}}
    file lstat $session s
    set f [open /proc/[pid]/stat];try {set procStat [read $f]} finally {close $f}
    set start [lindex [string trim [string range $procStat [expr {[string last ) $procStat]+1}] end]] 19]
    set owner [dict create owner_kind dataset_preview_browser_v1 session $session session_dev $s(dev) session_ino $s(ino) uid $s(uid) \
        gui_pid [pid] gui_startticks $start root_token $token intent_id browser-[dict get $browser generation] \
        dataset_id [dict get $parameters dataset_id] expected_key $key]
    set submission [_scriptJobSubmission core-service:dataset-preview $parameters [dict merge $options {core_service dataset-preview}]]
    dict set submission request _preview_browser_owner $owner
    tailcall ::GX::scriptJobAsync [list {*}[dict get $submission command] --framework-preview] [dict get $submission request] $callback
}
proc ::GX::_datasetPreviewCacheRequest {id options callback browser {advisory {}} {retryBrowser {}}} {
    variable ::GX::PreviewCache::tasks;variable ::GX::PreviewCache::misses
    set session $::GX::currentSession;set activation [_datasetPreviewActivationSnapshot];set key [datasetPreviewCacheKey $id $options]
    if {$browser ne {} && [dict exists $browser expected_key] && $key ne [dict get $browser expected_key]} {
        error {Preview source or settings changed while waiting. Select Render to prepare the current source.}
    }
    set cached [datasetPreviewCacheRead $id $key]
    if {$cached ne {}} {
        if {$advisory ne {}} {return $key}
        if {[datasetField $id storage_provider {}] eq "remote" && [llength [info commands ::winfo]]} {
            dict unset ::GX::PreviewCache::remoteVerified $key
            set node [dict get [scientificExecutionNodes] [datasetField $id remote_node_id]]
            set request [dict create node [_scientificExecutionNodeTransport $node] session_id [datasetField $id remote_session_id] operation dataset.metadata arguments [list $id [datasetField $id remote_revision]]]
            scriptJobAsync [list [runtimeToolResolve python] -B [file join $::GX::scriptDir core python gxtxt_remote_transport.py]] $request [list ::GX::_datasetPreviewCacheRemoteVerified $id $key [interactiveDocumentSessionToken] $callback]
        } elseif {$callback ne {}} {after idle [list {*}$callback [dict create status ready key $key cache_hit 1]]}
        return $key
    }
    if {[dict exists $tasks $key]} {
        if {$advisory ne {}} {return $key}
        if {$browser ne {} && ![_datasetPreviewLiveAdmit $key $id $options $callback $browser 0]} {return {}}
        if {$browser ne {} && ![dict exists $tasks $key cancelled]} {dict set tasks $key preview_browser $browser}
        if {[dict exists $tasks $key cancelled]} {
            # A new Render is not a subscriber to the cancelled generation.
            # Drain that Job first, then request the same source/options again.
            if {![dict exists $tasks $key retry]} {
                dict set tasks $key retry [dict create id $id options $options session_token [interactiveDocumentSessionToken] callbacks {} legacy_joined 0]
            }
            if {$browser ne {}} {dict set tasks $key retry preview_browser $browser}
            if {!$::GX::PreviewCache::watchCalling} {dict set tasks $key retry legacy_joined 1}
            if {$callback ne {}} {set callbacks [dict get $tasks $key retry callbacks];lappend callbacks $callback;dict set tasks $key retry callbacks $callbacks}
        } else {
            if {$advisory eq {} && !$::GX::PreviewCache::watchCalling &&
                    [dict exists $tasks $key advisory_id]} {
                dict set tasks $key advisory_foreground 1
            }
            if {!$::GX::PreviewCache::watchCalling} {dict set tasks $key legacy_joined 1}
            if {$callback ne {}} {set callbacks [dict get $tasks $key callbacks];lappend callbacks $callback;dict set tasks $key callbacks $callbacks}
        }
        return $key
    }
    set native [datasetPreviewProviderSelect $id standard [datasetPublicationV2DictDefault $options primary_component {}]]
    set managed [expr {($::GX::PreviewCache::watchCalling || [dict get $native status] eq {candidate}) &&
        [auto_execok setsid] ne {} && [auto_execok tclsh] ne {}}]
    if {$browser ne {} && !$managed && ![_datasetPreviewLiveAdmit $key $id $options $callback $browser 1]} {return {}}
    if {$advisory ne {} && ![_datasetPreviewAdvisoryCurrent $advisory]} {return {}}
    set owner [expr {$browser eq {} ? $retryBrowser : $browser}]
    incr misses
    dict unset ::GX::PreviewCache::outcomes $key
    dict set tasks $key [dict create session $session session_token [interactiveDocumentSessionToken] id $id options $options preview_activation $activation callbacks [expr {$callback eq {}?{}:[list $callback]}] job_id {} creator [expr {$::GX::PreviewCache::watchCalling ? {watch} : {legacy}}] legacy_joined [expr {!$::GX::PreviewCache::watchCalling}]]
    if {$owner ne {}} {dict set tasks $key preview_browser $owner}
    if {$managed} {
        _datasetPreviewCacheManagedStart $key $advisory
    } else {
        dict set tasks $key execution_kind durable_job
        try {
            set parameters [dict create dataset_id $id options $options expected_key $key]
            set jobOptions [dict create session $session preview_activation $activation]
            if {$advisory eq {}} {
                _datasetPreviewBrowserSubmit $key $parameters $jobOptions $owner [list ::GX::_datasetPreviewCacheSubmitted $key]
            } else {
                _datasetPreviewAdvisorySubmit $key $advisory $parameters $jobOptions
            }
        } on error {reason details} {
            if {$advisory ne {} && [dict exists $tasks $key advisory_id] &&
                    [dict exists $::GX::PreviewCache::advisoryPending [dict get $tasks $key advisory_id]]} {
                # A failed acknowledgement did not establish that the
                # original Supervisor reservation closed. Keep its scope and
                # its dispatch slot until the original fence resolves it.
                return $key
            }
            # A synchronous exception installed no completion callback. Only
            # the Supervisor can establish whether a Job was actually admitted.
            dict unset tasks $key
            if {$browser ne {}} {append reason " Check Jobs before retrying."}
            return -options $details $reason
        }
    }
    return $key
}
proc ::GX::_datasetPreviewCacheManagedStart {key {advisory {}}} {
    variable ::GX::PreviewCache::tasks
    set entry [dict get $tasks $key]
    set generation [incr ::GX::PreviewCache::managedSerial]
    dict set tasks $key execution_kind managed_request
    dict set tasks $key managed_generation $generation
    dict set tasks $key request_id {}
    set payload [dict create schema gxtxt.preview_worker.v1 session [dict get $entry session] dataset_id [dict get $entry id] options [dict get $entry options] expected_key $key preview_activation [dict get $entry preview_activation]]
    set command [list [auto_execok setsid] [auto_execok tclsh] [file join $::GX::scriptDir core tcl dataset_preview_worker_v1.tcl] $::GX::scriptDir]
    if {[catch {
        if {[string bytelength $payload]>1048576} {error {Preview worker request exceeds1MiB}}
        set callback [list ::GX::_datasetPreviewCacheManagedDone $key $generation]
        set limits {timeout_ms 120000 max_bytes 65536 process_group 1 ui_lifetime 1 separate_stderr 1 label {Dataset Preview preparation}}
        if {$advisory eq {}} {
            set request [scriptJobAsync $command $payload $callback $limits]
        } else {
            set request [_datasetPreviewAdvisoryLaunch managed {} $command $payload $callback $limits]
        }
    } reason]} {
        after idle [list ::GX::_datasetPreviewCacheFinish $key [dict create status error key $key execution_kind managed_request job_id {} request_id {} message $reason]]
        return
    }
    dict set tasks $key request_id $request
    after idle [list ::GX::_datasetPreviewCacheManagedPreparing $key $generation]
}
proc ::GX::_datasetPreviewCacheManagedPreparing {key generation} {
    variable ::GX::PreviewCache::tasks
    if {![dict exists $tasks $key managed_generation] || [dict get $tasks $key managed_generation]!=$generation || [dict exists $tasks $key cancelled]} return
    set entry [dict get $tasks $key]
    set response [dict create status preparing state RUNNING key $key execution_kind managed_request request_id [dict get $entry request_id] job_id {}]
    foreach callback [dict get $entry callbacks] {uplevel #0 [list {*}$callback $response]}
}
proc ::GX::_datasetPreviewCacheManagedDone {key generation response} {
    variable ::GX::PreviewCache::tasks
    if {![dict exists $tasks $key managed_generation] || [dict get $tasks $key managed_generation]!=$generation} return
    set entry [dict get $tasks $key]
    if {[catch {dict get $response ok} ok] || ![string is boolean -strict $ok] || (!$ok && ![dict exists $response error])} {set response [dict create ok 0 error {Preview worker returned a malformed control envelope}]}
    set result [dict create status error key $key execution_kind managed_request request_id [dict get $entry request_id] job_id {} cache_hit 0]
    if {[dict exists $entry cancelled]} {dict set result message {Preview preparation cancelled}
    } elseif {[catch {interactiveDocumentSessionToken} token] || $token ne [dict get $entry session_token] || $::GX::currentSession ne [dict get $entry session]} {
        dict set result message {Preview preparation cancelled: Session lifetime changed}
    } elseif {![dict get $response ok]} {dict set result message [dict get $response error]
    } elseif {[catch {
        if {[dict get $response result key] ne $key || [dict get $response result dataset_id] ne [dict get $entry id]} {error {Preview worker returned a mismatched source/key}}
        _datasetPreviewCacheValidateCompletion $key $entry
    } reason]} {dict set result message $reason
    } else {dict set result status ready}
    if {[dict exists $response diagnostic_tail]} {dict set result diagnostic_tail [dict get $response diagnostic_tail]}
    _datasetPreviewCacheFinish $key $result
}
proc ::GX::_datasetPreviewCacheRemoteVerified {id key token callback response} {
    if {[catch {interactiveDocumentSessionToken} current] || $token ne $current} {
        # A terminal notification still owns subscription cleanup even when its
        # Session has gone. Do not grant verification to the old lifetime.
        set result [dict create status error key $key message {Preview verification cancelled: Session lifetime changed}]
    } elseif {[dict get $response ok]} {
        dict set ::GX::PreviewCache::remoteVerified $key $token
        set result [dict create status ready key $key cache_hit 1]
    } else {set result [dict create status error key $key message [dict get $response error]]}
    if {$callback ne {}} {uplevel #0 [list {*}$callback $result]}
}
proc ::GX::_datasetPreviewCacheSubmitted {key response} {
    variable ::GX::PreviewCache::tasks
    if {![dict exists $tasks $key]} return
    if {![dict get $response ok]} {_datasetPreviewCacheFinish $key [dict create status error message [dict get $response error]];return}
    dict set tasks $key job_id [dict get $response result id]
    if {[dict exists $tasks $key cancelled]} {_datasetPreviewCacheCancelJob [dict get $response result id]}
    after 150 [list ::GX::_datasetPreviewCachePoll $key]
}
proc ::GX::_datasetPreviewCachePoll {key} {
    variable ::GX::PreviewCache::tasks
    if {![dict exists $tasks $key]} return
    set entry [dict get $tasks $key]
    if {[catch {
        scriptJobAsync [scriptJobCommand describe [dict get $entry job_id]] {} [list ::GX::_datasetPreviewCachePolled $key]
    } reason]} {_datasetPreviewCacheFinish $key [dict create status error message $reason]}
}
proc ::GX::_datasetPreviewCachePolled {key response} {
    variable ::GX::PreviewCache::tasks
    if {![dict exists $tasks $key]} return
    set entry [dict get $tasks $key]
    if {![dict get $response ok]} {_datasetPreviewCacheFinish $key [dict create status error message [dict get $response error]];return}
    set job [dict get $response result]
    if {[dict get $job state] ni {COMPLETED FAILED CANCELLED INTERRUPTED}} {
        after 200 [list ::GX::_datasetPreviewCachePoll $key]
        set progress [dict create status preparing state [dict get $job state] key $key job_id [dict get $entry job_id]]
        foreach callback [dict get $entry callbacks] {after 0 [list {*}$callback $progress]}
        return
    }
    set status [expr {[dict get $job state] eq "COMPLETED"?"ready":"error"}]
    if {$status eq {ready} && [catch {_datasetPreviewCacheValidateCompletion $key $entry} reason]} {
        set status error
        dict set job error $reason
    }
    if {[datasetPublicationV2DictDefault $job error {}] eq {}} {dict set job error [dict get $job state]}
    set result [dict create status $status key $key job_id [dict get $entry job_id] message [datasetPublicationV2DictDefault $job error [dict get $job state]] cache_hit 0]
    if {$status eq {error} && [dict get $job state] eq {FAILED} &&
        [regexp {^Worker exit status -?[0-9]+$} [dict get $result message]] &&
        [datasetPublicationV2DictDefault $job reference {}] eq {core-service:dataset-preview} &&
        [datasetPublicationV2DictDefault $job source_sha256 {}] ne {}} {
        # The original fixed CORE service keeps its protected refusal in the
        # original Job log. Read a bounded tail through that owner, outside Tk;
        # the scientific result remains FAILED, including if details expire.
        set id [dict get $entry job_id]
        set callback [list ::GX::_datasetPreviewCacheFailureDetails $key $id [dict get $job source_sha256] $result]
        if {![catch {set request [scriptJobAsync [scriptJobCommand log_read $id 0 8192 1] {} $callback \
            {timeout_ms 5000 max_bytes 65536 process_group 1 ui_lifetime 0 label {Dataset Preview failure details}}]}]} {
            dict set tasks $key request_id $request
            return
        }
    }
    _datasetPreviewCacheFinish $key $result
}
proc ::GX::_datasetPreviewCacheFailureDetails {key id sourceHash result response} {
    variable ::GX::PreviewCache::tasks
    if {![dict exists $tasks $key job_id] || [dict get $tasks $key job_id] ne $id} return
    set entry [dict get $tasks $key]
    if {[dict exists $entry cancelled]} {dict set result message {Preview preparation cancelled}
    } elseif {[dict get $entry session] ne $::GX::currentSession ||
        [catch {interactiveDocumentSessionToken} token] || $token ne [dict get $entry session_token]} {
        dict set result message {Preview preparation cancelled: Session lifetime changed}
    } else {
        # Optional diagnostic parsing never replaces the original failure if
        # the log has expired, differs from this Job or is malformed.
        catch {
            if {[dict get $response ok]} {
                set log [dict get $response result]
                if {[dict get $log available] && [dict get $log complete] &&
                    [dict get $log job_id] eq $id && [dict get $log source_sha256] eq $sourceHash} {
                    set detail [_datasetPreviewCacheBridgeFailure [dict get $log content]]
                    if {$detail ne {}} {dict set result message $detail}
                }
            }
        }
    }
    _datasetPreviewCacheFinish $key $result
}
proc ::GX::_datasetPreviewCacheBridgeFailure {content} {
    set prefix {gxtxt.GXTXTBridgeError: }
    set operation {DATASET_PREVIEW_API_v1/cache_generate: }
    foreach line [lreverse [split $content \n]] {
        set line [string trim $line]
        if {$line eq {MemoryError} || [string match {MemoryError:*} $line] ||
                [string match {*: Cannot allocate memory} $line]} {
            return {Operating-system memory was insufficient to prepare this Preview. Retry when memory is available.}
        }
        if {![string match "$prefix*" $line]} continue
        set start [string first $operation $line [string length $prefix]]
        if {$start<0} continue
        set detail [string trim [string range $line [expr {$start+[string length $operation]}] end]]
        if {$detail eq {} || [string length $detail]>2048 || [regexp {[\x00-\x08\x0b-\x1f]} $detail]} {return {}}
        return $detail
    }
    return {}
}
# Job completion proves execution ended; current usable Preview state belongs to
# the cache owner. Both execution routes apply the same existing source/key/read
# guards before notifying ready. This does not grant native-provider admission.
proc ::GX::_datasetPreviewCacheValidateCompletion {key entry} {
    if {[dict exists $entry cancelled]} {error {Preview preparation cancelled}}
    if {[catch {interactiveDocumentSessionToken} token] || $token ne [dict get $entry session_token] || $::GX::currentSession ne [dict get $entry session]} {error {Preview preparation cancelled: Session lifetime changed}}
    set id [dict get $entry id]
    if {[datasetPreviewCacheKey $id [dict get $entry options]] ne $key} {error {Preview source or preparation settings changed before completion}}
    set prepared [datasetPreviewCacheRead $id $key]
    if {$prepared eq {}} {error {Preview worker output is absent, damaged or stale}}
    return $prepared
}
proc ::GX::_datasetPreviewCacheFinish {key response} {
    variable ::GX::PreviewCache::tasks
    if {![dict exists $tasks $key]} return
    set entry [dict get $tasks $key];dict unset tasks $key
    dict set response key $key
    if {![dict exists $response execution_kind]} {dict set response execution_kind [datasetPublicationV2DictDefault $entry execution_kind durable_job]}
    if {![dict exists $response job_id]} {dict set response job_id [dict get $entry job_id]}
    if {![dict exists $response request_id]} {dict set response request_id [datasetPublicationV2DictDefault $entry request_id {}]}
    if {[dict get $response status] eq "ready" && [dict get $entry session] eq $::GX::currentSession && [datasetField [dict get $entry id] storage_provider {}] eq "remote" && ![catch {interactiveDocumentSessionToken} token]} {dict set ::GX::PreviewCache::remoteVerified $key $token}
    if {[dict get $response status] eq "error"} {
        # This diagnostic is disposable. Failure to write it must not lose the
        # terminal outcome or prevent existing subscribers from draining.
        if {[catch {
            set dir [datasetPreviewCachePath [dict get $entry session] $key]
            file mkdir $dir
            resourceLifecycleWriteBytes [file join $dir PREPARE_ERROR.tcldict] [encoding convertto utf-8 [dict merge $response [dict create dataset_id [dict get $entry id] generated_at [clock format [clock seconds] -gmt 1 -format %Y-%m-%dT%H:%M:%SZ]]]]
        } reason]} {dict set response cache_record_error $reason}
    }
    dict set ::GX::PreviewCache::outcomes $key $response
    while {[dict size $::GX::PreviewCache::outcomes]>128} {dict unset ::GX::PreviewCache::outcomes [lindex [dict keys $::GX::PreviewCache::outcomes] 0]}
    # Each terminal consumer runs in its own event turn. Cache/source validation,
    # widget adoption and publication observers must not accumulate into one
    # long fileevent callback on the Tcl/Tk thread.
    foreach callback [dict get $entry callbacks] {after 0 [list {*}$callback $response]}
    if {[dict exists $entry retry]} {
        set retry [dict get $entry retry]
        set callbacks [dict get $retry callbacks]
        set reason {}
        if {[dict get $entry session] ne $::GX::currentSession || [catch {interactiveDocumentSessionToken} token] || [dict get $retry session_token] ne $token} {
            set reason {Preview retry cancelled: Session lifetime changed}
        } elseif {[catch {datasetPreviewCacheKey [dict get $retry id] [dict get $retry options]} currentKey] || $currentKey ne $key} {
            set reason {Preview retry cancelled: scientific source or preparation settings changed; select Render again}
        }
        if {$reason ne {}} {
            # Complete subscription bookkeeping without starting work for a
            # closed/reopened Session. Its consumer retains its own token guard.
            foreach callback $callbacks {uplevel #0 [list {*}$callback [dict create status error key $key message $reason]]}
            return
        }
        if {![llength $callbacks]} {set callbacks [list {}]}
        set prior $::GX::PreviewCache::watchCalling
        set ::GX::PreviewCache::watchCalling [expr {![dict get $retry legacy_joined]}]
        try {
            set browser [datasetPublicationV2DictDefault $retry preview_browser {}]
            foreach callback $callbacks {_datasetPreviewCacheRequest [dict get $retry id] [dict get $retry options] $callback {} {} $browser}
        } finally {set ::GX::PreviewCache::watchCalling $prior}
    }
}
proc ::GX::datasetPreviewCacheStatus {key} {
    if {[dict exists $::GX::PreviewCache::tasks $key]} {
        set task [dict get $::GX::PreviewCache::tasks $key]
        return [dict create status preparing key $key job_id [dict get $task job_id] execution_kind [datasetPublicationV2DictDefault $task execution_kind durable_job] request_id [datasetPublicationV2DictDefault $task request_id {}]]
    }
    if {[dict exists $::GX::PreviewCache::outcomes $key]} {return [dict get $::GX::PreviewCache::outcomes $key]}
    return [dict create status missing key $key]
}
proc ::GX::_datasetPreviewCacheTaskScope {key token} {
    variable ::GX::PreviewCache::tasks
    if {![dict exists $tasks $key]} {return absent}
    if {[dict get $tasks $key session] ne $::GX::currentSession ||
        [dict get $tasks $key session_token] ne $token} {return foreign}
    if {[dict exists $tasks $key cancelled]} {return cancelled}
    return join
}
proc ::GX::datasetPreviewCacheCancel {key} {
    variable ::GX::PreviewCache::tasks
    if {![dict exists $tasks $key]} return
    set job [dict get $tasks $key job_id]
    if {$job ne {}} {_datasetPreviewCacheCancelJob $job}
    if {[dict exists $tasks $key request_id] && [dict get $tasks $key request_id] ne {}} {
        scriptJobRequestCancel [dict get $tasks $key request_id]
    }
    dict set tasks $key cancelled 1
    dict set tasks $key callbacks {}
    dict unset tasks $key retry
}
proc ::GX::_datasetPreviewCacheCancelJob {job} {
    if {[llength [info commands winfo]]} {scriptJobAsync [scriptJobCommand cancel $job] {} {} {timeout_ms 5000 max_bytes 1048576 label {Dataset Preview cancellation}}} else {scriptJobCancel $job}
}
proc ::GX::datasetPreviewCacheSubscribe {id options callback} {
    tailcall ::GX::_datasetPreviewCacheSubscribe $id $options $callback 0
}
proc ::GX::_datasetPreviewCacheSubscribe {id options callback foreground} {
    set ticket preview-watch-[incr ::GX::PreviewCache::watchSerial]
    set prior $::GX::PreviewCache::watchCalling;set ::GX::PreviewCache::watchCalling 1
    try {set key [datasetPreviewCacheRequest $id $options [list ::GX::_datasetPreviewCacheSubscriptionDone $ticket]]} finally {set ::GX::PreviewCache::watchCalling $prior}
    dict set ::GX::PreviewCache::watches $ticket [dict create key $key callback $callback session [interactiveDocumentSessionToken] foreground $foreground]
    return [dict create ticket $ticket key $key]
}
proc ::GX::_datasetPreviewCacheSubscriptionDone {ticket response} {
    if {![dict exists $::GX::PreviewCache::watches $ticket]} return
    set watch [dict get $::GX::PreviewCache::watches $ticket]
    if {[dict get $response status] ne {preparing}} {dict unset ::GX::PreviewCache::watches $ticket}
    if {[catch {interactiveDocumentSessionToken} current] || [dict get $watch session] ne $current} return
    if {[dict get $watch callback] ne {}} {uplevel #0 [list {*}[dict get $watch callback] $response]}
}
proc ::GX::datasetPreviewCacheUnsubscribe {ticket} {
    if {![dict exists $::GX::PreviewCache::watches $ticket]} {return 0}
    set key [dict get $::GX::PreviewCache::watches $ticket key];dict unset ::GX::PreviewCache::watches $ticket
    dict for {other watch} $::GX::PreviewCache::watches {if {[dict get $watch key] eq $key} {return 1}}
    if {[dict exists $::GX::PreviewCache::tasks $key]} {
        set task [dict get $::GX::PreviewCache::tasks $key]
        set legacy [datasetPublicationV2DictDefault $task legacy_joined 1]
        if {[dict exists $task retry] && [dict get $task retry legacy_joined]} {set legacy 1}
        if {[datasetPublicationV2DictDefault $task creator legacy] eq {watch} && !$legacy} {datasetPreviewCacheCancel $key}
    }
    return 1
}
proc ::GX::datasetPreviewCachePublished {session receipt} {
    variable ::GX::PreviewCache::worker
    if {$worker || [info exists ::env(GXTXT_PREVIEW_WORKER)] || $session ne $::GX::currentSession || [dict get $receipt change_kind] in {session namespace}} return
    # A reserved creation stage is not yet a stable Session location. Defer
    # speculative prewarming until ordinary promotion/open; explicit requests
    # keep their existing authority and the Generator drains them before move.
    if {[_sessionGeneratorStagingActive $session]} return
    datasetPreviewCacheInit
    if {![configurationGet preview.cache_enabled]} return
    set origin [expr {[llength [info commands winfo]] ? {gui} : {headless}}]
    foreach id [lsort -unique [concat [dict get $receipt added] [dict get $receipt changed]]] {
        if {[datasetField $id id {}] ne {}} {
            after idle [list ::GX::_datasetPreviewCachePrewarm $session [interactiveDocumentSessionToken] $id $origin]
        }
    }
}
proc ::GX::_datasetPreviewCachePrewarm {session token id {origin gui}} {
    if {$session ne $::GX::currentSession || [catch {interactiveDocumentSessionToken} current] || $current ne $token || [datasetField $id id {}] eq {}} return
    # Do not submit a speculative scientific curve Job for a parameter record.
    # Explicit inspection retains the existing descriptive/table Preview path.
    if {[_datasetPreviewCacheParameterTable $id]} return
    set scope [list $session $token]
    if {$::GX::PreviewCache::advisoryFrozen || $::GX::PreviewCache::advisoryApplicationClosing} {
        dict set ::GX::PreviewCache::advisoryDeferred [list $scope $id $origin] 1
        return
    }
    if {$origin eq {headless} && ![llength [info commands winfo]]} {
        catch {datasetPreviewCacheRequest $id}
    } elseif {$origin eq {gui} && [_datasetPreviewAdvisoryCurrent $scope]} {
        dict set ::GX::PreviewCache::advisoryQueue [list $scope $id] 1
        _datasetPreviewAdvisorySchedule
    }
}
proc ::GX::_datasetPreviewAdvisorySchedule {} {
    variable ::GX::PreviewCache::advisoryQueue
    variable ::GX::PreviewCache::advisoryActive
    variable ::GX::PreviewCache::advisoryTimer
    if {$advisoryQueue eq {} || $advisoryActive ne {} || $advisoryTimer ne {} ||
            $::GX::PreviewCache::advisoryPending ne {} ||
            $::GX::PreviewCache::advisoryFrozen || $::GX::PreviewCache::advisoryApplicationClosing} return
    set advisoryTimer [after idle ::GX::_datasetPreviewAdvisoryNext]
}
proc ::GX::_datasetPreviewAdvisoryNext {} {
    variable ::GX::PreviewCache::advisoryQueue
    variable ::GX::PreviewCache::advisoryActive
    set ::GX::PreviewCache::advisoryTimer {}
    if {$advisoryActive ne {} || $::GX::PreviewCache::advisoryPending ne {} ||
            $::GX::PreviewCache::advisoryFrozen || $::GX::PreviewCache::advisoryApplicationClosing} return
    if {$advisoryQueue eq {}} return
    set request [lindex [dict keys $advisoryQueue] 0]
    dict unset advisoryQueue $request
    lassign $request scope id
    if {![_datasetPreviewAdvisoryCurrent $scope] || ![configurationGet preview.cache_enabled] ||
            [_sessionGeneratorStagingActive [lindex $scope 0]] ||
            [datasetField $id id {}] eq {} || [_datasetPreviewCacheParameterTable $id]} {
        _datasetPreviewAdvisorySchedule
        return
    }
    set ticket [incr ::GX::PreviewCache::advisorySerial]
    set advisoryActive [dict create ticket $ticket phase checking]
    catch {_datasetPreviewCacheRequest $id {} {} {} $scope}
    if {[dict get $advisoryActive phase] eq {checking}} {_datasetPreviewAdvisoryRelease $ticket}
}
proc ::GX::_datasetPreviewAdvisoryLaunch {kind intent command payload callback limits} {
    variable ::GX::PreviewCache::advisoryActive
    set ticket [dict get $advisoryActive ticket]
    dict set advisoryActive phase launched
    dict set advisoryActive kind $kind
    dict set advisoryActive intent $intent
    if {$kind eq {durable}} {
        set prefix [dict get $::GX::PreviewCache::advisoryPending $intent prefix]
        dict set advisoryActive authority_prefix $prefix
        dict set advisoryActive authority_identity [_datasetPreviewAdvisoryAuthorityIdentity $prefix]
    }
    # If transport startup itself fails, tracked startup reports uncertainty.
    # A missing request or identities freezes further speculation.
    set request [_scriptJobAsyncTracked $command $payload         [list ::GX::_datasetPreviewAdvisoryHelperDone $ticket $callback] $limits]
    dict set advisoryActive request $request
    set identities {}
    if {[dict exists $::GX::scriptJobRequests $request tracked_identities]} {
        set entry [dict get $::GX::scriptJobRequests $request]
        set captured [dict get $entry tracked_identities]
        if {$captured ne {} && [lsort [dict keys $captured]] eq [lsort [dict get $entry pids]]} {
            set identities $captured
        }
    }
    dict set advisoryActive identities $identities
    return $request
}
proc ::GX::_datasetPreviewAdvisoryHelperDone {ticket callback response} {
    variable ::GX::PreviewCache::advisoryActive
    try {
        uplevel #0 [list {*}$callback $response]
    } finally {
        if {[dict exists $advisoryActive ticket] && [dict get $advisoryActive ticket] == $ticket} {
            dict set advisoryActive helper_response 1
            after 0 [list ::GX::_datasetPreviewAdvisoryCheckRetirement $ticket]
        }
    }
}
proc ::GX::_datasetPreviewAdvisoryCheckRetirement {ticket} {
    variable ::GX::PreviewCache::advisoryActive
    if {![dict exists $advisoryActive ticket] || [dict get $advisoryActive ticket]!=$ticket} return
    if {[dict get $advisoryActive phase] ne {launched} ||
            ![dict exists $advisoryActive helper_response] || [dict get $advisoryActive identities] eq {}} return
    set request [dict get $advisoryActive request]
    set ready [expr {![dict exists $::GX::scriptJobRequests $request]}]
    dict for {child identity} [dict get $advisoryActive identities] {
        set proof [_resourceManagementChildIdentity $child]
        set state [dict get $proof state]
        if {$state ne {dead} && !($state eq {live} && [dict get $proof identity] ne $identity)} {
            set ready 0
        }
    }
    if {!$ready} {
        after 500 [list ::GX::_datasetPreviewAdvisoryCheckRetirement $ticket]
        return
    }
    if {[dict get $advisoryActive kind] eq {managed}} {
        _datasetPreviewAdvisoryRelease $ticket
    } elseif {[dict exists $advisoryActive admission]} {
        lassign [dict get $advisoryActive admission] state job
        if {$state eq {CLOSED}} {
            _datasetPreviewAdvisoryRelease $ticket
        } else {
            dict set advisoryActive phase observing
            _datasetPreviewAdvisoryObserveJob $ticket $job
        }
    }
}
proc ::GX::_datasetPreviewAdvisoryAuthorityIdentity {prefix} {
    set root [lindex $prefix end]
    file lstat $root directory
    file lstat [file join $root jobs.sqlite] database
    if {$directory(type) ne {directory} || $database(type) ne {file}} {
        error {Original Preview Supervisor storage identity is unavailable}
    }
    return [list $directory(dev) $directory(ino) $database(dev) $database(ino)]
}
proc ::GX::_datasetPreviewAdvisoryObserveJob {ticket job} {
    variable ::GX::PreviewCache::advisoryActive
    if {![dict exists $advisoryActive ticket] || [dict get $advisoryActive ticket]!=$ticket} return
    if {[catch {
        set prefix [dict get $advisoryActive authority_prefix]
        set proof [_datasetPreviewAdvisoryAuthorityIdentity $prefix]
        if {$proof ne [dict get $advisoryActive authority_identity]} {
            error {Original Preview Supervisor storage identity changed}
        }
        scriptJobAsync [list {*}$prefix describe $job] {} [list ::GX::_datasetPreviewAdvisoryJobObserved $ticket $job]             {timeout_ms 5000 max_bytes 1048576 label {Speculative Preview Job retirement}}}]} {
        after 1000 [list ::GX::_datasetPreviewAdvisoryObserveJob $ticket $job]
    }
}
proc ::GX::_datasetPreviewAdvisoryJobObserved {ticket job response} {
    variable ::GX::PreviewCache::advisoryActive
    if {![dict exists $advisoryActive ticket] || [dict get $advisoryActive ticket]!=$ticket} return
    if {![catch {
        set proof [_datasetPreviewAdvisoryAuthorityIdentity [dict get $advisoryActive authority_prefix]]
        expr {$proof eq [dict get $advisoryActive authority_identity] &&
            [dict get $response ok] && [dict get $response result id] eq $job &&
            [dict get $response result state] in {COMPLETED FAILED CANCELLED INTERRUPTED}}
    } terminal] && $terminal} {
        _datasetPreviewAdvisoryRelease $ticket
    } else {
        after 1000 [list ::GX::_datasetPreviewAdvisoryObserveJob $ticket $job]
    }
}
proc ::GX::_datasetPreviewAdvisoryRelease {ticket} {
    variable ::GX::PreviewCache::advisoryActive
    if {![dict exists $advisoryActive ticket] || [dict get $advisoryActive ticket]!=$ticket} return
    set advisoryActive {}
    _datasetPreviewAdvisorySchedule
}
proc ::GX::_datasetPreviewCacheDiagnosticIdentity {record} {
    # Public engineering identity only: never forward arbitrary failure fields.
    set result [dict create execution_kind {} job_id {} request_id {}]
    if {![dict exists $record execution_kind]} {return $result}
    set kind [dict get $record execution_kind]
    if {$kind ni {durable_job managed_request}} {return $result}
    dict set result execution_kind $kind
    if {$kind eq {durable_job} && [dict exists $record job_id]} {
        set value [dict get $record job_id]
        if {[string length $value]<=192 && [regexp {^[A-Za-z0-9][A-Za-z0-9_.:-]*$} $value]} {dict set result job_id $value}
    } elseif {$kind eq {managed_request} && [dict exists $record request_id]} {
        set value [dict get $record request_id]
        if {[string length $value]<=192 && [regexp {^job-request-[0-9]+$} $value]} {dict set result request_id $value}
    }
    return $result
}
proc ::GX::datasetPreviewCacheInventory {session} {
    set result {};set root [datasetPreviewCacheRoot $session]
    foreach dir [glob -nocomplain -type d -directory $root *] {
        if {[file type $dir] eq "link" || ![regexp {^[a-f0-9]{64}$} [file tail $dir]]} continue
        set bytes 0;foreach file [glob -nocomplain -type f -directory $dir *] {incr bytes [file size $file]}
        set path [file join $dir representation.tcldict];set item [dict create key [file tail $dir] size_bytes $bytes status preparing dataset_id {} generated_at {} kind descriptive error {} source_revision {} execution_kind {} job_id {} request_id {}]
        set derivative [file join $dir derived.cache]
        if {[file isfile $derivative] && [file type $derivative] eq {file}} {
            if {[catch {
                set channel [open $derivative rb]
                try {set entry [_datasetPreviewDerivedHeader $channel [file tail $dir]]} finally {close $channel}
            } message]} {
                dict set item status unavailable;dict set item error $message
            } else {
                set item [dict merge $item [dict remove $entry digest] [dict create status ready kind derivative]]
            }
        }
        if {[file isfile $path] && [file type $path] eq {file}} {
            # Inventory is also used by eviction and Clear all. A damaged
            # disposable record must remain removable, not abort management
            # of every other entry before the normal reader can reject it.
            if {[catch {
                set f [open $path r];fconfigure $f -encoding utf-8
                try {set record [read $f]} finally {close $f}
                dict size $record
                set id [dict get $record dataset_id]
                set generated [dict get $record generated_at]
                set kind [dict get $record kind]
                set revision [lindex [dict get $record source] 1]
            } message]} {
                dict set item status unavailable
                dict set item error "Invalid cached representation metadata: $message"
            } else {
                dict set item dataset_id $id;dict set item generated_at $generated
                dict set item kind $kind;dict set item source_revision $revision
                if {[catch {set prepared [datasetPreviewCacheRead $id [file tail $dir]]} message]} {
                    dict set item status unavailable;dict set item error $message
                } else {dict set item status [expr {$prepared eq {} || ![dict get $prepared current]?"stale":"ready"}]}
            }
        }
        set errorPath [file join $dir PREPARE_ERROR.tcldict]
        if {[file isfile $errorPath] && [file type $errorPath] ne "link" && [file size $errorPath]<65536} {
            if {[catch {
                set f [open $errorPath r];try {set failure [read $f]} finally {close $f}
                set error [dict get $failure message]
            } message]} {
                dict set item status unavailable
                dict set item error "Invalid cached preparation failure: $message"
            } else {
                dict set item status error;dict set item error $error
                foreach field {dataset_id generated_at} {
                    if {[dict exists $failure $field]} {dict set item $field [dict get $failure $field]}
                }
                set item [dict merge $item [_datasetPreviewCacheDiagnosticIdentity $failure]]
            }
        }
        if {[dict exists $::GX::PreviewCache::outcomes [file tail $dir]]} {
            set outcome [dict get $::GX::PreviewCache::outcomes [file tail $dir]]
            if {[dict get $outcome status] eq "error"} {
                dict set item status error;dict set item error [dict get $outcome message]
                set item [dict merge $item [_datasetPreviewCacheDiagnosticIdentity $outcome]]
            }
        }
        lappend result $item
    }
    return $result
}
proc ::GX::datasetPreviewCacheClear {session {keys {}}} {
    variable ::GX::PreviewCache::decoded
    variable ::GX::PreviewCache::lockedDecoded
    variable ::GX::PreviewCache::lockedPages
    set root [datasetPreviewCacheRoot $session]
    if {$keys eq {}} {set keys [lmap item [datasetPreviewCacheInventory $session] {dict get $item key}]}
    foreach arrayName {lockedDecoded lockedPages} {
        foreach slot [dict keys [set $arrayName]] {
            if {[lindex $slot 0] eq $session && [lindex $slot 1] in $keys} {dict unset $arrayName $slot}
        }
    }
    foreach key $keys {
        datasetPreviewCacheCancel $key
        set dir [datasetPreviewCachePath $session $key]
        if {[file exists $dir] && [file type $dir] ne {link}} {file delete -force $dir}
        foreach name {derived.cache representation.tcldict} {dict unset decoded [file join $dir $name]}
    }
}
proc ::GX::datasetPreviewCacheEvict {session keep} {
    datasetPreviewCacheInit
    set limit [expr {[configurationGet preview.cache_mib] * 1048576}]
    if {$limit == 0} {return}
    set total 0;set entries [datasetPreviewCacheInventory $session]
    foreach item $entries {incr total [dict get $item size_bytes]}
    set ordered {}
    foreach item $entries {
        set name [expr {[dict get $item kind] eq {derivative} ? {derived.cache} : {representation.tcldict}}]
        set path [file join [datasetPreviewCachePath $session [dict get $item key]] $name]
        set modified 0;if {[file isfile $path]} {set modified [file mtime $path]}
        lappend ordered [list $modified [dict get $item key] $item]
    }
    foreach entry [lsort -integer -index 0 $ordered] {
        set item [lindex $entry 2]
        if {$total <= $limit} break
        set key [dict get $item key]
        if {$key eq $keep} continue
        datasetPreviewCacheClear $session [list $key];incr total -[dict get $item size_bytes]
    }
}

# Cache Bridge 022: canonical pages are disposable subresources of the SAME
# scientific Preview entry. Their directory is separate from retained-model
# artifacts; refreshing a page must never invalidate the retained model digest.
proc ::GX::_datasetPreviewCachedPageOptions {options} {
    if {[catch {dict size $options}]} {error {Cached page options must be a dictionary}}
    foreach name [dict keys $options] {if {$name ni {start count variable_ids}} {error {Unknown cached page option}}}
    foreach name {start count variable_ids} {if {![dict exists $options $name]} {error "Cached page options require $name"}}
    set start [dict get $options start];set count [dict get $options count];set ids [dict get $options variable_ids]
    if {![string is entier -strict $start] || $start<0 || ![string is entier -strict $count] || $count<1 || $count>1000 ||
        [llength $ids]<1 || [llength $ids]>32 || [llength [lsort -unique $ids]]!=[llength $ids]} {error {Invalid bounded cached page request}}
    foreach id $ids {if {![regexp {^[a-zA-Z][a-zA-Z0-9_.:-]{0,127}$} $id]} {error {Invalid cached page Variable ID}}}
    return [dict create start $start count $count variable_ids $ids]
}
proc ::GX::_datasetPreviewCachedPagePaths {id key options} {
    set options [_datasetPreviewCachedPageOptions $options]
    set digest [datasetStorageSha256Text $::GX::currentSession [list $key $options]]
    if {![regexp {^[a-f0-9]{64}$} $digest]} {error {Invalid cached page digest}}
    set root [file join [datasetPreviewCachePath $::GX::currentSession $key] pages]
    if {![catch {file lstat $root entry}] && $entry(type) ne {directory}} {error {Preview page directory must be an ordinary directory}}
    set base [file join $root $digest]
    return [list "$base.tcldict" "$base.sha256" $digest]
}
proc ::GX::datasetPreviewCachedPageRead {id options {cacheOptions {}}} {
    set options [_datasetPreviewCachedPageOptions $options]
    set key [datasetPreviewCacheKey $id $cacheOptions]
    set retained [datasetPreviewCacheRead $id $key]
    if {$retained eq {} || ![dict get $retained current]} {return {}}
    return [_datasetPreviewCachedPageReadAtKey $id $options $key]
}
# Internal reader: callers must first validate the current source/key through
# the normal retained-cache owner. Never expose raw cache paths to a module.
proc ::GX::_datasetPreviewCachedPageReadAtKey {id options key} {
    variable ::GX::PreviewCache::lockedPages
    set options [_datasetPreviewCachedPageOptions $options]
    set lock [_datasetLockRead $::GX::currentSession $id]
    if {$lock ne {}} {
        set slot [list $::GX::currentSession $key [dict get $lock token] $options]
        if {[dict exists $lockedPages $slot]} {return [dict get $lockedPages $slot]}
    }
    lassign [_datasetPreviewCachedPagePaths $id $key $options] path digest
    if {[catch {
        foreach file [list $path $digest] {
            if {![file isfile $file] || [file type $file] ne {file}} {error missing}
        }
        if {[file size $path]>4194304 || [file size $digest]>128} {error oversized}
        set f [open $digest r];try {set expected [string trim [read $f 128]]} finally {close $f}
        if {![regexp {^[a-f0-9]{64}$} $expected] || [sha256File $path] ne $expected} {error checksum}
        set f [open $path r];fconfigure $f -encoding utf-8
        try {set record [read $f 4194305]} finally {close $f}
        dict size $record
        foreach field {schema dataset_id cache_key options page} {if {![dict exists $record $field]} {error envelope}}
        if {[dict get $record schema] ne {gxtxt.preview_canonical_page.v1} || [dict get $record dataset_id] ne $id ||
            [dict get $record cache_key] ne $key || [dict get $record options] ne $options} {error identity}
        set page [dict get $record page]
        foreach field {available dataset_id start page_size count row_count rows source_rows columns} {if {![dict exists $page $field]} {error page}}
        if {![string is boolean -strict [dict get $page available]] || ![dict get $page available] || [dict get $page dataset_id] ne $id} {error unavailable}
        foreach field {start page_size count} {
            if {![string is entier -strict [dict get $page $field]] || [dict get $page $field]<0} {error bounds}
        }
        set count [dict get $page count];set ids [dict get $options variable_ids]
        set total [dict get $page row_count]
        if {![string is entier -strict $total] || $total< -1 || ($total>=0 && [dict get $options start]+$count>$total)} {error total}
        if {[dict get $page start]!=[dict get $options start] || [dict get $page page_size]!=[dict get $options count] ||
            $count>[dict get $options count] || $count!=[llength [dict get $page rows]] || $count!=[llength [dict get $page source_rows]] ||
            [llength [dict get $page columns]]!=[llength $ids]} {error shape}
        set schema {}
        foreach variable [datasetVariableSchemaV3 $id] {dict set schema [dict get $variable variable_id] $variable}
        set selected {}
        foreach column [dict get $page columns] {
            set variable [dict get $column variable_id];lappend selected $variable
            if {![dict exists $schema $variable]} {error column}
            foreach field {unit dtype rank shape semantic_role} {
                if {![dict exists $column $field] || [dict get $column $field] ne [dict get $schema $variable $field]} {error column}
            }
        }
        if {$selected ne $ids} {error variables}
        foreach row [dict get $page rows] {if {[llength $row]!=[llength $ids]} {error rowshape}}
        # Matching SHA and dtype declarations do not prove typed cell content.
        # Reuse the canonical writer's existing scalar rules without changing,
        # rounding or reformatting any cached value (including exact integers).
        set columnIndex 0
        foreach column [dict get $page columns] {
            if {[dict get $column dtype] ne {string}} {
                set values {}
                foreach row [dict get $page rows] {lappend values [lindex $row $columnIndex]}
                # Page rows are literal canonical cells, never writer transport
                # envelopes. Do not let a forged cell vector take that shortcut.
                if {[datasetPublicationV2IsResource $values] || [datasetPublicationV2IsBinaryBlock $values]} {error celltransport}
                datasetPublicationV2ValidateTypedValues $column $values
            }
            incr columnIndex
        }
        # The existing public page contract uses zero-based start but displays
        # canonical one-based source row identities. Preserve that distinction.
        set index [expr {[dict get $options start]+1}]
        foreach sourceRow [dict get $page source_rows] {
            if {![string is entier -strict $sourceRow] || $sourceRow!=$index} {error sourcerow}
            incr index
        }
    }]} {return {}}
    if {$lock ne {}} {dict set lockedPages $slot $page}
    return $page
}
proc ::GX::datasetPreviewCachedPageGenerate {id options expectedKey {cacheOptions {}}} {
    set options [_datasetPreviewCachedPageOptions $options]
    if {![regexp {^[a-f0-9]{64}$} $expectedKey] || [datasetPreviewCacheKey $id $cacheOptions] ne $expectedKey} {error {Canonical cached page source changed before preparation}}
    set retained [datasetPreviewCacheGenerate $id $cacheOptions $expectedKey]
    if {[dict exists $retained current] && ![dict get $retained current]} {error {Preview representation is not current}}
    if {[datasetPreviewCachedPageRead $id $options $cacheOptions] ne {}} {return [dict create status ready key $expectedKey cache_hit 1]}
    set page [datasetPreviewPage $::GX::currentSession $id $options]
    if {![dict get $page available]} {error {Canonical Dataset page unavailable}}
    if {[datasetPreviewCacheKey $id $cacheOptions] ne $expectedKey || [datasetPreviewCacheSource $id] ne [dict get $retained source]} {error {Canonical Dataset changed during page preparation}}
    lassign [_datasetPreviewCachedPagePaths $id $expectedKey $options] path digest
    set record [dict create schema gxtxt.preview_canonical_page.v1 dataset_id $id cache_key $expectedKey options $options page $page]
    set bytes [encoding convertto utf-8 $record]
    if {[string length $bytes]>4194304} {error {Canonical cached page exceeds 4 MiB}}
    file mkdir [file dirname $path]
    resourceLifecycleWriteBytes $path $bytes
    resourceLifecycleWriteBytes $digest [encoding convertto utf-8 [sha256File $path]]
    datasetPreviewCacheEvict $::GX::currentSession $expectedKey
    return [dict create status ready key $expectedKey cache_hit 0]
}

# This GUI owner uses only the original journal. Durable accepted Jobs remain
# supervisor-owned and may already be shared with a foreground consumer.
namespace eval ::GX::PreviewCache {
    variable advisoryFrozen 0
    variable advisoryApplicationClosing 0
    variable advisoryRetiredScope {}
    variable advisoryDeferred {}
    variable advisoryPending {}
    variable advisoryQueue {}
    variable advisoryActive {}
    variable advisoryTimer {}
    variable advisorySerial 0
}
proc ::GX::_datasetPreviewAdvisoryCurrent {scope} {
    if {$::GX::PreviewCache::advisoryFrozen || $::GX::PreviewCache::advisoryApplicationClosing ||
            $scope eq $::GX::PreviewCache::advisoryRetiredScope ||
            ![llength [info commands winfo]] || ![winfo exists .]} {return 0}
    lassign $scope session token
    return [expr {$session eq $::GX::currentSession &&
        ![catch {interactiveDocumentSessionToken} current] && $token eq $current}]
}
proc ::GX::_datasetPreviewAdvisoryCall {prefix operation payload args} {
    set rc [catch {exec {*}$prefix $operation {*}$args << $payload} response]
    if {$rc || [catch {dict get $response ok} ok] || !$ok} {
        error {Original speculative Preview admission could not be confirmed}
    }
    return [dict get $response result]
}
proc ::GX::_datasetPreviewAdvisorySubmit {key scope parameters options} {
    variable ::GX::PreviewCache::advisoryPending
    if {![_datasetPreviewAdvisoryCurrent $scope]} {error {Speculative Preview scope changed}}
    set submission [_scriptJobSubmission core-service:dataset-preview $parameters [dict merge $options {core_service dataset-preview}]]
    set binding [dict get $submission request]
    set prefix [lrange [scriptJobCommand admission_owner_open] 0 end-1]
    if {[lindex $prefix end] ne [dict get $binding root]} {error {Speculative Preview destination changed}}
    set supervisor [sha256File [lindex $prefix 2]]
    set session [dict get $binding session]
    file lstat $session s
    set f [open /proc/[pid]/stat];try {set procStat [read $f]} finally {close $f}
    set start [lindex [string trim [string range $procStat [expr {[string last ) $procStat]+1}] end]] 19]
    set f [open /dev/urandom rb];try {set entropy [read $f 16]} finally {close $f}
    if {[string length $entropy]!=16} {error {Speculative Preview identity unavailable}}
    set id job-admission-[binary encode hex $entropy]
    set owner [dict create owner_kind dataset_preview_advisory_v1 session $session session_dev $s(dev) session_ino $s(ino) uid $s(uid) \
        gui_pid [pid] gui_startticks $start root_token [lindex $scope 1] intent_id $id dataset_id [dict get $parameters dataset_id] expected_key $key]
    set ready [_datasetPreviewAdvisoryCall $prefix admission_owner_open [dict create owner_scope $owner scope {} supervisor_sha256 $supervisor]]
    dict set binding _admission_owner_scope $owner
    dict set binding _admission_session_identity [list $s(dev) $s(ino) $s(uid)]
    set payload [dict create submission_id $id binding $binding scope [dict get $ready scope] \
        authority_epoch [dict get $ready authority_epoch] supervisor_sha256 $supervisor]
    dict set advisoryPending $id [dict create scope $scope prefix $prefix payload $payload key $key]
    dict set ::GX::PreviewCache::tasks $key advisory_id $id
    set reserved [_datasetPreviewAdvisoryCall $prefix admission_begin $payload]
    if {[dict get $reserved admission_state] ne {OPEN}} {error {Original speculative Preview reservation is unavailable}}
    if {![_datasetPreviewAdvisoryCurrent $scope]} {
        _datasetPreviewAdvisoryResolve $id
        error {Speculative Preview scope changed}
    }
    dict set binding _tracked_admission $payload
    if {[catch {_datasetPreviewAdvisoryLaunch durable $id [dict get $submission command] $binding             [list ::GX::_datasetPreviewAdvisorySubmitted $id $key] {}} reason details]} {
        catch {_datasetPreviewAdvisoryResolve $id}
        return -options $details $reason
    }
}
proc ::GX::_datasetPreviewAdvisoryResolve {id} {
    variable ::GX::PreviewCache::advisoryPending
    set entry [dict get $advisoryPending $id]
    set receipt [_datasetPreviewAdvisoryCall [dict get $entry prefix] admission_resolve [dict get $entry payload] 1 0]
    if {[dict get $receipt submission_id] ne $id || [dict get $receipt admission_state] ni {CLOSED ACCEPTED}} {
        error {Original speculative Preview admission remains unresolved; retry leaving after it settles.}
    }
    dict unset advisoryPending $id
    variable ::GX::PreviewCache::advisoryActive
    if {[dict exists $advisoryActive intent] && [dict get $advisoryActive intent] eq $id} {
        set state [dict get $receipt admission_state]
        set job [datasetPublicationV2DictDefault $receipt job_id {}]
        if {$state eq {CLOSED} || $job ne {}} {
            dict set advisoryActive admission [list $state $job]
            if {[dict exists $advisoryActive helper_response]} {
                after 0 [list ::GX::_datasetPreviewAdvisoryCheckRetirement [dict get $advisoryActive ticket]]
            }
        }
    }
    return $receipt
}
proc ::GX::_datasetPreviewAdvisorySubmitted {id key response} {
    if {![dict exists $::GX::PreviewCache::advisoryPending $id]} return
    if {[catch {_datasetPreviewAdvisoryResolve $id} receipt]} {
        # Keep the original authority for Close or a later observation.
        return
    }
    _datasetPreviewAdvisoryDeliver $id $key $receipt
}
proc ::GX::_datasetPreviewAdvisoryDeliver {id key receipt} {
    if {![dict exists $::GX::PreviewCache::tasks $key advisory_id] ||
            [dict get $::GX::PreviewCache::tasks $key advisory_id] ne $id} return
    if {[dict get $receipt admission_state] eq {ACCEPTED}} {
        _datasetPreviewCacheSubmitted $key [dict create ok 1 result [dict create id [dict get $receipt job_id]]]
    } else {
        dict set ::GX::PreviewCache::tasks $key advisory_closed 1
        if {!$::GX::PreviewCache::advisoryFrozen && !$::GX::PreviewCache::advisoryApplicationClosing} {
            _datasetPreviewAdvisorySettle $key $id
        }
    }
}
proc ::GX::_datasetPreviewAdvisorySettle {key intent} {
    variable ::GX::PreviewCache::tasks
    if {$::GX::PreviewCache::advisoryFrozen || $::GX::PreviewCache::advisoryApplicationClosing ||
            ![dict exists $tasks $key advisory_closed] || [dict get $tasks $key advisory_id] ne $intent} return
    set entry [dict get $tasks $key]
    set scope [list [dict get $entry session] [dict get $entry session_token]]
    if {![_datasetPreviewAdvisoryCurrent $scope]} {
        dict unset tasks $key
        return
    }
    set direct [dict exists $entry advisory_foreground]
    set subscribed 0
    foreach callback [dict get $entry callbacks] {
        if {[llength $callback] != 2 || [lindex $callback 0] ne {::GX::_datasetPreviewCacheSubscriptionDone}} continue
        set ticket [lindex $callback 1]
        if {![dict exists $::GX::PreviewCache::watches $ticket]} continue
        set watch [dict get $::GX::PreviewCache::watches $ticket]
        if {[dict get $watch key] eq $key && [dict get $watch session] eq [lindex $scope 1] &&
                [datasetPublicationV2DictDefault $watch foreground 0]} {
            set subscribed 1
            break
        }
    }
    if {[dict exists $entry cancelled] || (!$direct && !$subscribed)} {
        _datasetPreviewCacheSubmitted $key [dict create ok 0 error {Speculative Preview admission closed before registration}]
        return
    }
    set id [dict get $entry id]
    set options [dict get $entry options]
    if {[catch {datasetPreviewCacheKey $id $options} currentKey] || $currentKey ne $key} {
        _datasetPreviewCacheFinish $key [dict create status error message {Preview retry cancelled: scientific source or preparation settings changed; select Render again}]
        return
    }
    # Retain the subscribed task while establishing the ordinary explicit Job.
    # The original reservation is CLOSED and cannot create a competing run ID.
    if {![dict exists $tasks $key advisory_id] || [dict get $tasks $key advisory_id] ne $intent ||
            ![_datasetPreviewAdvisoryCurrent $scope]} return
    dict set tasks $key [dict remove $entry advisory_closed advisory_id advisory_foreground]
    if {!$direct} {
        # A canceled last foreground ticket still uses the original watch
        # cancellation route for this new, explicitly requested Job.
        dict set tasks $key creator watch
        dict set tasks $key legacy_joined 0
    }
    set parameters [dict create dataset_id $id options $options expected_key $key]
    set jobOptions [dict create session [dict get $entry session] preview_activation [dict get $entry preview_activation]]
    set browser [datasetPublicationV2DictDefault $entry preview_browser {}]
    if {[catch {_datasetPreviewBrowserSubmit $key $parameters $jobOptions $browser [list ::GX::_datasetPreviewCacheSubmitted $key]} reason]} {
        _datasetPreviewCacheFinish $key [dict create status error message $reason]
    }
}
proc ::GX::_datasetPreviewAdvisoryFenceCurrent {} {
    set scope [list $::GX::currentSession [_workspaceHostToken]]
    dict for {id entry} $::GX::PreviewCache::advisoryPending {
        if {[dict get $entry scope] eq $scope} {
            set receipt [_datasetPreviewAdvisoryResolve $id]
            set key [dict get $entry key]
            if {[dict get $receipt admission_state] eq {CLOSED}} {
                _datasetPreviewAdvisoryDeliver $id $key $receipt
            } else {
                after 0 [list ::GX::_datasetPreviewAdvisoryDeliver $id $key $receipt]
            }
        }
    }
}
proc ::GX::_datasetPreviewAdvisoryResume {retired {scope {}}} {
    if {$retired && $scope ne {}} {set ::GX::PreviewCache::advisoryRetiredScope $scope}
    set ::GX::PreviewCache::advisoryFrozen 0
    if {$::GX::PreviewCache::advisoryApplicationClosing && !$retired} return
    set queued $::GX::PreviewCache::advisoryDeferred
    set ::GX::PreviewCache::advisoryDeferred {}
    dict for {key entry} $::GX::PreviewCache::tasks {
        if {![dict exists $entry advisory_closed]} continue
        if {$retired} {
            set entryScope [list [dict get $entry session] [dict get $entry session_token]]
            if {$scope eq {} || $scope eq $entryScope} {
                dict unset ::GX::PreviewCache::tasks $key
            }
        } else {
            after 0 [list ::GX::_datasetPreviewAdvisorySettle $key [dict get $entry advisory_id]]
        }
    }
    if {!$retired} {
        dict for {key unused} $queued {
            lassign $key scope id origin
            after idle [list ::GX::_datasetPreviewCachePrewarm {*}$scope $id $origin]
        }
        _datasetPreviewAdvisorySchedule
    } else {
        dict for {request unused} $::GX::PreviewCache::advisoryQueue {
            if {$scope eq {} || $scope eq [lindex $request 0]} {
                dict unset ::GX::PreviewCache::advisoryQueue $request
            }
        }
    }
}
