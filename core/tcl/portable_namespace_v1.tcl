# SPDX-License-Identifier: GPL-3.0-or-later
# Portable Namespace operations share the Dataset writer lease with publication,
# metadata, membership and Namespace placement.
namespace eval ::GX::PortableNamespace {namespace path ::GX}

proc ::GX::PortableNamespace::session {} {
    if {$::GX::DatasetPrivate::activeContext ne {}} {
        error {Namespace transfer requires a user Session operation.}
    }
    return [::GX::_datasetGroupRequireAdmin [::GX::sessionInspectionCurrentSession]]
}

proc ::GX::PortableNamespace::contains {parent name} {
    expr {$name eq $parent || [string first "$parent/" $name] == 0}
}

proc ::GX::portableNamespaceExportReview {namespaces} {
    set session [PortableNamespace::session]
    if {![datasetAuthorityActive $session]} {
        return [datasetAuthorityTransaction $session ::GX::portableNamespaceExportReview $namespaces]
    }
    set available [_datasetNamespaceListOwned $session 1]
    set selected {}
    foreach value $namespaces {
        set name [datasetNamespaceNormalize $value]
        if {$name ni $available || [PortableNamespace::contains pending $name]} {
            error "Choose an existing published Namespace. '$name' is unavailable."
        }
        lappend selected $name
    }
    set roots {}
    foreach name [lsort -unique $selected] {
        set parent [file dirname $name]
        while {$parent ne {.} && $parent ni $roots} {set parent [file dirname $parent]}
        if {$parent eq {.}} {lappend roots $name}
    }
    if {![llength $roots]} {error {Select one or more Namespaces to export.}}
    set included {}
    foreach name $available {
        foreach root $roots {
            if {[PortableNamespace::contains $root $name]} {dict set included $name 1;break}
        }
    }
    set placement {}
    foreach id [lsort [datasetRegistryIds]] {
        set name [_datasetNamespaceFromMetadata $session [_datasetMetadataReadRegistered $session $id]]
        if {[dict exists $included $name]} {dict set placement $id $name}
    }
    set groups {}
    foreach descriptor [datasetGroupList $session] {
        if {![dict exists $included [dict get $descriptor namespace]]} continue
        set id [dict get $descriptor group_id]
        set group [datasetGroupGet $session $id]
        if {[dict get $group status] ne {COMPLETE}} {error "Dataset Group '$id' is degraded."}
        lappend groups $id
    }
    return [dict create roots $roots namespaces [lsort [dict keys $included]] datasets [dict keys $placement] \
        dataset_namespaces $placement groups [lsort $groups]]
}

proc ::GX::portableResourceExportNamespaces {namespaces archive {expectedReview {}}} {
    set session [PortableNamespace::session]
    if {![datasetAuthorityActive $session]} {
        return [datasetAuthorityTransaction $session ::GX::portableResourceExportNamespaces $namespaces $archive $expectedReview]
    }
    set review [portableNamespaceExportReview $namespaces]
    if {$expectedReview ne {} && $review ne $expectedReview} {
        error {The selected Namespace contents changed. Review the export again.}
    }
    set archive [file normalize $archive]
    if {![string equal -nocase [file extension $archive] .zip]} {append archive .gxtxt-namespace.zip}
    set allocation [resourceManagementAllocate portable_namespace_plan [dict create category temporary lifetime request retention_seconds 0]]
    set fd {}
    try {
        set plan [file join [dict get $allocation path] namespace.tsv]
        set fd [open $plan {WRONLY CREAT EXCL}]
        fconfigure $fd -encoding utf-8 -translation lf
        foreach {field key} {root roots namespace namespaces dataset datasets group groups} {
            set items [dict get $review $key]
            _portableResourceWriteStateField $fd ${field}_count [llength $items]
            set n 0
            foreach item $items {
                set prefix $field.[incr n]
                switch -- $field {
                    root - namespace {_portableResourceWriteStateField $fd $prefix $item}
                    dataset {
                        _portableResourceWriteStateField $fd $prefix.dataset_id $item
                        _portableResourceWriteStateField $fd $prefix.namespace [dict get $review dataset_namespaces $item]
                    }
                    group {_portableResourceWriteGroupPlan $fd [datasetGroupGet $session $item] "$prefix."}
                }
            }
        }
        close $fd
        set fd {}
        set output [_portableResourceExportWithAssets [dict get $review datasets] export-namespace $session $plan $archive $::GX::version]
        return [_sessionPortableParseOutput $output]
    } finally {
        if {$fd ne {}} {catch {close $fd}}
        documentInteractiveAllocationRelease $allocation
    }
}

