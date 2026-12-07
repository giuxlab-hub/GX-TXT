# Observable catalog extension of CANONICAL_DATASET_API_v2.
# SPDX-License-Identifier: GPL-3.0-or-later
source [file join [file dirname [info script]] dataset_authority_v1.tcl]
namespace eval ::GX {
    variable datasetCatalogState [dict create]
    variable datasetCatalogCounter 0
    variable datasetCatalogSubscribers [dict create]
    variable datasetCatalogSubscriberCounter 0
    variable datasetCatalogDepth 0
    variable datasetCatalogNotifying 0
    variable datasetSelectorState [dict create]
}
# Revision/Snapshot/Observe are defined by the event projection below.
proc ::GX::datasetCatalogChangedSince {revision {session ""}} {
    variable datasetCatalogState
    if {![string is entier -strict $revision] || $revision<0} {error "Catalog revision must be a nonnegative integer"}
    set current [datasetCatalogRevision $session]
    set changes {}
    foreach receipt [dict get $datasetCatalogState history] {if {[dict get $receipt revision_after]>$revision} {lappend changes $receipt}}
    set first [dict get [lindex [dict get $datasetCatalogState history] 0] revision_before]
    return [dict create changed [expr {$current!=$revision}] revision $current reset_required [expr {$revision<$first || $revision>$current}] changes $changes]
}
proc ::GX::datasetCatalogSubscribe {callback {session ""}} {
    variable datasetCatalogSubscribers; variable datasetCatalogSubscriberCounter
    if {![llength $callback]} {error "Catalog subscriber requires a callback"}
    set snapshot [datasetCatalogSnapshot $session]
    set token "catalog-subscription#[incr datasetCatalogSubscriberCounter]"
    dict set datasetCatalogSubscribers $token [dict create callback $callback session_token [dict get $snapshot session_token]]
    return $token
}
proc ::GX::datasetCatalogUnsubscribe {token} {
    variable datasetCatalogSubscribers
    dict unset datasetCatalogSubscribers $token
}
proc ::GX::datasetCatalogTransaction {command args} {
    variable datasetCatalogDepth; variable currentSession
    variable datasetCatalogState
    set authoritySession $currentSession
    switch -glob -- $command {
        *saveDatasetRegistry_before_catalog - *datasetMetadata*_before_catalog -
        *datasetFilePublicationPublish_before_catalog - *datasetDelete_before_catalog -
        *datasetRename_before_catalog - *genericCsvBatchImportRowToSession_before_catalog -
        *_datasetNamespaceMigrateApply - *_datasetPublicationV2BatchExecute {set authoritySession [lindex $args 0]}
        *acquisitionHandlerImport*ToSession_before_catalog {set authoritySession [lindex $args 1]}
    }
    # Streaming finalize validates/closes/hashes outside the authority lock;
    # its commit continuation acquires the same transaction after that work.
    if {![string match *datasetPublicationV2Finalize_before_catalog $command] && $authoritySession ne {} && ![datasetAuthorityActive $authoritySession]} {
        return [datasetAuthorityTransaction $authoritySession ::GX::datasetCatalogTransaction $command {*}$args]
    }
    # Presentation initialization must never reload over pending CAS fields.
    # The original Authority alone owns the committed registry baseline.
    incr datasetCatalogDepth
    set code [catch {uplevel 1 [list $command {*}$args]} result options]
    incr datasetCatalogDepth -1
    if {!$code} {::GX::CatalogEvents::touch $command $args}
    if {$code && [datasetAuthorityActive]} {set ::GX::datasetAuthorityFailure $result}
    if {!$datasetCatalogDepth && !$code} {
        set session $currentSession
        switch -glob -- $command {
            *saveDatasetRegistry_before_catalog -
            *datasetMetadata*_before_catalog -
            *datasetFilePublicationPublish_before_catalog -
            *datasetDelete_before_catalog -
            *datasetRename_before_catalog -
            *genericCsvBatchImportRowToSession_before_catalog {set session [lindex $args 0]}
            *acquisitionHandlerImport*ToSession_before_catalog {set session [lindex $args 1]}
        }
        set renames {}
        if {[string match *datasetRename_before_catalog $command] && [lindex $args 1] ne [lindex $args 2]} {set renames [list [list [lindex $args 1] [lindex $args 2]]]}
        datasetCatalogObserve $session [expr {[llength $renames] ? "rename" : "committed"}] $renames
    }
    return -options $options $result
}
rename ::GX::loadDatasetRegistry ::GX::loadDatasetRegistry_before_catalog
proc ::GX::loadDatasetRegistry {session} {
    # Guarded runtime export already owns an authenticated Registry projection.
    # Nested schema and source adapters use it only during that export lease.
    if {[info exists ::GX::analysisSourceRuntimeRegistryLease] &&
        $::GX::analysisSourceRuntimeRegistryLease eq [list $session $::GX::datasetAuthorityChannel] &&
        [_datasetRegistryMetadataViewActive $session]} {
        return [datasetRegistryIds]
    }
    if {[llength [info commands ::GX::ScientificRead::canAwait]] && [::GX::ScientificRead::canAwait registry $session]} {
        return [::GX::ScientificRead::await registry $session {}]
    }
    if {![datasetAuthorityActive $session]} {
        if {[datasetAuthorityReadUnchanged $session]} {
            datasetCatalogObserve $session
            return [datasetRegistryIds]
        }
        return [datasetAuthorityTransaction $session ::GX::loadDatasetRegistry $session]
    }
    set result [loadDatasetRegistry_before_catalog $session]
    datasetCatalogObserve $session
    return $result
}
# Wrap the final public commit authorities, preserving argument/return contracts.
foreach name {saveDatasetRegistry _datasetMetadataWriteAll datasetVariableSchemaUpdate datasetPublicationV2Finalize datasetFilePublicationPublish datasetPublicationProcessFile datasetDelete datasetRename acquisitionHandlerImportSourcesToSession acquisitionHandlerImportSourceToSession genericCsvBatchImportRowToSession} {
    if {![llength [info commands ::GX::$name]]} continue
    rename ::GX::$name ::GX::${name}_before_catalog
    proc ::GX::$name {args} [format {tailcall ::GX::datasetCatalogTransaction ::GX::%s_before_catalog {*}$args} $name]
}

