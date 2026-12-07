# SPDX-License-Identifier: GPL-3.0-or-later
# User-authorized Dataset replacement using the existing Dataset authority and
# portable Dataset archive owners.
namespace eval ::GX::PortableNamespace {
    namespace path ::GX
}

proc ::GX::PortableNamespace::replacementJobGuard {session} {
    # The lifecycle projection includes active CORE service Jobs excluded from
    # the Runner's paginated visible list.
    set view [scriptJobPresentationCall view_list [dict create scope $session filter Active limit 1]]
    foreach job [dict get $view lifecycle] {
        if {[dict get $job session] eq $session} {
            error "Wait for active Session Job '[dict get $job id]' before replacing a Dataset."
        }
    }
}

proc ::GX::PortableNamespace::replacementLocalPath {session relative directory} {
    if {[file pathtype $relative] ne {relative} || $relative eq {} ||
        [regexp {(^|[/\\])[.][.]?([/\\]|$)|[\r\n]} $relative]} {
        error "Replacement requires a safe Session-relative path: '$relative'."
    }
    set path $session
    foreach component [file split $relative] {
        set path [file join $path $component]
        if {![catch {file type $path} kind] && $kind eq {link}} {
            error "Replacement resources must not traverse a symbolic link: '$relative'."
        }
    }
    if {![_datasetDeletePathWithin $path [file join $session $directory]] ||
        ([file exists $path] && ![file isfile $path])} {
        error "Replacement resource '$relative' is outside its managed storage or is not a regular file."
    }
    return $path
}

proc ::GX::PortableNamespace::selectionDatasetIds {selection} {
    set ids [list [datasetPublicationV2DictDefault $selection source_dataset_id {}]]
    foreach member [datasetPublicationV2DictDefault $selection members {}] {
        lappend ids [dict get $member dataset_id]
    }
    foreach binding [splitList [datasetPublicationV2DictDefault $selection x_bindings {}]] {
        lappend ids [lindex [split $binding :] 0]
    }
    return [lsearch -all -inline -not -exact [lsort -unique $ids] {}]
}

# Walk the existing native Workspace value representation. A Dataset ID only
# counts in a declared identity field; captions and arbitrary text stay inert.
proc ::GX::PortableNamespace::workspaceReferencesDataset {typed id} {
    lassign $typed kind value
    if {$kind eq {object}} {
        dict for {field child} $value {
            if {$field in {dataset_id source_dataset_id nodes_dataset_id} && $child eq [list text $id]} {
                return 1
            }
            if {$field eq {source_dataset_ids} && [lindex $child 0] eq {array} &&
                [list text $id] in [lindex $child 1]} {
                return 1
            }
            if {[workspaceReferencesDataset $child $id]} {return 1}
        }
    } elseif {$kind eq {array}} {
        foreach child $value {
            if {[workspaceReferencesDataset $child $id]} {return 1}
        }
    }
    return 0
}

proc ::GX::PortableNamespace::replacementWorkspaceDependencies {session id} {
    if {![file isfile [file join $session metadata workspaces.sqlite]]} {return {}}
    if {$session ne $::GX::currentSession} {
        return {{Saved Workspace references require review in the open destination Session.}}
    }
    set result {}
    if {[catch {
        set workspaces [nativeWorkspaceQuery {} {} {} 0 129]
        set remaining 128
        foreach workspace [lrange $workspaces 0 127] {
            set workspaceId [dict get $workspace id]
            set snapshot [nativeWorkspaceGet $workspaceId]
            foreach field {state properties} {
                if {[workspaceReferencesDataset [dict get $snapshot $field] $id]} {
                    lappend result "Saved Workspace '$workspaceId' retains its recorded Dataset bindings."
                    break
                }
            }
            foreach typed [lindex [nativeWorkspaceHistoryList $workspaceId] 1] {
                if {$remaining == 0} break
                incr remaining -1
                set historyId [dict get [nativeWorkspaceDecode $typed] id]
                if {[workspaceReferencesDataset [nativeWorkspaceHistoryGet $workspaceId $historyId] $id]} {
                    lappend result "Named History '$workspaceId/$historyId' retains its historical Dataset bindings."
                }
            }
        }
        if {[llength $workspaces] > 128 || $remaining == 0} {
            lappend result {The Workspace and Named History reference list reached its review limit. Their stored objects are preserved.}
        }
    }]} {
        lappend result {Some saved Workspace or Named History references could not be inspected. Their stored objects are preserved.}
    }
    return $result
}