proc ::GX::PortableNamespace::availableName {requested occupied reserved} {
    if {![dict exists $occupied $requested]} {return $requested}
    for {set index 1} {$index <= 999} {incr index} {
        set name [format {%s_%03d} $requested $index]
        if {![dict exists $occupied $name] && ![dict exists $reserved $name]} {return $name}
    }
    error "No three-digit suffix remains for '$requested'."
}

proc ::GX::PortableNamespace::placements {roots names existing} {
    set occupied {}
    foreach name $existing {dict set occupied $name 1}
    set reserved {}
    foreach name $names {dict set reserved $name 1}
    set mapped {}
    foreach name [lsort -unique $names] {
        if {[::GX::datasetNamespaceNormalize $name] ne $name || [contains pending $name]} {
            error "Invalid portable Namespace '$name'."
        }
        set requested $name
        if {$name ni $roots} {
            set parent [file dirname $name]
            if {![dict exists $mapped $parent]} {error "Missing Namespace parent for '$name'."}
            set requested "[dict get $mapped $parent]/[file tail $name]"
        }
        set target [::GX::datasetNamespaceNormalize [availableName $requested $occupied $reserved]]
        dict set occupied $target 1
        dict set mapped $name $target
    }
    return $mapped
}

proc ::GX::PortableNamespace::planItems {fields type {key {}}} {
    set values {}
    for {set i 1} {$i <= [dict get $fields ${type}_count]} {incr i} {
        set name $type.$i
        if {$key ne {}} {append name .$key}
        lappend values [dict get $fields $name]
    }
    return $values
}

proc ::GX::PortableNamespace::identityMap {ids existing} {
    set occupied {};set reserved {};set mapping {}
    foreach id $existing {dict set occupied $id 1}
    foreach id $ids {dict set reserved $id 1}
    foreach id $ids {
        set newId [availableName $id $occupied $reserved]
        acquisitionHandlerValidateDatasetId $newId
        dict set mapping $id $newId
        dict set occupied $newId 1
    }
    return $mapping
}

