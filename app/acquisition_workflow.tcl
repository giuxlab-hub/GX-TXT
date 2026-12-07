# SPDX-License-Identifier: GPL-3.0-or-later
# The interactive import table is a pending work queue. The older manifest and
# import routines remain callable by headless generators and compatibility tools.
namespace eval ::GX {
    variable interactiveImportQueue 0
    variable importQueueModule ""
    variable importerChoice ""
}

proc ::GX::importerBuilderSelectedId {} {
    if {[string match {builder.*} $::GX::importerChoice]} {
        return [string range $::GX::importerChoice 8 end]
    }
    return ""
}

proc ::GX::importerBuilderRefreshSelector {} {
    importerBuilderReload
    if {![llength [info commands winfo]] || ![winfo exists .top.nb.acq.browser.tree]} return
    acquisitionBrowserRefresh
}

proc ::GX::importerSelectionChanged {} {
    variable importerChoice
    variable importQueueModule
    if {$importerChoice ne $importQueueModule} { importQueueReset }
    set builderId [importerBuilderSelectedId]
    if {$builderId ne ""} {
        importerBuilderGet $builderId
        set ::GX::cfg(acquisition_module) acq.generic_csv
    } else {
        set ::GX::cfg(acquisition_module) $importerChoice
    }
    set importQueueModule $importerChoice
    refreshNativeAcquisitionConfig
    ::GX::onAcquisitionModuleChanged_before_import_queue
    refreshGenericCsvBatchVisibility
    acquisitionHandlerRefreshBatchLabel
    importQueueRefreshFolderButton
    acquisitionBrowserDescribe
}

proc ::GX::importerSessionOpenCheck {} {
    if {!$::GX::interactiveImportQueue} return
    if {[acquisitionPrimaryBusy]} {
        error {Acquisition is running; cancel it or wait for completion before opening a Session.}
    }
    set choice $::GX::importerChoice
    if {[string match builder.* $choice]} {
        if {[catch {importerBuilderGet [string range $choice 8 end]}]} {
            error {The selected custom importer is unavailable; select an installed importer before opening or creating a Session.}
        }
    } elseif {$choice ne {} && [moduleField $choice kind {}] ne {acquisition}} {
        error {The selected importer is unavailable; select an installed importer before opening or creating a Session.}
    }
}

proc ::GX::importerSessionOpened {} {
    if {!$::GX::interactiveImportQueue} return
    # This temporary queue follows the user's current importer, rather than
    # the importer recorded by an earlier acquisition in the opened Manifest.
    # Session-specific handler parameters have already loaded normally.
    if {$::GX::importerChoice eq {}} {set ::GX::importerChoice $::GX::cfg(acquisition_module)}
    importQueueReset
    importerSelectionChanged
    acquisitionBrowserRefresh
}

proc ::GX::importQueueRefreshFolderButton {} {
    set button .top.nb.acq.batch.bar.folder
    if {![winfo exists $button]} return
    set enabled [expr {[importerBuilderSelectedId] ne "" || $::GX::cfg(acquisition_module) eq "acq.generic_csv" ||
        [acquisitionHandlerSectionField $::GX::cfg(acquisition_module) group_folders 0]}]
    $button state [expr {$enabled ? "!disabled" : "disabled"}]
}

proc ::GX::importQueueAddFolder {{directory ""}} {
    if {$directory eq ""} { set directory [tk_chooseDirectory -title "Add data files to import queue"] }
    if {$directory eq ""} return
    if {![file isdirectory $directory]} { error "Import folder does not exist: $directory" }
    set builderId [importerBuilderSelectedId]
    if {$builderId ne ""} {
        set d [importerBuilderGet $builderId]
        set pattern [dict get $d match_regex]
    } elseif {$::GX::cfg(acquisition_module) eq "acq.generic_csv"} {
        set pattern {(?i)\.(csv|tsv|txt|dat)$}
    } elseif {[acquisitionHandlerSectionField $::GX::cfg(acquisition_module) group_folders 0]} {
        return [acquisitionHandlerQueueGroupedSources $::GX::cfg(acquisition_module) [list $directory]]
    } else {
        error "Folder import is unavailable for the selected importer."
    }
    set added 0
    foreach path [lsort -dictionary [glob -nocomplain -directory $directory *]] {
        if {![file isfile $path]} continue
        if {$pattern ne "" && ![regexp -- $pattern [file tail $path]]} continue
        genericCsvBatchAdd $path
        incr added
    }
    if {$added == 0} { error "No matching files were found in $directory." }
    return $added
}