proc ::GX::PortableNamespace::replacementDependencies {session id group} {
    set dependencies [replacementWorkspaceDependencies $session $id]
    set bindings {}
    # Review the committed Registry. Earlier rows in the same atomic import
    # can already have provisional in-memory records with the same IDs.
    dict for {other record} [_sessionInspectionRegistryRawRecords $session] {
        if {$other eq $id} continue
        if {$id in [splitList [datasetPublicationV2DictDefault $record source_dataset_ids {}]]} {
            lappend dependencies "Derived Dataset '$other' retains its original result and source provenance."
        }
    }
    if {$group ne {}} {
        lappend dependencies "Dataset Group '[dict get $group group_id]' retains its member fingerprints and can report a degraded member."
    }
    set ini [parseIni [file join $session metadata manifest.ini]]
    dict for {key value} $ini {
        if {$value eq $id && [regexp {^graph_series[.]([0-9]+)[.]dataset_id$} $key -> number]} {
            set prefix graph_series.$number
            set binding [lmap field {module_id graph_id variant_id series_id} {
                datasetPublicationV2DictDefault $ini $prefix.$field {}
            }]
            dict set bindings graph_series $binding $value
        } elseif {$value eq $id && [regexp {^plot_variant[.](.*)[.]binding_([^.]*)[.]dataset_id$} $key -> owner role]} {
            dict set bindings plot_variant [list $owner $role] 1
        } elseif {$value eq $id && ([string match *.source_dataset_id $key] || [string match *.dataset_id $key])} {
            lappend dependencies "Saved Session setting '$key' references this Dataset."
        }
    }
    foreach key [array names ::GX::graphSeries] {
        if {[dict get $::GX::graphSeries($key) dataset_id] ne $id} continue
        lassign [split $key ,] module graph variant series
        if {[llength [split $key ,]] == 3} {set series $variant; set variant {}}
        dict set bindings graph_series [list $module $graph $variant $series] 1
    }
    foreach key [array names ::GX::plotVariantBinding] {
        if {[dict get $::GX::plotVariantBinding($key) dataset_id] ne $id} continue
        lassign [split $key ,] module graph variant role
        dict set bindings plot_variant [list $module.$graph.$variant $role] 1
    }
    dict for {selectionId record} [_sessionInspectionSelectionRecords $session] {
        if {$id in [selectionDatasetIds $record]} {
            dict set bindings selection $selectionId 1
        }
    }
    set temporal [temporalSetRegistryPath $session]
    if {[file isfile $temporal]} {
        dict for {key value} [parseIni $temporal] {
            if {$value eq $id && [regexp {^temporal_set[.](tset_[0-9]+)[.]source_dataset_id$} $key -> setId]} {
                dict set bindings temporal_set $setId 1
            }
        }
    }
    foreach path [glob -nocomplain -types d -directory [file join $session analysis core.plot_clones] c*] {
        set record [::GX::PlotClone::infoForPath [file join $path graph.png]]
        if {$id in [splitList [datasetPublicationV2DictDefault $record clone.source_dataset_ids {}]]} {
            lappend dependencies "Detached Graph '[file tail $path]' retains its saved capture."
        }
    }
    foreach {type label} {graph_series {Graph series} plot_variant {Plot variant binding} selection {Dataset Selection} temporal_set {Temporal Set}} {
        if {![dict exists $bindings $type]} continue
        foreach key [dict keys [dict get $bindings $type]] {
            set display [join $key /]
            lappend dependencies "$label '$display' requires explicit review against the replacement."
        }
    }
    return [dict create dependencies [lsort -unique $dependencies] bindings $bindings]
}

