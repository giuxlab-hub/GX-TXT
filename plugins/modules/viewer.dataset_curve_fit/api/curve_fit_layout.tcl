# SPDX-License-Identifier: GPL-3.0-or-later
# Tk clipping follows actual ancestors, not pack -in geometry alone.
proc ::GX::DatasetCurveFit::_widget {w logical} {
    set paths {source source.body workspace sources.body filter filters.controls filters filters.list settings settings.body parameters settings.parameters selection selection.body accepted accepted.actions fits accepted.list samples samples.body presentation presentation.body}
    if {[dict exists $paths $logical]} {return $w.left.viewport.content.[dict get $paths $logical]}
    if {$logical eq "workspace.actions"} {return $w.left.viewport.content.sources.body.actions}
    if {$logical eq "residualPager"} {return $w.right.residuals.pager}
    return $w.$logical
}
proc ::GX::DatasetCurveFit::_layoutPrepare {w} {
    ttk::frame $w.footer
    ttk::panedwindow $w.main -orient horizontal
    ttk::frame $w.left -width 330;ttk::notebook $w.right
    $w.main add $w.left -weight 0;$w.main add $w.right -weight 1
    canvas $w.left.viewport -width 350 -highlightthickness 0 -yscrollcommand [list $w.left.scroll set]
    ttk::scrollbar $w.left.scroll -command [list $w.left.viewport yview]
    ttk::frame $w.left.viewport.content -padding 4
    $w.left.viewport create window 0 0 -window $w.left.viewport.content -anchor nw -tags content
    bind $w.left.viewport <Configure> [list $w.left.viewport itemconfigure content -width %w]
    bind $w.left.viewport.content <Configure> [list $w.left.viewport configure -scrollregion [list 0 0 %w %h]]
    pack $w.left.scroll -side right -fill y;pack $w.left.viewport -fill both -expand 1
    dict for {group field} [_panelFields] {
        set panel $w.left.viewport.content.$group
        ttk::labelframe $panel -padding 4
        ttk::button $panel.heading -text [dict get $field label] -command [list ::GX::DatasetCurveFit::_panelToggle $w $group]
        $panel configure -labelwidget $panel.heading
        # Keep one managed child when collapsed. An empty pack container keeps
        # its last requested size, leaving the expanded panel's blank space.
        # The themed labelframe still computes its own heading and padding.
        ttk::frame $panel.collapsed -width 1 -height 1
    }
    foreach {id label} {data {Data and selection} models {Models and fitting} results {Results and publication} view {Samples and presentation}} {
        ttk::label $w.left.viewport.content.category_$id -text $label -font TkHeadingFont -anchor w
    }
    ttk::frame $w.right.plot;ttk::frame $w.right.residuals;canvas $w.right.report -height 200 -width 1 -highlightthickness 0
    ttk::frame $w.right.details -padding 8
    foreach {page title} {plot {Fit & Plot} residuals Residuals report {Parameters & Statistics} details {Technical Details}} {
        $w.right add $w.right.$page -text $title
    }
    ttk::notebook::enableTraversal $w.right
    bind $w.right <<NotebookTabChanged>> [list ::GX::DatasetCurveFit::_resultsTabChanged $w]
    _reportViewportCreate $w
    bind $w.right <Configure> +[list ::GX::DatasetCurveFit::_resultsTabsLayout $w %w]
}
proc ::GX::DatasetCurveFit::_resultsTabsLayout {w width} {
    if {![winfo exists $w.right]} return
    set font [ttk::style lookup TNotebook.Tab -font]
    if {$font eq {}} {set font TkDefaultFont}
    set required 0
    foreach text {{Fit & Plot} Residuals {Parameters & Statistics} {Technical Details}} {incr required [expr {[font measure $font $text]+32}]}
    set compact [expr {$required>$width}]
    foreach page {plot residuals report details} full {{Fit & Plot} Residuals {Parameters & Statistics} {Technical Details}} narrow [list {Fit & Plot} Residuals "Parameters &\nStatistics" "Technical\nDetails"] {
        set title [expr {$compact ? $narrow : $full}]
        if {[$w.right tab $w.right.$page -text] ne $title} {$w.right tab $w.right.$page -text $title}
    }
}
proc ::GX::DatasetCurveFit::_resultsTabChanged {w} {
    variable state
    if {![winfo exists $w.right] || ![info exists state($w,scene)]} return
    set state($w,resultTab) [winfo name [$w.right select]]
    _savePresentation $w
    if {$state($w,resultTab) eq {details}} {_technicalDetailsRender $w}
    if {$state($w,resultTab) eq {residuals}} {_residualRedraw $w}
}
proc ::GX::DatasetCurveFit::_resultsSelect {w page} {
    $w.right select $w.right.$page
    focus $w.right
}
proc ::GX::DatasetCurveFit::_menuStates {w menu widgets} {
    set i 0
    foreach widget $widgets {
        set enabled [expr {[$widget cget -state] ne "disabled" && ([_historyEditable $w] || [string match *.cancel $widget])}]
        $menu entryconfigure $i -state [expr {$enabled ? "normal" : "disabled"}];incr i
    }
    ::GX::viewerCommandMenusRefresh $w
}
proc ::GX::DatasetCurveFit::_sourceTableHeight {body pixels} {
    grid rowconfigure $body 0 -minsize [expr {max([winfo reqheight $body.sources], $pixels)}]
}
proc ::GX::DatasetCurveFit::_sourceResizeStart {body y} {
    focus $body.resize
    set height [winfo height $body.sources]
    bind $body.resize <B1-Motion> [list ::GX::DatasetCurveFit::_sourceResizeDrag $body $height $y %Y]
}
proc ::GX::DatasetCurveFit::_sourceResizeDrag {body height start current} {
    _sourceTableHeight $body [expr {$height + $current - $start}]
}
proc ::GX::DatasetCurveFit::_sourceResizeStep {body direction} {
    set step [font metrics TkDefaultFont -linespace]
    _sourceTableHeight $body [expr {[winfo height $body.sources] + $direction * $step}]
}
proc ::GX::DatasetCurveFit::_sourceTableLayout {body} {
    pack forget $body.sources $body.scroll
    ttk::scrollbar $body.yscroll -orient vertical -command [list $body.sources yview]
    $body.sources configure -yscrollcommand [list $body.yscroll set]
    grid $body.sources -row 0 -column 0 -sticky nsew
    grid $body.yscroll -row 0 -column 1 -sticky ns
    grid $body.scroll -row 1 -column 0 -sticky ew
    grid columnconfigure $body 0 -weight 1

    ttk::label $body.resize -text {↕  Resize source list} -anchor center -takefocus 1 -cursor sb_v_double_arrow
    grid $body.resize -row 2 -column 0 -columnspan 2 -sticky ew
    bind $body.resize <ButtonPress-1> [list ::GX::DatasetCurveFit::_sourceResizeStart $body %Y]
    bind $body.resize <ButtonRelease-1> [list bind $body.resize <B1-Motion> {}]
    bind $body.resize <Up> [list ::GX::DatasetCurveFit::_sourceResizeStep $body -1]
    bind $body.resize <Down> [list ::GX::DatasetCurveFit::_sourceResizeStep $body 1]
    bind $body.resize <FocusIn> [list $body.resize configure -relief groove]
    bind $body.resize <FocusOut> [list $body.resize configure -relief flat]
}
proc ::GX::DatasetCurveFit::_layout {w} {
    variable state
    foreach child [winfo children $w] {pack forget $child}
    ttk::frame $w.menus -padding 4;pack $w.menus -side top -fill x
    _commandsAttach $w
    foreach {category names} {Sources {samples.load samples.publish filter.load filter.cancel workspace.actions.show workspace.actions.hide workspace.actions.style workspace.actions.remove workspace.actions.reload workspace.actions.reverse workspace.actions.span} Fit {actions.preview actions.accept settings.parametric settings.polar workspace.actions.preview workspace.actions.accept} Selection {actions.clear selection.remove} Results {actions.publish actions.export accepted.visibility accepted.delete accepted.publish} View {selection.zoomin selection.zoomout selection.reset presentation.settings}} {
        set button $w.menus.[string tolower $category];set menu $button.menu
        ttk::menubutton $button -text $category -menu $menu
        menu $menu -tearoff 0
        set widgets {}
        foreach name $names {
            set parts [split $name .];set widget [_widget $w [lindex $parts 0]]
            if {[llength $parts]>1} {append widget .[join [lrange $parts 1 end] .]}
            lappend widgets $widget
            set id [string map {. _} $name]
            if {$name in {actions.preview actions.accept}} {set id [lindex $parts 1]}
            ::GX::viewerCommandMenuAdd $w $menu $id
        }
        $menu configure -postcommand [list ::GX::DatasetCurveFit::_menuStates $w $menu $widgets]
        pack $button -side left -padx 3
    }
    # Categories expose existing registered commands; they do not own fit state.
    foreach {parent id label commands} {
        fit models {Models and fitting} {model_card model_suggestions parameter_settings solver_settings component_settings formula_settings knot_settings rational_settings implicit_settings complex_settings surface_workflow region_settings registered_settings registered_declare registered_cancel family_sources global_family template_apply}
        fit measurement {Measurements and uncertainty} {translation statistics_settings covariance_settings bootstrap_settings profile_settings}
        fit advanced {Advanced methods and preprocessing} {smoothing_settings baseline_settings smooth_source log_settings}
        results inference {Measurement and uncertainty results} {parameter_correlation solver_details prediction_details smoothing_details covariance_details measurement_details bootstrap_details profile_details log_details}
        results comparison {Model comparison and diagnostics} {model_comparison residual_source residual_predicted residual_sequence influence_details retained_query physical_plausibility derived_properties}
        results publication {Results and publication} {scientific_report parameter_dataset global_family_results log_publish model_workbench model_export function_publish recipe_python recipe_octave template_save}
    } {
        set menu $w.menus.$parent.menu.$id
        menu $menu -tearoff 0 -postcommand [list ::GX::viewerCommandMenusRefresh $w]
        foreach command $commands {::GX::viewerCommandMenuAdd $w $menu $command}
        $w.menus.$parent.menu add cascade -label $label -menu $menu
    }
    ::GX::viewerCommandMenuAdd $w $w.menus.fit.menu recompute_preview
    $w.menus.view.menu add separator
    ::GX::viewerCommandMenuAdd $w $w.menus.view.menu configuration
    ::GX::viewerCommandMenuAdd $w $w.menus.view.menu panels_reset
    ::GX::viewerCommandMenuAdd $w $w.menus.view.menu strip
    ::GX::viewerCommandMenuAdd $w $w.menus.view.menu history_details
    ttk::menubutton $w.menus.history -text History -menu $w.menus.history.menu
    menu $w.menus.history.menu -tearoff 0 -postcommand [list ::GX::DatasetCurveFit::_historyMenuRefresh $w]
    foreach id {undo redo previous next latest branch timeline} {::GX::viewerCommandMenuAdd $w $w.menus.history.menu $id}
    $w.menus.history.menu add separator
    ::GX::viewerCommandMenuAdd $w $w.menus.history.menu workspace_clear_history
    $w.menus.history.menu add command -label {Clear History status} -state disabled
    pack $w.menus.history -side left -padx 3
    ttk::menubutton $w.menus.workspace -text Workspace -menu $w.menus.workspace.menu
    menu $w.menus.workspace.menu -tearoff 0
    ::GX::sessionWorkspaceViewerMenu $w.menus.workspace.menu dataset_curve_fit [::GX::DatasetCurveFit::_workspaceCallbacks $w] $w
    $w.menus.workspace.menu add separator
    set index 0
    foreach id {workspace_new workspace_open save workspace_duplicate workspace_rename workspace_manager workspace_close workspace_delete} {::GX::viewerCommandMenuTrack $w $w.menus.workspace.menu $index $id;incr index}
    ::GX::viewerCommandMenuAdd $w $w.menus.workspace.menu workspace_clear_history
    $w.menus.workspace.menu configure -postcommand "[list ::GX::viewerCommandMenusRefresh $w];[list ::GX::sessionWorkspaceViewerMenuRefresh $w.menus.workspace.menu]"
    pack $w.menus.workspace -side left -padx 3
    ttk::menubutton $w.menus.help -text Help -menu $w.menus.help.menu
    menu $w.menus.help.menu -tearoff 0
    $w.menus.help.menu add command -label {User Manual…} -accelerator F1 -command [list ::GX::documentationBrowserOpenModuleWindow viewer.dataset_curve_fit $w]
    pack $w.menus.help -side left -padx 3
    ::GX::uiMenuRowAttach $w.menus [pack slaves $w.menus]
    pack $w.footer -side bottom -fill x
    pack $w.main -fill both -expand 1
    set p $w.left.viewport.content
    foreach {column width} {id 90 kind 90 identity 160 variables 150 rows 95 visible 120} {$p.sources.body.sources column $column -width $width -stretch 0}
    pack forget $p.sources.body.actions $p.accepted.actions
    _sourceTableLayout $p.sources.body
    foreach widget {add remove load title} {pack forget $p.filters.controls.$widget}
    pack $p.filters.controls.load -side bottom -fill x
    pack $p.filters.controls.add $p.filters.controls.remove -side bottom -fill x
    foreach widget {remove zoomin zoomout reset help} {pack forget $p.selection.body.$widget}
    foreach widget {settings coordinates} {pack forget $p.presentation.body.$widget}
    bind $w.right.report <Configure> [list ::GX::DatasetCurveFit::_reportWidth $w %w]
    ttk::label $w.footer.coordinateReadout -textvariable ::GX::DatasetCurveFit::state($w,coordinates)
    pack $w.footer.coordinateReadout -fill x
    $w.footer.status configure -wraplength 950;$w.right.report.result configure -wraplength 650
    foreach frame {source samples filter settings parameters selection presentation} {
        foreach child [winfo children [_widget $w $frame]] {bind $child <FocusIn> +[list ::GX::uiFieldScrollSee $w.left.viewport $p $child]}
    }
    foreach {frame children} {filter {variable operator value add remove load cancel} selection {l_mode mode} presentation {residuals split}} {
        set parent [_widget $w $frame];set widgets [lmap child $children {format %s.%s $parent $child}]
        foreach widget [winfo children $parent] {pack forget $widget;grid forget $widget}
        bind $parent <Configure> [list ::GX::native2DToolbarLayout $parent %w $widgets]
    }
    foreach area {body parameters} {bind $w.left.viewport.content.settings.$area <Configure> [list ::GX::DatasetCurveFit::_settingsControlsLayout $w $area %w]}
    _reportScrollBindings $w
    _residualPanelLayout $w
    foreach child [::GX::_viewerCommandsDescendants $w.left] {
        if {$child in [list $p.sources.body.sources $p.sources.body.yscroll]} continue
        bind $child <Button-4> +[list $w.left.viewport yview scroll -3 units]
        bind $child <Button-5> +[list $w.left.viewport yview scroll 3 units]
    }
    bind $w.main <Map> [list after idle [list ::GX::DatasetCurveFit::_layoutSash $w]]
    set state($w,configurationSubscription) [::GX::configurationSubscribe [list ::GX::DatasetCurveFit::_panelsChanged $w]]
    _panelsChanged $w {}
    after idle [list ::GX::DatasetCurveFit::_layoutSash $w]
}
proc ::GX::DatasetCurveFit::_historyMenuRefresh {w} {
    ::GX::viewerCommandMenusRefresh $w
    set reason {Available: clears the timeline and preserves the current scientific state}
    if {![_historyGuard $w]} {
        set reason {Finish or cancel the active operation before clearing}
    } elseif {![dict exists $::GX::ScientificHistory::viewers $w]} {
        set reason {History is not attached to this Workspace}
    } else {
        set adapter [dict get $::GX::ScientificHistory::viewers $w]
        set record [::GX::scientificHistoryViewerSummary $w]
        if {[dict get $adapter browsing] || [dict get $record cursor]!=[llength [dict get $record steps]]} {
            set reason {Return to latest before clearing}
        } elseif {![::GX::scientificHistoryViewerEditable $w]} {
            set reason {Wait for History preparation or restoration to finish}
        } elseif {[dict get $record steps] eq {}} {
            set reason {The timeline is already empty}
        }
    }
    $w.menus.history.menu entryconfigure end -label $reason
}
proc ::GX::DatasetCurveFit::_panelsChanged {w id} {
    if {![winfo exists $w] || $id ni {{} modules.dataset_curve_fit.panels}} return
    if {![dict exists $::GX::ViewerCommands::windows $w]} return
    set adapter [dict get $::GX::ViewerCommands::windows $w]
    if {[dict get $adapter session_token] ne {} && ([catch {::GX::interactiveDocumentSessionToken} token] || $token ne [dict get $adapter session_token])} return
    set values [_panelValidate [dict get [::GX::configurationResolve modules.dataset_curve_fit.panels] effective]]
    set p $w.left.viewport.content
    set fraction [lindex [$w.left.viewport yview] 0]
    foreach category {data models results view} {pack forget $p.category_$category}
    foreach group [dict keys [_panelFields]] {pack forget $p.$group}
    foreach {category groups} {data {source sources filters selection} models settings results accepted view {samples presentation}} {
        set shown 0
        foreach group $groups {if {[dict get $values $group] ne "hidden"} {set shown 1}}
        if {$shown} {pack $p.category_$category -fill x -padx 3 -pady {9 2}}
        foreach group $groups {
            foreach child [winfo children $p.$group] {if {$child ne "$p.$group.heading"} {pack forget $child}}
            set mode [dict get $values $group]
            if {$mode eq "hidden"} continue
            set arrow [expr {$mode eq "collapsed" ? "+" : "−"}]
            $p.$group.heading configure -text "$arrow [dict get [_panelFields] $group label]"
            pack $p.$group -fill x -pady 4
            if {$mode eq "visible"} {
                foreach child [winfo children $p.$group] {
                    if {$child in [list $p.$group.heading $p.$group.collapsed $p.accepted.actions]} continue
                    pack $child -fill x
                }
            } else {
                pack $p.$group.collapsed -fill x
            }
        }
    }
    after idle [list ::GX::DatasetCurveFit::_panelScrollRestore $w $fraction]
}
proc ::GX::DatasetCurveFit::_panelScrollRestore {w fraction} {
    if {[winfo exists $w.left.viewport]} {$w.left.viewport yview moveto $fraction}
}
proc ::GX::DatasetCurveFit::_panelToggle {w group} {
    if {![dict exists $::GX::ViewerCommands::windows $w]} return
    set expected [dict get $::GX::ViewerCommands::windows $w session_token]
    if {$expected ne {} && ([catch {::GX::interactiveDocumentSessionToken} token] || $token ne $expected)} {error {Session changed; reopen Fitter before changing its panels}}
    set resolved [::GX::configurationResolve modules.dataset_curve_fit.panels]
    set values [_panelValidate [dict get $resolved effective]]
    dict set values $group [expr {[dict get $values $group] eq "visible" ? "collapsed" : "visible"}]
    set scope [expr {$::GX::currentSession eq {} ? "user" : "session"}]
    ::GX::configurationCommit [list [dict create id modules.dataset_curve_fit.panels scope $scope value $values session_token [dict get $resolved session_token]]]
}
proc ::GX::DatasetCurveFit::_panelsReset {w} {
    set scope [expr {$::GX::currentSession eq {} ? "user" : "session"}]
    ::GX::configurationCommit [list [dict create id modules.dataset_curve_fit.panels scope $scope value {} clear 1 session_token [::GX::_configurationSessionToken]]]
}
proc ::GX::DatasetCurveFit::_layoutSash {w} {
    if {[winfo exists $w.main]} {$w.main sashpos 0 [expr {min(390,max(300,[winfo width $w]/3))}]}
}
proc ::GX::DatasetCurveFit::_residualPanelLayout {w} {
    variable state
    if {![winfo exists $w.right.residuals]} return
    if {$state($w,showResiduals)} {
        pack $w.right.residuals.pager -side bottom -fill x
        pack $w.right.residuals.scroll -side bottom -fill x
        pack forget $w.right.residuals.rows.table
        grid $w.right.residuals.rows.table -in $w.right.residuals.rows -row 0 -column 0 -sticky nsew
        pack $w.right.residuals.rows -side bottom -fill x
    } else {pack forget $w.right.residuals.rows $w.right.residuals.pager $w.right.residuals.scroll}
    if {[winfo exists $w.right.residuals.plot]} {pack $w.right.residuals.plot -fill both -expand 1 -padx 8 -pady 5}
}