proc ::GX::PortableNamespace::review {session stage digest fields} {
    if {![datasetAuthorityActive $session]} {error {Namespace review requires the Dataset authority.}}
    set roots [planItems $fields root]
    set namespaces [placements $roots [planItems $fields namespace] [_datasetNamespaceListOwned $session 1]]
    set ids [planItems $fields dataset dataset_id]
    set datasets [identityMap $ids [datasetRegistryIds]]
    set store [_datasetGroupStoreRead $session]
    set groupMap [identityMap [planItems $fields group group_id] [dict keys [dict get $store groups]]]
    set collisions {};set destinations [planItems $fields dataset namespace]
    foreach id $ids sourceNamespace $destinations {
        if {[dict get $datasets $id] eq $id} continue
        set root [file join $stage datasets $id]
        set registry [_portableResourceFields [file join $root registry.json]]
        set metadata {}
        if {[file exists [file join $root metadata.json]]} {set metadata [_portableResourceFields [file join $root metadata.json]]}
        set target [dict get $namespaces $sourceNamespace]
        set current [_datasetMetadataReadRegistered $session $id]
        set row [dict create existing_namespace [_datasetNamespaceFromMetadata $session $current] destination_namespace $target \
            existing_label [datasetPublicationV2DictDefault $current dataset.display_name $id] \
            existing_sha256 [datasetField $id canonical_sha256 [datasetField $id sha256 {}]] incoming_sha256 [dict get $registry canonical_sha256]]
        set verified [replacementReview $session $id $registry $metadata $target]
        foreach key {dependencies replace_reason replacement_token} {
            dict set row $key [datasetPublicationV2DictDefault $verified $key {}]
        }
        dict set collisions $id $row
    }
    set external {};set unresolved {}
    foreach id [planItems $fields external_dataset dataset_id] expected [planItems $fields external_dataset canonical_sha256] {
        set target {}
        if {$expected ne {} && [datasetField $id id {}] eq $id && [datasetField $id canonical_sha256 [datasetField $id sha256 {}]] eq $expected} {
            set path [datasetResolvePath $session $id]
            if {[file isfile $path] && [sha256File $path] eq $expected} {set target $id}
        }
        dict set external $id $target
        if {$target eq {}} {lappend unresolved $id}
    }
    set manifest [file join $session metadata manifest.ini]
    set entries [_datasetNamespaceManifestEntries [parseIni $manifest]]
    set entries [_datasetNamespaceMergeEntries $manifest $entries]
    set authority {}
    foreach name [lsort [dict keys $entries]] {lappend authority $name [dict get $entries $name]}
    return [dict create session $session archive_sha256 $digest namespace_authority $authority namespaces $namespaces datasets $datasets groups $groupMap \
        collisions $collisions external_dataset_map $external unresolved_source_dataset_ids $unresolved]
}

proc ::GX::PortableNamespace::openPackage {archive command args} {
    set session [session]
    set allocation [resourceManagementAllocate namespace_zip_import [dict create category temporary lifetime request retention_seconds 0]]
    set completed 0
    set cleanupError {}
    try {
        set folder [dict get $allocation path]
        set package [file join $folder package.zip]
        set stage [file join $folder extracted]
        if {![file isfile $archive]} {error {Choose an existing portable Namespace ZIP.}}
        set from [open $archive rb]
        try {
            set to [open $package {WRONLY CREAT EXCL} 0600]
            try {
                fconfigure $to -translation binary
                fcopy $from $to
            } finally {close $to}
        } finally {close $from}
        set info [_sessionPortableParseOutput [_portableResourceRun extract $package $stage]]
        if {[dict get $info resource_type] ne {dataset_namespace}} {error {Choose a portable Dataset Namespace ZIP.}}
        set digest [sha256File $package]
        set fields [_portableResourceDecodeFields [_portableResourceRun emit-namespace [file join $stage namespace descriptor.json]]]
        set result [datasetAuthorityTransaction $session $command $session $stage $digest $fields {*}$args]
        set completed 1
    } finally {
        if {[catch {documentInteractiveAllocationRelease $allocation} issue options]} {
            if {!$completed || $command ne {::GX::PortableNamespace::adopt}} {return -options $options $issue}
            set cleanupError $issue
        }
    }
    if {$cleanupError ne {}} {dict set result cleanup_diagnostic $cleanupError}
    return $result
}

proc ::GX::portableNamespaceImportReview {archive} {
    return [PortableNamespace::openPackage $archive ::GX::PortableNamespace::review]
}