proc ::GX::PortableNamespace::replacementProducerGuard {session id currentNamespace destinationNamespace incomingRegistry existingMetadata} {
    if {[dict exists $existingMetadata _gxtxt.framework.source_note_v1] ||
        [dict exists $existingMetadata _gxtxt.framework.file_edit_grant]} {
        error "Dataset '$id' has a live source or file-edit owner. Use that owner's replacement action."
    }
    set oldProducer [datasetField $id producer_module [datasetField $id source_module {}]]
    set newProducer [datasetPublicationV2DictDefault $incomingRegistry producer_module         [datasetPublicationV2DictDefault $incomingRegistry source_module {}]]
    if {[string match module/* $currentNamespace]} {
        if {$oldProducer eq {} || $newProducer ne $oldProducer} {
            error "Replacement of module-owned Dataset '$id' requires its recorded producer."
        }
        _datasetNamespaceRequireModuleWrite $session $oldProducer $id
        set ownerNamespace [datasetNamespaceForModule $oldProducer]
        if {$destinationNamespace ne $ownerNamespace && ![string match "$ownerNamespace/*" $destinationNamespace]} {
            error "Replacement cannot move module-owned Dataset '$id' out of its producer's namespace."
        }
        foreach field {producer_module source_module publication_api_version} {
            if {[datasetPublicationV2DictDefault $incomingRegistry $field {}] ne [datasetField $id $field {}]} {
                error "Replacement would change the recorded $field ownership of Dataset '$id'."
            }
        }
    } elseif {[string match module/* $destinationNamespace]} {
        error {Replacement cannot transfer a user Dataset into a module-owned namespace.}
    }
}

proc ::GX::PortableNamespace::replacementTargets {session id registry metadata} {
    if {[string is true -strict [datasetField $id immutable 0]]} {error "Dataset '$id' is immutable."}
    if {[dict get $registry id] eq {} || [datasetField $id id {}] ne $id} {error "Dataset '$id' is no longer registered."}
    set incomingSha [dict get $registry canonical_sha256]
    set oldSha [datasetField $id canonical_sha256 [datasetField $id sha256 {}]]
    if {![regexp {^[a-f0-9]{64}$} $incomingSha] || ![regexp {^[a-fA-F0-9]{64}$} $oldSha]} {
        error "Replacement for Dataset '$id' requires canonical content fingerprints."
    }
    foreach field {contract format storage_provider storage_kind} {
        set old [datasetField $id $field {}]
        set incoming [datasetPublicationV2DictDefault $registry $field {}]
        if {$field eq {contract}} {
            if {$old eq {}} {set old [datasetField $id kind {}]}
            if {$incoming eq {}} {set incoming [datasetPublicationV2DictDefault $registry kind {}]}
        }
        if {$old ne $incoming} {error "Replacement for Dataset '$id' must retain its canonical $field."}
        if {$field eq {storage_provider} && $old in {remote reference external}} {error "Dataset '$id' has nonlocal canonical storage."}
    }
    if {[dict exists $metadata _gxtxt.framework.dataset_namespace]} {
        datasetNamespaceNormalize [dict get $metadata _gxtxt.framework.dataset_namespace]
    }
    set relative [datasetField $id path {}]
    set path [replacementLocalPath $session $relative datasets]
    if {![file isfile $path] || [_datasetDeleteStorageShared $session $id $path]} {
        error "Replacement for Dataset '$id' requires a unique, available canonical payload."
    }
    if {![string equal -nocase [sha256File $path] $oldSha]} {
        error "The previous canonical bytes for Dataset '$id' differ from its registered fingerprint."
    }
    lassign [_datasetMetadataPath $session $id] metadataRelative ignored
    set metadataPath [replacementLocalPath $session $metadataRelative metadata/datasets]
    set noteRelative [datasetNoteRelativePath $id]
    set oldNote [datasetField $id user_notes_file {}]
    if {$oldNote ni [list {} $noteRelative]} {
        error "Dataset '$id' uses a nonstandard Notes owner path and requires repair before replacement."
    }
    set notePath [replacementLocalPath $session $noteRelative notes/datasets]
    if {[_datasetDeleteMetadataShared $session $id $metadataPath] ||
        [_datasetDeleteNoteShared $session $id $notePath]} {
        error "Dataset '$id' shares a metadata or Notes path with another Dataset."
    }
    return [dict create canonical_path $relative metadata_relative $metadataRelative note_relative $noteRelative         note_sha256 [expr {[file isfile $notePath] ? [sha256File $notePath] : {}}] previous_sha256 [string tolower $oldSha]]
}

proc ::GX::PortableNamespace::replacementToken {value} {
    set channel [file tempfile path]
    try {
        try {
            fconfigure $channel -encoding utf-8 -translation lf
            puts -nonewline $channel $value
        } finally {close $channel}
        return [sha256File $path]
    } finally {file delete -- $path}
}

proc ::GX::PortableNamespace::replacementReview {session id incomingRegistry incomingMetadata destinationNamespace} {
    set session [file normalize $session]
    if {![datasetAuthorityActive $session]} {
        return [datasetAuthorityTransaction $session ::GX::PortableNamespace::replacementReview             $session $id $incomingRegistry $incomingMetadata $destinationNamespace]
    }
    set result [dict create dependencies {} replace_reason {} destination_namespace $destinationNamespace]
    if {[catch {
        set destinationNamespace [datasetNamespaceNormalize $destinationNamespace]
        if {[lindex [split $destinationNamespace /] 0] eq {pending}} {
            error {Pending is reserved for unimported sources.}
        }
        set existingMetadata [_datasetMetadataReadRegistered $session $id]
        set currentNamespace [_datasetNamespaceFromMetadata $session $existingMetadata]
        set group {}
        set groupId [datasetGroupForDataset $session $id]
        if {$groupId ne {}} {set group [dict get [_datasetGroupStoreRead $session] groups $groupId]}
        set result [dict merge $result [replacementDependencies $session $id $group]             [dict create current_namespace $currentNamespace destination_namespace $destinationNamespace]]
        replacementProducerGuard $session $id $currentNamespace $destinationNamespace $incomingRegistry $existingMetadata
        replacementJobGuard $session
        set targets [replacementTargets $session $id $incomingRegistry $incomingMetadata]
        set revision [datasetRevisionPortableToken $id $session]
        set token [list $revision $targets $incomingRegistry $incomingMetadata $group $destinationNamespace [dict get $result dependencies] [dict get $result bindings]]
        dict set result replacement_token [replacementToken $token]
        dict set result previous_revision $revision
        dict set result targets $targets
    } reason]} {dict set result replace_reason $reason}
    return $result
}

proc ::GX::PortableNamespace::prepareReplacement {session id incomingRegistry incomingMetadata approvedRow} {
    if {![datasetAuthorityActive $session]} {error {Dataset replacement requires the held Dataset authority.}}
    if {$::GX::DatasetPrivate::activeContext ne {}} {error {Dataset replacement requires user authority.}}
    set destination [dict get $approvedRow destination_namespace]
    set review [replacementReview $session $id $incomingRegistry $incomingMetadata $destination]
    if {[dict get $review replace_reason] ne {}} {error [dict get $review replace_reason]}
    if {[dict get $review replacement_token] ne [dict get $approvedRow replacement_token]} {
        error "Dataset '$id' or its reviewed references changed. Review the replacement again."
    }
    set targets [dict get $review targets]
    set recovery [file join metadata ".dataset-replacement-[pid]-[clock clicks].gxtxt-dataset.zip"]
    set archive [replacementLocalPath $session $recovery metadata]
    if {[file exists $archive]} {error {The Dataset recovery archive target already exists.}}
    foreach path [list $archive [datasetRegistryPath $session] [file join $session metadata manifest.ini]         [file join $session [dict get $targets canonical_path]]         [file join $session [dict get $targets metadata_relative]]         [file join $session [dict get $targets note_relative]]] {
        datasetAuthorityEnlist $path
    }
    set saved [portableResourceExportDataset $id $archive]
    replacementJobGuard $session
    set existingMetadata [_datasetMetadataReadRegistered $session $id]
    set recoveryKey _gxtxt.framework.namespace_replacement_v1
    set previous [datasetPublicationV2DictDefault $existingMetadata $recoveryKey {}]
    set bindings [dict get $review bindings]
    if {[dict exists $previous bindings]} {
        dict for {type values} [dict get $previous bindings] {
            dict set bindings $type [dict merge [datasetPublicationV2DictDefault $bindings $type {}] $values]
        }
    }
    if {[dict exists $existingMetadata origin.definition]} {
        if {[dict exists $incomingMetadata origin.definition]} {
            dict set incomingMetadata _gxtxt.framework.namespace_replacement_source_origin_v1 [dict get $incomingMetadata origin.definition]
        }
        dict set incomingMetadata origin.definition [dict get $existingMetadata origin.definition]
    }
    dict set incomingMetadata $recoveryKey [dict create schema gxtxt.namespace_replacement.v1         archive $recovery archive_sha256 [dict get $saved sha256] dataset_id $id         prior_revision [dict get $review previous_revision] prior_namespace [dict get $review current_namespace]         prior_sha256 [dict get $targets previous_sha256] incoming_sha256 [dict get $incomingRegistry canonical_sha256]         prior_note_sha256 [dict get $targets note_sha256] bindings $bindings dependencies [dict get $review dependencies]]
    return [dict merge $targets [dict create metadata $incomingMetadata clear_registry 1 recovery_archive $recovery]]
}

proc ::GX::PortableNamespace::replacementState {session datasetId} {
    if {$session eq {} || $datasetId eq {}} {return {}}
    if {$session eq $::GX::currentSession} {
        set generation [datasetField $datasetId namespace_replacement_generation {}]
        if {$generation eq {}} {return {}}
        set metadata [_datasetMetadataReadRegistered $session $datasetId]
    } else {
        set record [sessionInspectionDataset $datasetId $session]
        set generation [datasetPublicationV2DictDefault $record namespace_replacement_generation {}]
        if {$generation eq {}} {return {}}
        set metadata [_datasetMetadataReadRecord $session $datasetId $record]
    }
    set state [datasetPublicationV2DictDefault $metadata _gxtxt.framework.namespace_replacement_v1 {}]
    if {[dict exists $state schema] && [dict get $state schema] eq {gxtxt.namespace_replacement.v1} &&
        [dict get $state dataset_id] eq $datasetId && [dict get $state archive] eq $generation} {return $state}
    error "Dataset '$datasetId' has inconsistent replacement provenance."
}

proc ::GX::PortableNamespace::bindingGeneration {session datasetId} {
    return [datasetPublicationV2DictDefault [replacementState $session $datasetId] archive {}]
}

proc ::GX::PortableNamespace::bindingRequiresReview {session datasetId kind key {generation {}}} {
    set state [replacementState $session $datasetId]
    return [expr {[dict exists $state bindings $kind $key] && [dict get $state archive] ne $generation}]
}

proc ::GX::PortableNamespace::selectionGenerations {session selection} {
    set generations {}
    foreach dataset [selectionDatasetIds $selection] {
        set generation [bindingGeneration $session $dataset]
        if {$generation ne {}} {dict set generations $dataset $generation}
    }
    return $generations
}

proc ::GX::PortableNamespace::selectionRequiresReview {session selection} {
    set id [dict get $selection id]
    set generations [datasetPublicationV2DictDefault $selection source_generations {}]
    foreach dataset [selectionDatasetIds $selection] {
        if {[bindingRequiresReview $session $dataset selection $id [datasetPublicationV2DictDefault $generations $dataset {}]]} {
            return 1
        }
    }
    return 0
}

proc ::GX::PortableNamespace::remapSourceVariableIds {registry mapping} {
    if {![dict exists $registry source_variable_ids]} {return $registry}
    set result {}
    foreach binding [split [dict get $registry source_variable_ids] {;}] {
        # These references are typed as Dataset-ID:Variable-ID. Leave legacy
        # unqualified Variables and unrecognized text exactly as received.
        if {[regexp {^([^:]+):([^:]+)$} $binding -> source variable] &&
            [dict exists $mapping $source] &&
            ![catch {datasetPublicationV2ValidateId variable $variable}]} {
            set target [dict get $mapping $source]
            if {$target eq {}} continue
            set binding "$target:$variable"
        }
        lappend result $binding
    }
    dict set registry source_variable_ids [join $result {;}]
    return $registry
}