proc ::GX::refreshNativeAcquisitionConfig {} {
    ::GX::refreshNativeAcquisitionConfig_before_importer_builder
    set builderId [importerBuilderSelectedId]
    if {$builderId eq ""} return
    set host .top.nb.acq.cfg
    if {![winfo exists $host]} return
    destroyChildren $host
    set d [importerBuilderGet $builderId]
    ttk::label $host.info -text "[dict get $d name] v[dict get $d version] — [dict get $d description]" -wraplength 850 -justify left
    grid $host.info -row 0 -column 0 -sticky ew -padx 5 -pady 5
}

proc ::GX::importQueueReset {} {
    variable genericCsvBatchEnabled
    variable genericCsvBatchResult
    genericCsvBatchClear
    array unset genericCsvBatchResult *
    set genericCsvBatchEnabled 1
    catch {genericCsvBatchRender}
    catch {genericCsvBatchRefreshImportButton}
}

# A newly queued row with an existing Dataset ID must reach preflight and show
# a correction message. The legacy batch helper silently omitted such rows.
proc ::GX::genericCsvBatchPendingEnabledRows {} {
    if {!$::GX::interactiveImportQueue} {
        return [::GX::genericCsvBatchPendingEnabledRows_before_import_queue]
    }
    set rows {}
    for {set i 1} {$i <= $::GX::genericCsvBatchCount} {incr i} {
        if {[info exists ::GX::genericCsvBatch($i,enabled)] && $::GX::genericCsvBatch($i,enabled)} { lappend rows $i }
    }
    return $rows
}

proc ::GX::genericCsvBatchRowStatus {row} {
    if {$::GX::interactiveImportQueue} {
        if {[info exists ::GX::genericCsvBatchResult($row,status)]} { return $::GX::genericCsvBatchResult($row,status) }
        return Pending
    }
    return [::GX::genericCsvBatchRowStatus_before_import_queue $row]
}

proc ::GX::genericCsvBatchClear {} {
    variable interactiveImportQueue
    variable genericCsvBatchEnabled
    variable genericCsvBatchResult
    ::GX::genericCsvBatchClear_before_import_queue
    array unset genericCsvBatchResult *
    if {$interactiveImportQueue} { set genericCsvBatchEnabled 1 }
    catch {genericCsvBatchRefreshImportButton}
}

proc ::GX::genericCsvBatchAdd {{path ""}} {
    if {$::GX::interactiveImportQueue && $path eq ""} {
        set module $::GX::cfg(acquisition_module)
        if {[acquisitionHandlerSectionField $module review_options_proc {}] ne {}} {
            set path [workspaceOpenFile acquisition_dir -title {Add acquisition source} -filetypes [acquisitionHandlerFileTypes $module]]
            if {$path eq {}} {return {}}
            return [acquisitionHandlerQueueGroupedSources $module [list $path]]
        }
        set path [tk_getOpenFile -filetypes {{{Data files} {.csv .txt .tsv .dat}} {{All files} *}}]
        if {$path eq ""} { return "" }
    }
    set builderId [importerBuilderSelectedId]
    if {$builderId ne ""} {
        set d [importerBuilderGet $builderId]
        if {$path ne "" && [dict get $d match_regex] ne "" && ![regexp -- [dict get $d match_regex] [file tail $path]]} {
            error "The selected file does not match importer '$builderId'."
        }
    }
    set row [::GX::genericCsvBatchAdd_before_import_queue $path]
    if {$builderId ne ""} { importerBuilderApplyToRow $builderId $row }
    return $row
}

