# SPDX-License-Identifier: GPL-3.0-or-later
# Presentation of prepared CORE Preview representations; no source reader,
# scheduler, numerical engine or persistent selection authority lives here.
namespace eval ::GX::PreviewLive {variable active {};variable epoch 0;variable extensionComposition 0;variable renderSerial 0;variable renderTasks {};variable receiptPending {};variable receiptActive {};variable receiptHook 0;variable receiptWake 0;variable receiptClosing 0;variable receiptAuthorityTrace 0}
namespace eval ::GX::PreviewLive {variable receiptCompiledActive {}}
namespace eval ::GX::PreviewLive {
    variable admissionToken {}
    variable admittingKeys {}
}
proc ::GX::datasetPreviewLiveEligible {id} {
    if {[datasetField $id format] in {csv hdf5 h5} && [datasetField $id contract [datasetField $id kind]] ni {geometry.sketch}} {return 1}
    # Other data retain their original fallback unless a compatible installed
    # component can contribute to the existing prepared Preview notebook.
    foreach provider [datasetPreviewProviders $id] {
        if {[dict get $provider available] && [datasetPublicationV2DictDefault $provider profile native] eq {presentation}} {return 1}
    }
    return 0
}
proc ::GX::datasetPreviewLiveShell {} {
    set f .top.nb.preview;set w $f.txt
    if {[winfo exists $f.live]} {return $f.live}
    grid remove $w $f.sy $f.sx
    ttk::frame $f.live;grid $f.live -row 2 -column 0 -columnspan 2 -sticky nsew -padx 5
    bind $f.live <Destroy> [list ::GX::datasetPreviewLiveDestroyed $f.live %W]
    ttk::frame $f.live.actions;pack $f.live.actions -fill x -pady {1 0}
    ttk::frame $f.live.actions.nav
    pack $f.live.actions.nav -side left -padx {1 7}
    if {![info exists ::GX::ui(previewFitToPane)]} {set ::GX::ui(previewFitToPane) 0}
    set fit $f.live.actions.fit
    ttk::checkbutton $fit -text Fit -variable ::GX::ui(previewFitToPane) \
        -command ::GX::datasetPreviewLiveFitSelection
    pack $fit -in $f.live.actions.nav -side left -padx 1 -pady 1
    foreach event {<Enter> <FocusIn>} {
        bind $fit $event [list ::GX::native2DViewportTooltipShow $fit {Fit the chart to the available preview width}]
    }
    foreach event {<Leave> <FocusOut>} {
        bind $fit $event [list ::GX::native2DViewportTooltipHide $fit]
    }
    foreach {id label operation} {zoomIn {Zoom +} zoom_in zoomOut {Zoom -} zoom_out} {
        ttk::button $f.live.actions.$id -text $label -width 0 -command [list ::GX::datasetPreviewLiveView $operation]
        pack $f.live.actions.$id -in $f.live.actions.nav -side left -padx 1 -pady 1
    }
    ttk::button $f.live.actions.cancel -text {Cancel preparation} -width 0 -command ::GX::datasetPreviewLiveCancel
    ttk::button $f.live.actions.status_details -text {Status details…} -width 0 \
        -command ::GX::datasetPreviewLiveStatusInspect
    ttk::label $f.live.actions.status -text {Preparing a source-verified scientific view…} -anchor w -takefocus 1 -cursor hand2
    bind $f.live.actions.status <Configure> {::GX::datasetPreviewLiveRefreshStatus}
    bind $f.live.actions.status <FocusIn> [list ::GX::datasetPreviewLiveStatusTip $f.live.actions.status]
    bind $f.live.actions.status <FocusOut> [list ::GX::native2DViewportTooltipHide $f.live.actions.status]
    bind $f.live.actions.status <Escape> [format {%s;break} [list ::GX::native2DViewportTooltipHide $f.live.actions.status]]
    foreach sequence {<Button-1> <Return> <KP_Enter> <space>} {bind $f.live.actions.status $sequence {::GX::datasetPreviewLiveStatusInspect;break}}
    pack $f.live.actions.cancel -side right -padx 3
    pack $f.live.actions.status -side left -fill x -expand 1 -padx {2 5}
    ttk::frame $f.live.selection
    ttk::label $f.live.selection.label -text Preview
    ttk::combobox $f.live.selection.choice -state readonly -width 42 -textvariable ::GX::ui(previewPrimaryChoice)
    ttk::label $f.live.selection.reason -anchor w -wraplength 680
    pack $f.live.selection.label -side left -padx 4
    pack $f.live.selection.choice -side left -padx 4
    pack $f.live.selection.reason -side left -fill x -expand 1 -padx 6
    bind $f.live.selection.choice <<ComboboxSelected>> ::GX::datasetPreviewLivePrimarySelected
    bind $f.live.selection.choice <FocusIn> [list ::GX::datasetPreviewLiveSelectionTip $f.live.selection.choice]
    bind $f.live.selection.choice <FocusOut> [list ::GX::native2DViewportTooltipHide $f.live.selection.choice]
    bind $f.live.selection.choice <Escape> [list ::GX::native2DViewportTooltipHide $f.live.selection.choice]
    ttk::notebook $f.live.panes;pack $f.live.panes -fill both -expand 1
    _uiFieldNotebookAttach $f.live.panes
    bind $f.live.panes <<NotebookTabChanged>> +::GX::datasetPreviewLiveTabChanged
    foreach name {plot source quality table details choice} {ttk::frame $f.live.panes.$name}
    $f.live.panes add $f.live.panes.details -text Preview
    ttk::label $f.live.panes.details.loading -text {Preparing Dataset Preview…} -padding 12
    pack $f.live.panes.details.loading -fill both -expand 1
    ttk::label $f.live.panes.plot.loading -text {Loading canonical curves asynchronously…} -anchor center -justify left -wraplength 600 -padding 12
    pack $f.live.panes.plot.loading -fill both -expand 1
    bind $f.live.panes.plot.loading <Configure> [list $f.live.panes.plot.loading configure -wraplength %w]
    # Reuse the original image controls inside the existing source pane. Their
    # widgets/callbacks retain their CORE owner and are hidden with that pane.
    if {[winfo exists $f.imageTools]} {
        foreach button {out actual in fit} {$f.imageTools.$button configure -width 0}
        grid $f.imageTools -in $f.live.panes.source -row 0 -column 0 -columnspan 2 -sticky ew
        grid remove $f.imageTools
        raise $f.imageTools
    }
    grid $w -in $f.live.panes.source -row 1 -column 0 -sticky nsew
    raise $w
    ttk::scrollbar $f.live.panes.source.sy -command [list $w yview];ttk::scrollbar $f.live.panes.source.sx -orient horizontal -command [list $w xview]
    $w configure -yscrollcommand [list $f.live.panes.source.sy set] -xscrollcommand [list $f.live.panes.source.sx set]
    grid $f.live.panes.source.sy -row 1 -column 1 -sticky ns;grid $f.live.panes.source.sx -row 2 -column 0 -sticky ew
    grid columnconfigure $f.live.panes.source 0 -weight 1;grid rowconfigure $f.live.panes.source 1 -weight 1
    return $f.live
}
proc ::GX::datasetPreviewLivePrimarySelected {} {
    variable ::GX::PreviewLive::active
    if {![dict exists $active id] || ![info exists ::GX::ui(previewPrimaryChoices)] || ![dict exists $::GX::ui(previewPrimaryChoices) $::GX::ui(previewPrimaryChoice)]} return
    set component [dict get $::GX::ui(previewPrimaryChoices) $::GX::ui(previewPrimaryChoice)]
    if {$component eq {}} return
    dict set active primary_component $component
    native2DViewportTooltipHide
    # Existing preparation/cache owners admit native providers; the selection
    # widget never loads a renderer or creates a second provider registry.
    datasetPreviewLiveActivate [dict get $active id] 1
    datasetPreviewLiveSetStatus {Preparing selected Preview…}
}
proc ::GX::datasetPreviewLiveSelectionTip {choice} {
    if {![winfo exists $choice] || ![winfo exists [winfo parent $choice].reason]} return
    native2DViewportTooltipShow $choice "Preview: [$choice get]\n[[winfo parent $choice].reason cget -text]"
}
proc ::GX::datasetPreviewLiveHeaderLayout {showSelector} {
    set root .top.nb.preview.live;set actions $root.actions;set frame $root.selection
    if {![winfo exists $actions] || ![winfo exists $frame]} return
    set compact $showSelector
    foreach button {fit zoomIn zoomOut} {if {![$actions.$button instate disabled]} {set compact 0}}
    set signature [list [winfo id $actions] $compact $showSelector]
    if {[info exists ::GX::ui(previewHeaderLayout)] && $::GX::ui(previewHeaderLayout) eq $signature} return
    set ::GX::ui(previewHeaderLayout) $signature
    # No renderer or work is changed. Reclaim the duplicate disabled navigation
    # row for managed presentations while retaining every usable host command.
    foreach widget [list $frame $actions.nav $actions.status $actions.cancel] {
        if {[winfo manager $widget] eq {grid}} {grid forget $widget}
        if {[winfo manager $widget] eq {pack}} {pack forget $widget}
    }
    if {$compact} {
        pack forget $frame.reason
        $frame.choice configure -width 1
        pack configure $frame.choice -fill x -expand 1
        $actions.status configure -width 1
        grid columnconfigure $actions 0 -weight 4 -minsize 140
        grid columnconfigure $actions 1 -weight 1 -minsize 40
        grid columnconfigure $actions 2 -weight 0 -minsize 0
        grid $frame -in $actions -row 0 -column 0 -sticky ew -padx 3 -pady 3
        grid $actions.status -row 0 -column 1 -sticky ew -padx 5
        grid $actions.cancel -row 0 -column 2 -sticky e -padx 3
        raise $frame
    } else {
        foreach column {0 1 2} {grid columnconfigure $actions $column -weight 0 -minsize 0}
        $frame.choice configure -width 42
        pack configure $frame.choice -fill none -expand 0
        pack $frame.reason -side left -fill x -expand 1 -padx 6
        $actions.status configure -width {}
        pack $actions.nav -side left -padx {1 7}
        pack $actions.cancel -side right -padx 3
        pack $actions.status -side left -fill x -expand 1 -padx {2 5}
        if {$showSelector} {pack $frame -fill x -before $root.panes -padx 3 -pady 3}
    }
}
proc ::GX::datasetPreviewLiveStandardTabs {id representation} {
    set notebook .top.nb.preview.live.panes
    set context [_datasetPreviewProviderContext $id $representation]
    set available [dict get $context availability]
    set current [$notebook select]
    set previous {};foreach pane [$notebook tabs] {if {[$notebook tab $pane -state] ne {hidden}} {lappend previous $pane}}
    foreach name {plot source quality table details choice} {
        if {"$notebook.$name" in [$notebook tabs]} {$notebook hide $notebook.$name}
    }
    set panes {}
    if {[dict get $available native_model]} {$notebook add $notebook.plot -text Plot;lappend panes $notebook.plot}
    if {[dict get $available table]} {
        set inspector $notebook.table.inspector
        if {[winfo exists $inspector] &&
            (![info exists ::GX::datasetPreviewPageState($inspector)] ||
             [datasetPublicationV2DictDefault $::GX::datasetPreviewPageState($inspector) copy_source_identity {}] ne [dict get $representation source])} {
            destroy $inspector
        }
        # Plot variants do not change the canonical table or its current page.
        if {[winfo exists $inspector] ||
            ![catch {datasetPreviewCreateTable $inspector $::GX::currentSession $id}]} {
            pack $inspector -fill both -expand 1
            $notebook add $notebook.table -text Table;lappend panes $notebook.table
        }
    }
    set curveControls [datasetPublicationV2DictDefault $available curve_controls 0]
    if {[dict get $available source_image] || $curveControls || [dict get $available media_artifact]} {
        set label [expr {[dict get $available source_image]?{Source image}:($curveControls?{Curve details}:{Preview})}]
        $notebook add $notebook.source -text $label;lappend panes $notebook.source
    }
    if {[dict get $available quality]} {$notebook add $notebook.quality -text Quality;lappend panes $notebook.quality}
    if {![llength $panes]} {
        foreach child [winfo children $notebook.details] {destroy $child}
        ttk::label $notebook.details.summary -text [datasetPublicationV2DictDefault $representation description {No graphical Preview is available for this Dataset. Standard Dataset inspection remains available.}] -padding 12 -wraplength 700 -justify left
        pack $notebook.details.summary -fill x -anchor nw
        $notebook add $notebook.details -text Details;lappend panes $notebook.details
    }
    if {$current in $panes && $current in $previous} {
        $notebook select $current
    } elseif {![info exists ::GX::ui(previewExtensionTabs)] || ![dict exists $::GX::ui(previewExtensionTabs) $current]} {
        $notebook select [lindex $panes 0]
    }
    return $context
}
proc ::GX::datasetPreviewLiveDestroyed {expected actual} {
    if {$expected eq $actual} {datasetPreviewLiveRelease 0}
}
proc ::GX::datasetPreviewLiveRelease {{restore 1}} {
    variable ::GX::PreviewLive::active;variable ::GX::PreviewLive::epoch
    incr epoch
    _datasetPreviewLiveDropPending
    if {[dict exists $active render_task] && [llength [info commands ::GX::PlotSourceWatch::cancelRender]]} {::GX::PlotSourceWatch::cancelRender [dict get $active render_task]}
    datasetPreviewGuiRelease
    set requestKey [datasetPublicationV2DictDefault $active request_pending {}]
    if {$requestKey ne {}} {datasetPreviewCacheCancel $requestKey}
    if {[dict exists $active subscription]} {datasetCatalogUnsubscribe [dict get $active subscription]}
    if {[dict exists $active configuration_subscription]} {configurationUnsubscribe [dict get $active configuration_subscription]}
    if {[dict exists $active catalog_after]} {after cancel [dict get $active catalog_after]}
    if {[info exists ::GX::ui(previewCacheWatch)]} {after cancel $::GX::ui(previewCacheWatch);unset ::GX::ui(previewCacheWatch)}
    native3DPreviewRelease .top.nb.preview.live.panes.plot
    set active {}
    unset -nocomplain ::GX::ui(previewExtensionTabs) ::GX::ui(previewPrimaryChoices) ::GX::ui(previewPrimaryChoice)
    datasetDigitizerPreviewClear
    if {!$restore} return
    set f .top.nb.preview
    if {![winfo exists $f.live]} return
    datasetPreviewImageRelease $f.txt
    previewDescriptorClearWidgetArtifact $f.txt
    if {[winfo exists $f.imageTools]} {
        grid forget $f.imageTools
        grid $f.imageTools -in $f -row 0 -column 0 -sticky ew
        grid remove $f.imageTools
    }
    grid remove $f.txt
    $f.txt configure -yscrollcommand [list $f.sy set] -xscrollcommand [list $f.sx set]
    grid $f.txt -in $f -row 2 -column 0 -sticky nsew -padx {5 0};grid $f.sy;grid $f.sx
    destroy $f.live
}
proc ::GX::datasetPreviewLiveCancel {} {
    variable ::GX::PreviewLive::active;variable ::GX::PreviewLive::epoch
    incr epoch
    _datasetPreviewLiveDropPending
    set requestKey [datasetPublicationV2DictDefault $active request_pending {}]
    dict unset active request_pending
    if {$requestKey ne {}} {datasetPreviewCacheCancel $requestKey}
    if {[dict exists $active render_task] && [dict exists $::GX::PreviewLive::renderTasks [dict get $active render_task]]} {
        set entry [dict get $::GX::PreviewLive::renderTasks [dict get $active render_task]]
        if {[llength [info commands ::GX::PlotSourceWatch::cancelRender]]} {::GX::PlotSourceWatch::cancelRender [dict get $active render_task]}
        dict unset active render_task
        _datasetPreviewLiveRenderRestore $entry {Preparation cancelled.}
        return
    }
    if {[dict exists $active id] && [dict exists $active token] && ![datasetPreviewLiveRetainSelection [dict get $active id] [dict get $active token] $epoch]} return
    _datasetPreviewLiveFailed {Preparation cancelled.}
}
proc ::GX::datasetPreviewLiveOptions {id} {
    # Axis and filter controls already persist deliberate edits. Values filled
    # automatically by a rendered plot, or left over from another Dataset's
    # controls, must not become a new preparation request.
    set options [_datasetPreviewConfiguredOptions $id]
    set active $::GX::PreviewLive::active
    if {[datasetPublicationV2DictDefault $active id {}] ne $id} {return $options}
    if {[dict exists $active primary_component]} {dict set options primary_component [dict get $active primary_component]}
    if {[dict exists $active source_window]} {
        set request [dict get $active source_window]
        dict set options source_window $request
        dict set options x [dict get $request x_variable_id]
        dict set options y [dict get $request y_variable_id]
        dict set options ordering {}
    }
    return $options
}
proc ::GX::datasetPreviewLiveWatchStamp {} {
    variable ::GX::PreviewLive::active
    set id [dict get $active id];set ids [concat [list $id] [datasetPublicationV2DictDefault $active extension_dependency_ids {}]]
    set md [datasetMetadataRead $::GX::currentSession $id]
    if {[dict exists $md curve_digitizer.source_dataset_id]} {lappend ids [dict get $md curve_digitizer.source_dataset_id]}
    if {[dict exists $active rendered_options processed_image dataset_id]} {lappend ids [dict get $active rendered_options processed_image dataset_id]}
    dict set active watch_dependency_ids [lsort -unique $ids]
    set stamp {}
    foreach dependency [lsort -unique $ids] {
        if {[set lock [_datasetLockRead $::GX::currentSession $dependency]] ne {}} {
            lappend stamp $dependency [list locked [dict get $lock token]]
            continue
        }
        set state missing
        catch {
            set path [datasetResolvePath $::GX::currentSession $dependency]
            set state [datasetViewerStamp $dependency $path]
            lappend state metadata [datasetMetadataRead $::GX::currentSession $dependency]
            if {[_interactiveDocumentCacheEnsure] &&
                ![catch {::GX::NativeDocument::snapshotCache identity $path} witness]} {
                lappend state file_identity $witness
            }
        }
        lappend stamp $dependency $state
    }
    lappend stamp components [datasetPreviewProviderIdentity $id]
    return $stamp
}
proc ::GX::datasetPreviewLiveCheck {{force 0}} {
    variable ::GX::PreviewLive::active
    # The phased renderer already checks lifetime, source and key at every
    # resume. A periodic observer must not rebuild its unfinished companions.
    if {[dict exists $active render_task] &&
        [_datasetPreviewLiveRenderCurrent [dict get $active render_task]]} return
    datasetPreviewGuiRefresh
    if {![dict exists $active rendered_key] || ![winfo exists .top.nb.preview.live]} return
    if {[catch {interactiveDocumentSessionToken} reason]} {
        datasetPreviewLiveSetStatus "Previous render — $reason Reopen the Session to refresh."
        return
    }
    if {[dict get $active token] ne $reason} {datasetPreviewLiveRelease;return}
    set failed [catch {set stamp [datasetPreviewLiveWatchStamp]}]
    if {!$force && !$failed && [dict exists $active watch_stamp] && $stamp eq [dict get $active watch_stamp]} return
    if {!$failed} {dict set active watch_stamp $stamp}
    set id [dict get $active id]
    set sameSource [expr {[dict exists $active representation source] && ![catch {datasetPreviewCacheSource $id} currentSource] && [dict get $active representation source] eq $currentSource}]
    # Retained visibility/preferences can change the watch stamp without
    # changing scientific source, provider assets or render policy. Keep the
    # current panes and their managed generation in that case. Session/token
    # checks above and source/provider/key invalidation below remain in force.
    set keyCurrent 0
    if {![catch {set current [datasetPreviewCacheKey $id [datasetPreviewLiveOptions $id]]}]} {
        set keyCurrent [expr {$current eq [dict get $active rendered_key]}]
    }
    if {$sameSource && $keyCurrent} return
    if {[dict exists $active representation] && $sameSource &&
        ![_datasetPreviewLiveRetainedCurrent $id [dict get $active rendered_key]]} {
        set notebook .top.nb.preview.live.panes
        set windowId [winfo id $notebook]
        set owner [list [dict get $active id] [dict get $active token] $::GX::PreviewLive::epoch $reason]
        datasetPreviewLiveExtensionTabs $id [dict get $active representation]
        if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner]} return
    }
    if {$sameSource && !$keyCurrent} {
        datasetPreviewLiveSetStatus {Previous render — Preview settings or renderer changed. Select Render to apply.}
    } elseif {!$sameSource} {
        datasetPreviewLiveSetStatus {Previous render — scientific source or linked image changed. Select Render to refresh.}
        if {![datasetPublicationV2DictDefault $active stale_qualified 0]} {
            datasetDigitizerPreviewQualifyPrevious $id
            set parent .top.nb.preview.live.panes.quality
            if {[winfo exists $parent.explanation]} {$parent.explanation configure -text {Previous-render published Quality report and CORE source receipt. Neither provider fields nor the old CORE observation describe current source bytes after this change. Select Render to verify again. Published diagnostics do not infer physical accuracy or uncertainty.}}
            set tree $parent.table.rows
            if {[winfo exists $tree]} {
                foreach {row value} {quality2 {Provider report from previous render} quality4 {Provider digest from previous render} host_source_status {Previous render; refresh required} host_source_digest {Not revalidated after source change} host_source_checked_at {Previous preparation; Render to refresh} host_source_reason {Source identity changed since this receipt. Render to verify.}} {
                    if {[$tree exists $row]} {set values [$tree item $row -values];lset values 0 $value;$tree item $row -values $values}
                }
                if {[winfo exists $parent.detail.value]} {datasetPreviewLiveQualityDetail $tree $parent.detail.value}
            }
            dict set active stale_qualified 1
        }
    }
}
proc ::GX::datasetPreviewLiveCatalogChanged {receipt} {
    variable ::GX::PreviewLive::active
    if {![dict exists $active id] || ![dict exists $active token]} return
    set kind [dict get $receipt change_kind]
    if {$kind eq {status}} {
        set status [dict get [datasetCatalogSnapshot] projection_status]
        if {$status in {unavailable needs_recovery}} {datasetPreviewLiveSetStatus "Retained prepared Preview — catalog $status. Use Refresh to reconcile current source."}
        return
    }
    set affected [dict get $receipt dataset_ids]
    set dependencies [concat [list [dict get $active id]] [datasetPublicationV2DictDefault $active watch_dependency_ids {}] [datasetPublicationV2DictDefault $active extension_dependency_ids {}]]
    set relevant [expr {$kind in {session namespace groups providers resync} || ![llength $affected]}]
    foreach id $dependencies {if {$id in $affected} {set relevant 1;break}}
    if {!$relevant} return
    datasetPreviewLiveScheduleCheck
}
proc ::GX::datasetPreviewLiveConfigurationChanged {id} {
    # The existing Configuration owner also announces Module activation and
    # presentation-policy changes. Coalesce its burst into one strict check.
    datasetPreviewLiveScheduleCheck
}
proc ::GX::datasetPreviewLiveScheduleCheck {} {
    variable ::GX::PreviewLive::active
    if {![dict exists $active id] || ![dict exists $active token]} return
    if {[dict exists $active catalog_after]} {after cancel [dict get $active catalog_after]}
    # Commit notification must not include another full presentation guard pass
    # in its transaction's Tk event. Scientific actions retain their own strict
    # source checks; reconcile this view in the next owned event turn.
    dict set active catalog_after [after 0 [list ::GX::_datasetPreviewLiveCatalogCheck [dict get $active id] [dict get $active token] $::GX::PreviewLive::epoch]]
}
proc ::GX::_datasetPreviewLiveCatalogCheck {id token generation} {
    if {![datasetPreviewLiveRecoveryCurrent $id $token $generation]} return
    dict unset ::GX::PreviewLive::active catalog_after
    datasetPreviewLiveCheck 1
}
# The public adoption helper remains synchronous. Only the GUI's private
# dispatcher phases its existing presentation owners across Tk event turns.
proc ::GX::_datasetPreviewLiveRenderCurrent {task} {
    variable ::GX::PreviewLive::renderTasks
    if {![dict exists $renderTasks $task]} {return 0}
    set entry [dict get $renderTasks $task]
    expr {[datasetPreviewLiveRecoveryCurrent [dict get $entry id] [dict get $entry token] [dict get $entry generation]] &&
        [dict exists $::GX::PreviewLive::active render_task] && [dict get $::GX::PreviewLive::active render_task] eq $task}
}
proc ::GX::_datasetPreviewLiveRenderResume {task} {
    if {[llength [info commands $task]]} {$task}
}
proc ::GX::_datasetPreviewLiveRenderWitness {id result} {
    variable ::GX::PreviewLive::active
    # Ordinary local plots can reuse the already verified key between UI
    # phases while its source, configuration and module inputs still match.
    # Linked images and specialized previews keep the full validation path.
    if {[dict get $result kind] ne {native2d} || [datasetPublicationV2DictDefault $result digitizer {}] ne {} ||
        [datasetPublicationV2DictDefault $result native_provider {}] ne {} || [dict exists $result options processed_image] ||
        [datasetProviderFor $id] eq {remote} || [llength [dict get $result source]] != 6} {return {}}
    set session $::GX::currentSession
    if {[set lock [_datasetLockRead $session $id]] ne {}} {
        set witness [list locked [dict get $lock token]]
    } else {
        set paths [list [datasetResolvePath $session $id] [datasetRegistryPath $session] \
            [lindex [_datasetMetadataPath $session $id] 1] [file join $session metadata manifest.ini]]
        set witness [_datasetPreviewFileWitness $paths 1]
    }
    if {$witness eq {}} {return {}}
    return [list $witness [datasetVariableSchemaV3 $id] [datasetPreviewProviderIdentity $id] \
        [lsort -stride 2 [array get ::GX::previewSettings]] \
        [datasetPublicationV2DictDefault $active primary_component {}] [datasetPublicationV2DictDefault $active source_window {}]]
}
proc ::GX::_datasetPreviewLiveRenderYield {} {
    variable ::GX::PreviewLive::renderTasks
    set task [info coroutine]
    if {$task eq {} || ![dict exists $renderTasks $task]} return
    if {![_datasetPreviewLiveRenderCurrent $task]} {error {Preview presentation cancelled}}
    after 0 [list ::GX::_datasetPreviewLiveRenderResume $task]
    yield
    if {![_datasetPreviewLiveRenderCurrent $task]} {error {Preview presentation cancelled}}
    set entry [dict get $renderTasks $task];set result [dict get $entry result]
    if {![datasetPublicationV2DictDefault $result current 1]} return
    set id [dict get $entry id]
    set witness {}
    catch {set witness [_datasetPreviewLiveRenderWitness $id $result]}
    if {$witness ne {} && [datasetPublicationV2DictDefault $entry witness {}] eq $witness} return
    if {[dict get $result source] ne [datasetPreviewCacheSource $id] ||
        [dict get $result key] ne [datasetPreviewCacheKey $id [datasetPreviewLiveOptions $id]]} {
        error {Preview source or settings changed during presentation}
    }
    dict set renderTasks $task witness $witness
}
proc ::GX::_datasetPreviewLiveRenderStart {id result cacheHit generation {persist 0} {statusAfter {}} {requestKey {}}} {
    variable ::GX::PreviewLive::renderTasks;variable ::GX::PreviewLive::renderSerial
    set task ::GX::PreviewLive::render[incr renderSerial]
    set previous [datasetPublicationV2DictDefault $::GX::PreviewLive::active representation {}]
    if {$persist && $cacheHit && [_datasetPreviewLiveReadOnlyRestore $id $result]} {set persist 0}
    dict set renderTasks $task [dict create id $id token [interactiveDocumentSessionToken] generation $generation result $result previous $previous persist $persist status_after $statusAfter request_key $requestKey cache_hit $cacheHit]
    dict set ::GX::PreviewLive::active render_task $task
    if {$statusAfter ne {}} {datasetPreviewLiveSetStatus $statusAfter
    } elseif {[datasetPublicationV2DictDefault $result current 1]} {
        datasetPreviewLiveSetStatus {Rendering prepared source-verified Dataset Preview…}
    } else {datasetPreviewLiveSetStatus {Restoring the previous Dataset Preview while current preparation continues…}}
    coroutine $task ::GX::_datasetPreviewLiveRenderTask $task $result $cacheHit
}
proc ::GX::_datasetPreviewLiveReadOnlyRestore {id result} {
    if {[dict get $result kind] ne {native2d} || [datasetProviderFor $id] eq {remote} ||
        [datasetPublicationV2DictDefault $result native_provider {}] ne {} ||
        [datasetPublicationV2DictDefault $result digitizer {}] ne {}} {return 0}
    dict for {host record} $::GX::PreviewCpp::mounts {
        if {[dict exists $record editor]} {return 0}
    }
    # Ordinary axis and filter choices are already persisted by their
    # editors. A receipt is still needed for a source window or provider
    # selection, including when a new render clears one from the last view.
    set saved [datasetPreviewConfigurationRead $id]
    foreach field {source_window primary_component processed_image} {
        if {[dict exists $result options $field] || [dict exists $saved last_render options $field]} {return 0}
    }
    return 1
}
proc ::GX::_datasetPreviewLiveRenderRestore {entry message} {
    set previous [dict get $entry previous]
    if {$previous eq {}} {_datasetPreviewLiveFailed $message;return}
    # A previous observation may be displayed after source/settings changed,
    # but it cannot acquire a current source receipt or live scientific guards.
    set id [dict get $entry id]
    if {[catch {datasetPreviewCacheSource $id} source] || $source ne [dict get $previous source] ||
        [catch {datasetPreviewCacheKey $id [datasetPreviewLiveOptions $id]} key] || $key ne [dict get $previous key]} {
        dict set previous current 0
    }
    _datasetPreviewLiveRenderStart $id $previous 1 $::GX::PreviewLive::epoch 0 $message
}
proc ::GX::_datasetPreviewLiveRenderTask {task result cacheHit} {
    variable ::GX::PreviewLive::renderTasks
    set entry [dict get $renderTasks $task];set id [dict get $entry id]
    set failed [catch {datasetPreviewLiveAdopt $id $result $cacheHit} reason]
    set current [_datasetPreviewLiveRenderCurrent $task]
    if {$current && [dict get $entry request_key] ne {}} {
        # Restoring an old frame must not replace the live preparation key:
        # Cancel and progress continue to address the new generation's Job.
        dict set ::GX::PreviewLive::active key [dict get $entry request_key]
    }
    dict unset renderTasks $task
    if {$current} {dict unset ::GX::PreviewLive::active render_task}
    if {!$current} return
    if {$failed} {
        if {[dict get $entry previous] eq {}} {_datasetPreviewLiveFailed "Preview unavailable: $reason" error
        } elseif {[dict get $entry status_after] eq {}} {_datasetPreviewLiveRenderRestore $entry "Preview unavailable: $reason"
        } else {datasetPreviewLiveSetStatus [dict get $entry status_after]}
        return
    }
    if {[dict get $entry status_after] ne {}} {datasetPreviewLiveSetStatus [dict get $entry status_after]}
}
proc ::GX::_datasetPreviewLiveRetainedCurrent {id key} {
    variable ::GX::PreviewLive::active
    if {[datasetPublicationV2DictDefault $active source_watch_pending 0] || [datasetPublicationV2DictDefault $active source_watch_failed 0]} {return 0}
    if {![dict exists $active rendered_key] || [dict get $active rendered_key] ne $key ||
        ![datasetPublicationV2DictDefault $active extension_complete 0] ||
        ![dict exists $active extension_gui_hosts] || ![dict exists $active extension_panes] ||
        ![winfo exists .top.nb.preview.live.panes.plot.retainedXY]} {return 0}
    if {[catch {datasetPreviewProviderIdentity $id} identity] ||
        ![dict exists $active extensions_identity] || [dict get $active extensions_identity] ne $identity} {return 0}
    foreach pane [dict get $active extension_panes] {if {![winfo exists $pane]} {return 0}}
    foreach host [dict get $active extension_gui_hosts] {
        if {[catch {_datasetPreviewGuiRequire $host}]} {return 0}
    }
    return 1
}
proc ::GX::_datasetPreviewLiveDropPending {} {
    variable ::GX::PreviewLive::active
    if {[dict exists $active admission_after]} {after cancel [dict get $active admission_after]}
    dict unset active admission_after
    dict unset active pending_admission
}
proc ::GX::_datasetPreviewLiveAdmissionCount {token} {
    variable ::GX::PreviewLive::admissionToken
    variable ::GX::PreviewLive::admittingKeys
    if {$token ne $admissionToken} {set admissionToken $token;set admittingKeys {}}
    dict for {key value} $admittingKeys {
        set status [datasetPreviewCacheStatus $key]
        if {[dict get $status status] ne {preparing} || [dict get $status job_id] ne {}} {
            dict unset admittingKeys $key
        }
    }
    return [dict size $admittingKeys]
}
proc ::GX::_datasetPreviewLiveAdmit {key id options callback browser needsSlot} {
    variable ::GX::PreviewLive::active
    set token [dict get $browser token]
    set generation [dict get $browser generation]
    if {$generation != $::GX::PreviewLive::epoch || [dict get $active id] ne $id ||
        [dict get $active token] ne $token || [interactiveDocumentSessionToken] ne $token} {
        error {Preview selection changed before admission}
    }
    if {[_datasetPreviewLiveHasCapacity $key $token $needsSlot]} {return 1}
    _datasetPreviewLiveDropPending
    dict set browser expected_key $key
    dict set active pending_admission [list $key $id $options $callback $browser $needsSlot]
    dict set active admission_after [after 200 [list ::GX::_datasetPreviewLiveResumeAdmission $generation]]
    datasetPreviewLiveSetStatus {Waiting for earlier Preview preparation. You can cancel or select another Dataset.}
    return 0
}
proc ::GX::_datasetPreviewLiveHasCapacity {key token needsSlot} {
    set count [_datasetPreviewLiveAdmissionCount $token]
    switch -- [_datasetPreviewCacheTaskScope $key $token] {
        join {return 1}
        foreign - cancelled {return 0}
        default {return [expr {!$needsSlot || $count < 2}]}
    }
}
proc ::GX::_datasetPreviewLiveResumeAdmission {generation} {
    variable ::GX::PreviewLive::active
    if {$generation != $::GX::PreviewLive::epoch || ![dict exists $active pending_admission]} return
    dict unset active admission_after
    lassign [dict get $active pending_admission] key id options callback browser needsSlot
    set token [dict get $browser token]
    if {[catch {interactiveDocumentSessionToken} current] || $current ne $token ||
        [dict get $active id] ne $id || [dict get $active token] ne $token} {
        _datasetPreviewLiveDropPending
        return
    }
    # Inspect only in-process request state while the foreground intent waits.
    # A previous Session can have the same immutable cache key on reopening.
    if {![_datasetPreviewLiveHasCapacity $key $token $needsSlot]} {
        dict set active admission_after [after 200 [list ::GX::_datasetPreviewLiveResumeAdmission $generation]]
        return
    }
    dict unset active pending_admission
    set actual [_datasetPreviewLiveRequest $id $options $callback $browser]
    if {$generation != $::GX::PreviewLive::epoch || $actual eq {}} return
    dict set active key $actual
    if {[dict exists $active render_task] && [dict exists $::GX::PreviewLive::renderTasks [dict get $active render_task]]} {
        dict set ::GX::PreviewLive::renderTasks [dict get $active render_task] request_key $actual
    }
}
proc ::GX::_datasetPreviewLiveRequest {id options callback browser} {
    variable ::GX::PreviewLive::admittingKeys
    if {[catch {set key [_datasetPreviewCacheRequest $id $options $callback $browser]} reason]} {
        dict unset ::GX::PreviewLive::active request_pending
        _datasetPreviewLiveFailed "Preview unavailable: $reason" error
        return {}
    }
    if {$key ne {}} {
        set status [datasetPreviewCacheStatus $key]
        if {[dict get $status status] eq {preparing} && [dict get $status execution_kind] eq {durable_job} &&
            [dict get $status job_id] eq {}} {dict set admittingKeys $key 1}
    }
    return $key
}
proc ::GX::datasetPreviewLiveActivate {id {explicit 0} {sourceRequest {}}} {
    variable ::GX::PreviewLive::active;variable ::GX::PreviewLive::epoch
    if {[catch {interactiveDocumentSessionToken} token]} {
        datasetPreviewLiveSetStatus "Preview unavailable: $token Reopen the Session to retry."
        return
    }
    if {[dict exists $active id] && [dict get $active id] eq $id && [dict get $active token] eq $token && !$explicit} {
        # A retained observation reconciles through its existing strict watch
        # and Source owners. Repeating first-admission Describe here can throw
        # a legitimate SHA refusal out of an asynchronous catalog callback.
        datasetPreviewLiveCheck 1
        return
    }
    set newView [expr {![dict exists $active id] || [dict get $active id] ne $id || [dict get $active token] ne $token}]
    if {$newView} {
        # Retire the previous presentation through the common owner, including
        # its legacy signature/watch. A legacy timer must not cancel this new
        # managed representation after its first activation.
        datasetPreviewStop
        set active [dict create id $id token $token]
        dict set active subscription [datasetCatalogSubscribe ::GX::datasetPreviewLiveCatalogChanged]
        dict set active configuration_subscription [configurationSubscribe ::GX::datasetPreviewLiveConfigurationChanged]
        datasetPreviewLiveShell
        set w .top.nb.preview.txt;$w configure -state normal;$w delete 1.0 end;$w insert end "Dataset: $id\nPreparing scientific data through a managed CORE Job. The GUI remains available.\n";$w configure -state disabled
    }
    if {[catch {datasetViewerDescribe $id} description]} {
        _datasetPreviewLiveFailed "Preview unavailable: $description" error
        return
    }
    if {[dict get $description target] ne {scientific} && [winfo exists .top.nb.preview.mapping]} {grid remove .top.nb.preview.mapping}
    if {$newView} {
        if {$sourceRequest eq {} && [_datasetPreviewLiveSourceGui $id $token]} {
            # Independent previews bind directly to the Dataset. Start the
            # generic scientific Job only when the Standard pane is requested.
            dict set active deferred_standard 1
            set notebook .top.nb.preview.live.panes
            $notebook tab $notebook.details -text Standard
            datasetPreviewLiveSetStatus {Select Standard to prepare its Plot and Table.}
            return
        }
        if {$sourceRequest eq {}} {_datasetPreviewLiveRestoreSelection $id}
    }
    if {$sourceRequest ne {}} {dict set active source_window [_datasetPreviewSourceRequestNormalize $id $sourceRequest]}
    dict unset active deferred_standard
    if {[catch {
        set options [datasetPreviewLiveOptions $id]
        set requestedKey [datasetPreviewCacheKey $id $options]
    } reason]} {
        _datasetPreviewLiveFailed "Preview unavailable: $reason" error
        return
    }
    if {[datasetPublicationV2DictDefault $active request_pending {}] eq $requestedKey} {return}
    dict unset active standard_retry
    set retry .top.nb.preview.live.panes.details.retry
    if {[winfo exists $retry]} {destroy $retry}
    # An identical scientific request retains the same presentation lifetime.
    # Advancing its epoch would invalidate the guards of retained companions.
    set sameGeneration 0
    if {$explicit} {set sameGeneration [_datasetPreviewLiveRetainedCurrent $id $requestedKey]}
    if {$sameGeneration && [datasetProviderFor $id] ne {remote} &&
        ([_datasetLockRead $::GX::currentSession $id] ne {} ||
         [file isfile [file join [datasetPreviewCachePath $::GX::currentSession $requestedKey] representation.tcldict]])} {
        datasetPreviewLiveSetStatus {Session cache hit — source-verified retained Preview}
        return
    }
    set generation [expr {$sameGeneration ? $epoch : [incr epoch]}]
    _datasetPreviewLiveDropPending
    dict unset active request_pending
    if {[datasetProviderFor $id] ne {remote} &&
        ![catch {datasetPreviewCacheRead $id $requestedKey} retained] && $retained ne {}} {
        # A local disk hit already has a verified representation. Begin
        # adoption directly so neither the job path nor a duplicate cache
        # read is needed.
        dict set active key $requestedKey
        _datasetPreviewLiveRenderStart $id $retained 1 $generation 1
        return
    }
    datasetPreviewLiveSetStatus {Preparing source-verified Preview in CORE Job Supervisor…}
    dict set active request_pending $requestedKey
    set requestKey [_datasetPreviewLiveRequest $id $options [list ::GX::_datasetPreviewLiveReady $id $token $generation $explicit] [dict create token $token generation $generation expected_key $requestedKey]]
    if {$requestKey ne {}} {dict set active key $requestKey}
}
proc ::GX::_datasetPreviewLiveRestoreSelection {id} {
    variable ::GX::PreviewLive::active
    set saved [datasetPreviewConfigurationRead $id]
    if {[dict exists $saved last_render options primary_component]} {
        dict set active primary_component [dict get $saved last_render options primary_component]
    }
    if {![dict exists $saved last_render options source_window] ||
        [catch {_datasetPreviewSourceRequestNormalize $id [dict get $saved last_render options source_window]} window]} return
    foreach {axis field} {x x_variable_id y y_variable_id} {
        if {[dict exists $saved $axis] && [dict get $saved $axis] ne [dict get $window $field]} return
    }
    dict set active source_window $window
}
proc ::GX::_datasetPreviewLivePersistReceipt {id token result} {
    set session $::GX::currentSession
    if {[_datasetLockRead $session $id] ne {}} {return 1}
    if {![datasetAuthorityActive $session]} {
        return [datasetAuthorityTransaction $session ::GX::_datasetPreviewLivePersistReceipt $id $token $result]
    }
    if {$::GX::DatasetPrivate::activeContext ne {}} {error {Preview receipt acknowledgement belongs to CORE}}
    # Receipt persistence never materializes automatically discovered scientific
    # controls. Recheck the actual preparation identity after widget adoption.
    if {$token ne [interactiveDocumentSessionToken] ||
        ![datasetPublicationV2DictDefault $result current 1] ||
        [dict get $result source] ne [datasetPreviewCacheSource $id] ||
        [dict get $result key] ne [datasetPreviewCacheKey $id [dict get $result options]]} {return 0}
    set metadata [datasetPrivateMetadataRead $::GX::currentSession $id]
    set saved [datasetPublicationV2DictDefault $metadata _gxtxt.framework.dataset_preview {}]
    if {$saved ne {} && (![dict exists $saved version] || [dict get $saved version]!=1)} {return 0}
    set previous $saved
    dict set saved version 1
    dict set saved last_render [dict create key [dict get $result key] options [dict get $result options]]
    if {$saved eq $previous} {return 1}
    # Revision/payload observations only acknowledge compiled read-only editor
    # panes. Ordinary Plot and digitizer companions have no such editor: do not
    # perform three unused scientific observations on the Tcl/Tk event loop.
    set acknowledgeEditor 0
    dict for {host record} $::GX::PreviewCpp::mounts {
        if {[dict exists $record editor]} {set acknowledgeEditor 1;break}
    }
    if {$acknowledgeEditor} {set before [datasetRevisionToken $id $session]}
    _datasetFrameworkMetadataUpdate $session $id [dict create dataset_preview $saved]
    if {$acknowledgeEditor} {set after [datasetRevisionToken $id $session]}
    # The successful view was mounted before this CORE-owned private receipt
    # commit. Acknowledge only that exact transaction in current readonly panes;
    # foreign stale baselines and editable drafts keep their full revision guard.
    if {$acknowledgeEditor} {_previewCppReceiptCommitted $id $token $before $after [dict get [sessionInspectionDatasetPayload $id] sha256]}
    return 1
}
proc ::GX::_datasetPreviewLiveReady {id token generation explicit response} {
    variable ::GX::PreviewLive::active;variable ::GX::PreviewLive::epoch
    if {$generation!=$epoch || ![dict exists $active id] || [dict get $active id] ne $id ||
        [catch {winfo exists .top.nb.preview.live} live] || !$live} return
    if {[catch {interactiveDocumentSessionToken} current]} {
        datasetPreviewLiveSetStatus "Preview unavailable: $current Reopen the Session to retry."
        return
    }
    if {$token ne $current} return
    if {[dict get $response status] eq "preparing"} {datasetPreviewLiveSetStatus "Preview preparation: [dict get $response state] — scientific data remain in CORE";return}
    dict unset active request_pending
    if {[dict get $response status] ne "ready"} {
        if {![datasetPreviewLiveRetainSelection $id $token $generation]} return
        _datasetPreviewLiveFailed "Preview unavailable: [dict get $response message]" error
        return
    }
    if {[catch {
        set result [datasetPreviewCacheRead $id [dict get $response key]]
        if {$result ne {} && [datasetPreviewCacheKey $id [datasetPreviewLiveOptions $id]] ne [dict get $result key]} {
            error {Preview settings changed. Select Render to apply them.}
        }
    } reason]} {
        # Ready means preparation finished, not that the source is still
        # available at this callback. Keep strict read errors local to this
        # asynchronous consumer, just as for later widget admission errors.
        if {![datasetPreviewLiveRetainSelection $id $token $generation]} return
        _datasetPreviewLiveFailed "Preview unavailable: $reason" error
        return
    }
    if {$result eq {}} {
        if {![datasetPreviewLiveRetainSelection $id $token $generation]} return
        _datasetPreviewLiveFailed {The prepared Preview is unavailable or no longer matches the current request.} error
        return
    }
    # A verified cache hit with the same scientific key already owns this
    # geometry and its presentation controls. Keep the existing Plot, source
    # overlay, companion panes and selected tab instead of rebuilding them.
    set retainedPlot .top.nb.preview.live.panes.plot.retainedXY
    if {[dict get $response cache_hit] && [dict get $result current] &&
        [dict exists $active rendered_key] && [dict get $active rendered_key] eq [dict get $result key] &&
        [dict exists $active representation source] && [dict get $active representation source] eq [dict get $result source] &&
        [dict exists $result native_model] && [winfo exists $retainedPlot] &&
        [_datasetPreviewLiveRetainedCurrent $id [dict get $result key]]} {
        datasetPreviewLiveSetStatus {Session cache hit — source-verified retained Preview}
        return
    }
    _datasetPreviewLiveRenderStart $id $result [dict get $response cache_hit] $generation 1
}