proc ::GX::PortableNamespace::writeManifest {path} {
    # Import owns only Namespace declarations. Keep every freshly saved
    # Experiment/Project, graphics and extension field, even in an old window.
    set data [parseIni $path]
    set entries [_datasetNamespaceManifestEntries $data]
    _plotVariantRequireManifestSave
    _datasetNamespacePrepareManifestWrite $path
    set merged {}
    foreach name $::GX::cfg(dataset_namespace_created) {
        set rule [list declared]
        if {[dict exists $::GX::cfg(dataset_namespace_shared_inputs) $name]} {
            lappend rule [dict get $::GX::cfg(dataset_namespace_shared_inputs) $name]
        }
        dict set merged $name $rule
    }
    set count [datasetPublicationV2DictDefault $data dataset_organization.namespace_count 0]
    set indexed {}
    for {set i 1} {$i <= $count} {incr i} {
        set name [datasetNamespaceNormalize [dict get $data dataset_namespace.$i.name]]
        if {![dict exists $merged $name]} {
            error {Save or discard pending Namespace removals before importing a ZIP.}
        }
        dict set indexed $name 1
        set key dataset_namespace.$i.shared_input_producers
        dict unset data $key
        if {[llength [dict get $merged $name]] == 2} {
            dict set data $key [join [lindex [dict get $merged $name] 1] {;}]
        }
    }
    foreach name [lsort -dictionary [dict keys $merged]] {
        if {[dict exists $indexed $name]} continue
        incr count
        dict set data dataset_namespace.$count.name $name
        if {[llength [dict get $merged $name]] == 2} {
            dict set data dataset_namespace.$count.shared_input_producers [join [lindex [dict get $merged $name] 1] {;}]
        }
    }
    dict set data dataset_organization.namespace_count $count
    _projectIniWrite $path $data
}

proc ::GX::PortableNamespace::adopt {session stage digest fields expected decisions} {
    set review [review $session $stage $digest $fields]
    if {$review ne $expected} {error {The archive, Session, or affected references changed. Review the import again.}}
    set collisions [dict get $review collisions]
    if {[lsort [dict keys $collisions]] ne [lsort [dict keys $decisions]]} {
        error {Choose Replace or Keep both for every Dataset collision.}
    }
    set mapping [dict get $review datasets]
    set replacedIds {}
    dict for {id decision} $decisions {
        switch -- $decision {
            replace {
                set reason [dict get $collisions $id replace_reason]
                if {$reason ne {}} {error $reason}
                dict set mapping $id $id
                lappend replacedIds $id
            }
            keep_both {}
            default {error {Choose Replace or Keep both, or cancel the import.}}
        }
    }
    set namespaces [dict get $review namespaces]
    set created [lsort -dictionary -unique [concat $::GX::cfg(dataset_namespace_created) [dict values $namespaces]]]
    if {[llength $created] > 10000} {error {The Session Manifest supports at most 10,000 declared Namespaces.}}
    set manifest [file join $session metadata manifest.ini]
    datasetAuthorityEnlist $manifest
    set imported {};set adoptedGroups {}
    if {[dict size $mapping]} {
        set registry [datasetRegistryPath $session]
        set before [expr {[file exists $registry] ? [sha256File $registry] : {}}]
        set previousContext $::GX::datasetRegistrySaveContext
        if {$previousContext ne {}} {error {The Dataset Registry is already committing another save.}}
        datasetAuthorityEnlist $registry
        set ::GX::datasetRegistrySaveContext [dict create session $session channel $::GX::datasetAuthorityChannel registry_sha256 $before dirty 0]
        try {
            foreach id [planItems $fields dataset dataset_id] sourceNamespace [planItems $fields dataset namespace] raw [planItems $fields dataset raw_source] {
                set to [dict get $mapping $id]
                set options [dict create destination_namespace [dict get $namespaces $sourceNamespace] dataset_id_map $mapping \
                    external_dataset_map [dict get $review external_dataset_map] raw_source $raw]
                if {[datasetPublicationV2DictDefault $decisions $id {}] eq {replace}} {dict set options replacement [dict get $collisions $id]}
                dict set imported $id [_portableResourceImportDataset $stage $to [file join datasets $id] $options]
            }
        } finally {set ::GX::datasetRegistrySaveContext $previousContext}
        set observed [expr {[file exists $registry] ? [sha256File $registry] : {}}]
        if {$observed ne $before} {error {The Dataset Registry changed during Namespace import.}}
        _datasetRegistrySaveIds $session [dict values $mapping]
    }
    foreach id [planItems $fields group group_id] sourceNamespace [planItems $fields group namespace] {
        set to [dict get $review groups $id]
        _portableResourceImportNamespaceGroup $stage $id $to [dict get $namespaces $sourceNamespace] $mapping $replacedIds
        dict set adoptedGroups $id $to
    }
    set ::GX::cfg(dataset_namespace_created) $created
    # The Dataset journal owns this Manifest together with imported files and
    # the receipt. A separately committed Project write cannot be undone here.
    writeManifest $manifest
    set ::GX::PortableNamespace::writtenSnapshot [_plotVariantWrittenManifestSnapshot $manifest]
    set result [dict create schema gxtxt.namespace_import.v1 archive_sha256 $digest namespaces $namespaces datasets $mapping groups $adoptedGroups \
        replacements $decisions external_dataset_map [dict get $review external_dataset_map] unresolved_source_dataset_ids [dict get $review unresolved_source_dataset_ids]]
    set relative [file join metadata "namespace_import_[pid]_[clock microseconds].tcldict"]
    set target [file join $session $relative]
    if {[file exists $target]} {error {Namespace import receipt already exists. Retry the operation.}}
    datasetAuthorityEnlist $target
    resourceLifecycleWriteBytes $target [encoding convertto utf-8 $result]
    datasetCatalogObserve $session namespace
    dict set result receipt $relative
    dict set result imported $imported
    return $result
}