proc ::GX::importerBuilderApplyToRow {id row} {
    variable genericCsvBatch
    variable genericCsvBatchVar
    variable genericCsvBatchVarCount
    set described [importerBuilderDescribe $id]
    set snapshot [importerBuilderSnapshot [dict get $described definition]]
    set d [dict get $snapshot definition]
    set genericCsvBatch($row,importer_definition) $id
    set genericCsvBatch($row,importer_snapshot) [dict merge $snapshot [dict create file_sha256 [dict get $described file_sha256]]]
    set genericCsvBatch($row,delimiter) [dict get $d delimiter]
    set genericCsvBatch($row,header_rows) [dict get $d header_rows]
    genericCsvBatchSetContract $row [dict get $d contract]
    genericCsvBatchClearVariables $row
    set j 0
    foreach mapping [dict get $d mappings] {
        incr j
        foreach {key value} [list enabled 1 source_column [dict get $mapping column] \
            original_header [dict get $mapping name] canonical [dict get $mapping name] \
            unit [dict get $mapping unit] semantic_role "" instrument_id "" instrument_channel ""] {
            set genericCsvBatchVar($row,$j,$key) $value
        }
    }
    set genericCsvBatchVarCount($row) $j
    catch {genericCsvBatchRender}
}

proc ::GX::genericCsvBatchEnsureVariables {row {force 0}} {
    if {[info exists ::GX::genericCsvBatch($row,importer_definition)]} {
        set id $::GX::genericCsvBatch($row,importer_definition)
        if {$force || ![info exists ::GX::genericCsvBatchVarCount($row)]} {
            importerBuilderApplyToRow $id $row
        }
        return $::GX::genericCsvBatchVarCount($row)
    }
    return [::GX::genericCsvBatchEnsureVariables_before_importer_builder $row $force]
}

proc ::GX::genericCsvBatchRemove {row} {
    variable genericCsvBatch
    variable genericCsvBatchCount
    set definitions [dict create]
    for {set i 1} {$i <= $genericCsvBatchCount} {incr i} {
        if {[info exists genericCsvBatch($i,importer_definition)]} {
            foreach key {importer_definition importer_snapshot} {
                if {[info exists genericCsvBatch($i,$key)]} {dict set definitions $i $key $genericCsvBatch($i,$key)}
            }
        }
    }
    ::GX::genericCsvBatchRemove_before_importer_builder $row
    for {set i 1} {$i <= $genericCsvBatchCount} {incr i} {
        foreach key {importer_definition importer_snapshot} {unset -nocomplain genericCsvBatch($i,$key)}
        set old [expr {$i >= $row ? $i+1 : $i}]
        if {[dict exists $definitions $old]} {
            dict for {key value} [dict get $definitions $old] {set genericCsvBatch($i,$key) $value}
        }
    }
    foreach key {importer_definition importer_snapshot} {unset -nocomplain genericCsvBatch([expr {$genericCsvBatchCount+1}],$key)}
}

proc ::GX::refreshGenericCsvBatchVisibility {} {
    if {!$::GX::interactiveImportQueue} {
        return [::GX::refreshGenericCsvBatchVisibility_before_import_queue]
    }
    set box .top.nb.acq.batch
    if {![llength [info commands winfo]] || ![winfo exists $box]} return
    set module $::GX::cfg(acquisition_module)
    if {$module eq "acq.generic_csv" || [acquisitionHandlerIsPluginModule $module]} {
        grid $box
    } else {
        grid remove $box
    }
}