# Bookkeeping commits use the existing fixed worker and Dataset authority.
# Scientific generation/Jobs keep their original routes and visible progress.
proc ::GX::_datasetPreviewReceiptEnqueue {id token generation result {compiledEditor 0}} {
    variable ::GX::PreviewLive::receiptPending;variable ::GX::PreviewLive::receiptHook
    if {[interactiveDocumentSessionToken] ne $token} {error {Preview receipt belongs to a previous Session lifetime}}
    set session $::GX::currentSession
    set instance $::GX::DocumentSessionScope::identity
    set slot [list $instance $id]
    set saved [datasetPreviewConfigurationRead $id]
    if {[datasetPublicationV2DictDefault $saved last_render {}] eq
        [dict create key [dict get $result key] options [dict get $result options]]} {return}
    set activation [_datasetPreviewActivationSnapshot]
    dict set receiptPending $slot [dict create session $session session_instance $instance id $id token $token generation $generation key [dict get $result key] options [dict get $result options] expected_saved $saved preview_activation $activation]
    if {$compiledEditor} {
        dict set receiptPending $slot compiled_editor 1
        dict set receiptPending $slot prepared_result $result
    }
    if {!$receiptHook && [winfo exists .]} {
        bind . <Destroy> +[list ::GX::_datasetPreviewReceiptShutdown %W]
        set receiptHook 1
    }
    _datasetPreviewReceiptNext
}
proc ::GX::_datasetPreviewReceiptNext {} {
    variable ::GX::PreviewLive::receiptPending;variable ::GX::PreviewLive::receiptActive
    if {$receiptActive ne {} || $::GX::PreviewLive::receiptCompiledActive ne {} || ![dict size $receiptPending]} return
    set slot {}
    dict for {candidate entry} $receiptPending {
        if {[llength [info commands ::GX::MetadataUi::receiptHeld]] &&
            [::GX::MetadataUi::receiptHeld [dict get $entry session] [dict get $entry id]]} continue
        set slot $candidate;break
    }
    # A live User draft holds only matching bookkeeping, never a scientific
    # lease. Its original Save/Cancel destruction callback resumes this queue.
    if {$slot eq {}} return
    set entry [dict get $receiptPending $slot];dict unset receiptPending $slot
    set receiptActive [dict create slot $slot entry $entry request {}]
    if {[datasetPublicationV2DictDefault $entry compiled_editor 0] &&
        [datasetPreviewLiveRecoveryCurrent [dict get $entry id] [dict get $entry token] [dict get $entry generation]]} {
        dict set receiptActive inline_compiled 1
        set ok [expr {![catch {set persisted [_datasetPreviewReceiptRunCompiled [dict get $entry id] [dict get $entry token] [dict get $entry prepared_result]]} reason]}]
        if {$ok} {
            set response [dict create ok 1 result [dict create dataset_id [dict get $entry id] key [dict get $entry key] persisted $persisted can_rebase 0]]
        } else {set response [dict create ok 0 error $reason]}
        _datasetPreviewReceiptDone $slot $entry $response
        return
    }
    set payload [dict create schema gxtxt.preview_receipt_worker.v1 session [dict get $entry session] session_instance [dict get $entry session_instance] dataset_id [dict get $entry id] options [dict get $entry options] expected_key [dict get $entry key] expected_saved [dict get $entry expected_saved] preview_activation [dict get $entry preview_activation]]
    if {[catch {
        if {[string bytelength $payload]>1048576} {error {Preview receipt request exceeds1MiB}}
        set command [list [auto_execok tclsh] [file join $::GX::scriptDir core tcl dataset_preview_worker_v1.tcl] $::GX::scriptDir]
        # No UI lifetime or kill timer: once accepted, an atomic metadata commit
        # must finish/recover through its owner even when the window closes.
        set request [scriptJobAsync $command $payload [list ::GX::_datasetPreviewReceiptDone $slot $entry] {timeout_ms 0 max_bytes 2097152 process_group 0 ui_lifetime 0 separate_stderr 1 label {Dataset Preview receipt persistence}}]
        dict set receiptActive request $request
    } reason]} {
        after 0 [list ::GX::_datasetPreviewReceiptDone $slot $entry [dict create ok 0 error $reason]]
    }
}
proc ::GX::_datasetPreviewReceiptDone {slot entry response} {
    variable ::GX::PreviewLive::receiptPending;variable ::GX::PreviewLive::receiptActive
    variable ::GX::PreviewLive::receiptWake
    if {$receiptActive eq {} || [dict get $receiptActive slot] ne $slot || [dict get $receiptActive entry] ne $entry} return
    set receiptActive {}
    set failed [expr {![dict exists $response ok] || ![dict get $response ok]}]
    if {!$failed} {
        if {[catch {
            set result [dict get $response result]
            if {[dict get $result dataset_id] ne [dict get $entry id] || [dict get $result key] ne [dict get $entry key]} {error {Preview receipt worker returned another Dataset or key}}
            set persisted [dict get $result persisted]
            if {$persisted && [datasetPublicationV2DictDefault $result can_rebase 1] && [dict exists $receiptPending $slot] &&
                [dict get $receiptPending $slot expected_saved] eq [dict get $result saved_before]} {
                # Only this actor's verified exact postimage may rebase a newer
                # accepted request. Foreign preferences never become our pin.
                dict set receiptPending $slot expected_saved [dict get $result saved_after]
            }
        } reason]} {set failed 1}
    } else {set reason [datasetPublicationV2DictDefault $response error {Preview receipt persistence failed}]}
    if {($failed || !$persisted) && [datasetPreviewLiveRecoveryCurrent [dict get $entry id] [dict get $entry token] [dict get $entry generation]]} {
        datasetPreviewLiveSetStatus {The prepared view is retained; its saved render receipt was not updated. Select Render to refresh.}
    }
    incr receiptWake
    if {![winfo exists .]} {_datasetPreviewReceiptShutdown .
    } else {after 0 ::GX::_datasetPreviewReceiptNext}
}
proc ::GX::_datasetPreviewReceiptRunCompiled {id token result} {
    variable ::GX::PreviewLive::receiptCompiledActive;variable ::GX::PreviewLive::receiptWake;variable ::GX::PreviewLive::receiptActive
    if {$receiptCompiledActive ne {}} {error {A compiled Preview acknowledgement is already pending}}
    set receiptCompiledActive [dict create session $::GX::currentSession id $id]
    try {return [_datasetPreviewLivePersistReceipt $id $token $result]} finally {
        set receiptCompiledActive {};incr receiptWake
        if {![winfo exists .]} {
            if {$receiptActive eq {} || ![dict exists $receiptActive inline_compiled]} {_datasetPreviewReceiptShutdown .}
        } else {after 0 ::GX::_datasetPreviewReceiptNext}
    }
}
proc ::GX::_datasetPreviewReceiptShutdown {actual} {
    variable ::GX::PreviewLive::receiptPending;variable ::GX::PreviewLive::receiptActive
    variable ::GX::PreviewLive::receiptClosing;variable ::GX::PreviewLive::receiptWake
    variable ::GX::PreviewLive::receiptAuthorityTrace
    if {$actual ne {.} || $receiptClosing || ($receiptActive eq {} && ![dict size $receiptPending])} return
    # Never wait on the synchronous acknowledgement's own suspended stack.
    # Its finally block drains accepted queued receipts after releasing it.
    if {$::GX::PreviewLive::receiptCompiledActive ne {}} return
    if {[datasetAuthorityActive]} {
        # A nested GUI close cannot wait while its foreground stack owns the
        # Dataset lock. Resume only after the existing authority clears it.
        if {!$receiptAuthorityTrace} {
            trace add variable ::GX::datasetAuthorityChannel write ::GX::_datasetPreviewReceiptAuthorityReleased
            set receiptAuthorityTrace 1
        }
        return
    }
    # The window is already gone. Drain accepted bookkeeping in the existing
    # event loop so a newer coalesced receipt survives ordinary GUI closure.
    # No new UI action or scientific computation is admitted here.
    set receiptClosing 1
    while {$receiptActive ne {} || [dict size $receiptPending]} {
        _datasetPreviewReceiptNext
        if {$receiptActive ne {} || [dict size $receiptPending]} {vwait ::GX::PreviewLive::receiptWake}
    }
}
proc ::GX::_datasetPreviewReceiptAuthorityReleased {args} {
    if {[datasetAuthorityActive]} return
    trace remove variable ::GX::datasetAuthorityChannel write ::GX::_datasetPreviewReceiptAuthorityReleased
    set ::GX::PreviewLive::receiptAuthorityTrace 0
    _datasetPreviewReceiptShutdown .
}
proc ::GX::_datasetPreviewLivePersistLater {id token generation result} {
    if {![datasetPreviewLiveRecoveryCurrent $id $token $generation]} return
    set compiledEditor 0
    dict for {host record} $::GX::PreviewCpp::mounts {if {[dict exists $record editor]} {set compiledEditor 1;break}}
    if {$compiledEditor} {
        if {[llength [info commands ::GX::MetadataUi::receiptHeld]] &&
            [::GX::MetadataUi::receiptHeld $::GX::currentSession $id]} {
            if {[catch {_datasetPreviewReceiptEnqueue $id $token $generation $result 1} reason]} {
                datasetPreviewLiveSetStatus {The prepared view is retained; its saved render receipt was not updated. Select Render to refresh.}
            }
            return
        }
        # Compiled editor acknowledgement retains its exact original UI owner.
        if {[catch {_datasetPreviewReceiptRunCompiled $id $token $result} persisted] || !$persisted} {
            if {[datasetPreviewLiveRecoveryCurrent $id $token $generation]} {datasetPreviewLiveSetStatus {The prepared view is retained; its saved render receipt was not updated. Select Render to refresh.}}
        }
    } elseif {[catch {_datasetPreviewReceiptEnqueue $id $token $generation $result} reason]} {
        if {[datasetPreviewLiveRecoveryCurrent $id $token $generation]} {datasetPreviewLiveSetStatus {The prepared view is retained; its saved render receipt was not updated. Select Render to refresh.}}
    }
}

