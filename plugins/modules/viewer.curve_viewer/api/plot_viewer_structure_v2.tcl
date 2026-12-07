# SPDX-License-Identifier: GPL-3.0-or-later
# Local PlotSpec edits are always admitted and drawn by the public v4 facade.
proc ::GX::CurveViewer::_panelDialog {w} {
    variable st
    set pi [_panelIndex $w];set panel [lindex [dict get $st($w,spec) panels] $pi]
    set fields [dict create action [_field {Panel action} choice {{Edit selected panel} {Add panel}}] \
        id [_field {Stable panel ID}] title [_field {Panel title}] multi_panel [_field {Separate panels with shared X} boolean]]
    _form $w panel {Panels and shared X layout} $fields [dict create action {Edit selected panel} id [dict get $panel id] title [_get $panel title {}] multi_panel [_get $st($w,spec) multi_panel 0]] [list ::GX::CurveViewer::_panelApply $w $pi]
}
proc ::GX::CurveViewer::_panelApply {w pi values} {
    variable st
    set spec $st($w,spec);set panels [dict get $spec panels]
    if {[dict get $values action] eq {Add panel}} {
        set panel [dict create id [dict get $values id] title [dict get $values title] axes {} series {} annotations {}]
        if {[dict exists [lindex $panels 0] axes x]} {dict set panel axes x [dict get [lindex $panels 0] axes x]}
        lappend panels $panel
    } else {
        set panel [lindex $panels $pi];dict set panel id [dict get $values id];dict set panel title [dict get $values title];lset panels $pi $panel
    }
    dict set spec panels $panels;dict set spec multi_panel [dict get $values multi_panel]
    _setSpec $w $spec {Edit panels and shared-X composition}
}
proc ::GX::CurveViewer::_removeSelected {w} {
    variable st
    set selection [split [_selection $w] :];set spec $st($w,spec)
    if {[lindex $selection 0] eq {series}} {
        lassign [lrange $selection 1 end] pi si
        set panels [dict get $spec panels];set panel [lindex $panels $pi];dict set panel series [lreplace [dict get $panel series] $si $si];lset panels $pi $panel;dict set spec panels $panels
    } elseif {[lindex $selection 0] eq {panel}} {
        set panels [dict get $spec panels]
        if {[llength $panels]==1} {error {The Plot must retain a panel; remove or replace its series instead}}
        set pi [lindex $selection 1];dict set spec panels [lreplace $panels $pi $pi]
    } elseif {[lindex $selection 0] eq {annotation}} {
        lassign [lrange $selection 1 end] pi ai
        set panels [dict get $spec panels];set panel [lindex $panels $pi];dict set panel annotations [lreplace [dict get $panel annotations] $ai $ai];lset panels $pi $panel;dict set spec panels $panels
    } else {error {Select a series, panel or annotation to remove from the local draft}}
    _setSpec $w $spec {Remove selected draft element}
}
proc ::GX::CurveViewer::_moveSelected {w delta} {
    variable st
    set parts [split [_selection $w] :];set spec $st($w,spec);set panels [dict get $spec panels]
    if {[lindex $parts 0] eq {series}} {
        lassign [lrange $parts 1 end] pi index
        set panel [lindex $panels $pi];set items [dict get $panel series]
        set destination [expr {max(0,min([llength $items]-1,$index+$delta))}]
        set moved [lindex $items $index];set items [lreplace $items $index $index];set items [linsert $items $destination $moved]
        # Explicit native presentation order must agree with the tree order.
        set ordered {};set rank 0
        foreach item $items {dict set item order $rank;incr rank;lappend ordered $item}
        set items $ordered;set selected series:$pi:$destination
        dict set panel series $items;lset panels $pi $panel
    } elseif {[lindex $parts 0] eq {panel}} {
        set index [lindex $parts 1];set destination [expr {max(0,min([llength $panels]-1,$index+$delta))}]
        set moved [lindex $panels $index];set panels [lreplace $panels $index $index];set panels [linsert $panels $destination $moved]
        set selected panel:$destination
    } else {error {Select a series or panel to reorder}}
    dict set spec panels $panels
    _setSpec $w $spec {Reorder draft elements}
    $w.body.sources.tree selection set $selected
    $w.body.sources.tree focus $selected
    $w.body.sources.tree see $selected
    _inspect $w
}
proc ::GX::CurveViewer::_visibility {w} {
    variable st
    lassign [_seriesLocation $w] pi si
    set spec $st($w,spec);set panels [dict get $spec panels];set panel [lindex $panels $pi];set series [dict get $panel series];set item [lindex $series $si]
    _showSelected $w [expr {![_get $item enabled 1]}]
}
proc ::GX::CurveViewer::_annotationDialog {w} {
    variable st
    set pi [_panelIndex $w];set ai -1
    set values {type reference_line axis x value 0 min 0 max 1 x 0 y 0 label {} color #555555 line_style dashed line_width 1}
    set parts [split [_selection $w] :]
    if {[lindex $parts 0] eq {annotation}} {
        lassign [lrange $parts 1 end] pi ai
        set values [dict merge $values [lindex [dict get [lindex [dict get $st($w,spec) panels] $pi] annotations] $ai]]
    }
    set fields {}
    foreach {key label type choices} {type Type choice {reference_line reference_region text} axis {Associated axis} choice {x left right} value {Reference line value} number {} min {Region minimum} number {} max {Region maximum} number {} x {Text annotation X position} number {} y {Text annotation Y position} number {} label {Text annotation content (type text only)} string {} color Color string {} line_style {Line style} choice {solid dashed dotted dashdot none} line_width {Line width} number {}} {dict set fields $key [_field $label $type $choices]}
    _form $w annotation {Scientific annotation · positions use the associated display units} $fields $values [list ::GX::CurveViewer::_annotationApply $w $pi $ai]
    ::GX::uiFieldFormNote $w.annotation {Reference lines use Value; reference regions use Minimum and Maximum. Text annotations use X, Y and Text annotation content. Text on a reference line or region requires a separate text annotation; nonempty text with either reference type is refused.}
}
proc ::GX::CurveViewer::_annotationApply {w pi ai values} {
    variable st
    set type [dict get $values type];set annotation [dict create type $type axis [dict get $values axis]]
    if {$type ne {text} && [dict get $values label] ne {}} {error {Text annotation content requires type text. Add a separate text annotation for a reference line or region.}}
    set fields [expr {$type eq {reference_line} ? {value} : $type eq {reference_region} ? {min max} : {x y label}}]
    foreach field [concat $fields {color line_style line_width}] {dict set annotation $field [dict get $values $field]}
    set spec $st($w,spec);set panels [dict get $spec panels];set panel [lindex $panels $pi];set annotations [_get $panel annotations {}]
    if {$ai<0} {lappend annotations $annotation} else {lset annotations $ai $annotation}
    dict set panel annotations $annotations;lset panels $pi $panel;dict set spec panels $panels
    _setSpec $w $spec {Edit scientific annotation}
}
proc ::GX::CurveViewer::_cellFieldDialog {w} {
    set ids [plotDatasetIds]
    if {$ids eq {}} {error {Publish the canonical cell and node Datasets first}}
    set fields [dict create mode [_field {Scientific presentation} choice {{Exact cell field} {Actual centroid profile}}]]
    foreach key {cells nodes} {dict set fields $key [_field "[string totitle $key] Dataset" choice $ids]}
    foreach {key label} {centroid_x {Cell sample X Variable ID} centroid_y {Cell sample Y Variable ID} node_id {True integer node identity Variable ID} node_x {Node X Variable ID} node_y {Node Y Variable ID} cell_id {True integer cell identity Variable ID} n1 {Triangle node reference 1} n2 {Triangle node reference 2} n3 {Triangle node reference 3} scalar {Cell scalar Variable ID}} {dict set fields $key [_field $label]}
    _form $w cellField {Exact triangular cell field · original topology, no interpolation} $fields [dict create mode {Exact cell field} cells [lindex $ids 0] nodes [lindex $ids 0]] [list ::GX::CurveViewer::_cellFieldApply $w]
}
proc ::GX::CurveViewer::_cellFieldApply {w values} {
    set binding [dict create schema GXTXT_CELL_FIELD_BINDING_v1 nodes_dataset_id [dict get $values nodes] node_id_variable_id [dict get $values node_id] x_variable_id [dict get $values node_x] y_variable_id [dict get $values node_y] \
        cell_id_variable_id [dict get $values cell_id] node_variable_ids [list [dict get $values n1] [dict get $values n2] [dict get $values n3]] scalar_variable_id [dict get $values scalar]]
    set spec [::GX::PlotDatasetAPIv4::cellFieldSpec [dict get $values cells] [dict get $values centroid_x] [dict get $values centroid_y] $binding]
    if {[dict get $values mode] eq {Actual centroid profile}} {set spec [::GX::PlotDatasetAPIv4::cellFieldProfileSpec $spec]}
    _setSpec $w $spec {Bind exact canonical cell field or actual centroid samples} 1
}
proc ::GX::CurveViewer::_specSummary {w} {
    variable st
    set spec $st($w,spec)
    set lines [list {This specification describes how GX-TXT displays the selected Dataset. It does not contain or change the measured source values. Save Workspace keeps this draft; Publish Plot is a separate action.} {}]
    lappend lines "Title: [_get $spec title {Untitled Plot}]" "Dimension: [_dimension $w]" "State: [expr {$st($w,published) eq {} ? {Unpublished draft} : {Draft associated with an explicitly published Plot}}]" "Pending preparation: [expr {[info exists st($w,pendingHost)] ? {Yes — previous accepted frame retained} : {No}}]" {}
    if {[_dimension $w] eq {3D}} {
        lappend lines {Renderer: existing modern GX3DE / Native3D engine} "Plot kind: [_scenePlotType $spec]" "Canonical Dataset: [_get $spec dataset_id {Not bound}]"
        foreach role {x y z color family} {
            set id [_get $spec ${role}_variable_id {}]
            if {$id eq {}} continue
            set label $id
            if {![catch {set meta [::GX::datasetVariableV3ById [dict get $spec dataset_id] $id]}]} {set label "[_get $meta canonical $id] ($id), unit [_get $meta unit 1]"}
            lappend lines "[string totitle $role] Variable: $label"
        }
        foreach key {axes config} {dict for {field value} [_get $spec $key {}] {lappend lines "[string totitle $key] — [string map {_ { }} $field]: $value"}}
    } else {
        lappend lines {Renderer: original native C++ 2D Plot renderer}
        foreach panel [dict get $spec panels] {
            lappend lines {} "Panel: [dict get $panel id] — [_get $panel title {}]"
            foreach series [dict get $panel series] {
                lappend lines "Series: [_get $series label [dict get $series id]] ([dict get $series id]); kind [dict get $series kind]; Y axis [_get $series axis left]; [expr {[_get $series enabled 1] ? {visible} : {hidden}}]" "  Canonical Dataset: [dict get $series dataset_id]"
                foreach role {x y family ordering secondary} {
                    set id [_get $series ${role}_variable_id {}]
                    if {$id eq {}} continue
                    set label $id
                    if {![catch {set meta [::GX::datasetVariableV3ById [dict get $series dataset_id] $id]}]} {set label "[_get $meta canonical $id] ($id), unit [_get $meta unit 1]"}
                    lappend lines "  [string totitle $role]: $label"
                }
                foreach field {style x_error y_error band bar_bounds step_mode histogram_bins histogram_normalization box_whisker_iqr box_show_outliers} {
                    if {[dict exists $series $field]} {lappend lines "  [string map {_ { }} $field]: [dict get $series $field]"}
                }
                set filters [_get $series row_filters {}]
                lappend lines "  Row predicates: [llength $filters]; exact original-row selection: [expr {[_get $series source_row_ordinals {}] eq {} ? {All admitted rows} : [_get $series source_row_ordinals {}]}]" "  Break at original-row gaps: [_get $series source_row_continuity 1]"
                foreach predicate $filters {lappend lines "    [_predicateDescription [dict get $series dataset_id] $predicate]"}
            }
            dict for {axis settings} [_get $panel axes {}] {
                lappend lines "Axis $axis:"
                dict for {field value} $settings {lappend lines "  [string map {_ { }} $field]: $value"}
            }
            lappend lines "Annotations: [llength [_get $panel annotations {}]]"
        }
    }
    lappend lines {} {Presentation overrides (blank or absent values inherit through the original owner):}
    dict for {section settings} [_get $spec native_presentation {}] {
        if {$section eq {schema}} continue
        lappend lines "[string totitle $section]:"
        dict for {field value} $settings {lappend lines "  [string map {_ { }} $field]: $value"}
    }
    return [join $lines \n]
}
proc ::GX::CurveViewer::_advancedDialog {w} {
    variable st
    set dialog $w.advanced
    if {[winfo exists $dialog]} {raise $dialog;return}
    toplevel $dialog;wm title $dialog {Plot specification — summary and expert editing};wm transient $dialog $w
    wm geometry $dialog 740x560;wm minsize $dialog 440 280
    set st($w,advancedExpected) $st($w,spec);set st($w,expertEditing) 0
    ttk::notebook $dialog.tabs
    foreach {id title} {summary {Plot summary} fields {Field reference} expert {Technical PlotSpec}} {
        ttk::frame $dialog.tabs.$id -padding 8
        $dialog.tabs add $dialog.tabs.$id -text $title
    }
    pack $dialog.tabs -fill both -expand 1
    foreach tab {summary fields} {
        text $dialog.tabs.$tab.text -wrap word -height 12 -width 65 -yscrollcommand [list $dialog.tabs.$tab.scroll set]
        ttk::scrollbar $dialog.tabs.$tab.scroll -command [list $dialog.tabs.$tab.text yview]
        pack $dialog.tabs.$tab.scroll -side right -fill y
        pack $dialog.tabs.$tab.text -fill both -expand 1
    }
    $dialog.tabs.summary.text insert 1.0 [_specSummary $w]
    $dialog.tabs.summary.text configure -state disabled
    set reference [list {Editable 2D panel axes} \
        {In panels, select the panel by ID. Its axes dictionary has x, y_left and y_right entries. Each accepts label, display_unit, scale, direction, min, max and major_step. The x axis also accepts tick_positions, tick_labels and minor_grid (off or auto).} \
        {} {X level scale} \
        {For a Native2D curve or scatter plot, x_level_scale in native_presentation axes or the panel presentation transforms X relative to its physical reference. Changing the level refits the previous X bounds. To set bounds in the new coordinates, edit the panel X limits in the same change.} \
        {} {Native3D camera} \
        {Graphics view_azimuth, view_elevation and projection set the initial view. A retained native_presentation camera supplies the current pose and projection. Use Native camera to change it, or remove the camera record to apply the Graphics view.} \
        {} {2D tick formatting} \
        {For example, set native_presentation → panels → <panel ID> → x_format to %.2f to show two decimal places on the X axis. Specify GXTXT_NATIVE_GRAPH_PRESENTATION_v1 in native_presentation → schema.} \
        {} {Editable 3D axes} \
        {Use the root axes → x, y or z dictionary for label, display_unit, scale, direction, min, max and major_step. In Sources select the desired axis and open Axis, units and bounds. Bounds use the display unit. A 3D logarithmic major_step is measured in decades.} \
        {Use native_presentation → axes → x_format, y_format or z_format for numeric tick formatting. 3D aspect_mode and aspect_ratio belong to native_presentation → graphics.} \
        {} {Title and legacy Axes fields} \
        {Edit the root title using Plot title or the 3D Scene title. In a 2D draft use the selected panel axis for bounds, units, scale and labels. In a 3D draft use the root X, Y and Z axes. The draft keeps saved flattened overrides for compatibility with published Graphs. You can delete those overrides. For draft edits, use the current title, axes and Graphics fields.} \
        {} {Editable 2D series style} \
        {In panels → series → style, use color, line_style, line_width, marker, marker_size, marker_fill and opacity. For example, set color to #235CA9, marker to diamond and opacity to 0.75.} \
        {} {Renderer settings} \
        {The following names describe the renderer’s section-specific settings. Use the corresponding Inspector or presentation section when editing a Plot.} {}]
    foreach section {graphics legend axes layout style plot_config model_axis camera} {
        if {[catch {set fields [::GX::PlotDatasetAPIv4::renderSettingsFieldTypes $section [_get $st($w,spec) graph_id plot.dataset.xy]]}]} continue
        if {$section eq {model_axis}} {
            lappend reference {Renderer model — resolved axis fields} \
                {These fields describe the axis after the renderer applies PlotSpec and presentation settings. For edits to a panel axis, use the editable keys listed above.}
        } elseif {$section eq {style}} {
            lappend reference {Renderer model — resolved style fields} \
                {These names describe rendered output. The editable series style keys are listed above.}
        } elseif {$section eq {axes}} {
            lappend reference {Axes — renderer settings and legacy fields} \
                {Use the editable axis paths above for labels, units, scale, bounds and major steps. Numeric formats such as z_format remain editable here. Enabled controls this presentation section.}
        } else {
            lappend reference "[string totitle [string map {_ { }} $section]] fields:"
        }
        dict for {key type} $fields {
            set guidance {}
            if {$section eq {axes}} {set guidance [_legacyAxesEditOwner [_dimension $w] $key]}
            if {$section eq {plot_config} && [_dimension $w] eq {3D} && $key in {title x_label y_label z_label}} {
                set guidance {the title and axis labels in 3D Scene}
            }
            if {$section eq {plot_config} && [_dimension $w] eq {2D} && $key eq {y2_label}} {
                set guidance {the panel's right-axis Label or panels → axes → y_right → label}
            }
            if {$section eq {plot_config} && [_dimension $w] eq {3D} && $key eq {extra_format}} {
                set guidance {3D Scene or config → extra_format to select the additional published file}
            }
            if {$section eq {plot_config} && [_dimension $w] eq {3D} && $key eq {plot_type}} {
                append type { · 3D Scene edits config → plot_type. A saved capture supplies the kind only when config has no plot_type.}
            }
            if {$section eq {plot_config} && [_dimension $w] eq {3D} && $key eq {chunk_rows}} {
                append type { · Requested rows per read. Native3D bounds its page budget to 100–65,536. This affects I/O only. Source order, point count and reduction follow their own settings.}
            }
            if {$guidance ne {}} {append type " · Graph compatibility; for a Viewer draft use $guidance"}
            lappend reference "  $key — $type"
        }
        lappend reference {}
    }
    lappend reference {Graph: an explicitly published Plot artifact. Variant: an explicitly published sibling presentation. Workspace: the saved Viewer draft and view. PlotSpec: a portable description of source bindings and display settings. Native renderer: the existing C++ owner that paints the scientific picture.}
    $dialog.tabs.fields.text insert 1.0 [join $reference \n];$dialog.tabs.fields.text configure -state disabled
    ttk::checkbutton $dialog.tabs.expert.enable -text {Enable expert editing (full validation required)} -variable ::GX::CurveViewer::st($w,expertEditing) -command [list ::GX::CurveViewer::_advancedEditing $w]
    ttk::button $dialog.tabs.expert.copy -text {Copy technical PlotSpec} -command [list ::GX::CurveViewer::_advancedCopy $w]
    pack $dialog.tabs.expert.enable $dialog.tabs.expert.copy -anchor w -pady 4
    text $dialog.text -wrap word -undo 1 -height 10 -width 65 -yscrollcommand [list $dialog.sy set]
    ttk::scrollbar $dialog.sy -command [list $dialog.text yview]
    pack $dialog.sy -in $dialog.tabs.expert -side right -fill y
    pack $dialog.text -in $dialog.tabs.expert -fill both -expand 1
    $dialog.text insert 1.0 $st($w,spec);$dialog.text configure -state disabled
    ttk::frame $dialog.actions
    ttk::button $dialog.actions.apply -text {Validate and apply draft} -state disabled -command [list ::GX::CurveViewer::_safe $w [list ::GX::CurveViewer::_advancedApply $w]]
    ttk::button $dialog.actions.close -text Close -command [list destroy $dialog]
    pack $dialog.actions.apply $dialog.actions.close -side left -padx 5;pack $dialog.actions -side bottom -fill x -padx 8 -pady 8
    bind $dialog <Escape> [list destroy $dialog]
    ::GX::uiFieldDialogPresent $dialog $dialog.tabs
}
proc ::GX::CurveViewer::_advancedCopy {w} {clipboard clear -displayof $w;clipboard append -displayof $w [$w.advanced.text get 1.0 end-1c]}
proc ::GX::CurveViewer::_advancedEditing {w} {
    variable st
    set enabled $st($w,expertEditing)
    $w.advanced.text configure -state [expr {$enabled ? {normal} : {disabled}}]
    $w.advanced.actions.apply configure -state [expr {$enabled ? {normal} : {disabled}}]
}
# Publication captures the current viewport as numeric bounds. They belong
# to the original coordinate system. Keep explicit replacement limits when
# the editor changes the X level, and fit previously captured limits anew.
proc ::GX::CurveViewer::_editedXLevelBounds {previous candidate} {
    if {[_get $candidate graph_type {}] ne {cartesian_2d} || ![dict exists $previous panels]} {return $candidate}
    set originals {}
    foreach panel [dict get $previous panels] {dict set originals [dict get $panel id] $panel}
    set updated {}
    foreach panel [dict get $candidate panels] {
        set id [dict get $panel id]
        if {[dict exists $originals $id]} {
            set levels {}
            foreach spec [list $previous $candidate] {
                set presentation [_get $spec native_presentation {}]
                set base [_get [::GX::PlotDatasetAPIv4::_axisPresentation $presentation] x_level_scale {}]
                set settings [_get [_get $presentation panels {}] $id {}]
                lappend levels [::GX::levelScaleValidate [_get $settings x_level_scale $base]]
            }
            lassign $levels before after
            if {$before ne $after && ([dict get $before scale] ne {linear} || [dict get $after scale] ne {linear})} {
                set prior [_get [_get [dict get $originals $id] axes {}] x {}]
                set axis [_get [_get $panel axes {}] x {}]
                if {([dict exists $axis min] || [dict exists $axis max]) &&
                    [_get $axis min {}] eq [_get $prior min {}] && [_get $axis max {}] eq [_get $prior max {}]} {
                    dict unset axis min
                    dict unset axis max
                    dict set panel axes x $axis
                }
            }
        }
        lappend updated $panel
    }
    dict set candidate panels $updated
    return $candidate
}
proc ::GX::CurveViewer::_legacyAxesEditOwner {dimension key} {
    if {$key eq {background}} {return {Graphics background}}
    if {$dimension eq {3D} && $key in {view_azimuth view_elevation projection}} {
        return {Graphics for the initial view or Native camera for a retained view}
    }
    if {$dimension eq {3D} && $key in {colormap colorbar_visible colorbar_label color_min color_max color_unit}} {
        return {Fonts and renderer settings (Graphics)}
    }
    if {$dimension eq {2D} && $key eq {time_unit}} {return {Display unit in the elapsed-time axis Inspector}}
    if {$key eq {title}} {return [expr {$dimension eq {3D}?{3D Scene or root title}:{Plot title or root title}}]}
    if {$key in {aspect_mode aspect_ratio}} {
        return [expr {$dimension eq {3D}?{Graphics aspect mode and ratio}:{the 2D XY aspect setting}}]
    }
    if {[regexp {^(x|y|y2|z)_(label|unit|scale|min|max|step)$} $key -> axis field]} {
        if {$dimension eq {3D}} {
            if {$axis eq {y2}} {return {the 3D X, Y or Z axis Inspector}}
            return "root axes → $axis or Axis, units and bounds"
        }
        if {$axis eq {z}} {return {one of the 2D panel axes}}
        set axis [_get {x x y y_left y2 y_right} $axis $axis]
        return "the panel axes → $axis or Axis, units and bounds"
    }
    return {}
}
proc ::GX::CurveViewer::_validateExpertAxesEdits {previous candidate} {
    set dimension [expr {[_get $candidate graph_type cartesian_2d] eq {cartesian_3d}?{3D}:{2D}}]
    set previous [_get $previous native_presentation {}]
    set presentation [_get $candidate native_presentation {}]
    if {$dimension eq {3D}} {
        if {[dict exists $candidate config plot_type] && [dict exists $presentation plot_config plot_type] &&
            [dict get $presentation plot_config plot_type] ne [dict get $candidate config plot_type] &&
            (![dict exists $previous plot_config plot_type] ||
             [dict get $presentation plot_config plot_type] ne [dict get $previous plot_config plot_type])} {
            error {3D Scene uses config → plot_type. Change the kind there or edit config → plot_type directly.}
        }
        if {[dict exists $presentation plot_config extra_format] &&
            (![dict exists $previous plot_config extra_format] ||
             [dict get $presentation plot_config extra_format] ne [dict get $previous plot_config extra_format])} {
            error {The captured plot_config → extra_format does not select a published file. Set config → extra_format or use 3D Scene.}
        }
        foreach key {title x_label y_label z_label} {
            if {[dict exists $presentation plot_config $key] &&
                (![dict exists $previous plot_config $key] || [dict get $presentation plot_config $key] ne [dict get $previous plot_config $key])} {
                error "native_presentation → plot_config → $key is a Graph compatibility field. Edit the title or axis label in 3D Scene."
            }
        }
    }
    if {$dimension eq {2D} && [dict exists $presentation plot_config y2_label] &&
        (![dict exists $previous plot_config y2_label] ||
         [dict get $presentation plot_config y2_label] ne [dict get $previous plot_config y2_label])} {
        error {The captured plot_config → y2_label does not set a panel axis. Edit the panel's right-axis Label or panels → axes → y_right → label.}
    }
    set paths {axes}
    foreach id [dict keys [_get $presentation panels {}]] {lappend paths [list panels $id]}
    foreach path $paths {
        if {![dict exists $presentation {*}$path]} continue
        dict for {key value} [dict get $presentation {*}$path] {
            if {[dict exists $previous {*}$path $key] && [dict get $previous {*}$path $key] eq $value} continue
            set owner [_legacyAxesEditOwner $dimension $key]
            if {$owner ne {}} {error "native_presentation → [join $path { → }] → $key is a Graph compatibility field. In a Viewer draft, edit $owner."}
        }
    }
}
proc ::GX::CurveViewer::_advancedApply {w} {
    variable st
    _scope $w
    if {!$st($w,expertEditing)} {error {Enable expert editing before applying technical data}}
    if {$st($w,advancedExpected) ne $st($w,spec)} {error {The draft changed. Reopen the Plot specification summary before editing}}
    if {[catch {
        set candidate [$w.advanced.text get 1.0 end-1c]
        if {[_get $candidate graph_type cartesian_2d] eq {cartesian_3d} && [dict exists $candidate output extra_format] &&
            (![dict exists $st($w,spec) output extra_format] ||
             [dict get $st($w,spec) output extra_format] ne [dict get $candidate output extra_format])} {
            error {A 3D Graph Variant uses config → extra_format for additional files. Edit that setting or use 3D Scene. The output → extra_format field applies to 2D Graphs.}
        }
        # The existing public complete-spec comparator includes original
        # typed Workspace admission. Reject unportable raw keys before any
        # render, History entry or accepted-state replacement.
        ::GX::PlotDatasetAPIv4::specEquivalent $candidate $candidate
        _validateExpertAxesEdits $st($w,spec) $candidate
        set candidate [_editedXLevelBounds $st($w,spec) $candidate]
        set preserveCamera 1
        if {[_get $candidate graph_type cartesian_2d] eq {cartesian_3d}} {
            set previousGraphics [_get [_get $st($w,spec) native_presentation {}] graphics {}]
            set presentation [_get $candidate native_presentation {}]
            set graphics [_get $presentation graphics {}]
            foreach key {view_azimuth view_elevation projection} {
                if {[dict exists $previousGraphics $key] == [dict exists $graphics $key] &&
                    [_get $previousGraphics $key {}] eq [_get $graphics $key {}]} continue
                if {[dict exists $presentation camera]} {
                    if {[dict exists $graphics $key]} {
                        error "The retained Native3D camera controls the current view. Edit Native camera, or remove native_presentation → camera to apply Graphics → $key."
                    }
                } else {
                    # An initial-view edit must reach the renderer before its first camera capture.
                    set preserveCamera 0
                }
            }
        }
        _setSpec $w $candidate {Apply validated advanced PlotSpec} 1 $preserveCamera
    } message options]} {
        return -options $options "The specification was refused; the previous accepted draft remains available. Correct the reported field, or use its Inspector. Technical details: $message"
    }
    set st($w,advancedExpected) $st($w,spec)
}
proc ::GX::CurveViewer::_legacyOpen {w document} {
    variable st
    set st($w,legacyDocument) $document
    set dialog $w.legacy
    ::GX::uiFieldDialogCreate $dialog $w {Legacy Curve Viewer Workspace · read-only} 850x600
    wm minsize $dialog 440 280
    ttk::frame $dialog.actions
    ttk::button $dialog.convert -text {Convert to a new Plot Workspace…} -command [list ::GX::CurveViewer::_safe $w [list ::GX::CurveViewer::_legacyConvert $w]]
    ttk::button $dialog.close -text {Close read-only record} -command [list destroy $dialog]
    grid $dialog.convert -in $dialog.actions -row 0 -column 0 -sticky w -padx 6 -pady 8
    grid $dialog.close -in $dialog.actions -row 0 -column 1 -sticky w -padx 6 -pady 8
    pack $dialog.actions -side bottom -fill x -padx 4
    ttk::label $dialog.info -text {This version-1 Workspace remains unchanged. Inspect its original source records below. Explicit conversion creates a new Plot Workspace only when every scientific record is faithfully representable.} -wraplength 790
    pack $dialog.info -fill x -padx 10 -pady 10
    ttk::frame $dialog.body
    text $dialog.records -wrap word -height 12 -yscrollcommand [list $dialog.body.scroll set]
    ttk::scrollbar $dialog.body.scroll -command [list $dialog.records yview]
    $dialog.records insert 1.0 "Original source records:\n[dict get $document payload records]\n\nOriginal view and presentation:\n[dict remove [dict get $document payload] records scientific_history workspace_metadata]";$dialog.records configure -state disabled
    pack $dialog.body.scroll -side right -fill y
    pack $dialog.records -in $dialog.body -fill both -expand 1
    pack $dialog.body -fill both -expand 1 -padx 10
    bind $dialog <Escape> [list destroy $dialog]
    bind $dialog <Configure> +[list ::GX::CurveViewer::_legacyLayout $dialog %W %w]
    ::GX::uiFieldDialogPresent $dialog $dialog.close
    set st($w,status) {Legacy Workspace opened read-only. Its original Document is preserved; conversion is explicit.}
}
proc ::GX::CurveViewer::_legacyLayout {dialog actual width} {
    if {$actual ne $dialog || ![winfo exists $dialog.close]} return
    $dialog.info configure -wraplength [expr {max(160,$width-24)}]
    ::GX::uiFieldControlsLayout $dialog.actions [expr {max(100,$width-8)}] [list $dialog.convert $dialog.close]
}
# Published Graphs and older Workspaces can already contain generated IDs.
proc ::GX::CurveViewer::_nextSeriesId {w} {
    variable st
    set used {}
    foreach panel [dict get $st($w,spec) panels] {
        foreach series [_get $panel series {}] {
            dict set used [dict get $series id] 1
        }
    }
    set id series[incr st($w,next)]
    while {[dict exists $used $id]} {set id series[incr st($w,next)]}
    return $id
}

# Convert only the canonical bindings and presentation fields with exact v4
# counterparts. Saved direction markers stay in the preserved legacy Document.
proc ::GX::CurveViewer::_legacySeries {record id} {
    set request [dict get $record request]
    foreach key [dict keys $request] {if {$key ni {dataset_id x_variable_id y_variable_id filters rows display_budget}} {error "source option '$key' needs an explicit supported conversion"}}
    set direction [_get $record direction {}]
    if {$direction ne {} && [_get $direction present 1] && [_get $direction visible 0]} {error {a visible native direction marker is not implicitly converted}}
    set pattern [_get $record line_style 0];set marker [_get $record marker 0]
    if {$pattern ni {0 1 2} || $marker ni {0 1 2 3}} {error {unsupported legacy native line or marker style}}
    set style [dict create color [_get $record color auto] line_width [_get $record width 2] \
        line_style [lindex {solid dashed dotted} $pattern] marker [lindex {none circle square plus} $marker]]
    if {$marker in {1 2}} {dict set style marker_fill full}
    set item [dict create id $id dataset_id [dict get $request dataset_id] x_variable_id [dict get $request x_variable_id] y_variable_id [dict get $request y_variable_id] \
        kind [expr {$marker?{line_marker}:{line}}] axis left label [_get $record presentation_label [_get $record name $id]] enabled [_get $record visible 1] style $style]
    if {[dict exists $request filters]} {dict set item row_filters [dict get $request filters]}
    if {[dict exists $request rows]} {dict set item source_row_ordinals [dict get $request rows]}
    return $item
}
proc ::GX::CurveViewer::_legacyConvert {w} {
    variable st
    set original $st($w,legacyDocument);set series {};set next 0;set failures {}
    foreach record [dict get $original payload records] {
        set id [_get $record id legacy[incr next]]
        if {[catch {set item [_legacySeries $record legacy[incr next]]} reason]} {lappend failures "$id: $reason"} else {lappend series $item}
    }
    if {$failures ne {}} {error "Original Workspace preserved. These records cannot be silently converted:\n[join $failures \n]"}
    if {$series eq {}} {error {The legacy Workspace has no faithfully representable source curves}}
    set spec [::GX::PlotDatasetAPIv4::newSpec -title {Converted Curve Viewer}]
    set panel [lindex [dict get $spec panels] 0];dict set panel series $series
    set payload [dict get $original payload]
    if {[dict exists $payload presentation aspect]} {
        set aspect [dict get $payload presentation aspect]
        if {$aspect ni {auto xy_equal}} {error "Legacy aspect '$aspect' cannot be silently converted"}
        dict set spec native_presentation schema GXTXT_NATIVE_GRAPH_PRESENTATION_v1
        dict set spec native_presentation axes xy_aspect_mode $aspect
    }
    if {[dict exists $payload view_requested]} {
        set bounds [lindex [dict get $payload view_requested] 6]
        if {[llength $bounds]!=4} {error {Legacy requested view has no exact supported bounds}}
        lassign $bounds xmin ymin xmax ymax
        dict set panel axes x min $xmin;dict set panel axes x max $xmax
        dict set panel axes y_left min $ymin;dict set panel axes y_left max $ymax
    }
    dict set spec panels [list $panel]
    _setSpec $w $spec {Explicitly convert legacy source records to a new Plot draft} 1
    set st($w,workspaceName) {Converted Curve Viewer Plot}
    _workspaceSaveCommand $w
    if {[winfo exists $w.legacy]} {destroy $w.legacy}
    set st($w,status) "Created Workspace $st($w,documentId) with original numeric aspect and requested bounds. Other legacy presentation remains in original [dict get $original id]; Publish Plot is separate."
}
# Compatibility adapter for canonical source additions. Prepared private drawing
# buffers are not transferred into a second renderer; v4 opens the source itself.
proc ::GX::CurveViewer::add {w record {token {}} {prepared {}}} {
    variable st
    _scope $w
    if {[_dimension $w] ne {2D}} {error {Canonical Curve Source additions require a 2D Plot draft}}
    set previousNext $st($w,next)
    if {[dict exists $record id]} {
        set id [dict get $record id]
    } else {
        set id [_nextSeriesId $w]
    }
    set item [_legacySeries $record $id]
    set spec $st($w,spec);set panels [dict get $spec panels];set panel [lindex $panels 0];dict lappend panel series $item;lset panels 0 $panel;dict set spec panels $panels
    _setSpec $w $spec {Add canonical curve through v4} 1
    # A declined History branch leaves the previous draft accepted.
    if {$st($w,spec) ne $spec} {
        set st($w,next) $previousNext
        return -code error -errorcode {GX HISTORY EDIT_CANCELLED} {Curve addition cancelled before changing the draft}
    }
    if {$token ne {}} {::GX::curveSourceClose $token}
    return [dict get $item id]
}
