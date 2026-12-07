# SPDX-License-Identifier: GPL-3.0-or-later
source [file join [file dirname [info script]] workspace_native.tcl]
namespace eval ::GX::Workbench3D {variable workspacePresentation {};variable workspaceDiscard 0;variable workspaceClosing 0}
proc ::GX::Workbench3D::workspaceOpen {id} {
    ::GX::sessionWorkspaceValidate $id
    ::GX::modulePublicApiActivate viewer.3d_workbench WORKBENCH_3D_API_v1
    return [::GX::viewerOpen viewer.3d_workbench workbench_3d [dict create workspace_id $id]]
}
proc ::GX::Workbench3D::workspaceOwnsProjection {id record} {
    variable projectedLayers
    expr {[dict exists $projectedLayers $id] && [dict get $record source_mode] eq {artifact} &&
          [dict get $record sha256] eq [dict get $projectedLayers $id]}
}
proc ::GX::Workbench3D::workspaceExternalLayers {} {
    variable module;variable provider;variable projectedLayers;variable preview
    set records [::GX::_viewerProviderLayerRecords $module $provider]
    dict for {id record} $records {if {[workspaceOwnsProjection $id $record]} {dict unset records $id}}
    # The modeling tools own their transient previews until Accept or Cancel.
    if {$preview ne {}} {
        foreach id [dict keys $records operation_preview*] {if {[regexp {^operation_preview(_tool|_[0-9]+)?$} $id]} {dict unset records $id}}
    }
    return $records
}
# A pre-Workspace manifest can be the last durable copy of external sources.
# Before replacing that projection on first mount, check for an older owner
# which still needs the unassigned bindings. Do not open or edit that owner.
proc ::GX::Workbench3D::workspaceGuardLegacyManifest {} {
    variable module;variable provider;variable presentationSession
    if {$presentationSession eq [::GX::interactiveDocumentSessionToken]} return
    set remaining [::GX::_viewerProviderLayerRecords $module $provider]
    if {$remaining eq {}} return
    set historical {}
    foreach row [::GX::_nativeWorkspaceQueryIfPresent $provider $module] {
        set id [dict get $row id]
        set payload [dict get [::GX::sessionWorkspaceGet $id] payload]
        if {![dict exists $payload presentation_layers]} {lappend historical $id}
        set saved [::GX::datasetPublicationV2DictDefault $payload presentation_layers {}]
        dict for {layer record} $remaining {
            if {[dict exists $saved $layer]} {
                set old [dict get $saved $layer]
                set equal 1
                foreach key {source_mode dataset_id source_dataset_id sha256 resource_path source_dataset_sha256 x_variable_id y_variable_id z_variable_id attributes} {
                    if {[::GX::datasetPublicationV2DictDefault $record $key {}] ne [::GX::datasetPublicationV2DictDefault $old $key {}]} {set equal 0;break}
                }
                if {$equal} {dict unset remaining $layer;continue}
            }
            foreach group {objects profiles} {
                if {[dict exists $payload model $group $layer display_geometry sha256] && [dict get $record source_mode] eq {artifact} &&
                    [dict get $record sha256] eq [dict get $payload model $group $layer display_geometry sha256]} {dict unset remaining $layer;break}
            }
        }
        if {$remaining eq {}} return
    }
    if {$historical ne {}} {
        error "Session Viewer layers have no saved Workspace binding. Open and save their original 3D Workspace before switching: $historical"
    }
}
proc ::GX::Workbench3D::workspaceRestoreScene {payload forceNew} {
    variable module;variable provider;variable document;variable model
    variable projectedLayers;variable presentationSession
    set session [::GX::interactiveDocumentSessionToken]
    set previous [::GX::_viewerProviderLayerRecords $module $provider]
    set previousView [::GX::viewerSceneGet $module $provider]
    set previousProjection $projectedLayers
    set sources {}
    set recoveredPresentation {}
    set view [::GX::datasetPublicationV2DictDefault $model view [::GX::viewerSceneDefaults]]
    if {[dict exists $payload presentation_layers]} {
        workspaceGuardLegacyManifest
        set sources [dict get $payload presentation_layers]
    } elseif {!$forceNew && $previous ne {} && $session ne $presentationSession} {
        # Older Sessions recorded external sources only in the provider
        # manifest. Recover them when one existing Workspace owns that view.
        set sources $previous
        foreach key {objects profiles} {
            dict for {id item} [dict get $model $key] {
                if {![dict exists $sources $id]} continue
                set layer [dict get $sources $id]
                if {[dict get $layer source_mode] eq {artifact} && [dict exists $item display_geometry sha256] &&
                    [dict get $layer sha256] eq [dict get $item display_geometry sha256]} {dict unset sources $id}
            }
        }
        foreach id [dict keys $sources operation_preview*] {if {[regexp {^operation_preview(_tool|_[0-9]+)?$} $id]} {dict unset sources $id}}
        if {$sources ne {}} {
            set rows [::GX::_nativeWorkspaceQueryIfPresent $provider $module]
            if {[llength $rows] != 1 || [dict get [lindex $rows 0] id] ne $document} {
                error {The Session has unassigned 3D Viewer layers and multiple Workspaces. Their original Workspace cannot be identified. The Session presentation is preserved.}
            }
            # Session Save could retain a field and source after the last
            # Workspace Save. Restore those linked records for that owner.
            foreach key {marker_definitions measurement_definitions curve_definitions timeline_definitions active_timeline_id field_definitions} {
                if {[dict get $previousView $key] ne {} && [::GX::datasetPublicationV2DictDefault $view $key {}] eq {}} {
                    dict set recoveredPresentation $key [dict get $previousView $key]
                }
            }
        }
    }
    dict for {id record} $sources {
        if {[dict exists $model objects $id] || [dict exists $model profiles $id]} {
            error "Viewer source layer '$id' conflicts with Workbench geometry"
        }
    }
    foreach field [::GX::datasetPublicationV2DictDefault $view field_definitions {}] {
        set timeline [::GX::datasetPublicationV2DictDefault $field timeline_id {}]
        if {$timeline ne {}} continue
        set id [::GX::datasetPublicationV2DictDefault $field source_layer {}]
        if {$id ne {} && ![dict exists $sources $id] && ![dict exists $model objects $id] && ![dict exists $model profiles $id]} {
            error "Field source layer is missing: $id. Reopen the Session containing its original Viewer binding."
        }
    }
    set prepared [::GX::_viewerProviderPrepareLayerRecords $module $provider $sources]
    if {$session ne [::GX::interactiveDocumentSessionToken] ||
        $previous ne [::GX::_viewerProviderLayerRecords $module $provider]} {
        error {The Session or its Viewer layers changed while opening this Workspace}
    }
    ::GX::_viewerProviderInstallLayerRecords $module $provider $prepared
    set projectedLayers {}
    dict set model view $view
    try {
        restore
    } on error {message options} {
        if {$session eq [::GX::interactiveDocumentSessionToken]} {
            ::GX::_viewerProviderInstallLayerRecords $module $provider $previous
            ::GX::viewerSceneSet $module $provider $previousView
            set projectedLayers $previousProjection
        }
        return -options $options $message
    }
    set presentationSession $session
    return $recoveredPresentation
}
proc ::GX::Workbench3D::workspaceApplyLegacyPresentation {presentation} {
    variable module;variable provider;variable model;variable historyContext
    # Recover Session-only presentation after the scientific History owner
    # restores its checkpoint. An explicitly recovered journal takes priority.
    if {$presentation eq {} || [dict get $::GX::ScientificHistory::viewers $historyContext dirty]} return
    set view [::GX::viewerSceneGet $module $provider]
    dict for {key value} $presentation {
        if {[::GX::datasetPublicationV2DictDefault $view $key {}] eq {}} {dict set view $key $value}
    }
    dict set model view [::GX::viewerSceneSet $module $provider $view]
}
proc ::GX::Workbench3D::workspacePresentationCapture {} {
    set result {};foreach key {dataset x y distance mode target profile nextName primitive dimensions radius height resultId exportFormat editAction closedProfile includeProfile convertProfileUnits assumeProfileUnit extrusionTargets keepExtrusionTool} {dict set result $key [set ::GX::Workbench3D::$key]}
    dict set result view [::GX::viewerSceneGet viewer.3d_workbench workbench_3d]
    dict set result presentation_layers [workspaceExternalLayers]
    return $result
}
proc ::GX::Workbench3D::workspaceDirty {} {
    variable scene;variable historyContext;variable workspacePresentation
    if {$scene eq {}} {return 0}
    if {$historyContext ne {} && [dict exists $::GX::ScientificHistory::viewers $historyContext] && [dict get $::GX::ScientificHistory::viewers $historyContext dirty]} {return 1}
    return [expr {[workspacePresentationCapture] ne $workspacePresentation}]
}
proc ::GX::Workbench3D::workspacePrepare {action} {
    variable scene;variable busy;variable preview;variable historyContext
    if {$scene eq {}} {return}
    ::GX::native3DGeometrySceneInfo $scene
    if {$busy || $::GX::Engine3D::workerBusy || $preview ne {}} {error {Finish or cancel the current 3D operation or preview before changing Workspace}}
    if {$action ne {query} && [dict get $::GX::ScientificHistory::viewers $historyContext browsing]} {error {Return History to Latest before changing Workspace}}
}
proc ::GX::Workbench3D::workspaceCloseHost {} {
    variable workspaceDiscard;variable workspaceClosing
    set workspaceDiscard 1;set workspaceClosing 1
    try {::GX::Engine3D::close} finally {set workspaceClosing 0;set workspaceDiscard 0}
}
proc ::GX::Workbench3D::workspaceCallbacks {} {return [dict create current {set ::GX::Workbench3D::document} save ::GX::Workbench3D::checkpoint open ::GX::Workbench3D::workspaceOpenAction close ::GX::Workbench3D::close discard ::GX::Workbench3D::workspaceCloseHost dirty ::GX::Workbench3D::workspaceDirty prepare ::GX::Workbench3D::workspacePrepare]}
proc ::GX::Workbench3D::workspaceOpenAction {context} {
    set id [dict get $context workspace_id]
    if {$id eq {new}} {return [::GX::viewerOpen viewer.3d_workbench workbench_3d $context]}
    return [workspaceOpen $id]
}
proc ::GX::Workbench3D::workspaceMenuAttach {parent} {
    if {![winfo exists $parent] || [winfo exists $parent.nativeWorkspace]} {return}
    set top [winfo toplevel $parent]
    set bar [$top cget -menu]
    if {$bar eq {}} {set bar $top.workspaceBar;menu $bar -tearoff 0;$top configure -menu $bar}
    menu $parent.nativeWorkspace -tearoff 0
    $bar add cascade -label {3D Workspace} -menu $parent.nativeWorkspace
    ::GX::sessionWorkspaceViewerMenu $parent.nativeWorkspace workbench_3d [workspaceCallbacks] $parent
}