proc ::GX::datasetPreviewLiveRecoveryCurrent {id token generation} {
    variable ::GX::PreviewLive::active;variable ::GX::PreviewLive::epoch
    expr {$generation==$epoch && [dict exists $active id] && [dict exists $active token] && [dict get $active id] eq $id && [dict get $active token] eq $token && [winfo exists .top.nb.preview.live.panes] && ![catch {interactiveDocumentSessionToken} current] && $current eq $token}
}
proc ::GX::datasetPreviewLiveRetainSelection {id token generation} {
    variable ::GX::PreviewLive::active
    if {![datasetPreviewLiveRecoveryCurrent $id $token $generation]} {return 0}
    if {![dict exists $active representation] || ![dict exists $active rendered_key]} {return 1}
    set successful [datasetPublicationV2DictDefault $active successful_primary_component {}]
    if {$successful eq {}} {dict unset active primary_component} else {dict set active primary_component $successful}
    dict set active key [dict get $active rendered_key]
    dict unset active selection_applied
    # Reconcile the control against the retained successful presentation. A
    # failed requested provider is never displayed as the active result.
    if {[dict exists $active representation source] && ![catch {datasetPreviewCacheSource $id} currentSource] && [dict get $active representation source] eq $currentSource} {
        catch {datasetPreviewLiveExtensionTabs $id [dict get $active representation]}
    } else {
        # Never join an old model/Quality report with freshly read scientific
        # metadata. Keep its existing previous-render qualification and restore
        # the control without calling any provider against that stale frame.
        if {[info exists ::GX::ui(previewPrimaryChoices)]} {dict for {label component} $::GX::ui(previewPrimaryChoices) {if {$component eq $successful} {set ::GX::ui(previewPrimaryChoice) $label;break}}}
        catch {datasetPreviewLiveCheck 1}
    }
    return [datasetPreviewLiveRecoveryCurrent $id $token $generation]
}
proc ::GX::datasetPreviewLiveAdopt {id result cacheHit} {
    variable ::GX::PreviewLive::active
    set f .top.nb.preview;set w $f.txt;set current [datasetPublicationV2DictDefault $result current 1]
    set path $f.live.panes.plot.retainedXY;set reused 0
    if {[dict exists $result native_model]} {
        set model [dict get $result native_model]
        if {!$current} {
            # Keep the previous frame as an explicitly stale representation.
            # Live source subscriptions cannot declare that old receipt current.
            set panels {};foreach panel [dict get $model panels] {set series {};foreach item [dict get $panel series] {lappend series [dict remove $item source_descriptor source_descriptors]};dict set panel series $series;lappend panels $panel};dict set model panels $panels
        }
        modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
        if {[winfo exists $path] && ![datasetDigitizerPreviewHasRecord $id] && [datasetPublicationV2DictDefault $result digitizer {}] eq {}} {
            # The public controller preflights source guards before replacing
            # its buffers. Keep the accepted ordinary numeric view intact if
            # this late admission fails. Digitizer overlays retain their own
            # existing attachment/release owner and are not bypassed here.
            ::GX::PlotDatasetAPIv4::widgetConfigure $path $model {prepared_model 1 retain_presentation 1}
            set reused 1
        }
        if {!$reused} {
            # Digitizer attachment creates its controller through the common
            # owner after its overlay is built. Reject stale replacement source
            # snapshots before clearing the accepted overlay/text/controller.
            ::GX::PlotDatasetAPIv4::widgetValidateSources $model {prepared_model 1 retain_presentation 1}
        }
    }
    _datasetPreviewLiveRenderYield
    # A Render request can fail or be cancelled. Retire the accepted XYZ host
    # only when a replacement has reached adoption and source admission.
    native3DPreviewRelease $f.live.panes.plot
    if {[dict get [datasetViewerDescribe $id] target] eq {scientific} && [dict exists $result axes]} {
        scientificDatasetPreviewControls $id [dict get $result axes] [datasetPublicationV2DictDefault $result dimensions {}]
    } elseif {[winfo exists $f.mapping]} {grid remove $f.mapping}
    _datasetPreviewLiveRenderYield
    datasetDigitizerPreviewClear
    datasetPreviewImageRelease $w
    previewDescriptorClearWidgetArtifact $w
    if {[winfo exists $w.imageProperties]} {destroy $w.imageProperties}
    foreach child [winfo children $f.live.panes.plot] {if {!$reused || $child ne $path} {destroy $child}}
    $w configure -state normal;$w delete 1.0 end
    $w insert end "Dataset: $id\n[datasetPublicationV2DictDefault $result description {}]\n"
    if {[dict exists $result digitizer] && [dict get $result digitizer] ne {}} {
        # A restored previous representation has its own preparation source.
        # Never recertify its old curves with today's source identity.
        set digitizer [dict get $result digitizer]
        dict set digitizer prepared_source [dict get $result source]
        datasetDigitizerPreviewRender $w $id $digitizer
    }
    # Source overlay and native Plot attachment are separate owner boundaries.
    # Resume only after the private render task rechecks its pinned source.
    _datasetPreviewLiveRenderYield
    if {[dict exists $result native_model]} {
        foreach button {zoomIn zoomOut} {$f.live.actions.$button state !disabled}
        if {!$reused && ![datasetDigitizerPreviewAttachNative $id $w $model $f.live.panes.plot]} {
            ::GX::PlotDatasetAPIv4::widgetCreate $path $model {prepared_model 1 retain_presentation 1}
            pack $path -fill both -expand 1
        }
        $w insert end "[dict get $result row_count] canonical rows; [dict get $result displayed_points] display points. Full scientific data remain canonical.\nWheel zooms; middle drag pans; Fit restores the complete bounds.\n"
    } else {
        foreach button {zoomIn zoomOut} {$f.live.actions.$button state disabled}
        if {[dict exists $result media_artifact]} {
            set directory [datasetPreviewCachePath $::GX::currentSession [dict get $result key]]
            set class [datasetPreviewMediaClass [datasetField $id media_type] [datasetField $id format] [datasetField $id contract [datasetField $id kind]] [datasetField $id path]]
            if {$class eq {image}} {
                # Standard is the actual preexisting CORE image presenter,
                # including properties and manual zoom/Fit, not a text-only
                # descriptor substitute when a companion happens to be active.
                datasetPreviewImagePresent $w $id [dict get $result media_artifact] $directory {} {compact_scale_label 1}
            } else {
                set descriptor [previewDescriptorNormalize [dict create preview_kind artifact preview_artifact [dict get $result media_artifact]] $directory]
                previewDescriptorRenderTextWidget $w $descriptor
            }
        } else {$w insert end [datasetPublicationV2DictDefault $result description {No applicable graphical Preview.}]}
    }
    $w configure -state disabled
    raise $w
    if {[winfo exists $f.imageTools]} {raise $f.imageTools}
    # Every successful adoption retires the initial loading placeholders,
    # including the hidden Details slot. A later status update must never
    # mistake an accepted media surface for an initial text-only placeholder.
    foreach pane {plot details} {
        set loading $f.live.panes.$pane.loading
        if {[winfo exists $loading]} {destroy $loading}
    }
    _datasetPreviewLiveRenderYield
    datasetPreviewLiveQuality $id $result
    datasetPreviewLiveStandardTabs $id $result
    _datasetPreviewLiveRenderYield
    if {![dict exists $active primary_component] && [dict exists $result options primary_component]} {dict set active primary_component [dict get $result options primary_component]}
    set notebook $f.live.panes
    set windowId [winfo id $notebook]
    set owner [list [datasetPublicationV2DictDefault $active id {}] [datasetPublicationV2DictDefault $active token {}] $::GX::PreviewLive::epoch [interactiveDocumentSessionToken]]
    datasetPreviewLiveExtensionTabs $id $result
    if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner]} return
    dict set active key [dict get $result key];dict set active source [dict get $result source]
    dict set active rendered_key [dict get $result key];dict set active rendered_options [dict get $result options]
    dict set active stale_qualified 0
    dict set active source_watch_pending 0;dict set active source_watch_failed 0
    dict set active watch_stamp [datasetPreviewLiveWatchStamp]
    set text {Previous render — scientific source changed}
    if {$current} {
        set text [expr {$cacheHit ? {Session cache hit — source-verified retained Preview} : {Prepared retained Preview — source-verified}}]
    } elseif {![catch {datasetPreviewCacheSource $id} source] && $source eq [dict get $result source]} {
        set text {Previous render — Preview settings or renderer changed. Select Render to apply.}
    }
    if {$current && [datasetPublicationV2DictDefault $result curve_status {}] eq {grouping_required}} {
        set text {Canonical Table Preview: define curve grouping to draw a graph. Plot filters are not applied to the table.}
    }
    if {[dict exists $result remote_unverified]} {set text {Previous remote render — verifying authoritative source availability and revision…}}
    if {$current && [dict exists $result digitizer unavailable_selection]} {set text {Selected processed image is unavailable. Choose Original source image to render the verified original.}}
    set visibilityNotice [_datasetDigitizerPreviewVisibilityNotice $id]
    if {$visibilityNotice ne {}} {append text " — $visibilityNotice"}
    datasetPreviewLiveSetStatus $text
    # Toolbar refresh can dispatch Close while reading the retained page.
    # Hand the adopted render to the receipt owner before that event boundary.
    set task [info coroutine]
    set adopted 0
    if {$current && [_datasetPreviewLiveRenderCurrent $task]} {
        set entry [dict get $::GX::PreviewLive::renderTasks $task]
        if {[dict get $entry persist] && [dict get $entry status_after] eq {}} {
            set adopted 1
            _datasetPreviewLivePersistLater $id [dict get $entry token] [dict get $entry generation] $result
        }
    }
    set tableAvailable [datasetPublicationV2DictDefault $result table_available {}]
    if {[catch {datasetPreviewActionsState $owner $windowId $tableAvailable} reason options]} {
        if {!$adopted} {return -options $options $reason}
        # The accepted scientific frame already owns its receipt. Report a
        # toolbar error on that frame, including any earlier receipt warning.
        if {[_datasetPreviewLiveRenderCurrent $task]} {
            datasetPreviewLiveSetStatus "Preview controls could not be refreshed: $reason" error
        }
    }
    if {!$current} {datasetPreviewLiveCheck 1}
}
proc ::GX::datasetPreviewLiveSourceWatchStatus {path state} {
    variable ::GX::PreviewLive::active
    if {$path ne {.top.nb.preview.live.panes.plot.retainedXY} || ![dict exists $active id] ||
        ![dict exists $active rendered_key] || ![winfo exists .top.nb.preview.live]} return
    switch -- $state {
        pending {
            dict set active source_watch_pending 1
            if {![datasetPublicationV2DictDefault $active source_watch_failed 0]} {datasetPreviewLiveSetStatus {Verifying Preview source. The previous Preview is retained.}}
        }
        deferred {
            dict set active source_watch_pending 1
            if {![datasetPublicationV2DictDefault $active source_watch_failed 0]} {datasetPreviewLiveSetStatus {Source verification is deferred. Use Refresh; the previous Preview is retained.}}
        }
        failed {
            dict set active source_watch_pending 0;dict set active source_watch_failed 1
            datasetDigitizerPreviewQualifyPrevious [dict get $active id]
            datasetPreviewLiveSetStatus {Previous render — source verification failed. Select Render to verify again.}
        }
        ready {
            dict set active source_watch_pending 0
            if {![datasetPublicationV2DictDefault $active source_watch_failed 0] && ![datasetPublicationV2DictDefault $active stale_qualified 0]} {datasetPreviewLiveSetStatus {Source-verified retained Dataset Preview}}
        }
    }
}
proc ::GX::datasetPreviewLiveQuality {id representation} {
    set parent .top.nb.preview.live.panes.quality
    foreach child [winfo children $parent] {destroy $child}
    set quality {};set rows {}
    if {[dict exists $representation digitizer quality]} {set quality [dict get $representation digitizer quality]}
    if {$quality eq {}} {
        ttk::label $parent.empty -text {No published Quality report is available for this Dataset. Missing diagnostics or uncertainty do not imply zero error. Preview does not infer accuracy from the image.} -wraplength 600 -justify left -padding 16
        pack $parent.empty -fill x -anchor nw
        bind $parent.empty <Configure> [list $parent.empty configure -wraplength %w]
        return
    }
    ttk::label $parent.explanation -text {Published Curve Digitizer Quality v2 · read-only. Provider fields are reported unchanged; the separate CORE receipt describes source-byte verification at preparation. Image/spacing diagnostics do not establish physical accuracy or uncertainty.} -wraplength 800 -justify left -padding 8
    pack $parent.explanation -fill x
    bind $parent.explanation <Configure> [list $parent.explanation configure -wraplength %w]
    ttk::frame $parent.table;pack $parent.table -fill both -expand 1 -padx 8
    set tree $parent.table.rows
    ttk::treeview $tree -columns {value unit meaning} -show {tree headings} -selectmode browse -height 12
    $tree heading #0 -text Diagnostic;$tree column #0 -width 240 -minwidth 140 -stretch 1
    foreach {column title width} {value Value 240 unit Unit 70 meaning Meaning 480} {$tree heading $column -text $title;$tree column $column -width $width -minwidth 60 -stretch 1}
    ttk::scrollbar $parent.table.y -command [list $tree yview]
    ttk::scrollbar $parent.table.x -orient horizontal -command [list $tree xview]
    $tree configure -yscrollcommand [list $parent.table.y set] -xscrollcommand [list $parent.table.x set]
    grid $tree -row 0 -column 0 -sticky nsew;grid $parent.table.y -row 0 -column 1 -sticky ns;grid $parent.table.x -row 1 -column 0 -sticky ew
    grid rowconfigure $parent.table 0 -weight 1;grid columnconfigure $parent.table 0 -weight 1
    foreach {field label unit meaning} {
        source_dataset_id {Source Dataset} {} {Canonical image identity recorded by the publication}
        source_integrity {Provider-reported source integrity} {} {Unchanged installed-provider result; this field alone is not independent CORE current-byte verification}
        source_sha256 {Published source SHA256} {} {Original image fingerprint; not a calibration measurement}
        source_current_sha256 {Provider-reported source SHA256} {} {Digest reported by the installed provider; its implementation determines whether it was measured or read from recorded metadata}
        status {Published quality status} {} {Publisher's diagnostic status, not measured accuracy}
        issue_count {Reported issues} count {Published diagnostic count}
        unique_raster_point_count {Unique raster points} count {Source point identities; publication may contain multiple calibration realizations}
        published_row_count {Published rows} count {Actual rows recorded by the publisher}
        curve_count Curves count {Published curve identities}
        calibration_realization_count {Calibration realizations} count {Alternative declared calibrations, not repeated physical measurements}
        segment_count Segments count {Published within-curve segments}
        image_evidence_available {Image evidence available} {} {Local raster evidence does not establish physical accuracy}
        accuracy_status {Physical accuracy} {} {The public Quality contract does not infer measured accuracy}
        uncertainty_status {Uncertainty declaration} {} {Absent declaration is not zero uncertainty; declared propagation retains its published assumptions}
    } {
        set value [datasetPublicationV2DictDefault $quality $field {}]
        if {$value eq {}} {set value {Not supplied}}
        lappend rows [dict create label $label value $value unit $unit meaning $meaning]
    }
    lappend rows {*}[datasetPublicationV2DictDefault [dict get $representation digitizer] quality_rows {}]
    set ordinal 0
    foreach row $rows {$tree insert {} end -id quality[incr ordinal] -text [dict get $row label] -values [list [dict get $row value] [dict get $row unit] [dict get $row meaning]]}
    # Existing numeric Quality row IDs remain stable, including summary rows.
    # New host observations have semantic IDs for stale-render qualification.
    set verification [datasetPublicationV2DictDefault [dict get $representation digitizer] host_source_verification \
        [dict create status unverified reason {This representation has no independent CORE source receipt. Render to verify.}]]
    foreach {field row label meaning} {
        status host_source_status {CORE source-byte verification} {Independent existing canonical/resource owner check for this preparation only}
        observed_sha256 host_source_digest {CORE observed source SHA256} {Actual source bytes verified by the named owner, or observed only after a failed canonical check; status and reason remain authoritative}
        published_expected_sha256 host_source_expected {Publication source SHA256} {Expected source identity retained by the publication; never replaced with newly observed bytes}
        registered_expected_sha256 host_source_registered {Registered source SHA256 at preparation} {Recorded canonical identity; not itself a current-byte measurement}
        method host_source_method {CORE verification owner} {Existing public owner used by the host; no provider output or registry meaning is changed}
        checked_at_utc host_source_checked_at {CORE observation time (UTC)} {Preparation observation time; a stale render requires a new check}
        reason host_source_reason {CORE verification details} {Missing, rejected or unsupported sources are not treated as verified}
    } {
        set value [datasetPublicationV2DictDefault $verification $field {}]
        if {$value eq {}} {set value {Not observed}}
        $tree insert {} end -id $row -text $label -values [list $value {} $meaning]
    }
    ttk::labelframe $parent.detail -text {Selected diagnostic} -padding 6
    text $parent.detail.value -height 4 -width 1 -wrap word -font TkDefaultFont -relief flat -highlightthickness 0
    $parent.detail.value insert 1.0 {Select a row to read its complete value, unit and meaning.}
    $parent.detail.value configure -state disabled
    ttk::scrollbar $parent.detail.scroll -command [list $parent.detail.value yview]
    $parent.detail.value configure -yscrollcommand [list $parent.detail.scroll set]
    grid $parent.detail.value -row 0 -column 0 -sticky nsew
    grid $parent.detail.scroll -row 0 -column 1 -sticky ns
    grid columnconfigure $parent.detail 0 -weight 1
    pack $parent.detail -fill x -padx 8 -pady 4
    bind $tree <<TreeviewSelect>> [list ::GX::datasetPreviewLiveQualityDetail $tree $parent.detail.value]
    ttk::frame $parent.actions;pack $parent.actions -fill x -padx 8 -pady 6
    ttk::button $parent.actions.full -text {Inspect full published report…} -command [list ::GX::datasetDigitizerQualityInspect [dict get $quality report_json]]
    ttk::button $parent.actions.copy -text {Copy full published report} -command [list ::GX::datasetMetadataCopyValue [dict get $quality report_json]]
    pack $parent.actions.full $parent.actions.copy -side left -padx 4
    # Reserve footer/detail space before the flexible table takes the remaining
    # viewport. A short viewport must not hide scientific details or actions.
    pack forget $parent.table $parent.detail $parent.actions
    pack $parent.actions -side bottom -fill x -padx 8 -pady 6
    pack $parent.detail -side bottom -fill x -padx 8 -pady 4
    pack $parent.table -side top -fill both -expand 1 -padx 8
}
proc ::GX::datasetPreviewLiveQualityDetail {tree label} {
    if {![winfo exists $tree] || ![winfo exists $label]} return
    set selected [lindex [$tree selection] 0]
    if {$selected eq {} || ![$tree exists $selected]} return
    lassign [$tree item $selected -values] value unit meaning
    if {$unit ne {}} {append value " $unit"}
    $label configure -state normal
    $label delete 1.0 end
    $label insert 1.0 "[$tree item $selected -text]\n$value\n$meaning"
    $label configure -state disabled
}
proc ::GX::datasetPreviewLiveNavigationTarget {} {
    set path .top.nb.preview.live.panes.plot.retainedXY
    set notebook .top.nb.preview.live.panes
    if {![winfo exists $notebook]} {return {}}
    set selected [$notebook select]
    if {[info exists ::GX::ui(previewExtensionTabs)] && [dict exists $::GX::ui(previewExtensionTabs) $selected]} {
        # Scope navigation to a Plot registered in the selected component.
        if {[winfo exists $selected.plot]} {return $selected.plot}
        if {[llength [info commands ::GX::PlotDatasetAPIv4::widgetsWithin]]} {
            foreach graph [::GX::PlotDatasetAPIv4::widgetsWithin $selected] {
                if {[winfo viewable $graph]} {return $graph}
            }
        }
        return {}
    }
    if {![winfo exists $path] || "$notebook.plot" ni [$notebook tabs] || [$notebook tab $notebook.plot -state] eq {hidden}} {return {}}
    return $path
}
proc ::GX::datasetPreviewLiveNavigationRefresh {} {
    set root .top.nb.preview.live
    if {![winfo exists $root.actions.fit]} return
    set path [datasetPreviewLiveNavigationTarget]
    set state [expr {$path eq {} ? {disabled} : {!disabled}}]
    foreach button {zoomIn zoomOut} {$root.actions.$button state $state}
    set id [datasetPublicationV2DictDefault $::GX::PreviewLive::active id {}]
    set allowFit [expr {$path ne {} || ($id ne {} && [datasetField $id format {}] in {csv hdf5 h5})}]
    $root.actions.fit state [expr {$allowFit ? {!disabled} : {disabled}}]
    datasetPreviewLiveHeaderLayout [expr {[info exists ::GX::ui(previewPrimaryChoices)] && [dict size $::GX::ui(previewPrimaryChoices)]>1}]
    datasetPreviewLiveRefreshStatus
}
proc ::GX::datasetPreviewLiveTabChanged {} {
    variable ::GX::PreviewLive::active
    datasetPreviewLiveNavigationRefresh
    if {[dict exists $active deferred_standard] || [dict exists $active standard_retry]} {
        after idle [list ::GX::_datasetPreviewLiveOpenDeferred [dict get $active id] [dict get $active token]]
    }
}
proc ::GX::_datasetPreviewLiveFailed {message {level info}} {
    variable ::GX::PreviewLive::active
    datasetPreviewLiveSetStatus $message $level
    set notebook .top.nb.preview.live.panes
    set pane $notebook.details
    if {![dict exists $active id] || [dict exists $active rendered_key] ||
        ![winfo exists $pane] || $pane ni [$notebook tabs]} return
    dict set active standard_retry 1
    if {![winfo exists $pane.retry]} {
        ttk::button $pane.retry -text {Retry Standard Preview} \
            -command [list ::GX::_datasetPreviewLiveOpenDeferred [dict get $active id] [dict get $active token]]
        pack $pane.retry -side bottom -pady 8
    }
}
proc ::GX::_datasetPreviewLiveOpenDeferred {id token} {
    variable ::GX::PreviewLive::active
    set notebook .top.nb.preview.live.panes
    if {([dict exists $active deferred_standard] || [dict exists $active standard_retry]) && [dict get $active id] eq $id &&
        [dict get $active token] eq $token && [winfo exists $notebook] && [$notebook select] eq "$notebook.details"} {
        datasetPreviewLiveActivate $id 1
    }
}
proc ::GX::datasetPreviewLiveFitViewport {fit} {
    if {![llength [info commands ::GX::PlotDatasetAPIv4::widgetsWithin]]} return
    foreach path [::GX::PlotDatasetAPIv4::widgetsWithin .top.nb.preview.live.panes] {
        ::GX::PlotDatasetAPIv4::widgetFitViewport $path $fit
    }
}
proc ::GX::datasetPreviewLiveBrowserResizing {} {
    if {![info exists ::GX::ui(previewFitToPane)] || !$::GX::ui(previewFitToPane)} {
        datasetPreviewLiveFitViewport 0
    }
}
proc ::GX::datasetPreviewLiveFitSelection {} {
    set fit $::GX::ui(previewFitToPane)
    if {$fit} {
        datasetPreviewLiveFitViewport 1
        if {[datasetPreviewLiveNavigationTarget] ne {}} {datasetPreviewLiveView fit}
    } else {
        datasetPreviewLiveFitViewport 0
    }
}
proc ::GX::datasetPreviewLiveView {operation} {
    if {$operation ni {fit zoom_in zoom_out}} {error {Unknown Preview navigation operation}}
    set path [datasetPreviewLiveNavigationTarget]
    if {$path eq {}} {
        datasetPreviewLiveNavigationRefresh
        datasetPreviewLiveSetStatus {Use the current Preview's view controls, or select Standard for CORE navigation.}
        return
    }
    set notebook .top.nb.preview.live.panes
    set pane [winfo parent $path]
    if {$pane in [$notebook tabs]} {$notebook select $pane}
    if {[catch {
        switch $operation {
            fit {::GX::PlotDatasetAPIv4::widgetView $path fit}
            zoom_in {::GX::PlotDatasetAPIv4::widgetView $path zoom main 1.25 .5 .5}
            zoom_out {::GX::PlotDatasetAPIv4::widgetView $path zoom main .8 .5 .5}
        }
    } reason options]} {
        # Buttons are UI notifications just like wheel/Fit gestures. Keep the
        # public controller's strict guards, but report a rejected old render
        # in the existing status rather than a repeated Tk background dialog.
        if {[llength [info commands ::GX::PlotSourceWatch::isPending]] && [::GX::PlotSourceWatch::isPending $options]} {
            datasetPreviewLiveSetStatus $reason
        } else {datasetPreviewLiveSetStatus "Previous render — $reason Select Render to refresh."}
    }
}
proc ::GX::datasetPreviewLiveSettingsChanged {} {
    datasetPreviewLiveSetStatus {Previous render — settings changed. Select Render to apply.}
}

# Keep the retained 2D generation message even while its independently admitted
# XYZ overlay is visible. Closing 3D restores that exact message; no source or
# options revision is acknowledged by this presentation-only reconciliation.
proc ::GX::datasetPreviewLiveSetStatus {text {level info}} {
    variable ::GX::PreviewLive::active
    if {$level ni {info error}} {error {Unknown Preview status presentation level}}
    if {$active ne {}} {dict set active status_2d $text;dict set active status_level_2d $level}
    # Before the first successful adoption, the initial loading surface is the
    # whole presentation. Project the same lifecycle message there and in its
    # source pane; a terminal error must not leave either claiming preparation.
    # Adoption removes this placeholder, so an accepted frame/source is never
    # overwritten by a later failure, cancellation or previous-render notice.
    set initial 0
    if {[dict exists $active id]} {
        foreach pane {plot details} {
            set loading .top.nb.preview.live.panes.$pane.loading
            if {[winfo exists $loading]} {$loading configure -text $text;set initial 1}
        }
    }
    if {$initial} {
        set source .top.nb.preview.txt
        if {[winfo exists $source]} {
            $source configure -state normal
            $source delete 1.0 end
            $source insert end "Dataset: [dict get $active id]\n$text\n"
            $source configure -state disabled
        }
    }
    datasetPreviewLiveRefreshStatus
}
proc ::GX::datasetPreviewLiveRefreshStatus {} {
    variable ::GX::PreviewLive::active
    set label .top.nb.preview.live.actions.status
    if {![winfo exists $label] || ![dict exists $active id]} return
    set text [datasetPublicationV2DictDefault $active status_2d {Preparing a source-verified scientific view…}]
    set level [datasetPublicationV2DictDefault $active status_level_2d info]
    set notebook .top.nb.preview.live.panes
    set cancel .top.nb.preview.live.actions.cancel
    set independent 0
    if {[dict exists $active deferred_standard] && [winfo exists $notebook] &&
        [info exists ::GX::ui(previewExtensionTabs)]} {
        set independent [dict exists $::GX::ui(previewExtensionTabs) [$notebook select]]
    }
    # The companion owns its preparation and status. Standard has no work
    # to cancel while its first request is deferred.
    if {$independent} {
        set text {}
        set level info
        if {[winfo manager $cancel] ne {}} {pack forget $cancel}
    } elseif {[winfo manager $cancel] eq {}} {
        pack $cancel -side right -padx 3 -before $label
    }
    if {$text in {{Previous render — settings changed. Select Render to apply.}
                  {Previous render — Preview settings or renderer changed. Select Render to apply.}} &&
        [winfo exists $notebook] && [info exists ::GX::ui(previewExtensionTabs)] &&
        [dict exists $::GX::ui(previewExtensionTabs) [$notebook select]]} {
        set text {Standard Preview settings changed. This tab has separate controls.}
    }
    set xyz [native3DPreviewXYZStatus .top.nb.preview.live.panes.plot [dict get $active id]]
    if {$xyz ne {}} {set text $xyz;set level info}
    dict set active status_visible_full $text
    set details .top.nb.preview.live.actions.status_details
    if {$level eq {error}} {
        if {[winfo manager $details] eq {}} {pack $details -side right -padx 3 -before $label}
    } elseif {[winfo manager $details] ne {}} {
        pack forget $details
    }
    set font [$label cget -font]
    if {$font eq {}} {set font [ttk::style lookup TLabel -font]}
    if {$font eq {}} {set font TkDefaultFont}
    set available [expr {max(1,[winfo width $label]-4)}]
    set summary [string map [list \n { } \r { } \t { }] $text]
    if {[string length $summary]>256} {set summary "[string range $summary 0 252]…"}
    while {[string length $summary]>1 && [font measure $font $summary]>$available} {
        set summary "[string range $summary 0 end-2]…"
    }
    if {[$label cget -text] ne $summary} {$label configure -text $summary}
    native2DViewportTooltip $label "$text\n\nClick or press Enter for the complete status."
}
proc ::GX::datasetPreviewLiveStatusTip {label} {
    variable ::GX::PreviewLive::active
    if {[dict exists $active status_visible_full]} {native2DViewportTooltipShow $label "[dict get $active status_visible_full]\n\nClick or press Enter for the complete status."}
}
proc ::GX::datasetPreviewLiveStatusCopy {text} {clipboard clear;clipboard append -- $text}
proc ::GX::datasetPreviewLiveStatusInspect {} {
    variable ::GX::PreviewLive::active
    set owner .top.nb.preview.live.actions.status
    if {![winfo exists $owner] || ![dict exists $active status_visible_full]} return
    set text "Dataset: [dict get $active id]\nStatus snapshot\n\n[dict get $active status_visible_full]"
    set frame .top.nb.preview.live.selection
    if {[winfo exists $frame] && [winfo manager $frame] ne {}} {append text "\n\nPreview: [$frame.choice get]\n[$frame.reason cget -text]"}
    set w .gxDatasetPreviewStatus
    if {[winfo exists $w]} {uiFieldDialogClose $w}
    native2DViewportTooltipHide $owner
    uiFieldDialogCreate $w $owner {Preview status snapshot} 760x420
    ttk::frame $w.body
    ::text $w.body.text -wrap word -font TkTextFont -width 1 -height 1 -yscrollcommand [list $w.body.scroll set]
    ttk::scrollbar $w.body.scroll -orient vertical -command [list $w.body.text yview]
    grid $w.body.text -row 0 -column 0 -sticky nsew
    grid $w.body.scroll -row 0 -column 1 -sticky ns
    grid columnconfigure $w.body 0 -weight 1;grid rowconfigure $w.body 0 -weight 1
    $w.body.text insert 1.0 $text;$w.body.text configure -state disabled
    bind $w.body.text <Control-a> [list $w.body.text tag add sel 1.0 end]
    ttk::frame $w.buttons
    ttk::button $w.buttons.copy -text {Copy status} -command [list ::GX::datasetPreviewLiveStatusCopy $text]
    ttk::button $w.buttons.close -text Close -command [list ::GX::datasetPreviewLiveStatusClose $w]
    pack $w.buttons.copy $w.buttons.close -side left -padx 4
    pack $w.buttons -side bottom -anchor e -padx 6 -pady 6
    pack $w.body -fill both -expand 1 -padx 6 -pady 6
    bind $w <Escape> [list ::GX::datasetPreviewLiveStatusClose $w]
    wm protocol $w WM_DELETE_WINDOW [list ::GX::datasetPreviewLiveStatusClose $w]
    uiFieldDialogPresent $w $w.buttons.close
}
proc ::GX::datasetPreviewLiveStatusClose {window} {
    uiFieldDialogClose $window
    set label .top.nb.preview.live.actions.status
    if {[winfo exists $label] && [winfo ismapped $label]} {focus $label}
}

# Compose module-owned descriptor data through the standard Preview renderers.
# These widgets are transient presentation, not another provider/module registry.
proc ::GX::datasetPreviewLiveExtensionCurrent {notebook windowId owner {composition {}}} {
    variable ::GX::PreviewLive::active;variable ::GX::PreviewLive::epoch
    variable ::GX::PreviewLive::extensionComposition
    if {![winfo exists $notebook] || [winfo id $notebook] ne $windowId || [catch {interactiveDocumentSessionToken} session]} {return 0}
    if {$composition ne {} && $composition != $extensionComposition} {return 0}
    expr {$owner eq [list [datasetPublicationV2DictDefault $active id {}] [datasetPublicationV2DictDefault $active token {}] $epoch $session]}
}
proc ::GX::_datasetPreviewLiveSourceGuiCurrent {notebook windowId id token} {
    variable ::GX::PreviewLive::active
    expr {[winfo exists $notebook] && [winfo id $notebook] eq $windowId &&
        [dict exists $active id] && [dict get $active id] eq $id &&
        [dict get $active token] eq $token && [interactiveDocumentSessionToken] eq $token}
}
proc ::GX::_datasetPreviewLiveSourceGui {id token} {
    variable ::GX::PreviewLive::active
    set notebook .top.nb.preview.live.panes
    set guard [list ::GX::_datasetPreviewLiveSourceGuiCurrent $notebook [winfo id $notebook] $id $token]
    if {[catch {datasetPreviewProviderTabs $id {} 1} result]} {return 0}
    set panes {};set ordinal 0
    foreach tab [dict get $result tabs] {
        if {![{*}$guard]} {return 0}
        set module [dict get $tab component_id]
        set tabId [dict get $tab id]
        set pane $notebook.early[incr ordinal]
        ttk::frame $pane
        if {[catch {_datasetPreviewGuiMount $module $id $pane {} {} $guard $tabId} host]} {
            destroy $pane
            continue
        }
        set identity [list $module $tabId]
        dict set panes $identity [list $pane $host]
        $notebook add $pane -text [dict get $tab label]
        dict set ::GX::ui(previewExtensionTabs) $pane $identity
    }
    if {![dict size $panes]} {return 0}
    dict set active early_gui $panes
    $notebook select [lindex [lindex [dict values $panes] 0] 0]
    return 1
}
proc ::GX::datasetPreviewLiveExtensionTabs {id representation} {
    variable ::GX::PreviewLive::active;variable ::GX::PreviewLive::epoch
    variable ::GX::PreviewLive::extensionComposition
    set notebook .top.nb.preview.live.panes
    if {![winfo exists $notebook] || [catch {interactiveDocumentSessionToken} session]} return
    if {![dict exists $active id] || [dict get $active id] ne $id || [dict get $active token] ne $session} return
    # Managed mounts service Tk while their worker is pending. A nested refresh
    # can have the same Dataset/Session/epoch and still replace this composition.
    dict set active extension_complete 0
    set composition [incr extensionComposition]
    set windowId [winfo id $notebook]
    set owner [list [datasetPublicationV2DictDefault $active id {}] [datasetPublicationV2DictDefault $active token {}] $epoch $session]
    set previous {};set priorPanes {}
    if {[info exists ::GX::ui(previewExtensionTabs)]} {
        set selected [$notebook select]
        if {[dict exists $::GX::ui(previewExtensionTabs) $selected]} {set previous [dict get $::GX::ui(previewExtensionTabs) $selected]}
        set priorPanes [dict keys $::GX::ui(previewExtensionTabs)]
    }
    set contributions [datasetPreviewProviderTabs $id $representation]
    _datasetPreviewLiveRenderYield
    # Module activation/callbacks can service Tk. An obsolete composition must
    # never remove or populate the replacement Dataset's notebook.
    if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner $composition]} return
    set early {};set earlyPanes {}
    dict for {identity pair} [datasetPublicationV2DictDefault $active early_gui {}] {
        lassign $pair pane host
        if {[winfo exists $pane] && ![catch {_datasetPreviewGuiRequire $host}]} {
            dict set early $identity $pair
            lappend earlyPanes $pane
        }
    }
    dict set active early_gui $early
    foreach pane $priorPanes {
        if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner $composition]} return
        if {$pane ni $earlyPanes && [winfo exists $pane]} {destroy $pane}
    }
    if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner $composition]} return
    set ::GX::ui(previewExtensionTabs) {}
    set diagnostics [dict get $contributions diagnostics]
    set selection [datasetPublicationV2DictDefault $contributions selection {}]
    set ordinal 0;set dependencies {};set componentPanes {};set primaryPanes {};set guiHosts {}
    dict for {identity pair} $early {
        lassign $identity module tabId
        lassign $pair pane host
        dict set ::GX::ui(previewExtensionTabs) $pane $identity
        dict set componentPanes $module $pane
        lappend guiHosts $host
    }
    foreach tab [dict get $contributions tabs] {
        if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner $composition]} return
        if {[dict exists $early [list [dict get $tab component_id] [dict get $tab id]]]} continue
        set pane $notebook.extension${composition}_[incr ordinal]
        ttk::frame $pane
        set paneId [winfo id $pane]
        set failed [catch {
            if {[dict get $tab kind] eq {gui}} {
                set plot $notebook.plot.retainedXY
                if {![winfo exists $plot]} {set plot {}}
                set guiHost [_datasetPreviewGuiMount [dict get $tab component_id] $id $pane $representation $plot [list ::GX::datasetPreviewLiveExtensionCurrent $notebook $windowId $owner $composition] [dict get $tab id]]
                lappend guiHosts $guiHost
                set rendered 1
            } else {set rendered [previewDescriptorTabRender $pane $tab $representation]}
        } reason]
        if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner $composition]} {
            if {[winfo exists $pane] && [winfo id $pane] eq $paneId} {destroy $pane}
            return
        }
        if {$failed} {
            lappend diagnostics "[dict get $tab component_id]: $reason"
            destroy $pane;continue
        }
        if {!$rendered} {destroy $pane;continue}
        if {[dict get $tab kind] eq {table}} {lappend dependencies [dict get $tab dataset_id]}
        $notebook add $pane -text [dict get $tab label]
        set identity [list [dict get $tab component_id] [dict get $tab id]]
        dict set ::GX::ui(previewExtensionTabs) $pane $identity
        set component [dict get $tab component_id]
        if {![dict exists $componentPanes $component] || ([datasetPublicationV2DictDefault $tab role complementary] eq {primary} && $component ni $primaryPanes)} {dict set componentPanes $component $pane}
        if {[datasetPublicationV2DictDefault $tab role complementary] eq {primary}} {lappend primaryPanes $component}
        if {$identity eq $previous} {$notebook select $pane}
        _datasetPreviewLiveRenderYield
    }
    set identity [datasetPreviewProviderIdentity $id]
    if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner $composition]} return
    dict set active extension_dependency_ids [lsort -unique $dependencies]
    dict set active representation $representation
    dict set active extensions_identity $identity
    dict set active extension_diagnostics $diagnostics
    if {[llength $diagnostics]} {
        # Errors never replace or suppress the working standard Preview.
        set pane $notebook.extensionDiagnostics${composition}
        ttk::frame $pane
        ttk::label $pane.message -text [join $diagnostics \n] -justify left -wraplength 650 -padding 12
        pack $pane.message -fill x -anchor nw
        bind $pane.message <Configure> [list $pane.message configure -wraplength %w]
        $notebook add $pane -text {Component status}
        dict set ::GX::ui(previewExtensionTabs) $pane status
    }
    datasetPreviewLiveSelection $id $representation $selection $componentPanes
    if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner $composition]} return
    set resolution [_contractVisualizerPreviewChoice [datasetField $id contract [datasetField $id kind {}]] $id]
    if {![datasetPreviewLiveExtensionCurrent $notebook $windowId $owner $composition]} return
    if {[dict get $resolution status] eq {selected}} {
        set module [dict get $resolution module_id]
        set declaration [_datasetPreviewProviderDescriptor $module]
        if {[datasetPublicationV2DictDefault $declaration runtime {}] eq {managed_cpp} && [dict exists $componentPanes $module] && [datasetPublicationV2DictDefault $active successful_primary_component {}] eq $module} {
            # A successfully admitted document presentation owns its three
            # canonical panes. Keep the standard fallback when admission fails.
            foreach name {plot source quality table details choice} {if {"$notebook.$name" in [$notebook tabs]} {$notebook hide $notebook.$name}}
            if {[$notebook select] ni [dict keys $::GX::ui(previewExtensionTabs)]} {$notebook select [dict get $componentPanes $module]}
        }
    }
    dict set active extension_gui_hosts $guiHosts
    dict set active extension_panes [dict keys $::GX::ui(previewExtensionTabs)]
    dict set active extension_complete 1
}
proc ::GX::datasetPreviewLiveSelection {id representation selection componentPanes} {
    variable ::GX::PreviewLive::active
    set frame .top.nb.preview.live.selection;set notebook .top.nb.preview.live.panes
    set components [datasetPublicationV2DictDefault $selection primary_components {}]
    set core [datasetPublicationV2DictDefault $selection core_specialized 0]
    set conflict [datasetPublicationV2DictDefault $selection conflict 0]
    set chosen [datasetPublicationV2DictDefault $active primary_component {}]
    set default [datasetPublicationV2DictDefault $selection default_component {}]
    set actualNative {}
    if {[dict exists $representation native_provider component_id] && ![catch {datasetPreviewNativeReceiptCurrent $id [dict get $representation native_provider]} valid] && $valid} {set actualNative [dict get $representation native_provider component_id]}
    set pending [expr {[dict exists $active key] && [dict get $active key] ne [datasetPublicationV2DictDefault $representation key {}]}]
    set fallback 0
    if {$chosen ne {} && $chosen ne {generic} && $chosen ni $components} {
        dict unset active primary_component;set chosen {};set fallback 1
    } elseif {!$pending && $chosen ne {} && $chosen ne {generic} && ![dict exists $componentPanes $chosen] && $chosen ne $actualNative} {
        dict set active primary_component generic;set chosen generic;set fallback 1
    }
    if {$default ne {} && ![dict exists $componentPanes $default] && $default ne $actualNative} {set default {};set fallback 1}
    set choices {};set labels {}
    if {$conflict && $chosen eq {}} {lappend labels {Choose a Preview…};dict set choices {Choose a Preview…} {}}
    lappend labels Standard;dict set choices Standard generic
    foreach component [lsort -dictionary $components] {
        set label [moduleField $component name $component]
        set base $label;set ordinal 1
        while {[dict exists $choices $label]} {set label "$base ([incr ordinal])"}
        lappend labels $label;dict set choices $label $component
    }
    set ::GX::ui(previewPrimaryChoices) $choices
    set displayed [expr {$chosen ne {}?$chosen:($default ne {}?$default:($conflict?{}:{generic}))}]
    set ::GX::ui(previewPrimaryChoice) Standard
    dict for {label component} $choices {if {$component eq $displayed} {set ::GX::ui(previewPrimaryChoice) $label;break}}
    $frame.choice configure -values $labels
    $frame.reason configure -text [expr {$fallback?{Selected Preview unavailable; standard inspection remains available.}:($chosen ne {} && $chosen ne {generic}?{Explicit replacement Preview selected.}:($conflict?{Several compatible previews are available; choose one.}:($default ne {}?{Specialized view for this Dataset.}:{Standard view for this Dataset.})))}]
    native2DViewportTooltipHide $frame.choice
    native2DViewportTooltip $frame.choice "Preview: [$frame.choice get]\n[$frame.reason cget -text]"
    set choice $frame.choice
    if {[focus -displayof $choice] eq $choice} {datasetPreviewLiveSelectionTip $choice}
    datasetPreviewLiveHeaderLayout [expr {[llength $components]>0}]
    set signature [list $id [interactiveDocumentSessionToken] [datasetPublicationV2DictDefault $representation key {}] $chosen $components $default $core $conflict]
    set apply [expr {![dict exists $active selection_applied] || [dict get $active selection_applied] ne $signature}]
    dict set active selection_applied $signature
    if {!$pending} {dict set active successful_primary_component [expr {$displayed ne {generic} && ($chosen ne {} || !$core)?$displayed:{}}]}
    # Explicit replacement is a host presentation choice, independent of the
    # provider's default companion/primary declaration. Hide only after its
    # actual pane has mounted successfully. Remember prior tab visibility so
    # Standard/failure restores precisely those CORE surfaces.
    set replacement [expr {!$pending && $chosen ne {} && $chosen ne {generic} && [dict exists $componentPanes $chosen]}]
    if {[dict exists $active replacement_hidden_tabs]} {
        dict for {pane state} [dict get $active replacement_hidden_tabs] {
            if {[winfo exists $pane] && $pane in [$notebook tabs]} {$notebook tab $pane -state $state}
        }
        dict unset active replacement_hidden_tabs
    }
    if {$replacement} {
        set hidden {}
        foreach name {plot source quality table details choice} {
            set pane $notebook.$name
            if {$pane in [$notebook tabs]} {
                set state [$notebook tab $pane -state]
                if {$state ne {hidden}} {dict set hidden $pane $state;$notebook hide $pane}
            }
        }
        dict set active replacement_hidden_tabs $hidden
    }
    if {$conflict && $chosen eq {} && !$core} {
        if {![winfo exists $notebook.choice.message]} {
            ttk::label $notebook.choice.message -text {Several equally suitable Preview components are available. Select a Preview above. Generic Plot and Table inspection remain available in their tabs.} -wraplength 700 -justify left -padding 16
            pack $notebook.choice.message -fill x -anchor nw
        }
        $notebook add $notebook.choice -text {Choose Preview}
        if {$apply} {$notebook select $notebook.choice}
    } elseif {"$notebook.choice" in [$notebook tabs]} {$notebook hide $notebook.choice}
    if {!$apply} {datasetPreviewLiveNavigationRefresh;return}
    if {$replacement} {$notebook select [dict get $componentPanes $chosen]
    } elseif {$core || $chosen eq {generic}} {
        foreach name [expr {$core && $chosen eq {generic}?{table plot source details}:{plot table source details}}] {
            set pane $notebook.$name
            if {$pane in [$notebook tabs] && [$notebook tab $pane -state] ne {hidden}} {$notebook select $pane;break}
        }
    } elseif {$displayed ne {} && [dict exists $componentPanes $displayed]} {$notebook select [dict get $componentPanes $displayed]
    } elseif {$displayed ne {} && $displayed eq $actualNative && "$notebook.plot" in [$notebook tabs]} {$notebook select $notebook.plot}
    datasetPreviewLiveNavigationRefresh
}