proc ::GX::onAcquisitionModuleChanged {} {
    variable importQueueModule
    variable importerChoice
    set choice $::GX::cfg(acquisition_module)
    # A custom CSV definition has its own queue identity while sharing the
    # generic handler. Do not discard that identity during a control refresh.
    if {[string match builder.* $importerChoice] && $choice eq {acq.generic_csv}} {set choice $importerChoice}
    if {$::GX::interactiveImportQueue && $importQueueModule ne "" &&
        $importQueueModule ne $choice} {
        importQueueReset
    }
    set importQueueModule $choice
    if {$::GX::interactiveImportQueue} {set importerChoice $choice}
    ::GX::onAcquisitionModuleChanged_before_import_queue
    refreshGenericCsvBatchVisibility
    if {$::GX::interactiveImportQueue} {
        refreshNativeAcquisitionConfig
        acquisitionBrowserRefresh
        acquisitionBrowserDescribe
        importQueueRefreshFolderButton
    }
}

proc ::GX::acquisitionHandlerRefreshBatchLabel {} {
    ::GX::acquisitionHandlerRefreshBatchLabel_before_import_queue
    if {!$::GX::interactiveImportQueue} return
    set box .top.nb.acq.batch
    if {![winfo exists $box]} return
    $box configure -text "Pending imports"
    $box.note configure -text "Select files for the current Session. Imported rows leave this temporary queue; failed rows remain for correction and retry."
    catch {$box.bar.add configure -text "+ Add file"}
    catch {$box.bar.multi configure -text "Add multiple..."}
}

# Final Manifest Format 2 serialization follows fixed named predecessors.
proc ::GX::manifestStringV2 {} {
    variable genericCsvBatchCount
    variable genericCsvBatchEnabled
    if {!$::GX::interactiveImportQueue} {
        return [::GX::manifestStringV2_before_import_queue]
    }
    set savedCount $genericCsvBatchCount
    set savedEnabled $genericCsvBatchEnabled
    try {
        set genericCsvBatchCount 0
        set genericCsvBatchEnabled 0
        return [::GX::manifestStringV2_before_import_queue]
    } finally {
        set genericCsvBatchCount $savedCount
        set genericCsvBatchEnabled $savedEnabled
    }
}

# Final Manifest Format 2 loader follows fixed named predecessors.
proc ::GX::loadManifestV2 {path} {
    set result [::GX::loadManifestV2_before_import_queue $path]
    if {$::GX::interactiveImportQueue} {
        importQueueReset
        # Explicit configuration imports choose their recorded handler. Opening
        # a Session preserves the interactive importer at Session completion.
        if {([info exists ::GX::importerConfigurationLoad] && $::GX::importerConfigurationLoad) ||
            ([info exists ::GX::modulePreviewLoadContext] &&
             [dict get $::GX::modulePreviewLoadContext purpose] eq {configuration})} {
            set ::GX::importerChoice $::GX::cfg(acquisition_module)
            importerSelectionChanged
            acquisitionBrowserRefresh
        }
    }
    return $result
}

proc ::GX::importQueuePruneSuccessful {{render 1}} {
    variable genericCsvBatchCount
    variable genericCsvBatchResult
    set retained {}
    set next 0
    for {set row 1} {$row <= $genericCsvBatchCount} {incr row} {
        if {[info exists genericCsvBatchResult($row,status)] &&
            $genericCsvBatchResult($row,status) eq {Imported}} continue
        dict set retained $row [incr next]
    }
    set removed [expr {$genericCsvBatchCount-$next}]
    if {!$removed} {
        if {$render} {catch {genericCsvBatchRender}}
        return 0
    }

    # One row map keeps all descriptors, Variable maps and diagnostics aligned.
    # Publish only the final queue so Tk never renders the intermediate rows.
    foreach name {genericCsvBatch genericCsvBatchVar genericCsvBatchVarCount genericCsvBatchResult} {
        upvar #0 ::GX::$name state
        set rows {}
        foreach {key value} [array get state] {
            set parts [split $key ,]
            set row [lindex $parts 0]
            if {[dict exists $retained $row]} {
                lset parts 0 [dict get $retained $row]
                lappend rows [join $parts ,] $value
            }
        }
        array unset state *
        array set state $rows
        unset rows
    }
    set genericCsvBatchCount $next
    if {$render} {catch {genericCsvBatchRender}}
    return $removed
}