# Shared JIT selector adapter. Choice callbacks retain existing label/filter models.
proc ::GX::datasetSelectorAttach {widget choices {changed ""}} {
    variable datasetSelectorState
    dict set datasetSelectorState $widget [dict create revision -1 choices $choices changed $changed]
    $widget configure -postcommand [list ::GX::datasetSelectorRefresh $widget]
    bind $widget <Destroy> +[list ::GX::datasetSelectorDetach $widget]
    datasetSelectorRefresh $widget
}
proc ::GX::datasetSelectorDetach {widget} {
    variable datasetSelectorState
    dict unset datasetSelectorState $widget
}
proc ::GX::datasetSelectorRefresh {widget} {
    variable datasetSelectorState
    if {![dict exists $datasetSelectorState $widget] || ![winfo exists $widget]} return
    set state [dict get $datasetSelectorState $widget]
    set revision [datasetCatalogRevision]
    if {$revision==[dict get $state revision]} return
    set value [$widget get]
    set choices [uplevel #0 [dict get $state choices]]
    $widget configure -values $choices
    # A missing current choice stays visible as historical input. Never choose another.
    $widget set $value
    dict set datasetSelectorState $widget revision $revision
    if {[dict get $state changed] ne ""} {uplevel #0 [list {*}[dict get $state changed] [datasetCatalogSnapshot]]}
}

# Replace polling presentation with the managed read-only projection. This is
# deliberately loaded after the canonical transaction wrappers above.
source [file join [file dirname [info script]] dataset_catalog_events_v1.tcl]
source [file join [file dirname [info script]] dataset_plot_source_watch_v1.tcl]