proc ::GX::portableNamespaceImport {archive expectedReview decisions} {
    variable cfg
    if {$::GX::portableDocumentImportActive} {error {Another portable resource import is still completing.}}
    set session [PortableNamespace::session]
    if {[datasetAuthorityActive] || $::GX::projectTransactionDepth} {
        error {Namespace import requires its own Session transaction. Finish the current operation and review again.}
    }
    set prior {}
    foreach key {dataset_namespace_created dataset_namespace_shared_inputs dataset_namespace_manifest_base} {
        if {[info exists cfg($key)]} {dict set prior $key $cfg($key)}
    }
    set priorSnapshot $::GX::plotVariantManifestSnapshot
    set ::GX::PortableNamespace::writtenSnapshot {}
    set committed 0
    set ::GX::portableDocumentImportActive 1
    set ::GX::portableDocumentImportOwners {}
    try {
        # Serialize this operational profile's Project journal, but do not
        # enlist the Manifest in it. The inner Dataset COMMIT is authoritative.
        set result [_projectAtomic {} {
            set result [PortableNamespace::openPackage $archive ::GX::PortableNamespace::adopt $expectedReview $decisions]
            set committed 1
            set result
        }]
        if {[catch {_plotVariantRememberWrittenManifest $::GX::PortableNamespace::writtenSnapshot} issue]} {
            dict set result cleanup_diagnostic $issue
        }
        return $result
    } on error {message options} {
        if {$committed} {
            # Dataset files and receipt are durable. A Project cleanup failure
            # cannot report their rollback or discard the adopted declaration.
            set entries [dict get $::GX::PortableNamespace::writtenSnapshot namespace_entries]
            _datasetNamespaceUseEntries $entries
            set cfg(dataset_namespace_manifest_base) [list [file join $session metadata manifest.ini] $entries]
            catch {_plotVariantRememberWrittenManifest $::GX::PortableNamespace::writtenSnapshot}
            dict set result cleanup_diagnostic $message
            return $result
        }
        foreach key {dataset_namespace_created dataset_namespace_shared_inputs dataset_namespace_manifest_base} {
            unset -nocomplain cfg($key)
            if {[dict exists $prior $key]} {set cfg($key) [dict get $prior $key]}
        }
        # Keep the original pinned inode alive; the failed Dataset transaction
        # restored its bytes and the next Manifest lookup rechecks its stamp.
        set ::GX::plotVariantManifestSnapshot $priorSnapshot
        return -options $options $message
    } finally {
        set owners $::GX::portableDocumentImportOwners
        set ::GX::portableDocumentImportActive 0
        set ::GX::portableDocumentImportOwners {}
        foreach owner $owners {_datasetDocumentAssetOwnerCloseForImport $owner}
    }
}