proc ::GX::genericCsvBatchImportIntoCurrentSessionSync {} {
    variable currentSession
    variable genericCsvBatchResult
    variable acquisitionHandlerBatchLastReport
    if {$::GX::CsvBatchPreparation::parallel} {error {CSV acquisition is already active}}
    set acquisitionHandlerBatchLastReport {}
    if {!$::GX::interactiveImportQueue} {
        return [::GX::genericCsvBatchImportIntoCurrentSessionSync_before_import_queue]
    }
    if {$currentSession eq "" || ![file isdirectory $currentSession]} {
        error "Create or open a Session before importing Datasets."
    }
    set session [file normalize $currentSession]
    set token [interactiveDocumentSessionToken]
    loadDatasetRegistry $session
    set rows [genericCsvBatchPendingEnabledRows]
    if {![llength $rows]} { return $currentSession }
    set ready {}
    set rejected [dict create]
    foreach row $rows {
        if {[catch {genericCsvBatchPreflightRows [list $row] $currentSession} reason]} {
            dict set rejected $row $reason
        } else {
            lappend ready $row
        }
    }
    if {[llength $ready]} {genericCsvBatchRunRows $session $ready}
    if {![_genericCsvBatchSessionCurrent $session $token]} {return $session}
    dict for {row reason} $rejected { genericCsvBatchRecord $row Failed $reason }
    set reports {}
    foreach row $rows {
        set status $genericCsvBatchResult($row,status)
        set message $genericCsvBatchResult($row,message)
        lappend reports "Import row $row $status: $message"
    }
    writeManifest [file join $session metadata manifest.ini] 1
    set logPath [file join $session logs pipeline.log]
    file mkdir [file dirname $logPath]
    set log [open $logPath a]
    fconfigure $log -encoding utf-8 -translation lf
    try { foreach line $reports { puts $log $line } } finally { close $log }
    importQueuePruneSuccessful
    catch {refreshDatasetInspectionChoices}
    catch {refreshNativeVariablesGui}
    catch {refreshStandardModuleControls}
    return $currentSession
}

# The GUI composition order is expressed by named calls in each layer.
# Import queue flags must be set before the base constructs its pages.
proc ::GX::launchGui {} {
    variable interactiveImportQueue
    variable genericCsvBatchEnabled
    variable importQueueModule
    set interactiveImportQueue 1
    set genericCsvBatchEnabled 1
    ::GX::launchGui_before_import_queue
    set ::GX::importerChoice $::GX::cfg(acquisition_module)
    set importQueueModule $::GX::importerChoice
    importerBuilderRefreshSelector
    acquisitionBrowserDescribe
    refreshGenericCsvBatchVisibility
    acquisitionHandlerRefreshBatchLabel
    catch {.top.nb.acq.batch.bar.importCurrent configure -text "Import into current Session"}
    ttk::button .top.nb.acq.batch.bar.folder -text "Add folder..." -command ::GX::importQueueAddFolder
    pack .top.nb.acq.batch.bar.folder -side left -padx 3
    # General catalog tools belong above the browser; queue tools stay left.
    pack forget .top.nb.acq.batch.bar.contracts
    bind .top.nb.acq.batch.bar <Configure> ::GX::acquisitionQueueToolbarLayout
    after idle ::GX::acquisitionQueueToolbarLayout
    importQueueRefreshFolderButton
    # The historical Run actions create a Session during acquisition. The
    # interactive path now imports through the queue into the open Session.
    catch {pack forget .top.nb.run.buttons.start .top.nb.run.buttons.all}
    catch {genericCsvBatchRefreshImportButton}
}
