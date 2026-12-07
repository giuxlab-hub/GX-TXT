# SPDX-License-Identifier: GPL-3.0-or-later
# Script Bridge operation policy: viewer_gui_design_v1.script_bridge_policy.json
# Exact exclusions below are source evidence, not a runtime capability registry.
# Declarative design-time facade of Viewer GUI Host. Rendering, command,
# field, Dataset, native and scientific state retain their public owners.
namespace eval ::GX::ViewerGui {variable manifests {};variable shells {};variable instances {};variable values;variable serial 0;variable traces {}}
proc ::GX::_viewerGuiGeometryObserved window {
    if {![dict exists $::GX::ViewerGui::instances $window] || ![winfo exists $window]} return
    catch {dict unset ::GX::ViewerGui::instances $window resize_timer}
    if {[dict exists $::GX::ViewerGui::instances $window documents_minimum_base]} {
        _viewerDocumentsMinimumSize $window
    }
    set geometry [lindex [split [wm geometry $window] +] 0]
    if {[datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] workspace_geometry_pending 0]} {
        # Mapping settles the requested saved size. Only this presentation
        # baseline changes here; edits made while mapping remain dirty.
        dict set ::GX::ViewerGui::instances $window workspace_geometry_pending 0
        if {[dict exists $::GX::ViewerGui::instances $window saved]} {dict set ::GX::ViewerGui::instances $window saved gui_properties [dict create geometry [wm geometry $window]]}
    }
    if {[dict exists $::GX::ViewerGui::instances $window last_geometry] && [dict get $::GX::ViewerGui::instances $window last_geometry] eq $geometry} return
    dict set ::GX::ViewerGui::instances $window last_geometry $geometry
    viewerGuiTraceEmit $window window resized [dict create status settled geometry $geometry]
}
proc ::GX::_viewerGuiGeometrySchedule {window actual} {
    if {$window ne $actual || ![dict exists $::GX::ViewerGui::instances $window]} return
    if {[dict exists $::GX::ViewerGui::instances $window resize_timer]} {after cancel [dict get $::GX::ViewerGui::instances $window resize_timer]}
    dict set ::GX::ViewerGui::instances $window resize_timer [after 120 [list ::GX::_viewerGuiGeometryObserved $window]]
}
proc ::GX::_viewerGuiHostDisposed {window actual} {if {$window eq $actual && [dict exists $::GX::ViewerGui::shells $window]} {dict unset ::GX::ViewerGui::shells $window}}
proc ::GX::viewerGuiCompare {original rebuilt {tolerance 4}} {
    if {![string is integer -strict $tolerance] || $tolerance<0 || $tolerance>40} {error {Comparison tolerance must be 0–40 pixels.}}
    set id comparison-[incr ::GX::ViewerGui::serial];set cases {};set boundaries {}
    foreach w [list $original $rebuilt] {
        if {![dict exists $::GX::ViewerGui::instances $w]} {
            return [dict create schema gxtxt.viewer_gui_comparison.v1 id $id status CORE_GAP cases {} original [viewerGuiHostInspect $original] rebuilt [viewerGuiHostInspect $rebuilt] boundaries [list [dict create classification coverage_limitation owner VIEWER_GUI_HOST_API_v1 reason {A complete declarative component model is unavailable for one side; shell geometry does not establish full parity.}]]]
        }
    }
    set a [viewerGuiRuntimeInspect $original];set b [viewerGuiRuntimeInspect $rebuilt]
    set ea [viewerGuiEnvironment $original];set eb [viewerGuiEnvironment $rebuilt]
    set valid 1
    foreach field {platform tk theme scaling font} {
        set equal [expr {[dict get $ea $field] eq [dict get $eb $field]}]
        if {!$equal} {set valid 0}
        lappend cases [dict create id environment:$field status [expr {$equal ? {PASS} : {INVALID COMPARISON}}] owner UI_FIELD_API_v1 expected [dict get $ea $field] observed [dict get $eb $field]]
    }
    set sizeA [list [winfo width $original] [winfo height $original]];set sizeB [list [winfo width $rebuilt] [winfo height $rebuilt]]
    if {$sizeA ne $sizeB} {set valid 0}
    lappend cases [dict create id environment:client_size status [expr {$sizeA eq $sizeB ? {PASS} : {INVALID COMPARISON}}] owner UI_FIELD_API_v1 expected $sizeA observed $sizeB]
    set da [dict get $::GX::ViewerGui::instances $original design];set db [dict get $::GX::ViewerGui::instances $rebuilt design]
    foreach field {components handlers requirements} {
        set equal [expr {[dict get $da $field] eq [dict get $db $field]}]
        lappend cases [dict create id declaration:$field status [expr {$equal ? {PASS} : {FAIL}}] owner VIEWER_GUI_HOST_API_v1 expected [dict get $da $field] observed [dict get $db $field]]
    }
    dict for {component row} [dict get $a components] {
        set status PASS;set observed {}
        if {![dict exists $b components $component]} {set status FAIL;set observed {Component missing from reconstruction}} else {
            set other [dict get $b components $component];set observed $other
            foreach field {type class mapped effective_text menu_entries scientific_binding readiness} {if {[dict exists $row $field] && (![dict exists $other $field] || [dict get $row $field] ne [dict get $other $field])} {set status FAIL}}
            if {$valid && [dict get $row mapped] && [dict get $other mapped] && [dict exists $row rectangle] && [dict exists $other rectangle]} {
                foreach x [dict get $row rectangle] y [dict get $other rectangle] {if {abs($x-$y)>$tolerance} {set status FAIL}}
            }
        }
        lappend cases [dict create id component:$component status $status owner [dict get $row api_id] expected $row observed $observed]
        if {[dict get $row type] in {field toggle choice dataset_selector entry combobox checkbutton list log progress} && [dict exists $b components $component]} {
            set valueStatus PASS;set detail {Values compared privately; contents excluded from this report.}
            if {[catch {
                set left [uiFieldComponentRead [dict get $row widget] [dict get $row type]]
                set right [uiFieldComponentRead [dict get $b components $component widget] [dict get $row type]]
                if {$left ne $right} {set valueStatus FAIL}
            } problem]} {set valueStatus {NOT RUN};set detail $problem}
            lappend cases [dict create id value:$component status $valueStatus owner UI_FIELD_API_v1 expected {Equivalent current UI value} observed $detail]
        }
    }
    set eventsA {};set eventsB {}
    foreach inspection [list $a $b] listName {eventsA eventsB} {
        foreach event [dict get $inspection trace] {if {[dict get $event event] eq {result}} {lappend $listName [list [dict get $event component] [dict get $event detail status]]}}
    }
    set behavior [expr {$eventsA eq {} || $eventsB eq {} ? {NOT RUN} : ($eventsA eq $eventsB ? {PASS} : {FAIL})}]
    lappend cases [dict create id behavior:observed_commands status $behavior owner CONFIGURATION_API_v1 expected $eventsA observed $eventsB scope {Only these actual command/result sequences; no unexecuted handler or scientific correctness claim.}]
    set status [expr {$valid ? {PASS} : {INVALID COMPARISON}}]
    foreach row $cases {if {[dict get $row status] eq {FAIL}} {set status FAIL;break};if {[dict get $row status] eq {NOT RUN} && $status eq {PASS}} {set status {NOT RUN}}}
    return [dict create schema gxtxt.viewer_gui_comparison.v1 id $id status $status environment $ea tolerance_px $tolerance cases $cases boundaries $boundaries behavior_scope {Observed commands only; full round-trip acceptance also requires persistence, package, handler-source and private scientific fixture receipts.}]
}
proc ::GX::viewerGuiComponentCapabilities {} {
    set result [uiFieldComponentCapabilities]
    foreach {type label api properties} {
        api_catalog {Installed API Catalog} API_CATALOG_SERVICE_API_v1 {title string language choice surface choice query string api_filter string provider_filter string presentation choice enabled boolean}
        library_browser {Scientific Library Browser page} SCIENTIFIC_LIBRARY_MANAGER_API_v1 {page choice group identifier scope dictionary resizable_lists list}
        command_toolbar {Responsive command toolbar} CONFIGURATION_API_v1 {actions list}
        native2d {Native2D scientific viewport} NATIVE2D_VIEWPORT_HOST_v1 {title string diagram_catalog choice document_slot identifier source_kind choice}
        plot {Native Plot Dataset v4 host} PLOT_DATASET_API_v4 {title string spec dictionary empty_style choice}
        document {Canonical document consultation or authorized Markdown/TeX/UML editing} VIEWER_GUI_HOST_API_v1 {kind choice title string mode choice pane choice}
        context_menu {Viewer contextual command menu} CONFIGURATION_API_v1 {actions list}
        menu {Viewer command menu} CONFIGURATION_API_v1 {label string actions list}
        help {Current module Manual and About} DOCUMENTATION_BROWSER_API_v1 {}
        workspace {Session Workspace lifecycle} SESSION_WORKSPACE_API_v1 {}
        history {Description / History and Undo / Redo} SCIENTIFIC_RECIPE_API_v1 {}
    } {dict set result $type [dict create label $label api_id $api api_version [expr {$type eq {plot} ? 4 : 1}] owner core/tcl/viewer_gui_host_api_v1.tcl properties $properties events [expr {$type in {native2d plot} ? {selection view_changed} : {invoke}}] status AVAILABLE]}
    dict set result api_catalog owner core/tcl/api_catalog_service_v1.tcl
    dict set result document default_properties {kind code mode read_only title Document}
    foreach {property datatype} {canvas_width number canvas_height number canvas_background list canvas_controls boolean} {dict set result native2d properties $property $datatype}
    dict set result native2d canvas_mode [dict create source_kind canvas label Canvas native_owner NATIVE2D_API_v1 multiple_instances 1]
    dict set result native2d label {Native2D viewport / Multilayer Canvas}
    dict set result library_browser owner core/tcl/scientific_library_browser_v1.tcl
    dict set result library_browser events {view_changed}
    dict set result library_browser default_properties {page records group libraries}
    dict set result library_browser scope_contract [dict create type dictionary dimensions {library_types record_types library_ids provider_ids source_ids} max_ids_per_dimension 64 max_utf8_json_bytes 32768 semantics {OR within each dimension; AND across dimensions; shared by every page in the group; absent or empty is unfiltered}]
    dict set result library_browser resizable_list_targets {records {records properties relations resources} sources {results selected_records suggestions}}
    dict set result library_browser properties record_view_actions dictionary
    dict set result action properties menu_only boolean
    dict set result table properties context_actions list
    dict set result api_catalog events {selection_changed manual_opened view_changed}
    dict set result checkbutton properties plot_visibility dictionary
    foreach type {toggle checkbutton action} {dict set result $type properties component_visibility identifier}
    foreach type {menu context_menu command_toolbar} {dict set result $type properties visibility_commands dictionary}
    dict set result menu properties section_labels dictionary
    dict set result command_toolbar properties checked_components dictionary
    dict set result command_toolbar properties overlay_targets list
    dict set result history properties presentation choice
    dict set result help properties alignment choice
    foreach {key datatype} {scientific_provider string scientific_parameters dictionary scientific_destination identifier scientific_status identifier scientific_log identifier} {dict set result section properties $key $datatype}
    foreach {key datatype} {scientific_sweep_axes dictionary scientific_sweep_enabled identifier scientific_sweep_case identifier scientific_sweep_workers identifier scientific_sweep_fail_fast identifier} {dict set result section properties $key $datatype}
    foreach key {scientific_probe_diagram scientific_probe_plot scientific_probe_mode scientific_probe_ac_form} {dict set result section properties $key identifier}
    foreach key {scientific_netlist scientific_netlist_diagram scientific_netlist_action} {dict set result section properties $key identifier}
    foreach key {plot_dataset plot_x plot_y plot_probe plot_x_scale plot_y_scale} {dict set result section properties $key identifier}
    foreach key {plot_series plot_series_label plot_series_axis plot_series_enabled plot_panel plot_panel_title plot_series_target plot_series_status} {dict set result section properties $key identifier}
    dict set result section properties plot_series_commands dictionary
    foreach key {comparison_target comparison_dataset comparison_x comparison_y comparison_library comparison_entry comparison_mode comparison_normalization comparison_offset comparison_floor comparison_sources comparison_source comparison_status} {dict set result section properties $key identifier}
    dict set result section properties documents_owner choice
    dict set result section properties documents_components dictionary
    dict set result section properties comparison_commands dictionary
    dict set result section properties analysis_module string
    foreach key {analysis_dataset analysis_status analysis_candidates analysis_candidate analysis_comparison_form analysis_page} {dict set result section properties $key identifier}
    foreach key {analysis_bindings analysis_config analysis_commands} {dict set result section properties $key dictionary}
    dict set result section properties comparison_library_browser_group identifier
    dict set result section properties comparison_single_source boolean
    dict set result plot properties comparison_form identifier
    foreach key {script_library_components scientific_preview_components} {dict set result section properties $key dictionary}
    dict set result section properties transform_kind choice
    foreach key {transform_dataset transform_x transform_y transform_method transform_grid_policy transform_nonfinite transform_output transform_baseline transform_corrected transform_row transform_status transform_report transform_plot} {dict set result section properties $key identifier}
    foreach key {transform_options transform_commands} {dict set result section properties $key dictionary}
    dict set result section properties pcb_source_kind choice
    foreach key {pcb_sources pcb_status pcb_inspector} {dict set result section properties $key identifier}
    dict set result section properties pcb_commands dictionary
    foreach key {numeric_dataset numeric_expression numeric_start numeric_count numeric_output_unit numeric_x numeric_status numeric_report numeric_source numeric_statistic numeric_observed numeric_relative_floor} {dict set result section properties $key identifier}
    foreach key {numeric_variables numeric_parameters} {dict set result section properties $key dictionary}
    dict set result section properties numeric_kind choice
    dict set result section properties catalog_owner choice
    foreach key {catalog_records catalog_mode catalog_filter catalog_type catalog_providers catalog_entry_filter catalog_entry_info catalog_entry_count catalog_info catalog_capabilities catalog_entries catalog_log catalog_status catalog_count catalog_extra_action catalog_page} {dict set result section properties $key identifier}
    dict set result section properties catalog_actions dictionary
    dict set result section properties catalog_browser_group identifier
    dict set result action properties preview_operation choice
    dict set result panel properties preview_anchor choice
    foreach type {label status} {dict set result $type properties preview_context choice}
    foreach key {numeric_y numeric_query_dataset numeric_query_x numeric_query_start numeric_query_count numeric_method numeric_extrapolation numeric_real numeric_imaginary numeric_projection} {dict set result section properties $key identifier}
    foreach key {tex_source tex_pdf tex_projects tex_assets tex_diagnostics tex_log tex_status tex_info tex_source_status tex_pdf_status} {dict set result section properties $key identifier}
    dict set result section properties em_parameters dictionary
    dict set result section properties em_actions dictionary
    dict set result section properties workbench_parameters dictionary
    dict set result section properties diagnostics_owner choice
    foreach key {diagnostics_log diagnostics_records diagnostics_status diagnostics_changed} {dict set result section properties $key identifier}
    foreach key {workbench_viewport workbench_documents workbench_objects workbench_selection workbench_selection_mode workbench_unit workbench_status} {dict set result section properties $key identifier}
    foreach key {em_models em_jobs em_status em_log em_report em_output_id em_dataset em_field_plot em_profile_plot em_field_native3d} {dict set result section properties $key identifier}
    dict set result plot properties plot_form identifier
    foreach type {action label status checkbutton toggle} {
        foreach {key datatype} {icon string icon_disabled string icon_hover string icon_selected string presentation choice icon_position choice icon_size number icon_spacing number} {dict set result $type properties $key $datatype}
    }
    dict set result action properties diagram_tool list
    dict set result action properties cad_action list
    dict set result cad_sketch [dict create label {Exact editable Sketch in 3D context} api_id NATIVE2D_API_v1 api_version 1 owner core/tcl/native_cad_sketch_v1.tcl properties {title string working_unit string plane dictionary presentation choice} events {changed selection} status AVAILABLE]
    dict set result action properties raster_tool list
    dict set result action properties raster_command list
    dict set result action properties plot_navigation_target identifier
    dict set result section properties viewport_anchor dictionary
    dict set result section properties annotation_fields dictionary
    foreach type {command_toolbar menu context_menu} {dict set result $type properties command_icons dictionary}
    dict set result context_menu properties semantic_viewport identifier
    dict set result context_menu properties semantic_rules dictionary
    dict set result context_menu properties cad_context identifier
    foreach type {field toggle choice dataset_selector entry combobox checkbutton list table} {dict set result $type properties change_action identifier}
    dict set result native3d [dict create label {Native3D embedded viewport} api_id NATIVE_3D_GUI_HOST_API_v2 api_version 2 owner core/tcl/native3d_gui_host_v2.tcl properties {title string width number height number projection choice camera_position string camera_target string camera_up string axes_world boolean navigation_cube_visible boolean lighting_ambient number background_rgb string compact_chrome boolean direct_presentation boolean demo boolean model_provider string model_actions list} events {ready view_changed selected error source_changed released} status AVAILABLE]
    dict set result editable3d [dict create label {Native3D canonical geometry editor} api_id WORKBENCH_3D_API_v1 api_version 1 owner plugins/modules/viewer.3d_workbench/api/workbench_3d_api_v1.tcl properties {title string} events {ready selected view_changed error released} status AVAILABLE]
    foreach {type owner} {native2d core/tcl/native2d_viewport_curve_source.tcl plot plugins/modules/plot.dataset/api/plot_dataset_api_v4.tcl menu core/tcl/configuration_viewer_commands.tcl help app/gui/documentation_module_window.tcl workspace core/tcl/session_workspace_api_v1.tcl history core/tcl/scientific_recipe_history.tcl} {dict set result $type owner $owner}
    dict for {type descriptor} $result {
        switch -- $type {
            menu {set parents menubar}
            context_menu {set parents canvas}
            command_toolbar {set parents {toolbar panel section}}
            help {set parents {toolbar footer}}
            workspace - history {set parents footer}
            tab {set parents tabs}
            default {set parents {toolbar inspector canvas footer panel section splitter tab}}
        }
        dict set descriptor supported_parents $parents
        dict set descriptor construction [expr {[dict exists [uiFieldComponentCapabilities] $type] ? {::GX::uiFieldComponentCreate} : {::GX::viewerGuiDesignCompose}}]
        dict set descriptor callback_signature [expr {$type eq {action} ? {window action -> status} : {CORE event -> component ID and redacted detail}}]
        dict set descriptor limitations [expr {$type in {native2d plot} ? {Empty until an explicit public scientific source binding; display is not scientific authority.} : ($type in {history workspace} ? {Requires a current Session; saved state uses existing Workspace/History owners.} : ($type eq {table} ? {Read-only bounded pages; no Worksheet formulas or editing.} : {Only declared properties and events are supported.}))}]
        if {[info exists ::GX::ComponentDemo::specs]&&[dict exists $::GX::ComponentDemo::specs $type]} {dict set descriptor demo [dict create api_id VIEWER_COMPONENT_DEMO_API_v1 fixture_version 1 provenance demo_fixture]}
        dict set result $type $descriptor
    }
    return $result
}
# One logical reserved presentation command has one optional declared Plot.
# Menus/key bindings invoke that same command ID; no widget path is authored.
proc ::GX::_viewerGuiPlotNavigationTargets {design} {
    set definitions {};set targets {};set untargeted {}
    foreach component [dict get $design components] {dict set definitions [dict get $component id] [dict get $component type]}
    foreach component [dict get $design components] {
        set properties [dict get $component properties];set type [dict get $component type]
        if {![dict exists $properties plot_navigation_target]} {
            if {$type eq {action} && [dict get $properties action] in {fit zoom_in zoom_out}} {lappend untargeted [dict get $properties action]}
            continue
        }
        if {$type ne {action} || [dict get $properties action] ni {fit zoom_in zoom_out}} {error {Plot navigation targets belong only to reserved Fit/Zoom actions}}
        set action [dict get $properties action];set target [dict get $properties plot_navigation_target]
        # Existing reserved handlers can be spelled unbound: the host already
        # owns their presentation dispatch. A mutating callback is not admitted.
        if {![dict exists $design handlers $action] || [dict get $design handlers $action effect] ni {unbound presentation}} {error {Targeted Plot navigation requires a reserved presentation handler}}
        if {![regexp {^[a-z][a-z0-9_]*$} $target] || ![dict exists $definitions $target] || [dict get $definitions $target] ne {plot}} {error {Plot navigation target must name a declared Plot component}}
        if {![dict exists $design requirements PLOT_DATASET_API_v4] || [dict get $design requirements PLOT_DATASET_API_v4]!=4} {error {Targeted Plot navigation requires PLOT_DATASET_API_v4@4}}
        foreach key {component_visibility diagram_tool raster_tool raster_command} {if {[dict exists $properties $key]} {error {Targeted Plot navigation cannot share another action owner}}}
        if {[dict exists $targets $action] && [dict get $targets $action] ne $target} {error {One Plot navigation command cannot address different components}}
        dict set targets $action $target
    }
    foreach action $untargeted {if {[dict exists $targets $action]} {error {Duplicate Plot navigation actions must declare the same target}}}
    return $targets
}
proc ::GX::viewerGuiDesignAction {window id} {
    set pcbAction [_viewerGuiPCBAction $window $id]
    if {$pcbAction ne {} && [lindex $pcbAction 1] in {cancel inspect}} {
        if {[catch {_viewerGuiPCBCommand $window {*}$pcbAction} result]} {return [dict create status failed message $result]}
        return $result
    }
    set transformAction [_viewerGuiTransformAction $window $id]
    # Only owned stop/inspection bypass current-source admission. This never
    # invokes authored C++ or creates a new Transform after a Session switch.
    if {$transformAction ne {} && [lindex $transformAction 1] in {cancel inspect}} {
        if {[catch {viewerGuiDesignTransform $window {*}$transformAction} result]} {return [dict create status failed message $result]}
        return $result
    }
    if {![viewerGuiDesignGuard $window]} {return [dict create status rejected message {Viewer belongs to a previous Session.}]}
    set instance [dict get $::GX::ViewerGui::instances $window]
    set incarnation [winfo id $window]
    if {[dict get $instance mode] eq {demo}} {return [viewerGuiDemoAction $window $id]}
    set correlation [viewerGuiTraceEmit $window $id invoke [dict create status started]]
    set started [clock microseconds]
    set status not_connected
    set statusMessage {}
    set navigate 0
    if {$id in {undo redo} && [dict exists $::GX::ScientificHistory::viewers $window]} {
        set record [scientificHistoryViewerSummary $window]
        set navigate [expr {$id eq {undo} ? [dict get $record cursor]>0 : [dict get $record cursor]<[llength [dict get $record steps]]}]
    }
    try {
        if {$pcbAction ne {}} {
            set result [_viewerGuiPCBCommand $window {*}$pcbAction]
            set status [dict get $result status]
            set statusMessage [datasetPublicationV2DictDefault $result message {}]
        } elseif {$transformAction ne {}} {
            set result [viewerGuiDesignTransform $window {*}$transformAction]
            set status [dict get $result status]
            set statusMessage [datasetPublicationV2DictDefault $result message {}]
        } elseif {[dict exists [viewerGuiDesignDiagramToolBindings [dict get $instance design]] $id]} {
            lassign [dict get [viewerGuiDesignDiagramToolBindings [dict get $instance design]] $id] target tool
            viewerGuiDesignDiagramCommand $window $target tool $tool
            set status completed
        } elseif {[dict exists [viewerGuiDesignRasterToolBindings [dict get $instance design]] $id]} {
            viewerGuiDesignRasterTool $window {*}[dict get [viewerGuiDesignRasterToolBindings [dict get $instance design]] $id]
            set status completed
        } elseif {[dict exists [viewerGuiDesignRasterCommandBindings [dict get $instance design]] $id]} {
            viewerGuiDesignRasterCommand $window {*}[dict get [viewerGuiDesignRasterCommandBindings [dict get $instance design]] $id]
            set status completed
        } elseif {$navigate} {scientificHistoryViewerNavigate $window $id;set status completed} elseif {[set seriesAction [_viewerGuiPlotSeriesAction $window $id]] ne {}} {
            viewerGuiDesignPlotSeries $window {*}$seriesAction;set status completed
        } elseif {[set netlistForm [_viewerGuiScientificNetlistAction $window $id]] ne {}} {
            viewerGuiDesignScientificNetlist $window $netlistForm;set status completed
        } elseif {[dict exists [viewerGuiDesignVisibilityCommands [dict get $instance design]] $id]} {
            set target [dict get [viewerGuiDesignVisibilityCommands [dict get $instance design]] $id]
            viewerGuiDesignComponentVisible $window $target [expr {![viewerGuiDesignComponentVisibleGet $window $target]}]
            if {[dict exists $::GX::ScientificHistory::viewers $window]} {scientificHistoryViewerRecordOperation $window "Toggle pane $target"}
            set status completed
        } elseif {$id in {fit zoom_in zoom_out} && ![_viewerGuiMarkdownZoomHandler $instance $id]} {
            set navigationTargets [_viewerGuiPlotNavigationTargets [dict get $instance design]]
            set navigationTarget [datasetPublicationV2DictDefault $navigationTargets $id {}]
            dict for {component widget} [dict get $instance widgets] {
                if {$navigationTarget ne {} && $component ne $navigationTarget} continue
                if {[winfo exists $widget.curve] && ![catch {native2DViewportCurveDescribe $widget.curve}]} {
                    set op [expr {$id eq {fit} ? {fit} : {zoom}}]
                    if {$op eq {fit}} {native2DViewportCurveNavigate $widget.curve fit} else {native2DViewportCurveNavigate $widget.curve zoom [expr {$id eq {zoom_in} ? 0.8 : 1.25}] [expr {[winfo width $widget.curve]/2}] [expr {[winfo height $widget.curve]/2}]}
                    set status completed
                }
                if {[dict exists $instance demo_bindings $component]} {
                    set fixture [dict get $instance demo_bindings $component fixture]
                    set temporary [dict get $instance demo_bindings $component widget]
                    if {$fixture eq {native2d}} {
                        if {$id eq {fit}} {native2DTemporaryDisplayNavigate $temporary fit} else {native2DTemporaryDisplayNavigate $temporary zoom [expr {$id eq {zoom_in}?1.25:0.8}] [expr {[winfo width $temporary]/2}] [expr {[winfo height $temporary]/2}]}
                    } elseif {$fixture eq {plot}} {nativePlotDisplayView $widget.plot [expr {$id eq {fit}?{fit}:{zoom}}] [expr {$id eq {zoom_in}?1.25:0.8}]}
                    set status completed
                }
                if {[dict exists $instance native3d $component]} {
                    set h [dict get $instance native3d $component]
                    if {$id eq {fit}} {native3DViewportCommand $h preset fit_scene} else {native3DViewportNavigate $h zoom [expr {$id eq {zoom_in}?-1:1}] 0}
                    set status completed
                }
                if {[winfo exists $widget.plot]&&![dict exists $instance demo_bindings $component]} {
                    if {$id eq {fit}} {::GX::PlotDatasetAPIv4::widgetView $widget.plot fit} else {
                        foreach panel [dict get $instance bindings $component spec panels] {::GX::PlotDatasetAPIv4::widgetView $widget.plot zoom [dict get $panel id] [expr {$id eq {zoom_in} ? 1.25 : 0.8}] .5 .5}
                    }
                    set status completed
                }
            }
        } elseif {[dict get $instance mode] eq {runtime} && [dict exists $instance handlers $id]} {
            set command [dict get $instance handlers $id]
            if {![catch {dict get $command command} prefix]} {set command $prefix}
            if {![llength [info commands [lindex $command 0]]]} {error "Handler '$id' is not connected."}
            set result [uplevel #0 [list {*}$command $window $id]]
            set status [datasetPublicationV2DictDefault $result status completed]
            set statusMessage [datasetPublicationV2DictDefault $result message {}]
        }
    } on error {message options} {
        if {![winfo exists $window] || [winfo id $window] ne $incarnation || ![dict exists $::GX::ViewerGui::instances $window]} {return [dict create status failed message $message window_closed 1]}
        viewerGuiTraceEmit $window $id result [dict create status failed message $message elapsed_us [expr {[clock microseconds]-$started}]] $correlation
        set statusWidget [dict get $instance slots status]
        if {[winfo exists $statusWidget]} {$statusWidget configure -text $message}
        return [dict create status failed message $message]
    }
    set display [expr {$status eq {not_connected} ? "Action '$id': not connected" : "Action '$id': $status"}]
    if {$statusMessage ne {}} {append display ": $statusMessage"}
    set receipt [dict create status $status]
    if {$statusMessage ne {}} {dict set receipt message $statusMessage}
    if {![winfo exists $window] || [winfo id $window] ne $incarnation || ![dict exists $::GX::ViewerGui::instances $window]} {dict set receipt window_closed 1;return $receipt}
    set statusWidget [dict get $instance slots status]
    if {[winfo exists $statusWidget]} {$statusWidget configure -text $display}
    viewerGuiTraceEmit $window $id result [dict merge $receipt [dict create elapsed_us [expr {[clock microseconds]-$started}]]] $correlation
    return $receipt
}
proc ::GX::viewerGuiDesignActionEnabled {window id} {
    set comparison [_viewerComparisonPlotActionEnabled $window $id]
    if {$comparison ne {}} {return $comparison}
    set pcb [_viewerGuiPCBActionEnabled $window $id]
    if {$pcb ne {}} {return $pcb}
    set transform [_viewerGuiTransformActionEnabled $window $id]
    if {$transform ne {}} {return $transform}
    if {![viewerGuiDesignGuard $window]} {return 0}
    set extension [_viewerGuiExtensionViewerCall $window action_enabled $id]
    if {$extension ne {} && !$extension} {return 0}
    set uml [_viewerGuiUmlActionEnabled $window $id]
    if {$uml ne {}} {return $uml}
    set instance [dict get $::GX::ViewerGui::instances $window]
    set anchored [_viewerGuiAnchoredActionEnabled $window $id]
    if {$anchored ne {}} {
        if {[dict exists $instance design handlers $id available] && ![dict get $instance design handlers $id available]} {return 0}
        return $anchored
    }
    set catalog [_viewerGuiCatalogActionEnabled $window $id]
    if {$catalog ne {}} {
        if {[dict exists $instance design handlers $id available] && ![dict get $instance design handlers $id available]} {return 0}
        return $catalog
    }
    set electromagnetic [_viewerGuiEMActionEnabled $window $id]
    if {$electromagnetic ne {}} {
        if {[dict exists $instance design handlers $id available] && ![dict get $instance design handlers $id available]} {return 0}
        return $electromagnetic
    }
    if {[dict exists $instance design handlers $id available]} {return [dict get $instance design handlers $id available]}
    if {$id in {undo redo}} {
        if {![dict exists $::GX::ScientificHistory::viewers $window]} {return 0}
        set record [scientificHistoryViewerSummary $window]
        return [expr {$id eq {undo} ? [dict get $record cursor]>0 : [dict get $record cursor]<[llength [dict get $record steps]]}]
    }
    if {$id in {fit zoom_in zoom_out}} {
        if {[_viewerGuiMarkdownZoomHandler $instance $id]} {return 1}
        if {[dict exists $instance demo_bindings]&&[dict size [dict get $instance demo_bindings]]} {return 1}
        if {[dict exists $instance native3d]} {dict for {component h} [dict get $instance native3d] {if {[dict get [native3DViewportInspect $h] status] eq {ready}} {return 1}}}
        dict for {component binding} [dict get $instance bindings] {
            set widget [dict get $instance widgets $component]
            if {[dict get $binding kind] eq {native2d} && [winfo exists $widget.curve] && ![catch {native2DViewportCurveDescribe $widget.curve} state] && [dict get $state status] eq {ready}} {return 1}
            if {[dict get $binding kind] eq {plot} && [winfo exists $widget.plot]} {return 1}
        }
        return 0
    }
    if {[dict get $instance mode] eq {runtime} && [dict exists $instance handlers $id]} {
        set handler [dict get $instance handlers $id]
        if {![catch {dict get $handler enabled} callback]} {return [uplevel #0 [list {*}$callback $window $id]]}
    }
    return 1
}
proc ::GX::_viewerGuiPlotViewState axes {
    # Native receipts also contain pixel rectangles and device tick positions.
    # Those depend on tab visibility/window size, not the saved scientific view.
    set view {}
    foreach axis $axes {
        set item {}
        foreach key {panel_id axis limits scale direction} {dict set item $key [dict get $axis $key]}
        lappend view $item
    }
    return $view
}
proc ::GX::viewerGuiDesignCapture {window {validateCustom 1}} {
    if {[llength [info commands ::GX::comparisonPlotApiInfo]] && [llength [info commands ::GX::_viewerGuiComparisonCapture]]} {_viewerGuiComparisonCapture $window}
    _viewerGuiMarkdownCapture $window
    _viewerDocumentsCapture $window
    _viewerCanvasCapture $window
    _viewerGuiScriptLibraryWorkspaceCapture $window
    set bindings [dict get $::GX::ViewerGui::instances $window bindings]
    dict for {id binding} $bindings {
        if {[dict get $binding kind] eq {raster}} {dict set bindings $id [_viewerGuiRasterCapture $window $id $binding]}
        if {[dict get $binding kind] eq {diagram}} {
            set widget [dict get $::GX::ViewerGui::instances $window widgets $id].diagram
            if {[dict exists $::GX::Native2DDiagram::viewports $widget]} {
                set token [dict get $::GX::Native2DDiagram::viewports $widget projection scene_token]
                dict set bindings $id view_state [dict get [native2DGeometryCall $token view_state {}] view_state]
            }
        }
        if {[dict get $binding kind] eq {plot}} {
            # A restored, not-yet-mapped widget may still have no live axes.
            # Normalize its retained view too: pixels/tick positions are never
            # a durable scientific view, including during this first frame.
            if {[dict exists $binding view_axes]} {dict set bindings $id view_axes [_viewerGuiPlotViewState [dict get $binding view_axes]]}
            set widget [dict get $::GX::ViewerGui::instances $window widgets $id].plot
            if {[winfo exists $widget]} {
                set receipt [::GX::PlotDatasetAPIv4::widgetReceipt $widget]
                if {[dict exists $receipt axes]} {dict set bindings $id view_axes [_viewerGuiPlotViewState [dict get $receipt axes]]}
            }
        }
    }
    set choices [_viewerGuiEMCapturedChoices $window [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] choice_options {}]]
    set visibility [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] component_visibility {}]
    set visibility [_viewerGuiExtensionViewerCall $window capture_visibility $visibility]
    set state [dict create schema gxtxt.viewer_interface_state.v1 values [_viewerGuiAnchoredCaptureValues $window] bindings $bindings choices $choices visibility $visibility domain_state [viewerGuiDesignContextGet $window] gui_properties [dict create geometry [wm geometry $window]]]
    if {[dict exists $::GX::ViewerGui::instances $window cpp_workspace_state]} {dict set state custom_state [dict get $::GX::ViewerGui::instances $window cpp_workspace_state]}
    set hooks [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] workspace_hooks {}]
    if {[dict exists $hooks capture]} {set custom [uplevel #0 [list {*}[dict get $hooks capture] $window]];if {$validateCustom && [dict exists $hooks validate]} {uplevel #0 [list {*}[dict get $hooks validate] $custom]};dict set state custom_state $custom}
    return $state
}
proc ::GX::viewerGuiDesignComponent {window id} {
    foreach component [dict get $::GX::ViewerGui::instances $window design components] {if {[dict get $component id] eq $id} {return $component}}
    error "Unknown Viewer component '$id'."
}
# Shared constructor for normal and semantic-panel component mounting. A panel
# changes the disposable parent, never the declared field's owner or contract.
proc ::GX::_viewerGuiDesignUIFieldMount {window component widget mode context {callback {}}} {
    set id [dict get $component id];set type [dict get $component type];set p [dict get $component properties]
    if {[dict exists $::GX::ViewerGui::instances $window widgets $id]} {_viewerGuiPCBComponentReplacing $window $id}
    if {$callback eq {}} {
        set callback [list ::GX::viewerGuiDesignFieldChanged $window $id]
        if {$type eq {action}} {set callback [list ::GX::viewerCommandInvoke $window [dict get $p action]]}
    }
    set componentContext {}
    if {$mode eq {demo} && $type eq {dataset_selector}} {set componentContext {demo_choices {{Synthetic sensor A} {Synthetic sensor B} {Synthetic calibration}}}}
    uiFieldComponentCreate $widget $type $p ::GX::ViewerGui::values($window,$id) $callback $componentContext
    if {$type eq {table} && [dict exists $p change_action]} {
        bind [uiFieldComponentTableWidget $widget] <<TreeviewSelect>> [list ::GX::viewerGuiDesignFieldChanged $window $id]
    }
    _viewerGuiPCBComponentMounted $window $id $widget
    if {$type eq {dataset_selector} && [dict exists $context dataset_id] && [dict get $context dataset_id] in [$widget.entry cget -values]} {set ::GX::ViewerGui::values($window,$id) [dict get $context dataset_id]}
    return $widget
}
proc ::GX::_viewerGuiDesignTraceMount {window id widget} {
    set tag GXGuiComponent$window.$id
    bind $tag <Button-1> [list ::GX::viewerGuiTraceEmit $window $id selected {status selected}]
    bind $tag <FocusIn> [list ::GX::viewerGuiTraceEmit $window $id selected {status selected}]
    foreach target [list $widget $widget.entry $widget.caption $widget.reset $widget.swatch] {
        if {[winfo exists $target]} {bindtags $target [linsert [bindtags $target] 0 $tag]}
    }
}
proc ::GX::_viewerGuiWorkspaceSnapshotChanged {before after} {
    # Use the existing native History patch's top-level dictionary semantics.
    if {[lsort [dict keys $before]] ne [lsort [dict keys $after]]} {return 1}
    dict for {key value} $after {if {[dict get $before $key] ne $value} {return 1}}
    return 0
}
# A sweep can receive its Jobs and default selection without a field edit.
# Compare the persistent form state before pairing it with a History cursor.
proc ::GX::_viewerGuiWorkspaceSweepProjection {window snapshot} {
    set campaigns [datasetPublicationV2DictDefault [dict get $snapshot domain_state] scientific_campaigns {}]
    set domain {};set values {};set choices {}
    if {[dict size $campaigns]} {dict set domain scientific_campaigns $campaigns}
    foreach form [dict keys $campaigns] {
        if {[dict exists $snapshot domain_state scientific_jobs $form]} {
            dict set domain scientific_jobs $form [dict get $snapshot domain_state scientific_jobs $form]
        }
        set selector [dict get [viewerGuiDesignComponent $window $form] properties scientific_sweep_case]
        if {[dict exists $snapshot values $selector]} {dict set values $selector [dict get $snapshot values $selector]}
        if {[dict exists $snapshot choices $selector]} {dict set choices $selector [dict get $snapshot choices $selector]}
    }
    return [dict create domain_state $domain values $values choices $choices]
}
proc ::GX::_viewerGuiWorkspaceRecordSweep {window checkpoint snapshot} {
    if {![dict exists $checkpoint domain_state scientific_campaigns] && ![dict exists $snapshot domain_state scientific_campaigns]} {return 0}
    set before [_viewerGuiWorkspaceSweepProjection $window $checkpoint]
    set after [_viewerGuiWorkspaceSweepProjection $window $snapshot]
    if {$before eq $after} {return 0}
    set design [dict get $::GX::ViewerGui::instances $window design]
    if {[workspaceNative typed_equal [viewerGuiWorkspaceEncode $before $design] [viewerGuiWorkspaceEncode $after $design]]} {return 0}
    if {![scientificHistoryViewerPrepareEdit $window]} {error {Workspace save cancelled; the current sweep and History are retained}}
    scientificHistoryViewerRecordOperation $window {Save physical sweep state} $snapshot
    return 1
}
proc ::GX::_viewerGuiWorkspaceInputsChanged {window before after} {
    if {[lsort [dict keys $before]] ne [lsort [dict keys $after]]} {return 1}
    set changed 0
    dict for {id value} $after {
        set previous [dict get $before $id]
        set component [viewerGuiDesignComponent $window $id]
        set properties [dict get $component properties]
        set datatype [datasetPublicationV2DictDefault $properties datatype {}]
        if {[dict get $component type] in {field toggle choice combobox checkbutton} && $datatype in {double number}} {
            # Undo can restore an integer spelling of a declared double. Use
            # the original input owner for both representations and bounds;
            # never coerce arbitrary string controls or scientific snapshots.
            set descriptor [dict create type $datatype]
            foreach key {min max} {if {[dict exists $properties $key]} {dict set descriptor $key [dict get $properties $key]}}
            set previous [uiFieldNormalize $descriptor $previous]
            set value [uiFieldNormalize $descriptor $value]
        }
        if {$previous ne $value} {set changed 1}
    }
    return $changed
}
# Draft content is independent of the editor's transient cursor and viewport.
# The existing typed Workspace codec validates text, assets and baseline records.
proc ::GX::_viewerGuiMarkdownContentEqual {left right} {
    if {$left eq $right} {return 1}
    foreach name {left right} {
        set contents {}
        dict for {component draft} [set $name] {
            dict set contents $component [dict remove $draft view zoom selection splitters cursor yview xview]
        }
        set $name [_viewerWorkspaceMarkdownEncode $contents]
    }
    return [workspaceNative typed_equal $left $right]
}
proc ::GX::_viewerGuiWorkspaceInitialProjection {window token id stamp nativeState} {
    # Only Compose supplies this prefix, after the ordinary validated Restore.
    # A History recovery dialog can yield: recheck the exact original context.
    if {![viewerGuiDesignGuard $window] || [interactiveDocumentSessionToken] ne $token ||
        [dict get $::GX::ViewerGui::instances $window workspace_id] ne $id ||
        [dict get $::GX::ViewerGui::instances $window workspace_stamp] ne $stamp} {error {Workspace changed during History adoption; reopen it}}
    set item [sessionWorkspaceGet $id]
    if {[list [dict get $item generation] [dict get $item revision] [dict get $item sha256]] ne $stamp} {error {Workspace changed during History adoption; reopen it}}
    set projection [viewerGuiDesignCapture $window]
    # Older saves captured local Markdown edits in the Document while keeping
    # the previous History checkpoint. Adopt the already-restored editor only
    # for the exact saved Document. The History owner checks journal selection
    # separately and restores a chosen recovery journal in full.
    set saved [dict get $item payload]
    if {[dict exists $saved domain_state markdown_drafts] &&
        [dict exists $projection domain_state markdown_drafts]} {
        set drafts [dict get $projection domain_state markdown_drafts]
        set hasHistoryDrafts [dict exists $nativeState domain_state markdown_drafts]
        if {(!$hasHistoryDrafts || [lsort [dict keys [dict get $nativeState domain_state markdown_drafts]]] eq [lsort [dict keys $drafts]]) &&
            [_viewerGuiMarkdownContentEqual [dict get $saved domain_state markdown_drafts] $drafts]} {
            dict set nativeState domain_state markdown_drafts $drafts
        }
    }
    # Controls/geometry and source-admitted C++ presentation state can be newer
    # than an old unrecorded History snapshot. Scientific bindings/domain data
    # and the C++ source/callback identities must still agree exactly.
    foreach variable {projection nativeState} {
        set value [dict remove [set $variable] values gui_properties]
        if {[dict exists $value domain_state restricted_cpp]} {
            dict set value domain_state restricted_cpp [dict remove [dict get $value domain_state restricted_cpp] state]
        }
        # Comparison's original Restore treats an absent forms map as empty;
        # its Capture can add that empty map after this old snapshot was saved.
        if {[dict exists $value domain_state comparison_forms] && [dict get $value domain_state comparison_forms] eq {}} {dict unset value domain_state comparison_forms}
        set $variable $value
    }
    return [expr {![_viewerGuiWorkspaceSnapshotChanged $nativeState $projection]}]
}
proc ::GX::_viewerGuiTableContextsMount {window} {
    set instance [dict get $::GX::ViewerGui::instances $window]
    foreach component [dict get $instance design components] {
        set properties [dict get $component properties]
        if {[dict get $component type] ne {table} || ![dict exists $properties context_actions]} continue
        set actions [dict get $properties context_actions]
        if {![llength $actions]} continue
        set widget [dict get $instance widgets [dict get $component id]]
        set table [uiFieldComponentTableWidget $widget]
        set menu $table.rowContext
        menu $menu -tearoff 0
        viewerCommandMenuBatchBegin $window
        try {
            foreach id $actions {
                if {$id eq {-}} {$menu add separator} else {viewerCommandMenuAdd $window $menu $id}
            }
        } finally {viewerCommandMenuBatchEnd $window}
        bind $table <Button-3> +[list ::GX::_viewerGuiTableContextPost $window $table $menu %x %y]
        bind $table <Shift-F10> +[list ::GX::_viewerGuiTableContextPost $window $table $menu {} {}]
    }
}
proc ::GX::_viewerGuiTableContextPost {window table menu x y} {
    if {![viewerGuiDesignGuard $window]} return
    if {$x eq {}} {
        set row [lindex [$table selection] 0]
        if {$row eq {}} return
        set bounds [$table bbox $row]
        if {[llength $bounds]!=4} return
        lassign $bounds x y width height
        incr y $height
    } else {
        if {[$table identify region $x $y] ni {cell tree}} return
        set row [$table identify item $x $y]
        if {$row eq {}} return
        $table selection set $row
        $table focus $row
        focus $table
    }
    viewerCommandMenusRefresh $window
    uiMenuPopup $menu [expr {[winfo rootx $table]+$x}] [expr {[winfo rooty $table]+$y}]
}
proc ::GX::viewerGuiDesignCompose {design window module provider {mode preview} {handlers {}} {context {}}} {
    set design [viewerGuiDesignValidate $design]
    if {$mode ni {preview runtime demo}} {error {Choose preview, demo or runtime mode.}}
    if {$mode eq {demo} && $handlers ne {}} {error {Synthetic demonstrations cannot connect domain handlers}}
    if {$mode eq {demo} && [_viewerGuiPlotNavigationTargets $design] ne {}} {error {Targeted Plot navigation is unavailable in synthetic demo mode}}
    set workspaceName {}
    if {[dict exists $context workspace_name]} {
        if {[datasetPublicationV2DictDefault $context workspace_id {}] ne {new}} {error {A Workspace name belongs only to a new Workspace}}
        set workspaceName [_workspaceName [dict get $context workspace_name]]
    }
    set catalog [dict create gui_inspect [dict create label {Inspect interface}]]
    set commands [dict create gui_inspect [dict create command [list ::GX::viewerGuiRuntimeInspect $window]]]
    set menus {};set history 0;set historyPresentation full;set workspace 0;set help 0;set toolbarHelp 0;set regions {canvas}
    dict for {id contract} [dict get $design handlers] {
        dict set catalog $id [dict create label [datasetPublicationV2DictDefault $contract label [string totitle [string map {_ { }} $id]]] default [datasetPublicationV2DictDefault $contract default {}]]
        dict set commands $id [dict create command [list ::GX::viewerGuiDesignAction $window $id] enabled [list ::GX::viewerGuiDesignActionEnabled $window $id]]
        if {[dict exists [viewerGuiDesignVisibilityCommands $design 1] $id]} {dict set commands $id checked [list ::GX::viewerGuiDesignVisibilityChecked $window $id]}
    }
    dict for {id pair} [viewerGuiDesignDiagramToolBindings $design] {
        dict set commands $id checked [list ::GX::viewerGuiDesignDiagramToolChecked $window {*}$pair]
    }
    dict for {id pair} [viewerGuiDesignRasterToolBindings $design] {
        dict set commands $id checked [list ::GX::viewerGuiDesignRasterToolChecked $window {*}$pair]
    }
    dict for {id pair} [_viewerDocumentsCommandBindings $design] {
        lassign $pair form operation
        dict set commands $id enabled [list ::GX::_viewerDocumentsCommandEnabled $window $form $operation $id]
        if {$operation in {roi pan}} {dict set commands $id checked [list ::GX::_viewerDocumentsCommandChecked $window $form $operation]}
    }
    foreach component [dict get $design components] {
        set properties [dict get $component properties];set type [dict get $component type]
        if {$type eq {action}} {
            set id [dict get $properties action]
            dict set catalog $id [dict create label [dict get $properties label] default [datasetPublicationV2DictDefault $properties shortcut {}]]
            if {[dict exists $properties cad_action]} {
                foreach state {enabled checked} {dict set commands $id $state [list ::GX::_viewerGuiCadBindingState $window [dict get $properties cad_action] $state]}
            }
        } elseif {$type eq {menu}} {lappend menus $properties} elseif {$type eq {history}} {set history 1;set historyPresentation [datasetPublicationV2DictDefault $properties presentation full]} elseif {$type eq {workspace}} {set workspace 1} elseif {$type eq {help}} {
            set help 1
            set toolbarHelp [expr {[dict get $component parent] eq {toolbar}}]
            if {$toolbarHelp} {lappend regions toolbar}
            if {!$toolbarHelp && $mode ne {demo} &&
                [datasetPublicationV2DictDefault $properties alignment standard] eq {end} &&
                [tk windowingsystem] eq {x11}} {
                option add *[string trimleft $window .]*Menu.useMotifHelp true widgetDefault
            }
        }
        # Embedded services report actionable diagnostics through the existing
        # shell status when no catalog status component is declared. A minimal
        # compatible Viewer must not need to author its own footer to see them.
        if {$type eq {library_browser} && $mode eq {runtime}} {lappend regions footer}
        set parent [datasetPublicationV2DictDefault [dict get $component layout] slot [dict get $component parent]]
        if {$parent in {toolbar inspector footer} && ![datasetPublicationV2DictDefault $properties menu_only 0] && ($type ni {menu context_menu workspace help}||$mode eq {demo}) && !($type eq {history} && $historyPresentation eq {commands})} {lappend regions $parent}
    }
    # History is a declared CORE component. Older generated sources need no
    # handwritten Undo handlers to receive the shared actions and shortcuts.
    if {$history} {
        foreach {action shortcut} {undo Ctrl+z redo Ctrl+y} {
            if {![dict exists $catalog $action]} {
                # Explicit design commands own their declared keys. Keep the
                # archive command available without injecting a competing
                # default; the original catalog still rejects authored clashes.
                dict for {declared descriptor} $catalog {
                    set key [viewerShortcutNormalize [datasetPublicationV2DictDefault $descriptor default {}] [datasetPublicationV2DictDefault $descriptor clipboard_operation {}]]
                    if {$key eq $shortcut} {set shortcut {};break}
                }
                dict set catalog $action [dict create label [string totitle $action] default $shortcut]
                dict set commands $action [dict create command [list ::GX::scientificHistoryViewerNavigate $window $action] enabled [list ::GX::viewerGuiDesignHistoryEnabled $window $action]]
            }
        }
    }
    set commandCatalog [datasetPublicationV2DictDefault $context command_catalog $module.$provider.design_commands]
    set shortcutKey design_shortcuts_[format %08x [zlib crc32 [list [dict get $design module_id] [dict get $design provider_id]]]]
    viewerCommandCatalogRegister $commandCatalog $catalog {} $shortcutKey $module
    set manifest [dict create schema gxtxt.viewer_gui_manifest.v1 viewer_id $module provider_id $provider command_catalog $commandCatalog window $window title [dict get $design title] handlers $commands menus $menus geometry [dict get $design geometry] toolbar_mode declarative help [expr {$help && !$toolbarHelp && $mode ne {demo}}]]
    foreach component [dict get $design components] {if {[dict get $component type] eq {context_menu}} {dict set manifest context_actions [dict get $component properties actions]}}
    foreach option {inspector_width inspector_side} {
        if {[dict exists $design shell $option]} {dict set manifest $option [dict get $design shell $option]}
    }
    if {$mode eq {demo}} {set history 0;set workspace 0;set help 0;lappend regions footer}
    if {[dict exists $design shell status]} {lappend regions footer}
    set token {};if {$mode ne {demo}} {catch {set token [interactiveDocumentSessionToken]}}
    set slots [viewerGuiCompose $manifest]
    set payload {};set workspaceId [datasetPublicationV2DictDefault $context workspace_id {}]
    if {$workspace && $mode ne {demo}} {viewerGuiWorkspaceProviderEnsure $module $provider $design $mode $handlers $context}
    set stamp {}
    if {$workspaceId ni {{} new}} {set item [sessionWorkspaceGet $workspaceId];set payload [dict get $item payload];set stamp [list [dict get $item generation] [dict get $item revision] [dict get $item sha256]]} else {set workspaceId {}}
    dict set ::GX::ViewerGui::instances $window [dict create design $design actor_module $module module [dict get $design module_id] provider [dict get $design provider_id] mode $mode handlers $handlers slots $slots widgets {} token $token opened_us [clock microseconds] traces {} subscriptions {} workspace_id $workspaceId workspace_name $workspaceName workspace_stamp $stamp bindings {} restoring 0 help $help workspace_hooks [datasetPublicationV2DictDefault $context workspace_hooks {}]]
    dict set ::GX::ViewerGui::instances $window uml_operations [datasetPublicationV2DictDefault $context uml_operations {}]
    _interactiveDocumentSessionChanged
    dict set ::GX::ViewerGui::instances $window context_epoch $::GX::DocumentSessionScope::epoch
    _viewerGuiAnchoredInitialize $window
    dict set ::GX::ViewerGui::instances $window workspace_properties [expr {$workspaceId eq {}?{object {}}:[datasetPublicationV2DictDefault $item typed_properties {object {}}]}]
    dict set ::GX::ViewerGui::instances $window saved_workspace_properties [dict get $::GX::ViewerGui::instances $window workspace_properties]
    dict set ::GX::ViewerGui::instances $window workspace_geometry_pending 1
    bind $window <Destroy> +[list ::GX::viewerGuiDesignDispose $window %W]
    bind $window <Configure> +[list ::GX::_viewerGuiGeometrySchedule $window %W]
    try {
        set index 0;set widgets {};set actionWidgets {};set policies {}
        foreach component [_viewerGuiDesignParentOrder [dict get $design components]] {
            set id [dict get $component id];set type [dict get $component type];set parent [dict get $component parent];set p [dict get $component properties]
            if {$type in {menu context_menu} || ($mode ne {demo} && ($type in {workspace history} || ($type eq {help} && !$toolbarHelp))) ||
                [datasetPublicationV2DictDefault $p menu_only 0]} continue
            # A presentation slot moves a panel and its children together.
            # Its logical owner and the compiled component order are retained.
            set parent [datasetPublicationV2DictDefault [dict get $component layout] slot $parent]
            if {[dict exists $slots $parent]} {set host [dict get $slots $parent]} else {set host [dict get $widgets $parent]}
            if {$parent eq {footer}} {
                if {![winfo exists $window.footer.designed]} {ttk::frame $window.footer.designed;pack $window.footer.designed -fill x -before [dict get $slots status]}
                set host $window.footer.designed
            }
            set widget $host.$id
            set ::GX::ViewerGui::values($window,$id) [datasetPublicationV2DictDefault $p default [expr {$type in {toggle checkbutton progress} ? 0 : {}}]]
            if {$mode eq {demo}&&$type in {workspace history help}} {
                viewerGuiLifecycleDemoCreate $widget $type [list ::GX::viewerGuiDemoLifecycleEvent $window $id]
            } elseif {$type eq {help}} {
                # The documentation owner populates the native menu. The
                # Builder layout places its button alongside authored actions.
                ttk::menubutton $widget -text Help
                dict set ::GX::ViewerGui::instances $window toolbar_help $widget
                documentationBrowserAttachViewerHelp $module $provider $window
            } elseif {$mode eq {demo}&&$type eq {native2d}} {
                native2DTemporaryDisplayCreate $widget [list ::GX::viewerGuiDemoNativeEvent $window $id]
                dict set ::GX::ViewerGui::instances $window demo_bindings $id [dict create fixture native2d widget $widget provenance display_only_RAM scientific_source {}]
            } elseif {$mode eq {demo}&&$type eq {plot}} {
                ttk::frame $widget
                nativePlotDisplayCreate $widget.plot [viewerGuiDemoPlotModel] [list ::GX::viewerGuiDemoNativeEvent $window $id]
                pack $widget.plot -fill both -expand 1
                dict set ::GX::ViewerGui::instances $window demo_bindings $id [dict create fixture plot widget $widget.plot provenance display_only_RAM scientific_source {}]
            } elseif {$type eq {library_browser}} {
                # Mount all declared pages together after every component has
                # its normal shell-owned widget. C++ receives no widget paths.
                ttk::frame $widget
            } elseif {$type eq {api_catalog}} {
                apiBrowserCreate $widget [datasetPublicationV2DictDefault $p language Public] [dict create scope catalog title [datasetPublicationV2DictDefault $p title {API Catalog}] api_id [datasetPublicationV2DictDefault $p api_filter {}] provider_id [datasetPublicationV2DictDefault $p provider_filter {}] presentation [datasetPublicationV2DictDefault $p presentation full] enabled [datasetPublicationV2DictDefault $p enabled 1]]
                if {[dict exists $p surface]} {set ::GX::ApiBrowser::state($widget,surface) [dict get $p surface]}
                if {[dict exists $p query]} {set ::GX::ApiBrowser::state($widget,query) [dict get $p query]}
                bind $widget <<ApiCatalogSelection>> [list ::GX::viewerGuiTraceEmit $window $id selection_changed {status reference_selected}]
                bind $widget <<ApiCatalogManual>> [list ::GX::viewerGuiTraceEmit $window $id manual_opened {status reference_manual}]
                bind $widget <<ApiCatalogView>> [list ::GX::viewerGuiTraceEmit $window $id view_changed {status indexed_reference_view}]
            } elseif {$type eq {command_toolbar}} {
                if {$parent eq {toolbar}} {set widget $host}
                if {[dict exists $p overlay_targets]} {
                    viewerCommandToolbarCreate $window $widget [dict get $p actions] 1
                } else {
                    viewerGuiActionsMount $window $widget [dict get $p actions]
                }
            } elseif {$mode eq {demo}&&$type eq {cad_sketch}} {
                # Builder's synthetic layout demonstration must not create a
                # canonical Sketch Document or attach a scientific History.
                ttk::frame $widget
                ttk::label $widget.empty -text {CAD Sketch: use Preview in an isolated Session to edit exact geometry.} -wraplength 400
                pack $widget.empty -fill both -expand 1 -padx 12 -pady 12
                dict set ::GX::ViewerGui::instances $window demo_bindings $id [dict create fixture cad_sketch widget $widget provenance layout_only_RAM scientific_source {}]
            } elseif {$type eq {cad_sketch}} {
                ttk::frame $widget
                _viewerGuiCadSketchMount $window $id $widget $p $payload
            } elseif {$type eq {editable3d}} {
                ttk::frame $widget
                ttk::label $widget.empty -text {Open or create a canonical 3D Document.} -wraplength 400
                pack $widget.empty -fill both -expand 1 -padx 12 -pady 12
            } elseif {$type eq {native3d}} {
                set options $p;dict unset options title;dict unset options demo
                dict unset options model_provider;dict unset options model_actions
                set handle [native3DViewportCreate $widget $options]
                dict set ::GX::ViewerGui::instances $window native3d $id $handle
                foreach event {ready view_changed selected error source_changed} {native3DViewportSubscribe $handle $event [list ::GX::_viewerGuiNative3DEvent $window $id]}
                if {[datasetPublicationV2DictDefault $p demo 0]} {native3DViewportBind $handle {kind demo};dict set ::GX::ViewerGui::instances $window demo_bindings $id [dict create fixture native3d widget $widget provenance display_only_RAM scientific_source {}]}
            } elseif {$type eq {document}} {
                if {[datasetPublicationV2DictDefault $p kind {}] ni {html pdf code table tex markdown uml}} {error {Unsupported canonical document kind}}
                ttk::frame $widget
                ttk::label $widget.empty -text {Select a compatible canonical Dataset, then Open.} -wraplength 500
                pack $widget.empty -fill both -expand 1 -padx 12 -pady 12
            } elseif {$type in {native2d plot}} {
                ttk::frame $widget
                # Empty is genuinely empty. Scientific sources are loaded only
                # through an explicit source/Plot binding operation below.
                if {$type ne {plot} || [datasetPublicationV2DictDefault $p empty_style canvas] ne {blank}} {canvas $widget.empty -background white -highlightthickness 0 -width 500 -height 350;pack $widget.empty -fill both -expand 1}
            } else {
                _viewerGuiDesignUIFieldMount $window $component $widget $mode $context
            }
            if {[dict exists $p icon]&&[dict get $p icon] ne {}} {uiFieldIconApply $widget $p [dict get $design icons [dict get $p icon]] [dict get $design icons]}
            dict set widgets $id $widget
            if {$type eq {document} && [dict get $p kind] in {markdown uml}} {_viewerGuiMarkdownMount $window $id $widget [datasetPublicationV2DictDefault $context dataset_id {}]}
            if {$type eq {action}} {
                dict lappend actionWidgets [dict get $p action] $widget
                # Apply the pure declared extension veto before layout or a later
                # constructor can yield; the command owner handles re-enable.
                set extension [_viewerGuiExtensionViewerCall $window action_enabled [dict get $p action]]
                if {$extension ne {} && !$extension} {$widget state disabled}
            }
            set parentType {};foreach ancestor [dict get $design components] {if {[dict get $ancestor id] eq $parent} {set parentType [dict get $ancestor type];break}}
            set layout [dict get $component layout]
            if {$type eq {command_toolbar} && ($parent eq {toolbar} || [dict exists $p overlay_targets])} {
                # The shell and canvas overlay use their own layout owners.
            } elseif {$parentType eq {splitter}} {$host add $widget -weight [datasetPublicationV2DictDefault $layout weight 1]} elseif {$parentType eq {tabs}} {$host add $widget -text [datasetPublicationV2DictDefault $p title $id]} elseif {[datasetPublicationV2DictDefault $layout manager grid] eq {pack}} {uiFieldComponentLayout $widget $host $layout} else {
                set row [datasetPublicationV2DictDefault $layout row 0];set col [datasetPublicationV2DictDefault $layout column 0]
                grid $widget -row $row -column $col -rowspan [datasetPublicationV2DictDefault $layout rowspan 1] -columnspan [datasetPublicationV2DictDefault $layout columnspan 1] -sticky [datasetPublicationV2DictDefault $layout sticky ew] -padx [datasetPublicationV2DictDefault $layout padding 3] -pady [datasetPublicationV2DictDefault $layout padding 3]
                foreach {axis index minimum} [list column $col minimum_width row $row minimum_height] {
                    set policy [datasetPublicationV2DictDefault $policies [list $host $axis $index] {weight 0 minsize 0}]
                    dict set policy weight [expr {max([dict get $policy weight],[datasetPublicationV2DictDefault $layout weight [expr {$axis eq {column} ? 1 : 0}]])}]
                    dict set policy minsize [expr {max([dict get $policy minsize],[datasetPublicationV2DictDefault $layout $minimum 0])}]
                    dict set policies [list $host $axis $index] $policy
                }
            }
            _viewerGuiDesignTraceMount $window $id $widget

        }
        dict for {key policy} $policies {lassign $key host axis index;grid ${axis}configure $host $index -weight [dict get $policy weight] -minsize [dict get $policy minsize]}
        dict set ::GX::ViewerGui::instances $window widgets $widgets
        _viewerGuiLibraryMount $window
        viewerCommandWidgetsAttach $window $actionWidgets
        dict for {id spec} [_viewerGuiAnchoredDefinitions $design] {
            set placeholder [dict get $widgets $id]
            if {[winfo manager $placeholder] eq {grid}} {grid remove $placeholder} elseif {[winfo manager $placeholder] eq {pack}} {pack forget $placeholder}
        }
        _viewerDocumentsInitialize $window
        _viewerGuiCanvasInitialize $window $payload
        _viewerGuiVisibilityInitialize $window
        _viewerGuiTeXInitialize $window $context
        _viewerGuiEMInitialize $window $context
        _viewerGuiWorkbenchInitialize $window
        _viewerGuiPCBInitialize $window
        _viewerGuiAnalysisInitialize $window
        if {$payload eq {} && $mode eq {runtime} && [info exists ::GX::ViewerDevelopment::windows] && [dict exists $::GX::ViewerDevelopment::windows $window validated_snapshot]} {
            set nativeClient [dict get $::GX::ViewerDevelopment::windows $window]
            if {[dict get $nativeClient module] ne $module || [dict get $nativeClient provider] ne $provider} {error {Native Viewer identity differs from the composed interface}}
            set domain [viewerGuiDesignContextGet $window]
            dict set domain restricted_cpp [_viewerDevelopmentStateEnvelope $window [dict get $nativeClient state]]
            viewerGuiDesignContextSet $window $domain
        }
        if {$mode eq {runtime} && ($workspace || $history)} {_viewerGuiRetainedWorkspaceAttach $window}
        if {$payload ne {}} {viewerGuiDesignRestore $window $payload}
        dict set ::GX::ViewerGui::instances $window committed_values [viewerGuiDesignValues $window]
        dict set ::GX::ViewerGui::instances $window saved [viewerGuiDesignCapture $window]
        if {$history && $token ne {}} {
            scientificRecipeHostRegister $module [dict create capture [list ::GX::viewerGuiDesignCapture $window] validate ::GX::viewerGuiDesignHistoryValidate replay ::GX::scientificHistoryState]
            set savedHistory [datasetPublicationV2DictDefault $payload history {}]
            set libraryPresentation [_viewerGuiScriptLibraryRecoveryCapture $window $savedHistory $payload]
            set historyCallbacks [dict create capture [list ::GX::viewerGuiDesignCapture $window] restore [list ::GX::viewerGuiDesignRestore $window] commit [list ::GX::viewerGuiDesignHistoryCommit $window] guard [list ::GX::viewerGuiDesignGuard $window] before_transition [list ::GX::_viewerGuiHistoryBeforeTransition $window] document_id $workspaceId]
            dict set historyCallbacks snapshot_equal [list ::GX::_viewerGuiHistorySnapshotEqual $design]
            if {$payload ne {} && $workspaceId ne {}} {dict set historyCallbacks initial_projection [list ::GX::_viewerGuiWorkspaceInitialProjection $window $token $workspaceId $stamp]}
            set activeHistory [scientificHistoryViewerAttach $window $module $historyCallbacks $savedHistory]
            _viewerGuiScriptLibraryRecoveryRestore $window $libraryPresentation
            set savedRevision [dict get [scientificHistoryViewerStatus $window] revision]
            if {$savedHistory ne {} && $activeHistory ne $savedHistory} {set savedRevision -1}
            dict set ::GX::ViewerGui::instances $window saved_history_revision $savedRevision
            if {$historyPresentation eq {full}} {
                scientificHistoryViewerStrip $window [dict get $slots footer] [dict get $slots status]
                menu $window.menus.history -tearoff 0 -postcommand [list ::GX::viewerCommandMenusRefresh $window]
                foreach action {undo redo} {viewerCommandMenuAdd $window $window.menus.history $action}
                $window.menus.history add separator
                $window.menus.history add command -label {Show / hide Description / History strip} -command [list ::GX::scientificHistoryViewerStripToggle $window]
                $window.menus.history add command -label {History details…} -command [list ::GX::scientificHistoryViewerDetails $window]
                $window.menus add cascade -label History -menu $window.menus.history
            }
        }
        if {$workspace && $token ne {}} {
            set registered [viewerGuiWorkspaceProviderEnsure $module $provider $design $mode $handlers $context]
            set wp [dict get $registered provider];set open [dict get $registered open]
            set callbacks [dict create current [list ::GX::viewerGuiDesignCurrent $window] save [list ::GX::viewerGuiDesignWorkspaceSave $window] dirty [list ::GX::viewerGuiDesignDirty $window] close [list ::GX::viewerGuiDesignWorkspaceClose $window] open $open discard [list ::GX::viewerGuiDesignWorkspaceDiscard $window]]
            if {$history} {dict set callbacks prepare [list ::GX::_viewerGuiHistoryBeforeTransition $window]}
            dict set callbacks rename [list ::GX::viewerGuiDesignWorkspaceRename $window]
            dict set callbacks save_as [list ::GX::viewerGuiDesignWorkspaceSaveAs $window]
            dict set ::GX::ViewerGui::instances $window workspace_provider $wp
            dict set ::GX::ViewerGui::instances $window workspace_callbacks $callbacks
            menu $window.menus.workspace -tearoff 0
            sessionWorkspaceViewerMenu $window.menus.workspace $wp $callbacks $window
            $window.menus add cascade -label Workspace -menu $window.menus.workspace
            if {$help} {documentationBrowserAttachViewerHelp $module $provider $window}
            wm protocol $window WM_DELETE_WINDOW [list ::GX::viewerGuiDesignWorkspaceClose $window]
        } elseif {($workspace || $history) && $token eq {}} {
            if {$workspace} {
                menu $window.menus.workspace -tearoff 0
                $window.menus.workspace add command -label {Open a Session to use Workspaces} -state disabled
                $window.menus add cascade -label Workspace -menu $window.menus.workspace
                if {$help} {documentationBrowserAttachViewerHelp $module $provider $window}
            }
            [dict get $slots status] configure -text {Open a Session to enable Workspace and History.}
        }
        # Restore can replace scientific hosts and relocate their declared
        # children (for example anchored raster controls). Preserve that
        # committed map when specializing the shell-owned menu components.
        set widgets [dict get $::GX::ViewerGui::instances $window widgets]
        set menuIndex 0
        foreach component [dict get $design components] {
            set id [dict get $component id]
            if {$mode eq {demo}&&[dict get $component type] in {workspace history help}} continue
            switch [dict get $component type] {
                menu {dict set widgets $id $window.menus.actions[incr menuIndex]}
                context_menu {dict set widgets $id $window.context}
                help {if {!$toolbarHelp} {dict set widgets $id $window.menus}}
                workspace {dict set widgets $id $window.menus.workspace}
                history {
                    if {$historyPresentation eq {full}} {dict set widgets $id $window.footer.historyStrip} else {dict set widgets $id $window.menus}
                }
            }
        }
        if {$toolbarHelp && [$window cget -menu] eq "$window.menus" && [$window.menus index end] eq {none}} {
            $window configure -menu {}
        }
        dict set ::GX::ViewerGui::instances $window widgets $widgets
        _viewerGuiCadContextsMount $window
        _viewerGuiTableContextsMount $window
        uiFieldViewerRegionsSet $window [lsort -unique $regions]
        _viewerGuiCommandIconsMount $window
        _viewerGuiCommandOverlayMount $window
        if {[dict exists $design shell status]} {[dict get $slots status] configure -text [dict get $design shell status]}
        set scriptLibraryClose 0
        dict for {form maps} [_viewerGuiClientRoleMapsValidate $design] {if {[dict exists $maps script_library_components]} {set scriptLibraryClose 1;break}}
        if {[dict exists $::GX::ViewerGui::instances $window library_browsers] || $scriptLibraryClose} {
            # A User Script Library remains useful without a Session. Its Close
            # action and the WM must still reach the same draft review owner.
            wm protocol $window WM_DELETE_WINDOW [list ::GX::viewerGuiDesignClose $window]
        }
        if {$mode eq {runtime} && [dict exists $design initial_action]} {viewerGuiDesignAction $window [dict get $design initial_action]}
        if {$workspaceId eq {}} {dict set ::GX::ViewerGui::instances $window saved [viewerGuiDesignCapture $window]}
        return $slots
    } on error {message options} {destroy $window;return -options $options $message}
}
proc ::GX::viewerGuiDesignCurrent window {return [dict get $::GX::ViewerGui::instances $window workspace_id]}
proc ::GX::viewerGuiDesignHistoryEnabled {window action} {
    if {![dict exists $::GX::ScientificHistory::viewers $window] || ![viewerGuiDesignGuard $window] || ![scientificHistoryViewerEditable $window]} {return 0}
    set status [scientificHistoryViewerStatus $window]
    return [expr {$action eq {undo} ? [dict get $status cursor]>0 : [dict get $status cursor]<[dict get $status count]}]
}
proc ::GX::viewerGuiDesignDirty window {
    set instance [dict get $::GX::ViewerGui::instances $window]
    if {[datasetPublicationV2DictDefault $instance workspace_properties {object {}}] ne [datasetPublicationV2DictDefault $instance saved_workspace_properties {object {}}]} {return 1}
    if {[_viewerGuiCadDirty $window]} {return 1}
    foreach form [dict keys [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] tex_forms {}]] {if {[_viewerGuiTeXDirty $window $form]} {return 1}}
    foreach form [dict keys [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] em_forms {}]] {if {[_viewerGuiEMDirty $window $form]} {return 1}}
    foreach form [dict keys [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] workbench_forms {}]] {if {[_viewerGuiWorkbenchDirty $window $form]} {return 1}}
    # A return to the saved visible state can still append meaningful History.
    # Browsing is transient. The accepted revision detects meaningful History
    # edits without exporting or comparing the accumulated scientific log.
    if {[dict exists $::GX::ScientificHistory::viewers $window] && [dict get [scientificHistoryViewerStatus $window] revision] != [dict get $::GX::ViewerGui::instances $window saved_history_revision]} {return 1}
    set current [viewerGuiDesignCapture $window];set saved [dict get $::GX::ViewerGui::instances $window saved]
    if {[datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] workspace_geometry_pending 0]} {set current [dict remove $current gui_properties];set saved [dict remove $saved gui_properties]}
    return [expr {$current ne $saved}]
}
proc ::GX::viewerGuiDesignDispose {window actual} {
    if {$window eq $actual && [dict exists $::GX::ViewerGui::instances $window]} {_viewerDiagnosticsDispose $window}
    if {$window eq $actual && [dict exists $::GX::ViewerGui::instances $window]} {_viewerGuiCadDispose $window}
    if {$window ne $actual} return
    if {[llength [info commands ::GX::_viewerNativeClientDisposed]]} {_viewerNativeClientDisposed $window}
    _viewerDocumentsDispose $window
    _viewerCanvasDispose $window
    _viewerGuiPCBDispose $window
    _viewerGuiTransformDispose $window
    _viewerGuiCatalogDispose $window
    _viewerGuiTeXDispose $window
    if {[dict exists $::GX::ViewerGui::instances $window em_availability_timer]} {after cancel [dict get $::GX::ViewerGui::instances $window em_availability_timer]}
    if {[llength [info commands ::GX::viewerGuiLaboratoryDispose]]} {viewerGuiLaboratoryDispose $window}
    if {[dict exists $::GX::ViewerGui::instances $window resize_timer]} {after cancel [dict get $::GX::ViewerGui::instances $window resize_timer]}
    if {[dict exists $::GX::ViewerGui::instances $window document_watch]} {after cancel [dict get $::GX::ViewerGui::instances $window document_watch]}
    if {[dict exists $::GX::ViewerGui::instances $window workspace_save_watch]} {after cancel [dict get $::GX::ViewerGui::instances $window workspace_save_watch]}
    if {[dict exists $::GX::ViewerGui::instances $window]} {
        if {[dict exists $::GX::ViewerGui::instances $window document_editors]} {
            foreach component [dict keys [dict get $::GX::ViewerGui::instances $window document_editors]] {viewerGuiDocumentRelease $window $component}
        }
        if {[dict exists $::GX::ViewerGui::instances $window document_readers]} {
            foreach component [dict keys [dict get $::GX::ViewerGui::instances $window document_readers]] {viewerGuiDocumentRelease $window $component}
        }
        if {[dict exists $::GX::ViewerGui::instances $window scientific_preparations]} {
            dict for {form receipt} [dict get $::GX::ViewerGui::instances $window scientific_preparations] {_viewerGuiScientificPreparationDiscard $receipt}
        }
        if {[dict exists $::GX::ViewerGui::instances $window scientific_retained_preparations]} {dict for {form receipt} [dict get $::GX::ViewerGui::instances $window scientific_retained_preparations] {_viewerGuiScientificPreparationDiscard $receipt}}
        foreach component [dict get $::GX::ViewerGui::instances $window design components] {
            set tag GXGuiComponent$window.[dict get $component id]
            foreach sequence [bind $tag] {bind $tag $sequence {}}
        }
        dict unset ::GX::ViewerGui::instances $window
    }
    array unset ::GX::ViewerGui::values $window,*
    dict for {id observer} $::GX::ViewerGui::traces {if {[dict get $observer window] eq $window} {dict unset ::GX::ViewerGui::traces $id}}
}
proc ::GX::viewerGuiDesignFieldChanged {window id args} {
    if {![viewerGuiDesignGuard $window] || [dict get $::GX::ViewerGui::instances $window restoring]} return
    set component [viewerGuiDesignComponent $window $id]
    if {[_viewerGuiAnchoredMember $window $id] ne {}} {return}
    if {[dict get $component type] eq {list}} {set widget [dict get $::GX::ViewerGui::instances $window widgets $id];set ::GX::ViewerGui::values($window,$id) [$widget curselection]}
    if {[dict get $component type] eq {table}} {
        set table [uiFieldComponentTableWidget [dict get $::GX::ViewerGui::instances $window widgets $id]]
        set selected {};foreach row [$table selection] {lappend selected [$table index $row]}
        set ::GX::ViewerGui::values($window,$id) $selected
    }
    set value $::GX::ViewerGui::values($window,$id)
    if {[dict get $component type] in {entry combobox} && [dict exists $component properties max_utf8_bytes]} {
        set descriptor [dict merge [dict create type [expr {[dict get $component type] eq {entry}?{string}:{choice}}]] [dict get $component properties]]
        if {[catch {_uiFieldTextByteBound $descriptor $value} reason]} {
            set ::GX::ViewerGui::values($window,$id) [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window committed_values] $id {}]
            [dict get $::GX::ViewerGui::instances $window slots status] configure -text $reason
            return
        }
    }
    # Explicitly choosing the already displayed singleton still replaces local
    # multiple candidates. Do this projection before the scalar no-op guard;
    # only the existing Select command changes authoritative geometry selection.
    _viewerGuiWorkbenchSelectionFieldChanged $window $id
    if {[dict exists $::GX::ViewerGui::instances $window committed_values $id] && [dict get $::GX::ViewerGui::instances $window committed_values $id] eq $value} {return}
    if {[dict exists $::GX::ScientificHistory::viewers $window]} {
        if {![scientificHistoryViewerEditable $window] || ![scientificHistoryViewerPrepareEdit $window]} {
            if {[dict exists $::GX::ViewerGui::instances $window committed_values $id]} {set ::GX::ViewerGui::values($window,$id) [dict get $::GX::ViewerGui::instances $window committed_values $id]}
            [dict get $::GX::ViewerGui::instances $window slots status] configure -text {History inspection or preparation is read-only. Return to latest before editing.}
            return
        }
    }
    dict set ::GX::ViewerGui::instances $window committed_values $id $value
    if {[dict exists $component properties component_visibility] && [dict get $component type] in {toggle checkbutton}} {viewerGuiDesignComponentVisible $window [dict get $component properties component_visibility] $value}
    if {[dict exists $component properties plot_visibility]} {
        set target [dict get $component properties plot_visibility]
        set plot [dict get $::GX::ViewerGui::instances $window widgets [dict get $target component]].plot
        if {[winfo exists $plot]} {
            set visible $::GX::ViewerGui::values($window,$id)
            ::GX::PlotDatasetAPIv4::widgetVisibility $plot [dict get $target panel] [dict get $target series] $visible
            dict set ::GX::ViewerGui::instances $window bindings [dict get $target component] visibility [dict get $target panel] [dict get $target series] $visible
        }
    }
    viewerGuiTraceEmit $window $id changed [dict create status accepted value redacted]
    if {[dict exists $::GX::ScientificHistory::viewers $window]} {scientificHistoryViewerRecordOperation $window "Change $id"}
    if {[dict exists $component properties change_action]} {viewerCommandInvoke $window [dict get $component properties change_action]}
    viewerGuiActionsRefresh $window
}
proc ::GX::viewerGuiDesignHandlerSource {module provider} {
    set descriptor [viewerProviderDefinition $module $provider 1]
    if {{gui_roundtrip} ni [split [datasetPublicationV2DictDefault $descriptor capabilities {}] {;}] || [datasetPublicationV2DictDefault $descriptor gui_design {}] eq {}} {error {This Viewer does not declare regenerable handler source.}}
    set directory [file normalize [file dirname [moduleField $module descriptor]]]
    set path [file join $directory handlers.tcl]
    if {![file isfile $path] || [file type $path] eq {link} || [file size $path]>4194304} {error {Declared handler source is unavailable or exceeds 4 MiB.}}
    set channel [open $path rb];try {return [read $channel]} finally {close $channel}
}
proc ::GX::viewerGuiDesignGenerate {project sourceDirectory outputDirectory callback} {
    set design [viewerGuiDesignRead $project]
    set command [list [runtimeToolRequired python] -B [file join $::GX::scriptDir core python viewer_gui_request.py]]
    set timeout [expr {[datasetPublicationV2DictDefault $design target viewer] eq {preview} && [datasetPublicationV2DictDefault [datasetPublicationV2DictDefault $design preview {}] runtime {}] eq {managed_cpp}?180000:60000}]
    return [scriptJobAsync $command [dict create operation generate project [file normalize $project] source_directory [file normalize $sourceDirectory] output_directory [file normalize $outputDirectory]] $callback [list timeout_ms $timeout max_bytes 1048576 process_group 1 ui_lifetime 1 label {Viewer module generation}]]
}
proc ::GX::viewerGuiDesignGuard window {
    if {![dict exists $::GX::ViewerGui::instances $window] || ![winfo exists $window]} {return 0}
    _interactiveDocumentSessionChanged
    if {[dict exists $::GX::ViewerGui::instances $window context_epoch] && [dict get $::GX::ViewerGui::instances $window context_epoch] ne $::GX::DocumentSessionScope::epoch} {return 0}
    set token [dict get $::GX::ViewerGui::instances $window token]
    return [expr {$token eq {} || (![catch {interactiveDocumentSessionToken} current] && $token eq $current)}]
}
proc ::GX::viewerGuiDesignHandlerBindings {module provider} {
    set descriptor [viewerProviderDefinition $module $provider]
    if {$descriptor eq {} || ![dict exists $descriptor gui_handler_command] || [dict get $descriptor gui_handler_command] eq {}} {error {This Viewer does not publish a GUI handler binding factory.}}
    set command [dict get $descriptor gui_handler_command]
    if {[llength $command]!=1 || ![regexp {^::[a-zA-Z_][a-zA-Z0-9_:]*$} $command]} {error {Invalid public Viewer handler factory.}}
    modulePublicApiActivate $module [dict get $descriptor activation_api]
    if {![llength [info commands $command]]} {error {Declared GUI handler factory is unavailable.}}
    set handlers [{*}$command]
    dict for {id binding} $handlers {if {![dict exists $binding command]} {error {Published GUI bindings require a command prefix.}}}
    return $handlers
}
proc ::GX::_viewerGuiHistorySnapshotEqual {design before after} {
    # Document revision/hash/time can advance during restoration. Compare all
    # typed scientific state and immutable owner identity, excluding ONLY those
    # operational receipt fields in local comparison copies. Persisted captures
    # retain the complete current receipt and every original source guard.
    foreach variable {before after} {
        set value [set $variable]
        if {[dict exists $value domain_state native2d_canvas]} {
            dict for {component binding} [dict get $value domain_state native2d_canvas] {
                set receipt [dict get $binding document_receipt]
                if {[dict get $binding document_id] ne [dict get $receipt id]} {error {History Canvas receipt belongs to a different Document}}
                dict set binding document_receipt [dict remove $receipt revision sha256 updated_at]
                dict set value domain_state native2d_canvas $component $binding
            }
        }
        set $variable [viewerGuiWorkspaceEncode $value $design]
    }
    return [workspaceNative typed_equal $before $after]
}
proc ::GX::viewerGuiDesignHistoryCommit {window record} {dict set ::GX::ViewerGui::instances $window history $record}
proc ::GX::viewerGuiDesignHistoryValidate record {return [viewerGuiDesignStateValidate [dict get $record base]]}
proc ::GX::viewerGuiDesignImport {module provider {captureLive 1}} {
    set descriptor [viewerProviderDefinition $module $provider 1]
    set query [datasetPublicationV2DictDefault $descriptor gui_design_command {}]
    if {$query ne {}} {
        if {[llength $query]!=1 || ![regexp {^::[a-zA-Z_][a-zA-Z0-9_:]*$} $query]} {error {Invalid public GUI design query.}}
        modulePublicApiActivate $module [dict get $descriptor activation_api]
        set report [{*}$query]
        if {[dict exists $report design]} {dict set report design [viewerGuiDesignValidate [dict get $report design]]}
        return $report
    }
    set path [datasetPublicationV2DictDefault $descriptor gui_design {}]
    if {$path ne {}} {
        set root [file normalize [file dirname [moduleField $module descriptor]]]
        set file [file normalize [file join $root $path]]
        if {![string match $root/* $file]} {error {Viewer GUI design path escapes its module.}}
        set report [dict create status FULL_DECLARATIVE design [viewerGuiDesignRead $file] boundaries {}]
        if {$captureLive} {
            foreach window [viewerGuiPublishedWindows $module $provider] {
                if {[viewerGuiDesignGuard $window]} {dict set report state [viewerGuiDesignCapture $window];break}
            }
        }
        return $report
    }
    set source [viewerGuiManifestDescribe $module $provider]
    if {[dict exists $source status]} {return $source}
    set design [viewerGuiDesignNew [dict get $source title]];set components {};set handlers {}
    set i 0;set row 0
    dict for {id handler} [dict get $source handlers] {dict set handlers $id [dict create arguments {window action} effect unbound]}
    foreach id [datasetPublicationV2DictDefault $source toolbar_actions {}] {
        if {$id eq {-}} continue
        lappend components [dict create id action_[incr i] type action parent toolbar properties [dict create action $id label [datasetPublicationV2DictDefault [dict get [viewerCommandCatalog $module] $id] label $id]] layout [dict create row 0 column $row]];incr row
    }
    foreach menu [datasetPublicationV2DictDefault $source menus {}] {lappend components [dict create id menu_[incr i] type menu parent menubar properties $menu layout {}]}
    if {[dict exists $source canvas]} {lappend components [dict create id scientific_view type [expr {[dict get $source canvas api_id] eq {PLOT_DATASET_API_v4} ? {plot} : {native2d}}] parent canvas properties {} layout {row 0 column 0 weight 1 sticky nsew}]}
    foreach kind {workspace history} {if {[dict exists $source $kind]} {lappend components [dict create id $kind type $kind parent footer properties {} layout {}]}}
    dict set design components $components;dict set design handlers $handlers
    foreach component $components {set cap [dict get [viewerGuiComponentCapabilities] [dict get $component type]];dict set design requirements [dict get $cap api_id] [dict get $cap api_version]}
    dict set design origin [dict create module $module provider $provider source_schema [dict get $source schema]]
    return [dict create status DECLARED_HOST_ONLY design [viewerGuiDesignValidate $design] boundaries [list [dict create classification coverage_limitation owner $module behavior {Custom inspector construction, scientific canvas binding and domain callbacks outside the published manifest are not represented.}]]]
}
proc ::GX::viewerGuiDesignModelCreate design {return [dict create schema gxtxt.viewer_design_model.v1 design [viewerGuiDesignValidate $design] saved $design past {} future {} revision 0]}
proc ::GX::_viewerGuiDesignRelocateLayout {layout components parent {excluded {}}} {
    set row 0;set manager [datasetPublicationV2DictDefault $layout manager grid]
    foreach item $components {
        set type [dict get $item type]
        if {[dict get $item parent] ne $parent || [dict get $item id] in $excluded || $type in {menu history workspace context_menu command_toolbar} || ($type eq {help} && $parent eq {footer})} continue
        set sibling [dict get $item layout];set manager [datasetPublicationV2DictDefault $sibling manager grid]
        set row [expr {max($row,[datasetPublicationV2DictDefault $sibling row 0]+[datasetPublicationV2DictDefault $sibling rowspan 1])}]
    }
    dict set layout manager $manager
    if {$manager eq {pack}} {
        foreach key {row column rowspan columnspan sticky} {dict unset layout $key}
        if {![dict exists $layout fill]} {dict set layout fill x}
    } else {
        foreach key {side fill expand anchor padx pady} {dict unset layout $key}
        dict set layout row $row;dict set layout column 0
    }
    return $layout
}
proc ::GX::_viewerGuiDesignParentOrder {components} {
    set known {toolbar inspector canvas footer menubar};set ordered {}
    while {[llength $components]} {
        set pending {};set count 0
        foreach item $components {
            if {[dict get $item parent] in $known} {lappend ordered $item;lappend known [dict get $item id];incr count} else {lappend pending $item}
        }
        if {!$count} {error {The design has a missing or cyclic container.}}
        set components $pending
    }
    return $ordered
}
proc ::GX::viewerGuiDesignModelEdit {model operation args} {
    set design [dict get $model design];set components [dict get $design components]
    set index -1;set id [lindex $args 0]
    for {set i 0} {$i<[llength $components]} {incr i} {if {[dict get [lindex $components $i] id] eq $id} {set index $i;break}}
    set prior $design
    switch $operation {
        icon {set design [viewerGuiIconEdit $design {*}$args];set components [dict get $design components]}
        add {
            set item [lindex $args 0];set actions {}
            if {[dict get $item type] eq {library_browser} && ![dict exists $item properties scope]} {
                set inherited [_viewerGuiLibraryScope $design [dict get $item properties group]]
                if {$inherited ne {}} {dict set item properties scope $inherited}
            }
            set capability [dict get [viewerGuiComponentCapabilities] [dict get $item type]]
            dict set design requirements [dict get $capability api_id] [dict get $capability api_version]
            if {[dict get $item type] eq {action}} {set actions [list [dict get $item properties action]]} elseif {[dict get $item type] in {menu context_menu command_toolbar}} {set actions [dict get $item properties actions]}
            if {[dict get $item type] eq {table} && [dict exists $item properties context_actions]} {
                lappend actions {*}[dict get $item properties context_actions]
            }
            if {[dict exists $item properties change_action]} {lappend actions [dict get $item properties change_action]}
            foreach action $actions {
                if {$action eq {-} || [dict exists $design handlers $action]} continue
                if {$action in {undo redo} && [dict get $item type] eq {menu} &&
                    {history} in [lmap component $components {dict get $component type}]} continue
                dict set design handlers $action [dict create arguments {window action} effect unbound]
            }
            lappend components $item
        }
        analysis_profile {
            if {[llength $args]!=2} {error {Analysis profile requires a section and complete typed property map}}
            set design [viewerGuiDesignAnalysisProfile $design {*}$args]
            set components [dict get $design components]
        }
        comparison_browser_only {
            if {[llength $args]!=2} {error {Browser-only profile requires a Comparison section and Browser group}}
            if {$index<0} {error {Select an existing Comparison section}}
            set item [lindex $components $index]
            if {[dict get $item type] ne {section} || ![dict exists $item properties comparison_target] || ![dict exists [_viewerGuiLibraryDefinitions $design 1] [lindex $args 1]]} {error {Select a Comparison section and complete shared Browser group}}
            dict set item properties comparison_library_browser_group [lindex $args 1]
            foreach key {comparison_library comparison_entry} {dict unset item properties $key}
            set commands [dict get $item properties comparison_commands]
            dict for {action operation} $commands {if {$operation eq {add_library}} {dict unset commands $action}}
            dict set item properties comparison_commands $commands
            lset components $index $item
        }
        properties {
            if {$index<0} {error {Select a component}}
            set item [lindex $components $index];dict set item properties [dict merge [dict get $item properties] [lindex $args 1]]
            lset components $index $item
        }
        property - layout - constraints {
            if {$index<0} {error {Select a component.}}
            set item [lindex $components $index]
            set field [expr {$operation eq {property} ? {properties} : {layout}}]
            if {$operation eq {constraints}} {
                dict set item layout [dict merge [dict get $item layout] [lindex $args 1]]
            } elseif {$operation eq {layout} && [lindex $args 1] eq {slot} && [lindex $args 2] eq {}} {
                dict unset item layout slot
            } else {
                dict set item $field [lindex $args 1] [lindex $args 2]
            }
            lset components $index $item
        }
        bind {
            if {$index<0} {error {Select an action, menu or input component.}}
            lassign $args id action effect options
            set contract [datasetPublicationV2DictDefault [dict get $design handlers] $action {}]
            dict set contract arguments {window action};dict set contract effect $effect
            if {$options ne {}} {
                if {[catch {dict size $options}]} {error {Handler options must be a dictionary}}
                dict for {key value} $options {
                    if {$key ni {label default}} {error {Only label and shortcut defaults are authorable handler options}}
                    dict set contract $key $value
                }
            }
            dict set design handlers $action $contract
            set item [lindex $components $index];set type [dict get $item type]
            if {$type eq {action}} {dict set item properties action $action} elseif {$type in {menu context_menu command_toolbar}} {
                if {$action ni [dict get $item properties actions]} {set actions [dict get $item properties actions];lappend actions $action;dict set item properties actions $actions}
            } elseif {$type in {field toggle choice dataset_selector entry combobox checkbutton list table}} {dict set item properties change_action $action} else {error {This component emits no bindable action/change event.}}
            lset components $index $item
        }
        reparent {
            if {$index<0} {error {Select a component.}}
            set subtree [list $id]
            foreach item [_viewerGuiDesignParentOrder $components] {if {[dict get $item parent] in $subtree} {lappend subtree [dict get $item id]}}
            set parent [lindex $args 1]
            if {$parent in $subtree} {error {A container cannot be placed inside itself.}}
            set item [lindex $components $index]
            dict set item parent $parent
            dict set item layout [_viewerGuiDesignRelocateLayout [dict get $item layout] $components $parent $subtree]
            # Declaration positions are the restricted SDK identities.
            # Construction order is derived separately, never persisted.
            lset components $index $item
        }
        remove - duplicate {
            if {$index<0} {error {Select a component.}}
            set subtree [list $id]
            foreach item [_viewerGuiDesignParentOrder $components] {if {[dict get $item parent] in $subtree} {lappend subtree [dict get $item id]}}
            if {$operation eq {remove}} {set kept {};foreach item $components {if {[dict get $item id] ni $subtree} {lappend kept $item}};set components $kept} else {
                set parent [dict get [lindex $components $index] parent]
                if {$operation eq {reparent}} {set parent [lindex $args 1];if {$parent in $subtree} {error {A container cannot be placed inside itself.}}}
                set existing {};foreach item $components {lappend existing [dict get $item id]}
                set additions {};set kept {};set mapping {}
                foreach old $subtree {set fresh $old;set n 1;while {$fresh in $existing} {set fresh ${old}_copy[incr n]};dict set mapping $old $fresh;lappend existing $fresh}
                foreach item $components {
                    set old [dict get $item id]
                    if {$old ni $subtree || $operation eq {duplicate}} {lappend kept $item}
                    if {$old ni $subtree} continue
                    set fresh $old
                    if {$operation eq {duplicate}} {set fresh [dict get $mapping $old];dict set item id $fresh}
                    if {$old eq $id} {
                        dict set item parent $parent
                        set excluded [expr {$operation eq {reparent} ? $subtree : {}}]
                        dict set item layout [_viewerGuiDesignRelocateLayout [dict get $item layout] $components $parent $excluded]
                    } elseif {[dict exists $mapping [dict get $item parent]]} {dict set item parent [dict get $mapping [dict get $item parent]]}
                    lappend additions $item
                }
                set components [concat $kept $additions]
            }
        }
        reorder {
            if {$index<0} {error {Select a component.}}
            set item [lindex $components $index];set parent [dict get $item parent];set candidates {}
            for {set j 0} {$j<[llength $components]} {incr j} {set c [lindex $components $j];if {[dict get $c parent] eq $parent} {lappend candidates [list [datasetPublicationV2DictDefault [dict get $c layout] row 0] [datasetPublicationV2DictDefault [dict get $c layout] column 0] $j]}}
            set candidates [lsort -integer -index 0 $candidates];set at -1
            for {set j 0} {$j<[llength $candidates]} {incr j} {if {[lindex [lindex $candidates $j] 2]==$index} {set at $j;break}}
            set other [expr {$at+[lindex $args 1]}]
            if {$other<0 || $other>=[llength $candidates]} {return $model}
            set j [lindex [lindex $candidates $other] 2];set second [lindex $components $j]
            if {[dict get $item type] eq {menu} || [datasetPublicationV2DictDefault [dict get $item layout] manager grid] eq {pack}} {set swap $item;set item $second;set second $swap} else {set layout [dict get $item layout];dict set item layout [dict get $second layout];dict set second layout $layout}
            lset components $index $item;lset components $j $second
        }
        swap {
            if {$index<0} {error {Select a component.}}
            set target [lindex $args 1];set other -1
            for {set j 0} {$j<[llength $components]} {incr j} {if {[dict get [lindex $components $j] id] eq $target} {set other $j;break}}
            if {$other<0} {error {Select a declared sibling target.}}
            set item [lindex $components $index];set second [lindex $components $other]
            if {[dict get $item parent] ne [dict get $second parent]} {error {Direct grid swap requires siblings.}}
            if {[datasetPublicationV2DictDefault [dict get $item layout] manager grid] ne {grid}} {error {Packed components use Move up / Move down to reorder.}}
            set layout [dict get $item layout];dict set item layout [dict get $second layout];dict set second layout $layout
            lset components $index $item;lset components $other $second
        }
        paste {
            lassign $args subtree parent
            dict for {action contract} [lindex $args 2] {
                if {[dict exists $design handlers $action] && [dict get $design handlers $action] ne $contract} {error "Pasted action '$action' has a conflicting contract."}
                dict set design handlers $action $contract
            }
            set ids {};foreach item $components {lappend ids [dict get $item id]}
            set mapping {};set rootId [dict get [lindex $subtree 0] id]
            foreach item $subtree {
                set old [dict get $item id];set fresh $old;set n 1
                while {$fresh in $ids} {set fresh ${old}_copy[incr n]}
                dict set mapping $old $fresh;lappend ids $fresh;dict set item id $fresh
                if {$old eq $rootId} {dict set item parent $parent;dict set item layout [_viewerGuiDesignRelocateLayout [dict get $item layout] $components $parent]} else {dict set item parent [dict get $mapping [dict get $item parent]]}
                set cap [dict get [viewerGuiComponentCapabilities] [dict get $item type]]
                dict set design requirements [dict get $cap api_id] [dict get $cap api_version]
                lappend components $item
            }
        }
        target {
            set target [lindex $args 0]
            if {$target ni {viewer preview}} {error {Choose Viewer or Preview Module}}
            dict set design target $target
            dict set design module_id "$target.[dict get $design provider_id]"
            if {$target eq {preview}} {
                dict set design preview {dataset_contracts table.generic view_role complementary}
                dict set design requirements PREVIEW_COMPONENT_GUI_API_v1 1
            } else {
                dict unset design preview
                if {[dict exists $design requirements PREVIEW_COMPONENT_GUI_API_v1]} {dict unset design requirements PREVIEW_COMPONENT_GUI_API_v1}
            }
        }
        metadata {
            set key [lindex $args 0];set value [lindex $args 1]
            if {$key in {inspector_width inspector_side}} {dict set design shell $key $value
            } elseif {[string match preview.* $key]} {dict set design preview [string range $key 8 end] $value
            } elseif {[string match catalog.* $key]} {dict set design catalog [string range $key 8 end] $value
            } elseif {[string match contract_visualizer.* $key]} {dict set design contract_visualizer [string range $key 20 end] $value
            } else {dict set design $key $value}
        }
        default {error {Unknown Viewer design edit operation.}}
    }
    if {$operation in {property properties} && $index>=0 && [dict get [lindex $components $index] type] eq {library_browser} && (($operation eq {property} && [lindex $args 1] eq {scope}) || ($operation eq {properties} && [dict exists [lindex $args 1] scope]))} {
        # The ordinary property editor changes one group-level scope in one
        # model revision/Undo step; hand-authored mismatched pages still refuse.
        set item [lindex $components $index]
        set scope [_viewerGuiLibraryScopeNormalize [dict get $item properties scope]]
        set group [dict get $item properties group];set updated {}
        foreach sibling $components {
            if {[dict get $sibling type] eq {library_browser} && [dict get $sibling properties group] eq $group} {
                if {$scope eq {}} {dict unset sibling properties scope} else {dict set sibling properties scope $scope}
            }
            lappend updated $sibling
        }
        set components $updated
    }
    dict set design components $components;set design [viewerGuiDesignValidate $design]
    if {$design eq $prior} {return $model}
    set past [dict get $model past];lappend past $prior
    dict set model past [lrange $past end-49 end];dict set model future {};dict set model design $design;dict incr model revision
    return $model
}
proc ::GX::viewerGuiDesignModelNavigate {model direction} {
    if {$direction ni {undo redo}} {error {Choose Undo or Redo.}}
    set from [expr {$direction eq {undo} ? {past} : {future}}];set to [expr {$direction eq {undo} ? {future} : {past}}]
    set stack [dict get $model $from];if {![llength $stack]} {return $model}
    dict lappend model $to [dict get $model design];dict set model design [lindex $stack end];dict set model $from [lrange $stack 0 end-1];dict incr model revision
    return $model
}
proc ::GX::viewerGuiDesignNew {{title {Untitled Viewer}}} {
    return [dict create schema gxtxt.viewer_design.v1 title $title module_id viewer.generated_interface provider_id generated_interface version 1.0.0 geometry 1100x720 requirements {VIEWER_GUI_HOST_API_v1 1 UI_FIELD_API_v1 1} components {} handlers {} origin {}]
}
proc ::GX::viewerGuiDesignPlotSet {window component spec {context {}}} {
    if {![viewerGuiDesignGuard $window]} {error {Plot belongs to a previous Session.}}
    set definition [viewerGuiDesignComponent $window $component]
    if {[dict get $definition type] ne {plot}} {error {Select a Plot Dataset v4 slot.}}
    if {[dict exists $definition properties title]} {dict set spec title [dict get $definition properties title]}
    modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    set widget [dict get $::GX::ViewerGui::instances $window widgets $component]
    if {[winfo exists $widget.plot]} {
        # The existing Plot owner validates/model-builds before configure, so
        # domain/source errors retain the prior native frame and binding.
        set plot [::GX::PlotDatasetAPIv4::widgetConfigure $widget.plot $spec $context]
    } else {
        set plot [::GX::PlotDatasetAPIv4::widgetCreate $widget.plot $spec $context]
        foreach child [winfo children $widget] {if {$child ne $plot} {destroy $child}}
        pack $plot -fill both -expand 1
        _viewerGuiPlotAttach $window $component $plot
        _viewerComparisonPlotAttach $window $component $plot
        viewerGuiSourceScopeAttach $window $component $plot
        if {[dict exists $::GX::ViewerGui::instances $window slots context_menu]} {viewerGuiContextMount $window $plot}
    }
    if {[dict exists $::GX::ViewerGui::instances $window demo_bindings $component]} {dict unset ::GX::ViewerGui::instances $window demo_bindings $component}
    dict set ::GX::ViewerGui::instances $window bindings $component [dict create kind plot spec $spec context $context]
    _viewerGuiPlotBindingChanged $window $component
    if {![dict get $::GX::ViewerGui::instances $window restoring] && [dict exists $::GX::ScientificHistory::viewers $window]} {scientificHistoryViewerRecordOperation $window "Bind Plot $component"}
    viewerGuiActionsRefresh $window
    return $plot
}
proc ::GX::viewerGuiDesignPublish {window design widgets values bindings {boundaries {}}} {
    set design [viewerGuiDesignValidate $design]
    if {![dict exists $::GX::ViewerGui::shells $window]} {error {Publish requires the existing CORE Viewer GUI shell.}}
    foreach component [dict get $design components] {
        set id [dict get $component id]
        if {![dict exists $widgets $id] || ![winfo exists [dict get $widgets $id]]} {error "Published component '$id' has no actual owner widget."}
    }
    set old [datasetPublicationV2DictDefault $::GX::ViewerGui::instances $window {}]
    set instance [dict create design $design mode observed handlers {} slots [dict get $::GX::ViewerGui::shells $window slots] widgets $widgets token [interactiveDocumentSessionToken] opened_us [datasetPublicationV2DictDefault $old opened_us [clock microseconds]] traces [datasetPublicationV2DictDefault $old traces {}] subscriptions {} workspace_id {} workspace_stamp {} bindings $bindings restoring 0 help 1 boundaries $boundaries]
    dict set ::GX::ViewerGui::instances $window $instance
    dict for {id value} $values {set ::GX::ViewerGui::values($window,$id) $value}
    foreach component [dict get $design components] {
        set id [dict get $component id];set widget [dict get $widgets $id];set tag GXGuiComponent$window.$id
        bind $tag <Button-1> [list ::GX::viewerGuiTraceEmit $window $id selected {status selected}]
        if {$tag ni [bindtags $widget]} {bindtags $widget [linsert [bindtags $widget] 0 $tag]}
    }
    if {$old eq {}} {
        bind $window <Destroy> +[list ::GX::viewerGuiDesignDispose $window %W]
        bind $window <Configure> +[list ::GX::_viewerGuiGeometrySchedule $window %W]
    }
    return [dict create design $design state [viewerGuiDesignCapture $window] boundaries $boundaries]
}
proc ::GX::viewerGuiDesignRead path {
    if {![file isfile $path] || [file size $path]>4194304} {error {Viewer project is unavailable or exceeds 4 MiB.}}
    # Tcl8.6's channel decoder can split supplementary Unicode characters at
    # buffer boundaries. Decode the complete bounded UTF-8 buffer once so
    # persisted literal scope identities retain their exact scalar characters.
    set f [open $path rb]
    try {set bytes [read $f 4194305]} finally {close $f}
    if {[string length $bytes]>4194304} {error {Viewer project is unavailable or exceeds 4 MiB.}}
    set design [encoding convertfrom utf-8 $bytes]
    set design [string map [list \r\n \n \r \n] $design]
    return [viewerGuiDesignValidate $design]
}
proc ::GX::viewerGuiDesignRestore {window state} {
    _viewerGuiDesignRestoreCheck $window $state
    set previous [viewerGuiDesignCapture $window 0]
    try {
        set result [_viewerGuiDesignRestoreApply $window $state 1]
    } on error {message options} {
        # Hooks must be compensatable by restoring their captured prior state.
        # Keep the complete prior snapshot if compensation itself fails; saved
        # native data is untouched, and further persistence is explicitly denied.
        set rollbackFailure {}
        if {[catch {_viewerGuiDesignRestoreApply $window $previous} rollback]} {set rollbackFailure $rollback}
        if {$rollbackFailure ne {}} {
            dict set ::GX::ViewerGui::instances $window workspace_restore_failure [dict create before $previous requested $state error $message rollback_error $rollbackFailure]
            dict set options -errorcode {GX WORKSPACE RESTORE_RECOVERY_REQUIRED}
            append message "; prior-state restoration also failed: $rollbackFailure"
        }
        return -options $options $message
    }
    if {[dict exists $::GX::ViewerGui::instances $window workspace_restore_failure]} {dict unset ::GX::ViewerGui::instances $window workspace_restore_failure}
    return $result
}
proc ::GX::_viewerGuiDesignRestoreCheck {window state} {
    viewerGuiDesignStateValidate $state
    if {[llength [info commands ::GX::comparisonPlotApiInfo]] && [llength [info commands ::GX::_viewerGuiComparisonRestoreCheck]]} {_viewerGuiComparisonRestoreCheck $window [datasetPublicationV2DictDefault $state domain_state {}]}
    set hooks [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] workspace_hooks {}]
    if {[dict exists $state custom_state] && [dict exists $hooks validate]} {uplevel #0 [list {*}[dict get $hooks validate] [dict get $state custom_state]]}
    _viewerGuiPCBRestoreCheck $window $state
    _viewerGuiTeXRestoreCheck $window [datasetPublicationV2DictDefault $state domain_state {}]
    _viewerGuiEMRestoreCheck $window [datasetPublicationV2DictDefault $state domain_state {}]
    _viewerGuiWorkbenchRestoreCheck $window [datasetPublicationV2DictDefault $state domain_state {}]
    if {[dict exists $state domain_state markdown_drafts]} {_viewerWorkspaceMarkdownEncode [dict get $state domain_state markdown_drafts]}
    if {[dict exists $state domain_state uml_drafts]} {_viewerWorkspaceUmlEncode [dict get $state domain_state uml_drafts]}
    _viewerDocumentsRestoreCheck $window [datasetPublicationV2DictDefault $state domain_state {}]
    _viewerCanvasRestoreCheck $window [datasetPublicationV2DictDefault $state domain_state {}]
    _viewerGuiScriptLibraryWorkspaceCheck $window [datasetPublicationV2DictDefault $state domain_state {}]
    dict for {id binding} [datasetPublicationV2DictDefault $state bindings {}] {
        if {[dict get $binding kind] eq {document}} {_viewerGuiDocumentRestoreCheck $window $id $binding}
        if {[dict get $binding kind] eq {raster}} {_viewerGuiRasterRestoreCheck $window $id $binding}
    }
}
proc ::GX::_viewerGuiDesignRestoreApply {window state {checked 0}} {
    if {!$checked} {_viewerGuiDesignRestoreCheck $window $state}
    set hooks [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] workspace_hooks {}]
    # Stop only after existing restore admission succeeds. A restore starts a
    # new form lifetime even when its displayed scalar values happen to match.
    _viewerGuiPCBDispose $window
    _viewerGuiTransformDispose $window
    dict set ::GX::ViewerGui::instances $window restoring 1
    try {
        if {[dict exists $state custom_state] && [dict exists $hooks restore]} {uplevel #0 [list {*}[dict get $hooks restore] $window [dict get $state custom_state]]}
        _viewerWorkspaceCppRestore $window $state
        viewerGuiDesignContextSet $window [datasetPublicationV2DictDefault $state domain_state {}]
        set retainedEdit [expr {[dict exists $hooks restore_retained] &&
            [dict exists $::GX::ScientificHistory::viewers $window] &&
            [dict get [scientificHistoryViewerRestoreContext $window] mode] in {undo redo}}]
        if {!$retainedEdit && [dict exists $state gui_properties geometry]} {
            wm geometry $window [dict get $state gui_properties geometry]
        }
        if {[dict exists $state custom_state] && ![dict exists $hooks restore] && ![dict exists $hooks restore_retained]} {dict set ::GX::ViewerGui::instances $window cpp_workspace_state [dict get $state custom_state]}
        _viewerGuiTeXRestore $window
        set restoreValues [_viewerGuiEMRestore $window [dict get $state values]]
        # Only full-state restoration batches these field projections. The
        # broader restoring flag also guards ordinary Plot/Comparison edits.
        set hadRefreshDeferral [dict exists $::GX::ViewerGui::instances $window restore_values_refresh_deferred]
        set priorRefreshDeferral [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] restore_values_refresh_deferred 0]
        dict set ::GX::ViewerGui::instances $window restore_values_refresh_deferred 1
        try {
            set restoredChoices [datasetPublicationV2DictDefault $state choices {}]
            set priorChoices [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] choice_options {}]
            dict for {id choices} $priorChoices {
                if {[dict exists $restoredChoices $id] || ![dict exists $::GX::ViewerGui::instances $window widgets $id]} continue
                set definition [viewerGuiDesignComponent $window $id]
                if {![dict exists $definition properties choices]} continue
                viewerGuiDesignChoicesSet $window $id [dict get $definition properties choices]
                dict unset ::GX::ViewerGui::instances $window choice_options $id
            }
            dict for {id choices} $restoredChoices {
                if {[dict exists $::GX::ViewerGui::instances $window widgets $id]} {viewerGuiDesignChoicesSet $window $id $choices}
            }
            _viewerGuiVisibilityRestore $window [datasetPublicationV2DictDefault $state visibility {}]
            dict for {id value} $restoreValues {
                if {![info exists ::GX::ViewerGui::values($window,$id)]} continue
                set definition [viewerGuiDesignComponent $window $id]
                if {[dict get $definition type] eq {tabs} && $value ne {}} {
                    set page [viewerGuiDesignComponent $window $value]
                    if {[dict get $page type] ne {tab} || [dict get $page parent] ne $id} {error {Saved notebook selection must name its own declared tab}}
                    set widgets [dict get $::GX::ViewerGui::instances $window widgets]
                    if {[viewerGuiDesignComponentVisibleGet $window $value]} {[dict get $widgets $id] select [dict get $widgets $value]}
                } elseif {[dict get $definition type] eq {api_catalog}} {apiBrowserRestore [dict get $::GX::ViewerGui::instances $window widgets $id] $value
                } elseif {[dict get $definition type] in {field toggle choice dataset_selector progress entry combobox checkbutton list}} {viewerGuiDesignValueSet $window $id $value} else {set ::GX::ViewerGui::values($window,$id) $value}
            }
        } finally {
            if {$hadRefreshDeferral} {dict set ::GX::ViewerGui::instances $window restore_values_refresh_deferred $priorRefreshDeferral} else {dict unset ::GX::ViewerGui::instances $window restore_values_refresh_deferred}
        }
        set desired [datasetPublicationV2DictDefault $state bindings {}]
        set prior [dict get $::GX::ViewerGui::instances $window bindings]
        dict for {id binding} $prior {
            if {![dict exists $desired $id]} {
                set widget [dict get $::GX::ViewerGui::instances $window widgets $id]
                foreach child [winfo children $widget] {destroy $child}
                canvas $widget.empty -background white -highlightthickness 0;pack $widget.empty -fill both -expand 1
                dict unset ::GX::ViewerGui::instances $window bindings $id
            }
        }
        dict for {id binding} $desired {
            if {[dict exists $prior $id] && [dict get $prior $id] eq $binding} continue
            if {[dict get $binding kind] eq {diagram}} {viewerGuiDesignDiagramSet $window $id [dict get $binding document_id] [dict get $binding payload] [datasetPublicationV2DictDefault $binding view_state {}]
            } elseif {[dict get $binding kind] eq {document}} {
                _viewerGuiDocumentBindDataset $window $id [dict get $binding dataset_id]
            } elseif {[dict get $binding kind] eq {raster}} {
                _viewerGuiRasterBindDataset $window $id [dict get $binding source dataset_id] $binding
            } elseif {[dict get $binding kind] eq {native2d}} {viewerGuiDesignSourceSet $window $id [dict get $binding request] [dict get $binding source_id]} elseif {[dict get $binding kind] eq {plot}} {
                set plot [viewerGuiDesignPlotSet $window $id [dict get $binding spec] [datasetPublicationV2DictDefault $binding context {}]]
                dict for {panel seriesStates} [datasetPublicationV2DictDefault $binding visibility {}] {dict for {series visible} $seriesStates {::GX::PlotDatasetAPIv4::widgetVisibility $plot $panel $series $visible}}
                if {[dict exists $binding view_axes]} {::GX::PlotDatasetAPIv4::widgetView $plot restore [dict get $binding view_axes]}
                dict set ::GX::ViewerGui::instances $window bindings $id $binding
            }
        }
        _viewerGuiMarkdownRestore $window [datasetPublicationV2DictDefault $state domain_state {}]
        _viewerDocumentsRestore $window [datasetPublicationV2DictDefault $state domain_state {}]
        _viewerCanvasRestore $window [datasetPublicationV2DictDefault $state domain_state {}]
        _viewerGuiScriptLibraryWorkspaceRestore $window [datasetPublicationV2DictDefault $state domain_state {}]
        _viewerGuiNumericRestore $window
        if {[llength [info commands ::GX::comparisonPlotApiInfo]] && [llength [info commands ::GX::_viewerGuiComparisonRestore]]} {_viewerGuiComparisonRestore $window [datasetPublicationV2DictDefault $state domain_state {}]}
        _viewerGuiScientificRestore $window
        _viewerGuiWorkbenchRestore $window
        _viewerGuiPCBRestore $window
        if {[dict exists $state custom_state] && [dict exists $hooks restore_retained]} {
            {*}[dict get $hooks restore_retained] $window [dict get $state custom_state]
        }
        _viewerGuiVisibilitySync $window
    } finally {dict set ::GX::ViewerGui::instances $window restoring 0}
    viewerGuiActionsRefresh $window
}
proc ::GX::viewerGuiDesignSave {path design} {set design [viewerGuiDesignValidate $design];resourceLifecycleWriteBytes $path [encoding convertto utf-8 $design];return $path}
proc ::GX::viewerGuiDesignSourceReady {window component canvas receipt} {
    if {![dict exists $::GX::ViewerGui::instances $window] || ![winfo exists $canvas]} return
    viewerGuiTraceEmit $window $component source_ready [dict create status [dict get $receipt status]]
    viewerGuiActionsRefresh $window
}
proc ::GX::viewerGuiDesignSourceSelected {window component canvas receipt} {
    set detail [dict create status selected hit [dict get $receipt hit]]
    foreach key {source_id source_row_ordinal row_identity_kind} {if {[dict exists $receipt $key]} {dict set detail $key [dict get $receipt $key]}}
    viewerGuiTraceEmit $window $component selected $detail
}
proc ::GX::viewerGuiDesignSourceSet {window component request {expectedSource {}}} {
    if {![viewerGuiDesignGuard $window]} {error {Viewer source binding belongs to a previous Session.}}
    set definition [viewerGuiDesignComponent $window $component]
    if {[dict get $::GX::ViewerGui::instances $window token] eq {}} {dict set ::GX::ViewerGui::instances $window token [interactiveDocumentSessionToken]}
    if {[dict get $definition type] ne {native2d}} {error {Select a Native2D source slot.}}
    set token [curveSourceOpen $::GX::currentSession $request]
    try {
        set descriptor [curveSourceDescribe $token]
        if {$expectedSource ne {} && [dict get $descriptor source_id] ne $expectedSource} {error {Scientific source changed; rebind it explicitly.}}
    } finally {curveSourceClose $token}
    set widget [dict get $::GX::ViewerGui::instances $window widgets $component]
    foreach child [winfo children $widget] {destroy $child}
    set title [datasetPublicationV2DictDefault [dict get $definition properties] title [dict get $::GX::ViewerGui::instances $window design title]]
    set canvas [native2DViewportCurveCreate $widget $::GX::currentSession $request [dict create title $title selected [list ::GX::viewerGuiDesignSourceSelected $window $component] completed [list ::GX::viewerGuiDesignSourceReady $window $component] view_changed [list ::GX::viewerGuiDesignSourceView $window $component]]]
    pack $canvas -fill both -expand 1
    viewerGuiSourceScopeAttach $window $component $canvas
    if {[dict exists $::GX::ViewerGui::instances $window slots context_menu]} {viewerGuiContextMount $window $canvas}
    if {[dict exists $::GX::ViewerGui::instances $window demo_bindings $component]} {dict unset ::GX::ViewerGui::instances $window demo_bindings $component}
    dict set ::GX::ViewerGui::instances $window bindings $component [dict create kind native2d request $request source_id [dict get $descriptor source_id]]
    if {![dict get $::GX::ViewerGui::instances $window restoring] && [dict exists $::GX::ScientificHistory::viewers $window]} {scientificHistoryViewerRecordOperation $window "Bind scientific source $component"}
    viewerGuiTraceEmit $window $component source_bound [dict create status loading source_identity [dict get [native2DViewportCurveDescribe $canvas] source]]
    viewerGuiActionsRefresh $window
    return $canvas
}
proc ::GX::viewerGuiDesignSourceView {window component canvas receipt} {
    if {![dict exists $::GX::ViewerGui::instances $window] || ![winfo exists $canvas]} return
    viewerGuiTraceEmit $window $component view_changed [dict merge {status presentation_only} $receipt]
}
proc ::GX::viewerGuiDesignStateValidate payload {
    if {[dict get $payload schema] ne {gxtxt.viewer_interface_state.v1} || [catch {dict size [dict get $payload values]}]} {error {Invalid declarative Viewer state.}}
    return 1
}
proc ::GX::viewerGuiDesignTableSet {window id rows} {
    set component [viewerGuiDesignComponent $window $id]
    if {[dict get $component type] ne {table} || [llength $rows]>1000 || [string bytelength $rows]>4194304} {error {Use a declared table and a bounded page of at most 1000 rows / 4 MiB.}}
    set widget [dict get $::GX::ViewerGui::instances $window widgets $id]
    set table [uiFieldComponentTableWidget $widget]
    set selected {}
    if {[dict exists $component properties change_action]} {foreach row [$table selection] {lappend selected [$table index $row]}}
    $table delete [$table children {}];foreach row $rows {$table insert {} end -values $row}
    set children [$table children {}]
    foreach index $selected {if {$index<[llength $children]} {$table selection add [lindex $children $index]}}
    if {[datasetPublicationV2DictDefault [dict get $component properties] scrollbars none] in {horizontal both}} {uiFieldInspectionColumnsSchedule $table}
}
proc ::GX::_viewerGuiManagedNumericPreview {design} {
    if {[datasetPublicationV2DictDefault $design target viewer] ne {preview} || [datasetPublicationV2DictDefault [datasetPublicationV2DictDefault $design preview {}] runtime {}] ne {managed_cpp}} {return 0}
    foreach component [dict get $design components] {if {[dict get $component type] ne {document}} {return 1}}
    return 0
}
proc ::GX::_viewerGuiNumericPreviewDesignValidate {design} {
    set capabilities [viewerGuiComponentCapabilities];set surfaces 0
    foreach component [dict get $design components] {
        set id [dict get $component id];set type [dict get $component type];set p [dict get $component properties]
        if {![regexp {^[a-z][a-z0-9_]{0,47}$} $id] || [string match gxpreview_* $id]} {error {Managed numeric Preview requires stable unreserved control IDs}}
        if {$type ni [viewerGuiPreviewComponentTypes $design]} {error {Managed numeric Preview supports read-only canonical Plot/table and presentation controls only}}
        foreach key [dict keys $p] {
            if {![dict exists $capabilities $type properties $key]} {error {Unsupported numeric Preview component property}}
            if {$type eq {plot} && $key ni {title plot_form}} {error {Numeric Preview Plots bind only the host's actual canonical Dataset}}
            if {$type eq {section} && $key ni {title padding plot_dataset plot_x plot_y plot_probe plot_x_scale plot_y_scale scientific_preview_components}} {error {Numeric Preview section has an unsupported scientific facility}}
            if {$key in {component_visibility diagram_tool raster_tool raster_command cad_action change_action}} {error {Numeric Preview has no mutation or alternate host capability}}
        }
        if {$type in {plot table}} {incr surfaces}
    }
    if {!$surfaces} {error {Managed numeric Preview requires a real Plot or read-only table}}
    dict for {id handler} [dict get $design handlers] {
        if {[datasetPublicationV2DictDefault $handler effect unbound] ni {presentation unbound}} {error {Numeric Preview handlers must be presentation-only}}
    }
    if {![dict exists $design requirements VIEWER_GUI_HOST_API_v1] || [dict get $design requirements VIEWER_GUI_HOST_API_v1]!=1} {error {Numeric Preview requires the typed Viewer GUI Host context}}
    _viewerGuiPlotDesignValidate $design
}
proc ::GX::_viewerGuiPreviewDesignValidate {design} {
    if {![dict exists $design preview]} {error {Preview Module requires compatibility options}}
    if {[dict exists $design initial_action]} {
        set initial [dict get $design initial_action]
        set declaration [dict get $design handlers $initial]
        if {[datasetPublicationV2DictDefault $declaration effect {}] ne {presentation} || ![datasetPublicationV2DictDefault $declaration available 1]} {error {Preview initial action must be an available presentation-only handler}}
        set bound 0
        foreach component [dict get $design components] {
            if {[dict get $component type] eq {action} && [datasetPublicationV2DictDefault [dict get $component properties] action {}] eq $initial} {set bound 1}
        }
        if {!$bound} {error {Preview initial action must have a declared action control}}
    }
    set options [dict get $design preview]
    foreach key [dict keys $options] {if {$key ni {runtime dataset_contracts view_role match_producer_modules match_source_modules match_producer_versions match_provenance match_metadata match_semantic_roles match_source_contracts}} {error {Unknown Preview compatibility option}}}
    dict for {key value} $options {
        if {[string bytelength $value]>4096 || [regexp {[\x00\r\n]} $value]} {error {Preview compatibility values must be bounded single-line text}}
        if {$key eq {match_metadata}} {
            if {[catch {dict size $value}] || [dict size $value]>32} {error {Preview metadata constraints require a bounded dictionary}}
            dict for {name expected} $value {_datasetMetadataValidateKey $name}
        } elseif {$key ni {runtime view_role match_provenance dataset_contracts}} {
            if {[llength $value]>32 || [llength [lsort -unique $value]]!=[llength $value]} {error {Preview match list must be bounded and unique}}
            foreach item $value {if {![regexp {^[A-Za-z0-9_][A-Za-z0-9_.:+-]*$} $item]} {error {Invalid Preview match identity}}}
        }
    }
    _datasetPreviewProviderContracts [dict get $options dataset_contracts]
    if {[dict exists $options runtime]} {
        if {[dict get $options runtime] ne {managed_cpp}} {error {Unknown managed Preview runtime}}
        if {[datasetPublicationV2DictDefault $options view_role complementary] ni {primary complementary}} {error {Managed Preview role must be primary or complementary}}
        if {[dict exists $design initial_action]} {error {Managed Preview starts through its compiled open event}}
        if {[_viewerGuiManagedNumericPreview $design]} {_viewerGuiNumericPreviewDesignValidate $design;return}
        set panes {};set documentKind {}
        foreach component [dict get $design components] {
            set p [dict get $component properties]
            if {[dict get $component type] ne {document} || [dict get $component parent] ne {canvas} || [dict get $p kind] ni {markdown uml} || [datasetPublicationV2DictDefault $p mode read_only] ne {read_only}} {error {Managed document Preview requires read-only canonical Markdown/UML panes in the standard Preview host}}
            set kind [dict get $p kind]
            if {$documentKind ne {} && $documentKind ne $kind} {error {Managed Preview panes must share one document kind}}
            set documentKind $kind
            set pane [datasetPublicationV2DictDefault $p pane [expr {$kind eq {uml}?{diagram}:{rendered}}]]
            if {$pane in $panes} {error {Managed Preview declares each document pane once}}
            lappend panes $pane
        }
        if {[llength $panes]>[expr {$documentKind eq {uml}?3:4}]} {error {Managed Preview exceeds the declared document family pane limit}}
        return
    }
    if {[datasetPublicationV2DictDefault $options view_role complementary] ne {complementary}} {error {Authored GUI Preview modules contribute complementary panes}}
    # The same UI Field definitions own widgets in both targets. Native Viewer
    # surfaces, Workspace/History and menu hosts have no Preview GUI admission.
    set fields [uiFieldComponentCapabilities]
    foreach c [dict get $design components] {
        set id [dict get $c id];set type [dict get $c type];set p [dict get $c properties]
        if {![regexp {^[a-z][a-z0-9_]{0,47}$} $id] || [string match gxpreview_* $id]} {error {Preview component IDs have at most 48 characters; gxpreview_ is reserved}}
        if {![dict exists $fields $type]} {error "CORE gap: '$type' has no public Preview GUI component; use existing Preview view actions and panels"}
        set allowed [dict get $fields $type properties]
        foreach key [dict keys $p] {
            if {![dict exists $allowed $key] && $key ni {change_action preview_context preview_operation preview_anchor}} {error "CORE gap: Preview component '$id' does not support '$key'"}
        }
        if {[dict exists $p preview_context] && ($type ni {label status} || [dict get $p preview_context] ni {dataset_id session_token component_id})} {error {Preview context labels support Dataset, Session and component identity}}
        if {[dict exists $p preview_operation] && ($type ne {action} || [dict get $p preview_operation] ni {fit zoom_in zoom_out})} {error {Preview actions support fit, zoom_in and zoom_out}}
        if {[dict exists $p preview_anchor] && ($type ne {panel} || [dict get $p preview_anchor] ni {top-left top-center top-right center-left center center-right bottom-left bottom-center bottom-right})} {error {Preview panels require a public viewport anchor}}
    }
}
proc ::GX::viewerGuiDesignPreviewMount {design host callback} {
    set design [viewerGuiDesignValidate $design]
    if {[datasetPublicationV2DictDefault $design target viewer] ne {preview}} {error {Select the Preview Module target}}
    set context [datasetPreviewGuiContext $host]
    set icons [datasetPublicationV2DictDefault $design icons {}]
    # Slot containers preserve the established design grid without a Viewer
    # shell. Every widget and overlay remains owned by the real Preview host.
    set row 0
    foreach slot {toolbar inspector canvas footer menubar} {
        set slotWidget [datasetPreviewGuiControlCreate $host gxpreview_$slot panel {} [dict create layout [dict create row $row column 0 sticky nsew weight [expr {$slot eq {canvas}}]] icons $icons]]
        set pane [winfo parent $slotWidget]
        grid rowconfigure $pane $row -weight [expr {$slot eq {canvas}}]
        incr row
    }
    foreach c [_viewerGuiDesignParentOrder [dict get $design components]] {
        set id [dict get $c id];set type [dict get $c type];set p [dict get $c properties]
        set parent [dict get $c parent]
        if {$parent in {toolbar inspector canvas footer menubar}} {set parent gxpreview_$parent}
        set overlay [datasetPublicationV2DictDefault $p preview_anchor {}]
        set identity [datasetPublicationV2DictDefault $p preview_context {}]
        foreach key {change_action preview_context preview_operation preview_anchor} {if {[dict exists $p $key]} {dict unset p $key}}
        if {$overlay ne {}} {
            if {![dict get $context viewport_available]} {error {This Preview source has no public Plot viewport for the declared panel}}
            datasetPreviewGuiPanelCreate $host $id [datasetPublicationV2DictDefault $p title $id] $overlay
        } elseif {[_viewerGuiManagedNumericPreview $design] && $type eq {plot}} {
            set plotProperties {};if {[dict exists $p title]} {dict set plotProperties title [dict get $p title]}
            datasetPreviewGuiPlotCreate $host $id $plotProperties [dict create parent $parent layout [dict get $c layout] icons $icons]
        } elseif {[_viewerGuiManagedNumericPreview $design] && $type eq {dataset_selector}} {
            # A numeric Preview always consults its exact current Dataset. A
            # disabled single-choice field cannot select a foreign source.
            datasetPreviewGuiControlCreate $host $id choice [dict create label [datasetPublicationV2DictDefault $p label Dataset] choices [list [dict get $context dataset_id]] default [dict get $context dataset_id]] [dict create parent $parent layout [dict get $c layout] icons $icons]
            datasetPreviewGuiControlState $host $id {enabled 0}
        } else {
            datasetPreviewGuiControlCreate $host $id $type $p [dict create parent $parent layout [dict get $c layout] callback $callback icons $icons]
            if {$identity ne {}} {
                set key [expr {$identity eq {session_token} ? {token} : $identity}]
                datasetPreviewGuiControlSet $host $id "$identity: [datasetPublicationV2DictDefault $context $key unavailable]"
            }
        }
    }
    # A sole weighted notebook is the canvas viewport, not a request to make
    # every hidden page simultaneously fit. Structural slot padding/empty rows
    # must not steal its live allocation. Authored controls and page overflow
    # retain their own layout, paths and existing shared owners.
    set childrenByParent {}
    foreach component [dict get $design components] {
        dict lappend childrenByParent [dict get $component parent] $component
    }
    set canvasChildren [datasetPublicationV2DictDefault $childrenByParent canvas {}]
    if {[llength $canvasChildren]==1 &&
        [dict get [lindex $canvasChildren 0] type] eq {tabs} &&
        [datasetPublicationV2DictDefault [dict get [lindex $canvasChildren 0] layout] weight 0]>0} {
        foreach slot {toolbar inspector canvas footer menubar} {
            set widget [dict get [_datasetPreviewGuiControl $host gxpreview_$slot] widget]
            $widget configure -padding 0
            grid configure $widget -padx 0 -pady 0
            if {$slot eq {canvas}} {
                grid propagate $widget 0
                $widget configure -width 1 -height 1
            }
        }
        # Default control gaps must not consume the small scientific viewport.
        # Explicit authored padding remains authoritative.
        foreach slot {toolbar footer} {
            foreach component [datasetPublicationV2DictDefault $childrenByParent $slot {}] {
                if {[dict exists $component layout padding]} continue
                set widget [dict get [_datasetPreviewGuiControl $host [dict get $component id]] widget]
                if {[winfo manager $widget] eq {grid}} {grid configure $widget -pady 0}
            }
        }
        # The declared zero-padding Plot already owns its complete page.
        # Do not add the generic tab and panel insets around that viewport.
        set notebook [dict get [lindex $canvasChildren 0] id]
        foreach page [datasetPublicationV2DictDefault $childrenByParent $notebook {}] {
            if {[dict get $page type] ne {tab}} continue
            set content [datasetPublicationV2DictDefault $childrenByParent [dict get $page id] {}]
            if {[llength $content]!=1} continue
            set plot [lindex $content 0]
            if {[dict get $plot type] ne {plot} ||
                [datasetPublicationV2DictDefault [dict get $plot layout] padding {}] ne {0} ||
                [datasetPublicationV2DictDefault [dict get $plot layout] weight 0]<=0} continue
            foreach id [list [dict get $page id] [dict get $plot id]] {
                set widget [dict get [_datasetPreviewGuiControl $host $id] widget]
                $widget configure -padding 0
            }
        }
    }
    # The same adaptive grid owner used by native tab pages retains every
    # control's parent/path and original fitting grid. Its wheel and focus
    # projection reveals an overflowing generated pane without another host.
    uiFieldTabOverflowAttach $pane
    if {[dict exists $design initial_action]} {
        foreach component [dict get $design components] {
            if {[dict get $component type] ne {action} || [datasetPublicationV2DictDefault [dict get $component properties] action {}] ne [dict get $design initial_action]} continue
            # Same authored callback and live source/module guard as user input.
            # Only bounded context metadata/choices may initialize here; scientific
            # reads, imports and scans remain explicit user actions.
            datasetPreviewGuiContext $host
            {*}$callback $host [dict create control_id [dict get $component id] type action event invoke value {} mount 1]
            datasetPreviewGuiContext $host
            break
        }
    }
    return [dict create target preview controls [llength [dict get $design components]]]
}
proc ::GX::viewerGuiDesignValidate design {
    foreach field {schema title module_id provider_id version geometry requirements components handlers origin} {if {![dict exists $design $field]} {error "Viewer design requires '$field'."}}
    foreach field [dict keys $design] {if {$field ni {schema title module_id provider_id version geometry requirements extensions components handlers origin shell initial_action icons catalog target preview contract_visualizer session_default_enabled}} {error "Unknown Viewer design field '$field'."}}
    if {[dict exists $design contract_visualizer]} {
        set role [dict get $design contract_visualizer]
        foreach key [dict keys $role] {if {$key ni {id name contracts targets inheritance document_kinds media_types formats source_note_open match_provenance_fields}} {error {Unknown Contract Visualizer authoring field}}}
        if {[dict exists $role match_provenance_fields]} {_contractVisualizerProvenanceFields [dict get $role match_provenance_fields]}
        if {[dict exists $role id] && ![regexp {^[a-z][a-z0-9_]{0,63}$} [dict get $role id]]} {error {Visualizer provider ID must be a stable identifier}}
        if {[dict exists $role name] && ([string length [dict get $role name]]>200 || [regexp {[\r\n\x00]} [dict get $role name]])} {error {Visualizer name must be bounded single-line text}}
        foreach key {contracts targets document_kinds media_types formats} {
            if {![dict exists $role $key]} continue
            if {[string bytelength [dict get $role $key]]>4096} {error {Visualizer authoring list exceeds its bound}}
            _contractVisualizerList [dict get $role $key]
        }
        if {[dict exists $role inheritance] && [dict get $role inheritance] ni {exact declared}} {error {Visualizer inheritance must be exact or declared}}
        if {[dict exists $role source_note_open] && [dict get $role source_note_open] ni {none source_editor_first}} {error {Source-note Open policy must be none or source_editor_first}}
    }
    set target [datasetPublicationV2DictDefault $design target viewer]
    if {$target ni {viewer preview}} {error {Design target must be viewer or preview}}
    if {[dict exists $design session_default_enabled] && ($target ne {viewer} || [dict get $design session_default_enabled] ni {0 1})} {
        error {Session default activation requires a Viewer and a 0 or 1 value.}
    }
    if {[dict exists $design initial_action] && ![dict exists $design handlers [dict get $design initial_action]]} {error {Initial action must name a declared public handler}}
    if {[dict exists $design shell]} {
        foreach key [dict keys [dict get $design shell]] {if {$key ni {inspector_width inspector_side status}} {error {Unknown Viewer shell property.}}}
        set width [datasetPublicationV2DictDefault [dict get $design shell] inspector_width 320]
        if {[datasetPublicationV2DictDefault [dict get $design shell] inspector_side left] ni {left right}} {
            error {Inspector side must be left or right.}
        }
        if {![string is integer -strict $width] || $width<200 || $width>600} {error {Inspector width must be 200–600 pixels.}}
    }
    if {[dict get $design schema] ne {gxtxt.viewer_design.v1}} {error {Unsupported Viewer design schema.}}
    if {[string trim [dict get $design title]] eq {} || [string length [dict get $design title]]>200 || [regexp {[\r\n]} [dict get $design title]]} {error {Use a single-line Viewer title of 1–200 characters.}}
    if {![regexp "^${target}\\.\[a-z\]\[a-z0-9_\]*$" [dict get $design module_id]] || ![regexp {^[a-z][a-z0-9_]*$} [dict get $design provider_id]] || ![regexp {^[0-9]+\.[0-9]+\.[0-9]+$} [dict get $design version]]} {error "Use a stable ${target}.lowercase_id, provider ID and semantic version."}
    if {$target eq {preview}} {_viewerGuiPreviewDesignValidate $design} elseif {[dict exists $design preview]} {error {Preview options require the Preview Module target}}
    if {![regexp {^[0-9]{3,4}x[0-9]{3,4}$} [dict get $design geometry]]} {error {Runtime geometry must be WIDTHxHEIGHT.}}
    if {[string bytelength $design]>4194304 || [llength [dict get $design components]]>1000} {error {Viewer design exceeds its 4 MiB / 1000-component bound.}}
    set icons [viewerGuiIconsValidate [datasetPublicationV2DictDefault $design icons {}]]
    if {[dict exists $design catalog]} {
        dict for {key value} [dict get $design catalog] {
            if {$key ni {semantic_group group_title short_title icon}} {error {Unknown Viewer catalog field}}
            if {[string length $value]>200 || [regexp {[\r\n\x00]} $value]} {error {Viewer catalog values must be bounded single-line text}}
            if {$key eq {semantic_group} && ![regexp {^[a-z][a-z0-9_]{0,63}$} $value]} {error {Viewer semantic group must be a stable identifier}}
            if {$key eq {icon} && ![dict exists $icons $value]} {error {Viewer catalog icon must name an admitted project icon}}
        }
    }
    set capabilities [viewerGuiComponentCapabilities];set ids {};set cells {};set singletons {}
    set versions {VIEWER_GUI_HOST_API_v1 1 PREVIEW_COMPONENT_GUI_API_v1 1}
    dict for {type capability} $capabilities {if {[dict get $capability status] eq {AVAILABLE}} {dict set versions [dict get $capability api_id] [dict get $capability api_version]}}
    foreach {api command} {SCIENTIFIC_EXECUTION_API_v1 ::GX::scientificExecutionApiInfo QUANTITATIVE_RASTER_API_v1 ::GX::quantitativeRasterApiInfo SCRIPT_JOB_API_v1 ::GX::scriptJobApiInfo PARALLEL_EXECUTION_API_v1 ::GX::parallelExecutionApiInfo SCIENTIFIC_LIBRARY_MANAGER_API_v1 ::GX::ScientificLibraryManagerAPIv1::apiInfo FILE_PUBLICATION_API_v1 ::GX::filePublicationApiInfo STDERR_DIAGNOSTICS_API_v1 ::GX::stderrDiagnosticsApiInfo} {
        if {[llength [info commands $command]]} {dict set versions $api [dict get [$command] api_version]}
    }
    if {[llength [info commands ::GX::datasetTransformExecuteResponsive]]} {dict set versions DATASET_TRANSFORM_API_v1 1}
    if {[dict exists $design requirements NUMERIC_API_v1]} {
        modulePublicApiActivate math.numeric NUMERIC_API_v1
        dict set versions NUMERIC_API_v1 [dict get [::GX::NumericAPIv1::apiInfo] api_version]
    }
    if {[dict exists $design requirements ELECTROMAGNETIC_SIMULATION_API_v1]} {
        modulePublicApiActivate math.electromagnetic_simulation ELECTROMAGNETIC_SIMULATION_API_v1
        dict set versions ELECTROMAGNETIC_SIMULATION_API_v1 [dict get [::GX::ElectromagneticSimulation::apiInfo] api_version]
    }
    foreach {api command version} {OCR_LAYOUT_API_v1 ::GX::OCRLayoutAPIv1::apiInfo 1 TABLE_EXTRACTOR_API_v1 ::GX::TableExtractorAPIv1::apiInfo 1 DATASET_FILE_PUBLICATION_API_v1 ::GX::datasetFilePublicationPublish 1 DATASET_PUBLICATION_API_v2 ::GX::datasetPublicationV2Prepare 2} {
        if {[llength [info commands $command]]} {dict set versions $api $version}
    }
    dict set versions NATIVE_WORKSPACE_API_v1 1
    if {[llength [info commands ::GX::scriptLibraryApiInfo]]} {dict set versions SCRIPT_LIBRARY_API_v1 1}
    if {[llength [info commands ::GX::comparisonPlotApiInfo]]} {dict set versions COMPARISON_PLOT_API_v1 [dict get [comparisonPlotApiInfo] api_version]}
    if {[llength [info commands ::GX::moduleTargetedAnalysisApiInfo]]} {dict set versions MODULE_TARGETED_ANALYSIS_API_v1 [dict get [moduleTargetedAnalysisApiInfo] api_version]}
    dict for {api requiredVersion} [dict get $design requirements] {
        if {[dict exists $versions $api]} continue
        set owners {}
        foreach module $::GX::moduleOrder {if {$api in [modulePublicApiIds $module]} {lappend owners $module}}
        if {[llength $owners]!=1} {error "Required public API has no unique declared owner: $api"}
        set module [lindex $owners 0]
        set descriptor [parseIni [moduleField $module descriptor {}]]
        set declared [descriptorValue $descriptor public_api.$api api_version {}]
        if {![string is integer -strict $declared] || $declared<1 || $declared ne $requiredVersion} {error {Required public API/version differs from its actual descriptor}}
        modulePublicApiActivate $module $api
        dict set versions $api $declared
    }
    dict for {component extension} [datasetPublicationV2DictDefault $design extensions {}] {
        set definition {};foreach item [dict get $design components] {if {[dict get $item id] eq $component} {set definition $item;break}}
        if {$definition eq {} || [dict get $definition type] ne {native2d} || [datasetPublicationV2DictDefault [dict get $definition properties] source_kind {}] ne {canvas}} {error {Viewer extension must target its declared Native2D Canvas component}}
        set contract [dict get [_nativeCanvasExtensionDefinition $extension] contract]
        if {![dict exists $design requirements [dict get $contract api_id]] || [dict get $design requirements [dict get $contract api_id]] ne [dict get $contract api_version]} {error {Viewer extension requires its actual activated public API/version}}
    }
    dict for {api version} [dict get $design requirements] {if {![dict exists $versions $api] || ![string is integer -strict $version] || [dict get $versions $api]!=$version} {error "Unavailable CORE API/version: $api @ $version"}}
    # Index every declaration first: a parent may follow its child without
    # changing either one's public one-based SDK component number.
    foreach component [dict get $design components] {
        foreach key {id type parent properties layout} {if {![dict exists $component $key]} {error "Component requires '$key'."}}
        set id [dict get $component id]
        if {![regexp {^[a-z][a-z0-9_]*$} $id] || [dict exists $ids $id] || $id in {toolbar inspector canvas footer menubar}} {error "Duplicate or invalid component ID '$id'."}
        dict set ids $id [dict get $component type]
    }
    _viewerGuiVisibilityDesignValidate $design
    _viewerGuiDesignParentOrder [dict get $design components]
    foreach component [dict get $design components] {
        foreach key {id type parent properties layout} {if {![dict exists $component $key]} {error "Component requires '$key'."}}
        foreach key [dict keys $component] {if {$key ni {id type parent properties layout}} {error "Unknown component field '$key'."}}
        set id [dict get $component id];set type [dict get $component type];set parent [dict get $component parent]
        if {![dict exists $capabilities $type] || [dict get $capabilities $type status] ne {AVAILABLE}} {error "Unavailable CORE component '$type'."}
        set api [dict get $capabilities $type api_id]
        if {![dict exists $design requirements $api]} {error "Component '$id' needs a declared $api capability requirement."}
        if {$parent ni {toolbar inspector canvas footer menubar} && ![dict exists $ids $parent]} {error "Parent '$parent' must be a declared container."}
        if {$type in {command_toolbar context_menu history workspace help}} {
            if {$type in $singletons} {error "Only one '$type' host belongs to a Viewer shell."}
            lappend singletons $type
        }
        if {$type eq {context_menu} && $parent ne {canvas}} {error {The main contextual menu belongs to the canvas slot.}}
        if {$type in {workspace history} && $parent ne {footer}} {error {Workspace and History use the shell footer declaration.}}
        if {$type eq {help} && $parent ni {toolbar footer}} {error {Help uses the shell toolbar or footer declaration.}}
        if {$type eq {command_toolbar} && $parent ne {toolbar} &&
            [datasetPublicationV2DictDefault $ids $parent {}] ni {panel section}} {
            error {A command toolbar needs the shell toolbar or a declared panel or section.}
        }
        if {$parent eq {menubar} && $type ne {menu}} {error {Only menu components belong to the menubar.}}
        if {$type eq {menu} && $parent ne {menubar}} {error {Menus require the menubar slot.}}
        if {[dict exists $ids $parent]} {
            set parentType [dict get $ids $parent]
            if {$parentType ni {panel section splitter tabs tab}} {error "Component '$parent' is not a container."}
            if {($parentType eq {tabs}) != ($type eq {tab})} {error {A tab must be inside tabs, and tabs contain only tab pages.}}
        } elseif {$type eq {tab}} {error {A tab requires a tabs parent.}}
        set properties [dict get $component properties]
        if {[dict exists $properties alpha] && ($type ne {field} || [datasetPublicationV2DictDefault $properties datatype string] ne {color})} {error {Alpha is an option of an existing color field only}}
        set allowed [dict get $capabilities $type properties]
        if {$type eq {command_toolbar} && [dict exists $properties overlay_targets]} {
            set targets [dict get $properties overlay_targets]
            if {$parent eq {toolbar} || ![llength $targets] || [llength [lsort -unique $targets]]!=[llength $targets]} {
                error {A canvas toolbar overlay requires unique surface targets in a declared panel or section.}
            }
            foreach target $targets {
                if {[datasetPublicationV2DictDefault $ids $target {}] ni {native3d panel}} {
                    error "Canvas toolbar target '$target' is not a declared Native3D viewport or surface panel."
                }
                foreach candidate [dict get $design components] {
                    if {[dict get $candidate id] eq $target && [dict get $candidate parent] ne $parent} {
                        error "Canvas toolbar target '$target' must share the toolbar's parent."
                    }
                }
            }
        }
        if {$type eq {help} && ([datasetPublicationV2DictDefault $properties alignment standard] ni {standard end} ||
            ([dict exists $properties alignment] && $parent eq {toolbar}))} {
            error {Help alignment is a menubar option: choose standard or end.}
        }
        if {$type eq {history} && [datasetPublicationV2DictDefault $properties presentation full] ni {full commands}} {
            error {History presentation must be full or commands.}
        }
        if {$type eq {document}} {
            if {[datasetPublicationV2DictDefault $properties kind {}] ni {html pdf code table tex markdown uml}} {error {Unsupported canonical document kind}}
            if {[datasetPublicationV2DictDefault $properties mode read_only] ni {read_only editable} || ([datasetPublicationV2DictDefault $properties mode read_only] eq {editable} && [dict get $properties kind] ni {tex markdown uml})} {error {Only declared Markdown, TeX or UML source forms are editable}}
            if {[dict exists $properties pane]} {
                set kind [dict get $properties kind];set panes [expr {$kind eq {uml}?{diagram source metadata}:{rendered source metadata associated_source}}]
                if {$kind ni {markdown uml} || [dict get $properties pane] ni $panes} {error {Document pane must match its declared Markdown or UML kind}}
            }
        }
        if {$type eq {api_catalog}} {
            set language [datasetPublicationV2DictDefault $properties language Public]
            if {$language ni {Public Python Octave Cpp}} {error {API Catalog language must be Python, Octave or Cpp}}
            set surfaces {{All public} {Script Bridge} {C++ documentation} {C++ SDK} {Trusted host}}
            if {[dict exists $properties surface] && [dict get $properties surface] ni $surfaces} {error {API Catalog surface does not match its language}}
            if {[datasetPublicationV2DictDefault $properties presentation full] ni {full compact}} {error {API Catalog presentation must be full or compact}}
            if {[string length [datasetPublicationV2DictDefault $properties query {}]]>256} {error {API Catalog query exceeds 256 characters}}
        }
        if {$type eq {table} && [datasetPublicationV2DictDefault $properties scrollbars none] ni {none vertical horizontal both}} {error {Table scrollbars must be none, vertical, horizontal or both.}}
        if {$type eq {tabs} && [datasetPublicationV2DictDefault $properties tab_position north] ni {north west}} {error {Tab position must be north or west}}
        if {$type eq {dataset_selector} && [datasetPublicationV2DictDefault $properties content_kind {}] ni {{} html pdf code table raster markdown uml document_image}} {error {Unsupported canonical Dataset content_kind}}
        dict for {key value} $properties {
            if {![dict exists $allowed $key]} {error "Unsupported $type property '$key'."}
            set datatype [dict get $allowed $key]
            if {$datatype eq {boolean} && ![string is boolean -strict $value]} {error "Invalid boolean '$key'."}
            if {$datatype eq {number} && (![string is double -strict $value] || [catch {expr {abs(double($value))<Inf}} finite] || !$finite)} {error "Invalid finite number '$key'."}
            if {$datatype eq {identifier} && ![regexp {^[a-z][a-z0-9_]*$} $value]} {error "Invalid action identifier '$value'."}
            if {$datatype eq {dictionary} && [catch {dict size $value}]} {error "Property '$key' requires a dictionary."}
            if {$datatype eq {list} && [catch {llength $value}]} {error "Property '$key' requires a valid list."}
            if {$key in {width height wraplength padding} && (![string is integer -strict $value] || $value<0 || $value>2000)} {error "Property '$key' requires an integer from 0 to 2000."}
        }
        _viewerGuiCommandIconsValidate $type $properties $icons
        if {[dict exists $properties icon]&&[dict get $properties icon] ne {}} {
            if {![dict exists $icons [dict get $properties icon]]} {error "Missing project icon: [dict get $properties icon]"}
            if {[datasetPublicationV2DictDefault $properties presentation icon_text] eq {icon_only} && [string trim [datasetPublicationV2DictDefault $properties label [datasetPublicationV2DictDefault $properties text {}]]] eq {} && [string trim [datasetPublicationV2DictDefault $properties tooltip {}]] eq {}} {error {Icon-only controls require an accessible text label or tooltip}}
            if {[datasetPublicationV2DictDefault $properties presentation icon_text] ni {icon_only text_only icon_text}||[datasetPublicationV2DictDefault $properties icon_position left] ni {left right top bottom}||[datasetPublicationV2DictDefault $properties icon_size 24] ni {16 24 32 48}||[datasetPublicationV2DictDefault $properties icon_spacing 4] ni {0 2 4 6 8 12}} {error {Invalid typed icon presentation, placement, size or spacing}}
        }
        foreach key {icon_disabled icon_hover icon_selected} {
            set stateIcon [datasetPublicationV2DictDefault $properties $key {}]
            if {$stateIcon eq {}} continue
            if {[datasetPublicationV2DictDefault $properties icon {}] eq {} || ![dict exists $icons $stateIcon]} {error "Icon state $key requires a normal icon and an existing project resource"}
        }
        if {$type eq {splitter} && [datasetPublicationV2DictDefault $properties orientation horizontal] ni {horizontal vertical}} {error {Splitter orientation must be horizontal or vertical.}}
        if {$type eq {native2d} && [datasetPublicationV2DictDefault $properties diagram_catalog {}] ne {}} {native2DGeometryDiagramCatalog [dict get $properties diagram_catalog]}
        if {$type eq {native2d} && [dict exists $properties source_kind]} {
            if {[dict get $properties source_kind] ni {raster canvas} || [datasetPublicationV2DictDefault $properties diagram_catalog {}] ne {}} {error {Native2D source_kind raster/canvas cannot also declare a diagram catalog}}
            if {[dict get $properties source_kind] eq {canvas}} {
                _nativeCanvasExtent [datasetPublicationV2DictDefault $properties canvas_width 1024] [datasetPublicationV2DictDefault $properties canvas_height 768]
                set rgba [datasetPublicationV2DictDefault $properties canvas_background {1 1 1 1}]
                if {[llength $rgba]!=4} {error {Canvas background requires normalized RGBA}}
                foreach value $rgba {_nativeCanvasNumber $value 0 1 background}
                uiFieldNormalize {type boolean} [datasetPublicationV2DictDefault $properties canvas_controls 1]
            }
        }
        if {$type eq {section} && [dict exists $properties scientific_provider]} {
            if {![dict exists $design requirements SCIENTIFIC_EXECUTION_API_v1] || [dict get $design requirements SCIENTIFIC_EXECUTION_API_v1]!=1} {error {Scientific form requires SCIENTIFIC_EXECUTION_API_v1@1}}
            if {[dict get $properties scientific_provider] ne {core.ngspice.circuit}} {error {Unsupported declared scientific source profile}}
        }
        if {$type eq {field} && [datasetPublicationV2DictDefault $properties datatype string] ni {string integer double number boolean choice color}} {error {Unsupported UI Field datatype.}}
        if {$type in {field toggle choice}} {
            set descriptor [uiFieldComponentDescriptor $type $properties]
            # Ask the value owner to admit both endpoints against the complete
            # range, even when no initial value was declared. No widget or
            # design model has changed at this point.
            set bounds [dict create type number]
            foreach key {min max} {if {[dict exists $descriptor $key]} {dict set bounds $key [uiFieldNormalize {type number} [dict get $descriptor $key]]}}
            foreach key {min max} {if {[dict exists $bounds $key]} {uiFieldNormalize $bounds [dict get $bounds $key]}}
            # Existing optional empty/unset values remain admitted. A declared
            # nonempty initial value must obey the actual mounted descriptor.
            if {[dict exists $properties default] && [dict get $properties default] ne {}} {uiFieldNormalize $descriptor [dict get $properties default]}
        }
        if {$type eq {plot} && [datasetPublicationV2DictDefault $properties empty_style canvas] ni {blank canvas}} {error {Unsupported empty Plot style.}}
        if {$type eq {native3d}} {
            if {[datasetPublicationV2DictDefault $properties projection perspective] ni {perspective orthographic}} {error {Native3D projection must be perspective or orthographic.}}
            foreach key {camera_position camera_target camera_up} {if {[dict exists $properties $key]} {viewerTriple [dict get $properties $key] $key}}
            foreach key {width height} {if {[dict exists $properties $key]&&[dict get $properties $key]<160} {error {Native3D dimensions must be at least 160 pixels.}}}
        }
        if {$type eq {cad_sketch}} {
            if {![dict exists $design requirements NATIVE2D_API_v1] || [dict get $design requirements NATIVE2D_API_v1]!=1} {error {Editable Sketch requires NATIVE2D_API_v1@1}}
            if {[datasetPublicationV2DictDefault $properties presentation canvas] ni {viewer canvas}} {error {Sketch control presentation must be viewer or canvas}}
            unitRegistryConversionPlan [datasetPublicationV2DictDefault $properties working_unit mm] mm
            if {[dict exists $properties plane]} {::GX::NativeCadSketch::validate [dict create format gxtxt.native_cad_sketch.v1 working_unit [datasetPublicationV2DictDefault $properties working_unit mm] plane [dict get $properties plane]]}
        }
        if {[dict exists $properties cad_action]} {
            set pair [dict get $properties cad_action]
            if {[llength $pair]!=2 || ![dict exists [native2DCadActions] [lindex $pair 1]]} {error {CAD action binding requires a declared Sketch ID and a catalogued action ID}}
            set target {};foreach item [dict get $design components] {if {[dict get $item id] eq [lindex $pair 0]} {set target [dict get $item type]}}
            if {$target ne {cad_sketch}} {error {CAD action target must be a declared Sketch component}}
        }
        if {[dict exists $properties cad_context]} {
            set target {};foreach item [dict get $design components] {if {[dict get $item id] eq [dict get $properties cad_context]} {set target [dict get $item type]}}
            if {$type ne {context_menu} || $target ne {cad_sketch} || [dict exists $properties semantic_viewport]} {error {CAD context requires its declared Sketch component and cannot also bind another semantic viewport}}
        }
        if {[dict exists $properties diagnostics_owner]} {
            if {$type ne {section} || [dict get $properties diagnostics_owner] ne {stderr}} {error {Unsupported diagnostic consultation owner}}
            if {![dict exists $design requirements STDERR_DIAGNOSTICS_API_v1] || [dict get $design requirements STDERR_DIAGNOSTICS_API_v1]!=1} {error {Diagnostics form requires STDERR_DIAGNOSTICS_API_v1@1}}
        }
        if {$type eq {list} && [datasetPublicationV2DictDefault $properties selectmode browse] ni {browse single multiple extended}} {error {Unsupported native list selection mode.}}
        if {[datasetPublicationV2DictDefault $properties menu_only 0] && [datasetPublicationV2DictDefault $properties shortcut {}] ne {}} {error {Menu-only actions cannot register global shortcuts}}
        set layout [dict get $component layout]
        foreach key [dict keys $layout] {if {$key ni {row column rowspan columnspan weight padding sticky minimum_width minimum_height manager side fill expand anchor padx pady slot}} {error "Unsupported layout property '$key'."}}
        if {[dict exists $layout slot]} {
            set slot [dict get $layout slot]
            if {$target ne {viewer} || $type ne {panel} || $parent ne {canvas} || $slot ne {inspector}} {
                error {Only a Viewer panel declared in the canvas can move to the inspector presentation slot.}
            }
            set parent $slot
        }
        set manager [datasetPublicationV2DictDefault $layout manager grid]
        if {$manager ni {grid pack}} {error {Use the public grid or pack container layout.}}
        set managedLayout [expr {![dict exists $properties overlay_targets] && ![datasetPublicationV2DictDefault $properties menu_only 0] && $type ni {menu context_menu workspace history} && ($type ne {help} || $parent eq {toolbar}) && (![dict exists $ids $parent] || [dict get $ids $parent] ni {tabs splitter})}]
        if {$managedLayout} {
            if {[dict exists $cells manager:$parent] && [dict get $cells manager:$parent] ne $manager} {error {A container cannot mix grid and pack children.}}
            dict set cells manager:$parent $manager
        }
        foreach {key choices} {side {top bottom left right} fill {none x y both} anchor {n ne e se s sw w nw center}} {if {[dict exists $layout $key] && [dict get $layout $key] ni $choices} {error "Invalid pack property '$key'."}}
        if {[dict exists $layout expand] && ![string is boolean -strict [dict get $layout expand]]} {error {Pack expand must be boolean.}}
        foreach key {padx pady} {if {[dict exists $layout $key] && (![string is integer -strict [dict get $layout $key]] || [dict get $layout $key]<0 || [dict get $layout $key]>1000)} {error {Pack padding must be 0–1000 pixels.}}}
        foreach key {row column rowspan columnspan weight padding minimum_width minimum_height} {
            if {[dict exists $layout $key] && (![string is integer -strict [dict get $layout $key]] || [dict get $layout $key]<0 || [dict get $layout $key]>[expr {$key in {minimum_width minimum_height} ? 2000 : 1000}])} {error "Invalid grid property '$key'."}
        }
        foreach key {rowspan columnspan} {if {[dict exists $layout $key] && [dict get $layout $key]<1} {error {Grid spans must be positive.}}}
        if {[dict exists $layout sticky] && ![regexp {^[nsew]*$} [dict get $layout sticky]]} {error {Invalid grid alignment.}}
        if {$manager eq {grid} && $managedLayout} {
            set r [datasetPublicationV2DictDefault $layout row 0];set c [datasetPublicationV2DictDefault $layout column 0]
            set bottom [expr {$r+[datasetPublicationV2DictDefault $layout rowspan 1]}];set right [expr {$c+[datasetPublicationV2DictDefault $layout columnspan 1]}]
            foreach cell [datasetPublicationV2DictDefault $cells $parent {}] {
                lassign $cell previous pr pc pb pe
                if {$r<$pb && $bottom>$pr && $c<$pe && $right>$pc} {error "Overlapping grid spans: '$id' and '$previous' in '$parent'."}
            }
            dict lappend cells $parent [list $id $r $c $bottom $right]
        }
        dict set ids $id $type
    }
    dict for {id contract} [dict get $design handlers] {
        if {[dict exists $contract label] && ([string length [dict get $contract label]]>200 || [regexp {[\x00\r\n]} [dict get $contract label]])} {error {Handler label must be bounded single-line text}}
        if {[dict exists $contract default] && ([catch {llength [dict get $contract default]}] || [string length [dict get $contract default]]>256 || [regexp {[\x00\r\n]} [dict get $contract default]])} {error {Handler shortcuts require a bounded key list}}
        if {[dict exists $contract available] && ![string is boolean -strict [dict get $contract available]]} {error {Command availability must be boolean.}}
        foreach key {arguments effect} {if {![dict exists $contract $key]} {error "Handler '$id' requires '$key'."}}
        foreach key [dict keys $contract] {if {$key ni {arguments effect label default available}} {error "Unknown handler contract field '$key'."}}
        if {![regexp {^[a-z][a-z0-9_]*$} $id] || [dict get $contract arguments] ne {window action} || [dict get $contract effect] ni {unbound presentation mutating}} {error "Invalid callback contract '$id'; expected (window, action) and an explicit effect."}
    }
    foreach component [dict get $design components] {
        set p [dict get $component properties]
        if {[dict exists $p plot_visibility]} {
            set target [dict get $p plot_visibility]
            if {[lsort [dict keys $target]] ne {component panel series} || ![dict exists $ids [dict get $target component]] || [dict get $ids [dict get $target component]] ne {plot}} {error {Visibility binding requires a declared Plot component, panel and series.}}
        }
        if {[dict get $component type] eq {action}} {set actions [list [dict get $p action]]} elseif {[dict get $component type] in {menu command_toolbar context_menu}} {set actions [dict get $p actions]} else {set actions {}}
        if {[dict exists $p section_labels]} {_viewerGuiMenuSectionLabelsValidate $actions [dict get $p section_labels]}
        if {[dict get $component type] eq {table} && [dict exists $p context_actions]} {lappend actions {*}[dict get $p context_actions]}
        if {[dict exists $p change_action]} {lappend actions [dict get $p change_action]}
        if {[dict get $component parent] eq {toolbar} && [dict get $component type] ne {command_toolbar} &&
            ![datasetPublicationV2DictDefault $p menu_only 0]} {
            foreach candidate [dict get $design components] {
                if {[dict get $candidate type] eq {command_toolbar} && [dict get $candidate parent] eq {toolbar}} {
                    error {Use either the responsive command toolbar or custom toolbar components.}
                }
            }
        }
        foreach id $actions {
            if {$id eq {-} || ($id in {undo redo} && {history} in $singletons && [dict get $component type] eq {menu})} continue
            if {![dict exists $design handlers $id]} {error "Missing handler contract '$id'."}
        }
    }
    _viewerGuiScientificDesignValidate $design
    _viewerGuiClientRoleMapsValidate $design
    _viewerDocumentsDefinitions $design
    _viewerGuiComparisonDesignValidate $design
    _viewerGuiAnalysisDesignValidate $design
    _viewerGuiPlotDesignValidate $design
    _viewerGuiPlotNavigationTargets $design
    _viewerGuiTransformDesignValidate $design
    _viewerGuiPCBDesignValidate $design
    _viewerGuiNumericDesignValidate $design
    _viewerGuiCatalogDesignValidate $design
    _viewerGuiTeXDesignValidate $design
    _viewerGuiEMDesignValidate $design
    _viewerGuiWorkbenchDesignValidate $design
    _viewerGuiSemanticContextDesignValidate $design
    viewerGuiDesignDiagramToolBindings $design
    viewerGuiDesignRasterToolBindings $design
    viewerGuiDesignRasterCommandBindings $design
    _viewerGuiAnchoredDefinitions $design
    return [dict create {*}$design]
}
proc ::GX::viewerGuiDesignValueSet {window id value} {
    if {[dict get $::GX::ViewerGui::instances $window mode] eq {observed}} {error {An observed original Viewer is read-only through the design API.}}
    set component [viewerGuiDesignComponent $window $id];set type [dict get $component type];set p [dict get $component properties]
    set widget [dict get $::GX::ViewerGui::instances $window widgets $id]
    if {$type in {status label}} {$widget configure -text $value;return $value}
    if {$type ni {field toggle choice dataset_selector progress entry combobox checkbutton list}} {error {This component has no public value binding.}}
    if {$type in {field toggle choice combobox checkbutton}} {
        set datatype [datasetPublicationV2DictDefault $p datatype [dict get {field string toggle boolean choice choice combobox choice checkbutton boolean} $type]]
        set descriptor [dict create type $datatype]
        if {$datatype eq {choice}} {dict set descriptor values [dict get $p choices];if {[dict exists $::GX::ViewerGui::instances $window choice_options $id]} {dict set descriptor values [dict get $::GX::ViewerGui::instances $window choice_options $id]}}
        foreach key {min max alpha max_utf8_bytes} {if {[dict exists $p $key]} {dict set descriptor $key [dict get $p $key]}}
        # The typed C++ numeric transport carries finite doubles. Preserve an
        # exact integral value such as 1.0 for an integer destination; never
        # round a fractional value or relax the interactive field validator.
        if {$datatype eq {integer} && ![string is entier -strict $value]} {
            set numeric [uiFieldNormalize {type number} $value]
            if {$numeric!=floor($numeric)} {error {Enter an integer}}
            set value [expr {entier($numeric)}]
        }
        set value [uiFieldNormalize $descriptor $value]
    }
    if {$type eq {entry}} {set value [_uiFieldTextByteBound [dict merge [dict create type string] [dict get $component properties]] $value]}
    if {$type eq {list}} {
        foreach index $value {if {![string is integer -strict $index] || $index<0 || $index>=[$widget size]} {error {List selection index is outside the declared items.}}}
        $widget selection clear 0 end;foreach index $value {$widget selection set $index}
    }
    set ::GX::ViewerGui::values($window,$id) $value
    dict set ::GX::ViewerGui::instances $window committed_values $id $value
    # Keep the shared field owner's baseline coherent with programmatic values.
    # The Design baseline above suppresses a duplicate authored change event.
    if {$type in {field toggle choice}} {
        if {$datatype eq {color}} {uiFieldRefreshColor $widget}
        uiFieldCommit $widget
    }
    # Full-state RestoreApply refreshes actions after its field batch; other
    # callers, including edits under the shared restoring guard, refresh now.
    if {![datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] restore_values_refresh_deferred 0]} {viewerGuiActionsRefresh $window}
    return $value
}
proc ::GX::viewerGuiDesignValues window {
    set result {};set design [dict get $::GX::ViewerGui::instances $window design]
    foreach component [dict get $design components] {
        set id [dict get $component id]
        if {[dict get $component type] eq {api_catalog} && [dict exists $::GX::ViewerGui::instances $window widgets $id]} {dict set result $id [apiBrowserCapture [dict get $::GX::ViewerGui::instances $window widgets $id]];continue}
        if {[dict get $component type] eq {tabs} && [dict exists $::GX::ViewerGui::instances $window widgets $id]} {
            set widget [dict get $::GX::ViewerGui::instances $window widgets $id]
            if {[winfo exists $widget]} {dict set result $id [file tail [string map {. /} [$widget select]]];continue}
        }
        if {[info exists ::GX::ViewerGui::values($window,$id)]} {dict set result $id $::GX::ViewerGui::values($window,$id)}
    }
    return $result
}
proc ::GX::viewerGuiDesignWorkspaceClose window {
    if {[dict exists $::GX::ViewerGui::instances $window project_draft]} {return [_viewerDevelopmentProjectDraftClose $window]}
    if {![_viewerGuiLibraryCanClose $window]} {return}
    set instance [dict get $::GX::ViewerGui::instances $window]
    sessionWorkspaceViewerAction [dict get $instance workspace_provider] [dict get $instance workspace_callbacks] $window close
}
proc ::GX::viewerGuiDesignWorkspaceDiscard window {
    # Drain accepted bytes before Viewer widgets and scientific callbacks vanish.
    # The journal retains recovery state; discard never projects into a saved
    # Workspace or an unrelated Session.
    set instance [dict get $::GX::ViewerGui::instances $window]
    set incarnation [winfo id $window]
    if {[viewerGuiDesignGuard $window] && [dict get $instance workspace_id] ne {} && [_nativeWorkspaceExists [dict get $instance workspace_id]]} {
        nativeWorkspaceFlush [dict get $instance workspace_id]
        if {[datasetPublicationV2DictDefault $instance workspace_pending_saves {}] ne {}} {
            if {[dict exists $instance workspace_save_watch]} {after cancel [dict get $instance workspace_save_watch]}
            _viewerWorkspaceSaveWatch $window [winfo id $window]
        }
    }
    if {![winfo exists $window] || [winfo id $window] ne $incarnation} {return}
    if {[dict exists $::GX::ScientificHistory::viewers $window]} {scientificHistoryViewerFlush $window 30000 0}
    # Close an owned scientific child while its original host and adapter are
    # still live. Its existing Save/Cancel/History guards can refuse teardown.
    if {![_viewerGuiWorkbenchClose $window]} {return}
    if {![winfo exists $window] || [winfo id $window] ne $incarnation} {return}
    # A clean unnamed editor created only a baseline journal. On an explicit
    # close it has nothing to offer recovery when New opens the next editor.
    # Retain saved, dirty, stale, and abruptly closed journals as before.
    if {[dict get $instance workspace_id] eq {} && [viewerGuiDesignGuard $window] &&
        [dict exists $::GX::ScientificHistory::viewers $window] &&
        ![llength [dict get [scientificHistoryViewerSummary $window] steps]] &&
        ![viewerGuiDesignDirty $window]} {
        scientificHistoryViewerDiscard $window
    }
    destroy $window
}
proc ::GX::viewerGuiDesignWorkspaceOpen {module provider design mode handlers context} {
    if {$context ne {} && ![catch {sessionWorkspaceGet $context} item]} {set context [dict create workspace_id [dict get $item workspace_id]]}
    set descriptor [viewerProviderDefinition $module $provider]
    if {{restricted_cpp} in [split [datasetPublicationV2DictDefault $descriptor capabilities {}] {;}] && {RESTRICTED_VIEWER_CLIENT_API_v1} in [modulePublicApiIds $module]} {
        return [viewerDevelopmentInstalledOpen $module $provider [file dirname [moduleField $module descriptor]] $context]
    }
    set id [datasetPublicationV2DictDefault $context workspace_id {}]
    if {$id ni {{} new}} {set item [sessionWorkspaceGet $id];set payload [dict get $item payload];viewerGuiDesignStateValidate $payload;set design [dict get $payload design]}
    set window .designed_[incr ::GX::ViewerGui::serial]
    viewerGuiDesignCompose $design $window $module $provider $mode $handlers $context
    return $window
}
proc ::GX::viewerGuiDesignWorkspaceSave {window {asynchronous 0}} {
    if {[dict exists $::GX::ViewerGui::instances $window project_draft]} {
        if {![string is boolean -strict $asynchronous] || $asynchronous} {error {Local project drafts use explicit synchronous Save}}
        return [_viewerDevelopmentProjectDraftSave $window]
    }
    if {![viewerGuiDesignGuard $window]} {error {Session changed; reopen this Viewer.}}
    if {[dict exists $::GX::ViewerGui::instances $window workspace_restore_failure]} {return -code error -errorcode {GX WORKSPACE RESTORE_RECOVERY_REQUIRED} {Recover the retained prior snapshot or reopen the saved Workspace before saving}}
    _viewerGuiUmlHistoryBeforeSave $window
    _viewerGuiCadSave $window
    if {[dict exists $::GX::ScientificHistory::viewers $window]} {scientificHistoryViewerFlush $window}
    foreach form [dict keys [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] tex_forms {}]] {if {[_viewerGuiTeXDirty $window $form]} {_viewerGuiTeXSave $window $form}}
    foreach form [dict keys [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] em_forms {}]] {if {[_viewerGuiEMDirty $window $form]} {_viewerGuiEMSave $window $form}}
    foreach form [dict keys [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] workbench_forms {}]] {if {[_viewerGuiWorkbenchDirty $window $form]} {_viewerGuiWorkbenchSave $window $form}}
    # Programmatic, validated input setters suppress an extra authored field
    # event. Save must nevertheless keep its payload and retained History
    # coherent. Do not append on unchanged/Undo saves or silently branch.
    if {[dict exists $::GX::ScientificHistory::viewers $window]} {
        set instance [dict get $::GX::ViewerGui::instances $window]
        set id [dict get $instance workspace_id]
        if {$id ne {}} {
            set current [sessionWorkspaceGet $id]
            if {[dict get $instance workspace_stamp] ne [list [dict get $current generation] [dict get $current revision] [dict get $current sha256]]} {error {Workspace changed in another window; reopen it before saving.}}
        }
        set snapshot [viewerGuiDesignCapture $window]
        # Reconcile inputs, not incidental geometry/C++ presentation changes.
        # After Undo those can differ while every mounted input is unchanged;
        # trying to append would incorrectly require an explicit new branch.
        set checkpoint [scientificHistoryViewerState $window]
        set currentDrafts [datasetPublicationV2DictDefault [datasetPublicationV2DictDefault $snapshot domain_state {}] markdown_drafts {}]
        set savedDrafts [datasetPublicationV2DictDefault [datasetPublicationV2DictDefault $checkpoint domain_state {}] markdown_drafts {}]
        if {![_viewerGuiMarkdownContentEqual $savedDrafts $currentDrafts]} {
            if {![scientificHistoryViewerPrepareEdit $window]} {error {Workspace Save cancelled; the Markdown draft remains in the editor}}
            scientificHistoryViewerRecordOperation $window {Save Markdown draft} $snapshot
        } elseif {[_viewerGuiWorkspaceInputsChanged $window [dict get $checkpoint values] [dict get $snapshot values]]} {
            scientificHistoryViewerRecordOperation $window {Save current Workspace inputs} $snapshot
        } else {
            _viewerGuiWorkspaceRecordSweep $window $checkpoint $snapshot
        }
        scientificHistoryViewerFlush $window
    }
    set instance [dict get $::GX::ViewerGui::instances $window]
    set payload [viewerGuiDesignCapture $window];dict set payload design [dict get $instance design]
    if {[dict exists $::GX::ScientificHistory::viewers $window]} {dict set payload history [scientificHistoryViewerRecord $window]}
    set id [dict get $instance workspace_id]
    if {$id eq {}} {
        set name [datasetPublicationV2DictDefault $instance workspace_name {}]
        if {$name eq {}} {set name [sessionWorkspaceAvailableName [dict get $instance design title]]}
        set item [sessionWorkspaceCreate [dict get $instance workspace_provider] $name $payload $asynchronous [dict get $instance workspace_properties]]
    } else {
        set current [sessionWorkspaceGet $id]
        if {[dict get $instance workspace_stamp] ne [list [dict get $current generation] [dict get $current revision] [dict get $current sha256]]} {error {Workspace changed in another window; reopen it before saving.}}
        set item [sessionWorkspaceUpdate $id $payload $current $asynchronous [dict get $instance workspace_properties]]
    }
    dict set ::GX::ViewerGui::instances $window workspace_id [dict get $item workspace_id]
    dict set ::GX::ViewerGui::instances $window workspace_stamp [list [dict get $item generation] [dict get $item revision] [dict get $item sha256]]
    dict set ::GX::ViewerGui::instances $window saved [viewerGuiDesignCapture $window]
    dict set ::GX::ViewerGui::instances $window saved_workspace_properties [dict get $instance workspace_properties]
    set hooks [datasetPublicationV2DictDefault $instance workspace_hooks {}]
    if {!$asynchronous && [dict exists $hooks committed]} {uplevel #0 [list {*}[dict get $hooks committed] $window [nativeWorkspaceStatus [dict get $item workspace_id]]]}
    if {!$asynchronous} {_viewerWorkspaceCppCommitted $window [nativeWorkspaceStatus [dict get $item workspace_id]]}
    if {$asynchronous} {
        set pending [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] workspace_pending_saves {}]
        lappend pending [nativeWorkspaceStatus [dict get $item workspace_id]]
        dict set ::GX::ViewerGui::instances $window workspace_pending_saves $pending
        _viewerWorkspaceSaveWatchStart $window
    }
    if {[dict exists $::GX::ScientificHistory::viewers $window]} {
        scientificHistoryViewerBindDocument $window [dict get $item workspace_id]
        scientificHistoryViewerFlush $window 30000 0
        dict set ::GX::ViewerGui::instances $window saved_history_revision [dict get [scientificHistoryViewerStatus $window] revision]
    }
    if {$asynchronous} {return [nativeWorkspaceStatus [dict get $item workspace_id]]}
    return [dict get $item workspace_id]
}
proc ::GX::viewerGuiHostInspect window {
    if {![winfo exists $window] || ![dict exists $::GX::ViewerGui::shells $window]} {return [dict create status CORE_GAP window $window reason {No live public GUI Host declaration.}]}
    set shell [dict get $::GX::ViewerGui::shells $window];set rows {}
    dict for {slot widget} [dict get $shell slots] {
        if {![winfo exists $widget]} continue
        dict set rows $slot [dict create widget $widget class [winfo class $widget] mapped [winfo ismapped $widget] rectangle [list [expr {[winfo rootx $widget]-[winfo rootx $window]}] [expr {[winfo rooty $widget]-[winfo rooty $window]}] [winfo width $widget] [winfo height $widget]]]
    }
    return [dict create status DECLARED_HOST_ONLY window $window manifest [dict get $shell manifest] slots $rows environment [viewerGuiEnvironment $window] boundary {Private construction outside these declared slots is not introspected or reconstructed.}]
}
proc ::GX::viewerGuiManifestDescribe {module provider} {
    set key [list $module $provider]
    if {![dict exists $::GX::ViewerGui::manifests $key]} {return [dict create status CORE_GAP reason {This Viewer has not published a GUI manifest through Viewer GUI Host. No private widget reconstruction was attempted.}]}
    return [dict get $::GX::ViewerGui::manifests $key]
}
proc ::GX::viewerGuiRuntimeInspect window {
    if {![dict exists $::GX::ViewerGui::instances $window] || ![winfo exists $window]} {return [dict create status CLOSED window $window]}
    set instance [dict get $::GX::ViewerGui::instances $window];set rows {};set capabilities [viewerGuiComponentCapabilities]
    foreach component [dict get $instance design components] {
        set id [dict get $component id];set type [dict get $component type]
        set widget [datasetPublicationV2DictDefault [dict get $instance widgets] $id {}]
        set status MOUNTED
        if {$widget eq {} || ![winfo exists $widget]} {set status [expr {$type in {history workspace} && [dict get $instance token] eq {} ? {SESSION_REQUIRED} : {MISSING}}]}
        set row [dict create component $id type $type api_id [dict get $capabilities $type api_id] api_version [dict get $capabilities $type api_version] owner [dict get $capabilities $type owner] widget $widget status $status declared_properties [dict get $component properties]]
        if {$status eq {MOUNTED}} {
            dict set row class [winfo class $widget]
            dict set row mapped [winfo ismapped $widget]
            dict set row rectangle [list [expr {[winfo rootx $widget]-[winfo rootx $window]}] [expr {[winfo rooty $widget]-[winfo rooty $window]}] [winfo width $widget] [winfo height $widget]]
            if {$type eq {native3d}} {dict set row native_state [native3DViewportInspect [dict get $instance native3d $id]]}
            if {$type eq {editable3d}} {
                dict set row native_state [dict create status unbound owner viewer.3d_workbench/workbench_3d]
                foreach form [dict keys [datasetPublicationV2DictDefault $instance workbench_forms {}]] {
                    if {[dict get [viewerGuiDesignComponent $window $form] properties workbench_viewport] eq $id && [_viewerGuiWorkbenchOwned $window $form]} {dict set row native_state [::GX::Workbench3D::guiInspect]}
                }
            }
            if {[dict exists $instance demo_bindings $id]} {
                dict set row status DEMO_BOUND
                dict set row demo_binding [dict get $instance demo_bindings $id]
                if {$type eq {native2d}} {dict set row native_state [native2DTemporaryDisplayInspect [dict get $instance demo_bindings $id widget]]}
                if {$type eq {plot}} {dict set row native_state [nativePlotDisplayInspect $widget.plot]}
            } elseif {$type in {native2d plot}} {
                if {[dict exists $instance bindings $id]} {dict set row scientific_binding [viewerGuiScientificBindingSummary [dict get $instance bindings $id]];dict set row status SOURCE_BOUND} else {dict set row status UNBOUND_SOURCE_SLOT}
                if {$type eq {native2d} && [winfo exists $widget.curve] && ![catch {native2DViewportCurveDescribe $widget.curve} native]} {dict set row native_metrics [dict get $native metrics];dict set row readiness [dict get $native status]}
                if {$type eq {native2d} && [dict exists $instance bindings $id] && [dict get $instance bindings $id kind] eq {raster}} {
                    if {[catch {viewerGuiDesignRasterDescribe $window $id} raster]} {dict set row readiness STALE_SOURCE;dict set row diagnostic $raster} else {dict set row readiness [dict get $raster status];dict set row native_state $raster}
                }
                if {$type eq {plot} && [winfo exists $widget.plot]} {
                    if {[catch {::GX::PlotDatasetAPIv4::widgetReceipt $widget.plot} receipt]} {dict set row readiness STALE_SOURCE;dict set row diagnostic $receipt} else {dict set row readiness [expr {[dict exists $receipt axes] ? {ready} : {waiting_first_paint}}]}
                }
            }
            if {$type in {action label status}} {dict set row effective_text [$widget cget -text]}
            if {[winfo class $widget] eq {Menu}} {
                set entries {};set end [$widget index end]
                if {$end ne {none}} {for {set i 0} {$i<=$end} {incr i} {
                    set entry [dict create type [$widget type $i]]
                    foreach key {label state accelerator} {if {![catch {$widget entrycget $i -$key} value]} {dict set entry $key $value}}
                    lappend entries $entry
                }}
                dict set row menu_entries $entries
            }
        }
        dict set rows $id $row
    }
    set pending {};foreach timer [after info] {set data [after info $timer];if {[string first $window [lindex $data 0]]>=0} {lappend pending [list $timer $data]}}
    set commands {};set adapter [dict get $::GX::ViewerCommands::windows $window]
    dict for {id handler} [dict get $adapter handlers] {
        dict set commands $id [dict create enabled [viewerCommandEnabled $window $id] applicable [viewerCommandApplicable $window $id] shortcut [dict get $adapter bindings $id] handler [dict get $handler command]]
    }
    set correlations {};set anomalies {};set active {};set commandTimings {}
    foreach trace [dict get $instance traces] {
        set correlation [dict get $trace correlation_id];set event [dict get $trace event]
        if {$event in {invoke result}} {
            if {[dict exists $correlations $correlation $event]} {lappend anomalies [dict create correlation_id $correlation status DUPLICATE event $event owner VIEWER_GUI_HOST_API_v1]}
            dict set correlations $correlation $event 1
            if {$event eq {invoke}} {
                foreach activeCommand [dict values $active] {if {[dict get $activeCommand component] eq [dict get $trace component]} {lappend anomalies [dict create correlation_id $correlation status REENTRANT component [dict get $trace component] owner CONFIGURATION_API_v1]}}
                dict set active $correlation $trace
            } elseif {[dict exists $active $correlation]} {
                set started [dict get $active $correlation];dict unset active $correlation
                lappend commandTimings [dict create correlation_id $correlation component [dict get $trace component] command_callback_ms [expr {([dict get $trace monotonic_us]-[dict get $started monotonic_us])/1000.0}] scope {Synchronous command callback, excluding subsequent asynchronous scientific Job/paint time.}]
            }
        }
    }
    set subscriptions {};dict for {id observer} $::GX::ViewerGui::traces {if {[dict get $observer window] eq $window} {lappend subscriptions $id}}
    return [dict create schema gxtxt.viewer_gui_inspection.v1 status INSPECTED window $window mapped [winfo ismapped $window] viewable [winfo viewable $window] geometry [wm geometry $window] theme [ttk::style theme use] tk_scaling [tk scaling] font [font actual TkDefaultFont] focus [focus] grab [grab current] components $rows commands $commands anomalies $anomalies command_timings $commandTimings incomplete_commands [dict keys $active] subscriptions $subscriptions scoped_timers $pending trace [dict get $instance traces] managed_requests_observed [dict size $::GX::scriptJobRequests] managed_requests_attribution {Global count; not proof of per-Viewer scientific execution.}]
}
proc ::GX::viewerGuiTraceClear window {if {[dict exists $::GX::ViewerGui::instances $window]} {dict set ::GX::ViewerGui::instances $window traces {}}}
proc ::GX::viewerGuiTraceEmit {window component event detail {correlation {}}} {
    if {![dict exists $::GX::ViewerGui::instances $window]} return
    if {$correlation eq {}} {set correlation gui-[incr ::GX::ViewerGui::serial]}
    set record [dict create correlation_id $correlation monotonic_us [clock microseconds] window $window component $component event $event detail $detail]
    set traces [dict get $::GX::ViewerGui::instances $window traces]
    lappend traces $record;dict set ::GX::ViewerGui::instances $window traces [lrange $traces end-1999 end]
    dict for {id observer} $::GX::ViewerGui::traces {if {[dict get $observer window] eq $window} {catch {uplevel #0 [list {*}[dict get $observer callback] $record]}}}
    return $correlation
}
proc ::GX::viewerGuiTraceSubscribe {window callback} {set id observer-[incr ::GX::ViewerGui::serial];dict set ::GX::ViewerGui::traces $id [dict create window $window callback $callback];return $id}
proc ::GX::viewerGuiTraceUnsubscribe id {if {[dict exists $::GX::ViewerGui::traces $id]} {dict unset ::GX::ViewerGui::traces $id}}
proc ::GX::viewerGuiWindowHelpRequested window {
    if {[dict exists $::GX::ViewerGui::instances $window help]} {return [dict get $::GX::ViewerGui::instances $window help]}
    return 1
}

proc ::GX::viewerGuiPublishedWindows {module provider} {
    set result {}
    dict for {window record} $::GX::ViewerGui::shells {
        if {[winfo exists $window] && [dict get $record manifest viewer_id] eq $module && [dict get $record manifest provider_id] eq $provider} {lappend result $window}
    }
    return $result
}

proc ::GX::viewerGuiScientificBindingSummary {binding} {
    set kind [dict get $binding kind]
    if {$kind eq {raster}} {return [dict create kind raster document_id [dict get $binding document_id] source [dict get $binding source] authority NATIVE_2D_GEOMETRY_API_v1]}
    if {$kind eq {diagram}} {
        set owner [dict get $binding document_receipt]
        return [dict create kind diagram document_id [dict get $owner id] generation [dict get $owner generation] revision [dict get $owner revision] sha256 [dict get $owner sha256] catalog [dict get $binding payload catalog] component_count [dict size [dict get $binding payload components]] wire_count [dict size [dict get $binding payload wires]] authority INTERACTIVE_DOCUMENT_API_v1 payload redacted]
    }
    if {$kind eq {native2d}} {
        set request [dict get $binding request]
        set result [dict create kind $kind source_id [dict get $binding source_id]]
        foreach key {dataset_id x_variable_id y_variable_id} {if {[dict exists $request $key]} {dict set result $key [dict get $request $key]}}
        return $result
    }
    set spec [dict get $binding spec];set datasets {};set seriesCount 0
    if {[dict exists $spec comparison]} {
        set configuration [dict get $spec comparison]
        return [dict create kind plot comparison_mode [dict get $configuration mode] source_count [llength [dict get $configuration sources]] source_pins [dict get $configuration sources] authority COMPARISON_PLOT_API_v1 payload redacted]
    }
    if {[dict exists $spec dataset_id]} {lappend datasets [dict get $spec dataset_id]}
    foreach panel [datasetPublicationV2DictDefault $spec panels {}] {
        foreach series [dict get $panel series] {incr seriesCount;if {[dict exists $series dataset_id]} {lappend datasets [dict get $series dataset_id]}}
    }
    set identities {};foreach id [lsort -unique $datasets] {dict set identities $id [datasetField $id canonical_sha256 [datasetField $id sha256 {}]]}
    return [dict create kind plot prepared_model [datasetPublicationV2DictDefault [datasetPublicationV2DictDefault $binding context {}] prepared_model 0] panels [llength [datasetPublicationV2DictDefault $spec panels {}]] series $seriesCount dataset_sha256 $identities model_crc32 [zlib crc32 $spec] fingerprint_scope {Noncryptographic equality of the retained model; fixture scientific SHA is verified separately.} payload redacted]
}

proc ::GX::viewerGuiSourceScopeAttach {window component widget} {
    set tag GXGuiSourceScope$window.$component
    foreach event {<ButtonPress> <ButtonRelease> <Motion> <MouseWheel> <KeyPress>} {
        bind $tag $event [format {if {![::GX::viewerGuiSourceScopeAllowed %s %s]} {break}} [list $window] [list $component]]
    }
    if {$tag ni [bindtags $widget]} {bindtags $widget [linsert [bindtags $widget] 0 $tag]}
    bind $widget <Destroy> +[list ::GX::_viewerGuiSourceScopeDispose $tag $widget %W]
}
proc ::GX::viewerGuiSourceScopeAllowed {window component} {
    if {[viewerGuiDesignGuard $window]} {return 1}
    if {[dict exists $::GX::ViewerGui::instances $window] && [winfo exists $window]} {
        [dict get $::GX::ViewerGui::instances $window slots status] configure -text {Session changed; reopen this scientific source before interacting.}
    }
    return 0
}
proc ::GX::_viewerGuiSourceScopeDispose {tag expected actual} {
    if {$expected ne $actual} return
    foreach event [bind $tag] {bind $tag $event {}}
}

proc ::GX::viewerGuiDesignChoicesSet {window component choices {presentation {}}} {
    if {[llength $choices]>4096} {error {Choice projection exceeds 4096 entries}}
    set definition [viewerGuiDesignComponent $window $component]
    set widget [dict get $::GX::ViewerGui::instances $window widgets $component]
    set type [dict get $definition type]
    set typed [expr {$type eq {choice} || ($type eq {field} && [datasetPublicationV2DictDefault [dict get $definition properties] datatype string] eq {choice})}]
    if {$presentation ne {} && !$typed} {error {Choice defaults and labels require a typed choice control}}
    if {$type eq {list}} {
        # Lists project their owning provider's current records. Changed rows
        # invalidate old positional UI selection; the owner restores its actual
        # logical identities explicitly after projecting the new records.
        if {[$widget get 0 end] ne $choices} {
            $widget delete 0 end
            foreach value $choices {$widget insert end $value}
            viewerGuiDesignValueSet $window $component {}
        }
        dict set ::GX::ViewerGui::instances $window choice_options $component $choices
        return $choices
    }
    if {$typed} {
        uiFieldChoicesSet $widget $choices $presentation
        set widget $widget.entry
    }
    if {[winfo class $widget] ne {TCombobox}} {error {The component is not a public choice control}}
    $widget configure -values $choices
    dict set ::GX::ViewerGui::instances $window choice_options $component $choices
}
proc ::GX::viewerGuiDesignComponentVisible {window component visible} {
    return [_viewerGuiComponentVisibilityApply $window $component $visible]
}
proc ::GX::viewerGuiDesignTextSet {window component content} {
    set definition [viewerGuiDesignComponent $window $component]
    if {[string bytelength $content]>1048576} {error {Presentation text exceeds 1 MiB; use bounded consultation}}
    set widget [dict get $::GX::ViewerGui::instances $window widgets $component]
    switch [dict get $definition type] {
        log {$widget configure -state normal;$widget delete 1.0 end;$widget insert 1.0 $content;$widget configure -state disabled}
        label - status {$widget configure -text $content}
        default {error {Select an existing public read-only text component}}
    }
}

proc ::GX::viewerGuiDesignContextSet {window value} {
    if {[catch {dict size $value}]} {error {Viewer domain state requires an inert dictionary}}
    # Canonical Markdown draft bodies have their own declared typed owner and
    # 4MiB text limit. Keep the original 64KiB limit for every other domain.
    if {[string bytelength [dict remove $value markdown_drafts uml_drafts script_library_drafts document_extraction native2d_canvas]]>65536} {error {Ordinary Viewer domain state exceeds64KiB}}
    if {[dict exists $value native2d_canvas]} {
        if {[string bytelength [dict get $value native2d_canvas]]>8388608} {error {Canvas Workspace state exceeds the existing8MiB History boundary}}
        _viewerCanvasEncode [dict get $value native2d_canvas]
    }
    if {[dict exists $value markdown_drafts]} {
        set drafts [dict get $value markdown_drafts]
        if {[string bytelength $drafts]>16777216} {error {Markdown draft domain exceeds16MiB}}
        _viewerWorkspaceMarkdownEncode $drafts
    }
    if {[dict exists $value document_extraction]} {
        if {[string bytelength [dict get $value document_extraction]]>8388608} {error {Document extraction review exceeds8MiB}}
        _viewerWorkspaceShapeEncode {map {named document_extraction_state}} [dict get $value document_extraction]
    }
    if {[dict exists $value uml_drafts]} {_viewerWorkspaceUmlEncode [dict get $value uml_drafts]}
    if {[dict exists $value script_library_drafts]} {_viewerWorkspaceScriptLibraryEncode [dict get $value script_library_drafts]}
    dict set ::GX::ViewerGui::instances $window domain_state $value
}
proc ::GX::viewerGuiDesignContextGet {window} {return [datasetPublicationV2DictDefault [dict get $::GX::ViewerGui::instances $window] domain_state {}]}

proc ::GX::_viewerGuiNative3DEvent {window id handle event detail} {
    if {![viewerGuiDesignGuard $window]} return
    viewerGuiTraceEmit $window $id $event $detail
    if {$event eq {selected} && [dict exists [viewerGuiDesignComponent $window $id] properties model_provider] &&
        [dict exists $::GX::ViewerDevelopment::windows $window runtime_module_root]} {
        set pick [dict get $detail native_pick]
        if {[datasetPublicationV2DictDefault $detail intent select] eq {context_menu}} {dict set pick intent context_menu}
        if {[catch {_viewerGuiRetainedModelCall $window $id pick $pick} message]} {
            viewerGuiTraceEmit $window $id error [dict create reason $message]
        }
    }
    viewerGuiActionsRefresh $window
}
# The installed service owns action admission and model data. The C++ worker
# can emit a logical action but supplies no procedure, path or instance handle.
proc ::GX::_viewerGuiRetainedModelOwner {window component} {
    if {![viewerGuiDesignGuard $window]} {error {Reopen the Viewer in the active Session.}}
    set definition [viewerGuiDesignComponent $window $component]
    set p [dict get $definition properties]
    if {[dict get $definition type] ne {native3d} || ![dict exists $p model_provider]} {error {Select a declared retained model viewport.}}
    set module [dict get $p model_provider]
    set api VIEWER_RETAINED_MODEL_API_v1
    set descriptor [moduleField $module descriptor {}]
    # Session selection lists omit ALWAYS services. Use effective runtime
    # availability, then enforce the original viewer and action declarations.
    if {$descriptor eq {} || ![file isfile $descriptor]} {
        error "Retained model provider '$module' is missing from this installation."
    }
    if {![moduleIsEnabled $module]} {
        error "Retained model provider '$module' is disabled."
    }
    set manifest [parseIni $descriptor]
    set viewer [dict get $::GX::ViewerDevelopment::windows $window module]
    set ns [descriptorValue $manifest public_api.$api namespace {}]
    if {$viewer ni [splitList [descriptorValue $manifest viewer_retained_model viewers {}]] ||
        ![regexp {^::GX::[[:alnum:]_]+(?:::[[:alnum:]_]+)*$} $ns]} {
        error {The retained model service does not admit this Viewer.}
    }
    return [list $module $api $ns $manifest]
}
proc ::GX::_viewerGuiRetainedModelCall {window component action event} {
    lassign [_viewerGuiRetainedModelOwner $window $component] module api ns manifest
    if {$action ni [splitList [descriptorValue $manifest viewer_retained_model actions {}]]} {
        error {The retained model service does not admit this Viewer action.}
    }
    modulePublicApiActivate $module $api
    return [${ns}::command $window $component $action $event]
}
# State belongs to the provider already admitted for this compiled Viewer.
# The installed provider opts in with fixed callbacks; authored designs cannot
# supply Tcl callbacks or replace an existing Workspace state owner.
proc ::GX::_viewerGuiRetainedWorkspaceAttach {window} {
    if {![info exists ::GX::ViewerDevelopment::windows] || ![dict exists $::GX::ViewerDevelopment::windows $window]} return
    foreach definition [dict get $::GX::ViewerGui::instances $window design components] {
        if {[dict get $definition type] ne {native3d} || ![dict exists $definition properties model_provider]} continue
        set component [dict get $definition id]
        lassign [_viewerGuiRetainedModelOwner $window $component] module api ns manifest
        if {![descriptorValue $manifest viewer_retained_model workspace_state 0]} continue
        if {[dict get $::GX::ViewerGui::instances $window workspace_hooks] ne {}} {
            error {A Viewer Workspace can have only one model state owner.}
        }
        modulePublicApiActivate $module $api
        foreach callback {workspaceCapture workspaceValidate workspaceRestore} {
            if {![llength [info commands ${ns}::$callback]]} {error {Retained Workspace provider is incomplete.}}
        }
        dict set ::GX::ViewerGui::instances $window workspace_hooks [dict create capture ${ns}::workspaceCapture             validate ${ns}::workspaceValidate restore_retained [list ${ns}::workspaceRestore $component]]
        if {[llength [info commands ${ns}::workspaceMount]]} {${ns}::workspaceMount $window $component}
    }
}
proc ::GX::viewerGuiDesignRetainedModelCommand {window component action} {
    set definition [viewerGuiDesignComponent $window $component]
    if {$action eq {pick} || ![dict exists $definition properties model_actions] ||
        $action ni [dict get $definition properties model_actions]} {error {Unknown declared model command.}}
    return [_viewerGuiRetainedModelCall $window $component $action {}]
}
proc ::GX::viewerGuiDesignNative3DSet {window component source} {
    if {![viewerGuiDesignGuard $window]} {error {Viewer belongs to a previous Session}}
    set definition [viewerGuiDesignComponent $window $component]
    if {[dict get $definition type] ne {native3d}} {error {Select a Native3D component}}
    set result [native3DViewportBind [dict get $::GX::ViewerGui::instances $window native3d $component] $source]
    if {[dict exists $::GX::ViewerGui::instances $window demo_bindings $component]} {dict unset ::GX::ViewerGui::instances $window demo_bindings $component}
    viewerGuiActionsRefresh $window
    return $result
}
proc ::GX::viewerGuiDesignTemporarySceneSet {window component fixture {callback {}}} {
    if {![viewerGuiDesignGuard $window]} {error {Viewer belongs to a previous lifetime}}
    set definition [viewerGuiDesignComponent $window $component]
    set type [dict get $definition type]
    if {$fixture ni {native2d plot native3d}||$type ne $fixture} {error {Temporary fixture must match the declared native component}}
    set widget [dict get $::GX::ViewerGui::instances $window widgets $component]
    if {$type eq {native3d}} {set result [native3DViewportBind [dict get $::GX::ViewerGui::instances $window native3d $component] {kind demo}]} else {
        foreach child [winfo children $widget] {destroy $child}
        if {$type eq {native2d}} {set result [native2DTemporaryDisplayCreate $widget.demo $callback]} else {set result [nativePlotDisplayCreate $widget.plot [viewerGuiDemoPlotModel] $callback]}
        pack $result -fill both -expand 1
    }
    if {[dict exists $::GX::ViewerGui::instances $window bindings $component]} {dict unset ::GX::ViewerGui::instances $window bindings $component}
    dict set ::GX::ViewerGui::instances $window demo_bindings $component [dict create fixture $fixture widget [expr {$type eq {native3d}?$widget:$result}] provenance display_only_RAM scientific_source {}]
    viewerGuiActionsRefresh $window
    return $result
}

source [file join [file dirname [info script]] viewer_gui_icons_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_visibility_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_diagrams_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_scientific_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_plot_bindings_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_numeric_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_document_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_raster_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_semantic_context_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_anchored_panels_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_catalog_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_tex_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_em_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_workbench_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_pcb_source_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_numeric_preview_authoring_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_comparison_design_v1.tcl]
if {[file isfile [file join [file dirname [info script]] viewer_gui_comparison_v1.tcl]]} {source [file join [file dirname [info script]] viewer_gui_comparison_v1.tcl]}
source [file join [file dirname [info script]] viewer_gui_comparison_presentation_v1.tcl]
source [file join [file dirname [info script]] viewer_gui_role_maps_v1.tcl]

source [file join [file dirname [info script]] viewer_gui_analysis_v1.tcl]

# Typed input write-back reuses original UIField, History and Resource owners.
# Inert input text never authenticates Dataset/Job/result identity on its own.
proc ::GX::_viewerInputSourceStamp {window} {
    if {![viewerGuiDesignGuard $window]} {error {Input Viewer Session lifetime ended}}
    set instance [dict get $::GX::ViewerGui::instances $window]
    set result [dict create session [interactiveDocumentSessionToken]];set datasets {}
    foreach component [dict get $instance design components] {
        set id [dict get $component id]
        if {[dict get $component type] eq {dataset_selector} && [info exists ::GX::ViewerGui::values($window,$id)]} {
            set selected $::GX::ViewerGui::values($window,$id)
            dict set result selectors $id $selected
            if {$selected ne {}} {dict set datasets $selected [_viewerInputDatasetStamp $selected]}
        }
    }
    dict for {id handle} [datasetPublicationV2DictDefault $instance canvas_slots {}] {
        set row [_nativeCanvasRequire $handle]
        _nativeCanvasAdmitSources $row
        dict set result documents $id [interactiveDocumentMetadata [dict get $row document]]
        # Native selection can change without a Document checkpoint.
        dict set result canvas_selection $id [dict get [native2DCanvasDescribe $handle] selection]
        dict for {token object} [dict get $::GX::Native2DGeometry::scenes [dict get $row geometry] objects] {
            if {[dict exists $object metadata raster_dataset dataset_id]} {
                set source [dict get $object metadata raster_dataset dataset_id]
                dict set datasets $source [_viewerInputDatasetStamp $source]
                dict set result canvas_sources $id $token [dict get $object metadata raster_dataset]
            }
        }
    }
    # Existing provider open context is real authority, unlike an authored ID.
    set context [datasetPublicationV2DictDefault [dict get $::GX::ViewerDevelopment::windows $window] open_context {}]
    if {[dict exists $context dataset_id] && [dict get $context dataset_id] ne {}} {set source [dict get $context dataset_id];dict set datasets $source [_viewerInputDatasetStamp $source]}
    if {[dict exists $context document_id] && [dict get $context document_id] ne {}} {dict set result bound_document [interactiveDocumentMetadata [dict get $context document_id]]}
    dict set result datasets $datasets
    return $result
}
proc ::GX::_viewerInputValidate {window id value} {
    set scope [_viewerNativeClientScope $window]
    set record [dict get $::GX::ViewerDevelopment::windows $window]
    if {{value_set} ni [datasetPublicationV2DictDefault [dict get $record native_client_grants] VIEWER_GUI_HOST_API_v1 {}] || ![datasetPublicationV2DictDefault $record input_text_input 0]} {error {Input update lacks its admitted value_set method}}
    # Empty reset carries no source/result identity. A stale image must not
    # prevent clearing old receipt fields in this same live declared event.
    # Nonempty writes require both held and current canonical source admission.
    if {$value ne {} && (![datasetPublicationV2DictDefault $record input_source_valid 0] || ![dict exists $record input_source_stamp] || [catch {_viewerInputSourceStamp $window} currentSource] || $currentSource ne [dict get $record input_source_stamp])} {error {Canonical input source changed during native event}}
    if {[dict get $::GX::ViewerGui::instances $window mode] ne {runtime}} {error {Typed input requires an installed runtime Viewer}}
    set component [viewerGuiDesignComponent $window $id];set kind [dict get $component type];set properties [dict get $component properties]
    if {$kind ni {field entry choice combobox}} {error {Input update requires a declared string/choice component}}
    set datatype [datasetPublicationV2DictDefault $properties datatype [expr {$kind in {choice combobox}?{choice}:{string}}]]
    if {$datatype ni {string choice}} {error {Input update cannot write a numeric/boolean field}}
    if {![dict exists $::GX::ViewerGui::instances $window widgets $id] || ![winfo exists [dict get $::GX::ViewerGui::instances $window widgets $id]]} {error {Input control has closed}}
    if {[_viewerGuiAnchoredMember $window $id] ne {}} {error {Input belongs to a declared CORE form owner}}
    set descriptor [dict create type $datatype]
    if {[dict exists $properties max_utf8_bytes]} {dict set descriptor max_utf8_bytes [dict get $properties max_utf8_bytes]}
    if {$datatype eq {choice}} {
        dict set descriptor values [datasetPublicationV2DictDefault $properties choices {}]
        if {[dict exists $::GX::ViewerGui::instances $window choice_options $id]} {dict set descriptor values [dict get $::GX::ViewerGui::instances $window choice_options $id]}
    }
    if {$kind eq {entry}} {return [_uiFieldTextByteBound $descriptor $value]}
    return [uiFieldNormalize $descriptor $value]
}
proc ::GX::_viewerInputRead {window id metadata} {
    # Only the captured opcode55 result selects this fixed internal reader.
    set context [_viewerBridgeContext $window [_viewerBridgeCurrent $window]]
    set scope [nativeWorkspaceJsonDecode [dict get $::GX::ViewerDevelopment::windows $window input_control_scope]]
    if {[nativeWorkspaceDecode $scope] ne [nativeWorkspaceDecode [nativeWorkspaceJsonDecode [_viewerBridgeControlScope $context]]]} {error {Input transport scope changed}}
    set descriptor [nativeWorkspaceJsonDecode [dict get $metadata descriptor_json]]
    set fields [dict create descriptor $descriptor scope $scope component [list int [dict get $metadata component]]]
    set payload [nativeWorkspaceJsonEncode [list object $fields]]
    set helper [file join $::GX::scriptDir core python viewer_bridge_control_v1.py]
    set command [list env GXTXT_RESOURCE_LEASE=[dict get [nativeWorkspaceDecode $descriptor] resource_id] GXTXT_RESOURCE_ROOT=[resourceManagementRoot] [runtimeToolRequired python] -I -B $helper input_text]
    try {
        set encoded [exec {*}$command << $payload]
        set value [encoding convertfrom utf-8 [binary decode base64 $encoded]]
    } finally {
        # Synchronous exec returned: the exact leased reader has drained before
        # original Resource release. Cleanup refusal remains protected/error.
        _viewerInputRelease $metadata [dict get $::GX::ViewerDevelopment::windows $window input_control_scope]
    }
    return [_viewerInputValidate $window $id $value]
}
proc ::GX::_viewerInputRelease {metadata scopeJson} {
    set fields [dict create descriptor [nativeWorkspaceJsonDecode [dict get $metadata descriptor_json]] scope [nativeWorkspaceJsonDecode $scopeJson]]
    set payload [nativeWorkspaceJsonEncode [list object $fields]]
    exec [runtimeToolRequired python] -I -B [file join $::GX::scriptDir core python viewer_bridge_control_v1.py] input_text_release << $payload
}
proc ::GX::_viewerInputDatasetStamp {dataset} {
    set stamp [list revision [datasetRevisionToken $dataset]]
    if {[datasetField $dataset contract [datasetField $dataset kind {}]] eq {image.raster}} {
        # Original payload owner verifies full local SHA (or the original
        # authenticated remote record) without granting its path to C++.
        lappend stamp payload [sessionInspectionDatasetPayload $dataset]
    }
    return $stamp
}
