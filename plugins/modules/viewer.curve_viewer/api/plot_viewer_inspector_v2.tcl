# SPDX-License-Identifier: GPL-3.0-or-later
# Progressive property forms use shared GX-TXT fields and public Plot admission.
proc ::GX::CurveViewer::_field {label {type string} {values {}}} {
    set field [dict create label $label type $type required 0]
    if {$type eq {choice}} {dict set field values $values}
    return $field
}
proc ::GX::CurveViewer::_form {w id title fields values apply {sections {}} {colorSection {}}} {
    variable st
    _scope $w
    set colors {};set expanded {};set variables {}
    set dataset [_get $values dataset_id [_get $st($w,spec) dataset_id {}]]
    if {$dataset eq {} && ![catch {lassign [_seriesLocation $w] pi si}]} {
        set dataset [dict get [lindex [dict get [lindex [dict get $st($w,spec) panels] $pi] series] $si] dataset_id]
    }
    if {$sections eq {}} {set sections [dict create properties Properties]}
    dict for {key field} $fields {
        if {![dict exists $field section]} {dict set field section [lindex [dict keys $sections] 0]}
        if {$dataset ne {} && [dict get $field type] eq {choice} && ($key eq {variable} || [string match {*variable_id} $key])} {
            set choices {};set mapping {}
            foreach variable [dict get $field values] {
                set label $variable
                if {$variable ne {} && ![catch {set metadata [::GX::datasetVariableV3ById $dataset $variable]}]} {
                    set label "[_get $metadata canonical $variable] ([_get $metadata unit 1]) — $variable"
                }
                lappend choices $label;dict set mapping $label $variable
                if {[_get $values $key {}] eq $variable} {dict set values $key $label}
            }
            dict set field values $choices;dict set variables $key $mapping
        }
        # RGB properties only. Scientific scalar bindings and named palettes
        # keep their original selectors. Special values are carried separately
        # through the original serialized field, without inventing an RGB.
        if {$key in {color background legend_background border_color legend_border_color grid_color marker_edge_color marker_face_color fill_color edge_color text_color}} {
            set original [_get $values $key {}]
            set keep "Keep current ([expr {$original eq {} ? {unset / inherited} : $original}])"
            set choices [list $keep {Custom RGB}]
            if {$key eq {color} && $id eq {editSeries}} {lappend choices Automatic}
            if {$id ne {annotation}} {lappend choices {Unset / inherit}}
            if {$key eq {background} && $title eq {Graphics · blank inherits}} {lappend choices Transparent}
            if {$key eq {background} && [string match {Legend*} $title]} {lappend choices None Transparent}
            set mode ${key}__mode
            dict set expanded $mode [dict merge [_field "[dict get $field label] setting" choice $choices] [dict create section [dict get $field section]]]
            dict set field type color;dict set field allow_inherit 1
            dict set expanded $key $field
            dict set colors $key [dict create original $original keep $keep]
            dict set values $mode $keep
            if {![regexp {^#[0-9A-Fa-f]{6}$} $original]} {dict set values $key {}}
        } else {dict set expanded $key $field}
    }
    set dialog [::GX::uiFieldFormCreate $w.$id $title $expanded $values \
        [list ::GX::CurveViewer::_formApply $w $w.$id $st($w,spec) [list ::GX::CurveViewer::_variableFormApply $variables [list ::GX::CurveViewer::_colorFormApply $colors $apply]]] $w $sections]
    $dialog.viewport configure -yscrollcommand [list ::GX::CurveViewer::_formScroll $dialog]
    bind $dialog.viewport.content.sections <<NotebookTabChanged>> +[list after idle [list ::GX::CurveViewer::_formFit $dialog [winfo id $dialog]]]
    after idle [list ::GX::CurveViewer::_formFit $dialog [winfo id $dialog]]
    foreach key [dict keys $colors] {
        set mode [dict get [::GX::uiFieldFormField $dialog ${key}__mode] widget]
        bind $mode.entry <<ComboboxSelected>> +[list ::GX::CurveViewer::_colorMode $dialog $key]
        set widget [dict get [::GX::uiFieldFormField $dialog $key] widget]
        bind $widget.entry <FocusOut> +[list ::GX::CurveViewer::_colorEdited $dialog $key]
        $widget.swatch configure -command [list ::GX::CurveViewer::_colorChoose $dialog $key [$widget.swatch cget -command]]
        if {[winfo exists $widget.inherit]} {
            if {$id eq {annotation}} {grid remove $widget.inherit} else {$widget.inherit configure -command [list ::GX::CurveViewer::_colorUnset $dialog $key]}
        }
        set original [dict get $colors $key original]
        set effective [_effectiveColor $w $colorSection $key $original]
        set note "Accepted effective color: [_get $effective description {not exposed by this renderer receipt}]"
        ttk::label $widget.acceptedColor -text $note -wraplength 300
        grid $widget.acceptedColor -row 5 -column 0 -columnspan 4 -sticky ew -pady 3
        if {[dict exists $effective rgb]} {
            set rgb [dict get $effective rgb]
            $widget.acceptedColor configure -background $rgb -foreground [::GX::uiFieldColorReadableText $rgb]
        }
    }
    bind $dialog <Return> [list ::GX::uiFieldFormApply $dialog]
    ::GX::uiFieldDialogPresent $dialog $dialog.actions.apply
    return $dialog
}
proc ::GX::CurveViewer::_effectiveColor {w section key original} {
    variable st
    if {[_dimension $w] eq {2D}} {
        if {$section eq {graphics} && $key eq {background} && ![catch {set receipt [::GX::PlotDatasetAPIv4::widgetReceipt $w.body.view.native2d 1]}]} {
            set rgb [dict get $receipt render_settings settings canvas background]
            if {[regexp {^#[0-9A-Fa-f]{6}$} $rgb]} {return [dict create rgb $rgb description "$rgb (renderer canvas; saved [expr {$original eq {} ? {unset / inherited} : $original}])"]}
        }
        if {(($section eq {legend}&&$key in {background border_color})||($section eq {graphics}&&$key in {legend_background legend_border_color}))&&![catch {set receipt [::GX::PlotDatasetAPIv4::widgetReceipt $w.body.view.native2d 1]}]} {
            set legend [_get [_get [_get $receipt render_settings {}] settings {}] legend {}]
            if {[_get $legend placement inside] eq "none"||[_get $receipt legends {}] eq {}} {return [dict create description {legend is not visible in the accepted native frame}]}
            set field [expr {$key in {background legend_background}?"background":"border_color"}]
            if {$field eq "border_color"&&[_get $legend border {}] in {0 false off}} {return [dict create description {legend border is disabled in the accepted native frame}]}
            set rgb [_get $legend $field {}]
            if {$field eq "background"&&$rgb in {none transparent}} {return [dict create description {legend has no opaque fill in the accepted native frame}]}
            if {[regexp {^#[0-9A-Fa-f]{6}$} $rgb]} {return [dict create rgb $rgb description "$rgb (accepted native Legend projection; explicit Legend fields take precedence over Graphics defaults)"]}
        }
    } elseif {[info exists st($w,host)] && ![catch {set receipt [::GX::PlotDatasetAPIv4::previewSpecReceipt $st($w,host)]}] && [dict get $receipt ready] && ![dict get $receipt busy] && ![dict get $receipt pending]} {
        set style [_get [_get $receipt scientific_figure {}] native_style {}]
        set components {}
        if {$section eq {graphics} && $key eq {background} && [dict exists $receipt view background_rgb]} {
            set components [split [dict get $receipt view background_rgb] {;}]
        } else {
            set prefix {}
            if {($section eq {legend} && $key eq {background}) || ($section eq {graphics} && $key eq {legend_background})} {
                if {![_get $style legend_background 0]} {return [dict create description {no legend fill (accepted native figure)}]}
                set prefix legend_background
            } elseif {($section eq {legend} && $key eq {border_color}) || ($section eq {graphics} && $key eq {legend_border_color})} {
                if {![_get $style legend_border 0]} {return [dict create description {legend border is disabled (accepted native figure)}]}
                set prefix legend_border
            } elseif {$key eq {grid_color}} {set prefix grid}
            if {$prefix ne {} && [dict exists $style ${prefix}_r] && [dict exists $style ${prefix}_g] && [dict exists $style ${prefix}_b]} {
                set components [list [dict get $style ${prefix}_r] [dict get $style ${prefix}_g] [dict get $style ${prefix}_b]]
            }
        }
        if {[llength $components]==3 && ![catch {set rgb [dict get [::GX::uiFieldColorFromRGBA [concat $components 1]] rgb]}]} {
            return [dict create rgb $rgb description "$rgb (accepted native figure; saved [expr {$original eq {} ? {unset / inherited} : $original}])"]
        }
    }
    if {[regexp {^#[0-9A-Fa-f]{6}$} $original]} {return [dict create description "renderer RGB is not exposed here; saved explicit override $original"]}
    return [dict create description "not exposed for saved [expr {$original eq {} ? {unset / inherited} : $original}]; no RGB override inferred"]
}
proc ::GX::CurveViewer::_colorUnset {dialog key} {
    ::GX::uiFieldFormValue $dialog ${key}__mode {Unset / inherit}
    ::GX::uiFieldFormValue $dialog $key {}
    _colorMode $dialog $key
}
proc ::GX::CurveViewer::_colorChoose {dialog key originalCommand} {
    set before [::GX::uiFieldFormValue $dialog $key]
    uplevel #0 $originalCommand
    if {[winfo exists $dialog] && [::GX::uiFieldFormValue $dialog $key] ne $before} {
        ::GX::uiFieldFormValue $dialog ${key}__mode {Custom RGB}
    }
}
proc ::GX::CurveViewer::_colorEdited {dialog key} {
    if {![winfo exists $dialog]} return
    set widget [dict get [::GX::uiFieldFormField $dialog $key] widget]
    set value [$widget.entry get]
    if {[regexp {^#[0-9A-Fa-f]{6}$} $value] && $value ne [::GX::uiFieldFormValue $dialog $key]} {
        ::GX::uiFieldFormValue $dialog ${key}__mode {Custom RGB}
    }
}
proc ::GX::CurveViewer::_variableFormApply {variables apply values} {
    dict for {key mapping} $variables {
        set value [dict get $values $key]
        if {![dict exists $mapping $value]} {error {Choose an actual canonical Variable from the displayed list}}
        dict set values $key [dict get $mapping $value]
    }
    return [uplevel #0 [list {*}$apply $values]]
}
proc ::GX::CurveViewer::_colorMode {dialog key} {
    set mode [::GX::uiFieldFormValue $dialog ${key}__mode]
    set widget [dict get [::GX::uiFieldFormField $dialog $key] widget]
    set enabled [expr {$mode eq {Custom RGB} || [string match {Keep current*} $mode]}]
    ::GX::uiFieldComponentEnabled $widget field $enabled
    if {[winfo exists $widget.swatch]} {$widget.swatch configure -state [expr {$enabled ? {normal} : {disabled}}]}
}
proc ::GX::CurveViewer::_colorFormApply {colors apply values} {
    dict for {key record} $colors {
        set mode [dict get $values ${key}__mode];dict unset values ${key}__mode
        set rgb [dict get $values $key]
        if {$mode eq [dict get $record keep]} {
            if {$rgb eq {} || [string equal -nocase $rgb [dict get $record original]]} {set rgb [dict get $record original]}
        } else {
            switch -- $mode {
                {Custom RGB} {if {$rgb eq {}} {error "Choose an RGB color for $key, or keep the current setting"}}
                Automatic {set rgb auto}
                {Unset / inherit} {set rgb {}}
                None {set rgb none}
                Transparent {set rgb transparent}
                default {error {Choose an available color setting}}
            }
        }
        dict set values $key $rgb
    }
    return [uplevel #0 [list {*}$apply $values]]
}
proc ::GX::CurveViewer::_formScroll {dialog first last} {
    if {![winfo exists $dialog.scroll]} return
    $dialog.scroll set $first $last
    if {$first<=0.00001 && $last>=0.99999} {pack forget $dialog.scroll} else {pack $dialog.scroll -side right -fill y -before $dialog.viewport}
}
proc ::GX::CurveViewer::_formFit {dialog identity} {
    if {![winfo exists $dialog] || [winfo id $dialog] ne $identity} return
    set notebook $dialog.viewport.content.sections
    set tab [$notebook select]
    if {$tab eq {}} return
    lassign [::GX::uiMenuWorkarea $dialog [winfo rootx $dialog] [winfo rooty $dialog]] left top availableWidth availableHeight
    set frameWidth 16
    set frameHeight [expr {max(70,3*[font metrics TkDefaultFont -linespace]+16)}]
    set originX [winfo rootx $dialog];set originY [winfo rooty $dialog]
    if {[regexp {^([0-9]+)x([0-9]+)([+-])([0-9]+)([+-])([0-9]+)$} [wm geometry $dialog] -> oldWidth oldHeight xSign xValue ySign yValue]} {
        set originX [expr {$xSign eq {+} ? $xValue : [winfo screenwidth $dialog]-$oldWidth-$xValue}]
        set originY [expr {$ySign eq {+} ? $yValue : [winfo screenheight $dialog]-$oldHeight-$yValue}]
        if {[winfo ismapped $dialog]} {
            set border [expr {max(0,[winfo rootx $dialog]-$originX)}]
            set title [expr {max(0,[winfo rooty $dialog]-$originY)}]
            set frameWidth [expr {max($frameWidth,2*$border)}]
            set frameHeight [expr {max($frameHeight,$title+max(8,$border))}]
        }
    }
    set tabBar [expr {[font metrics TkDefaultFont -linespace]+24}]
    set width [expr {min($availableWidth-$frameWidth-32,max(430,[winfo reqwidth $tab]+36))}]
    foreach label [winfo children $tab] {
        if {[winfo class $label] eq {TLabel}} {$label configure -wraplength [expr {max(140,int($width*.40))}]}
    }
    set extra [expr {max(0,[winfo reqheight $dialog.viewport.content]-[winfo reqheight $notebook])}]
    set height [expr {min($availableHeight-$frameHeight-32,max(150,[winfo reqheight $tab]+$extra+$tabBar+[winfo reqheight $dialog.actions]+[winfo reqheight $dialog.status]+42))}]
    wm minsize $dialog [expr {min(430,$availableWidth-32)}] [expr {min(150,$availableHeight-70)}]
    set x [expr {max($left+16,min($originX,$left+$availableWidth-$width-$frameWidth-16))}]
    set y [expr {max($top+16,min($originY,$top+$availableHeight-$height-$frameHeight-16))}]
    wm geometry $dialog [format {%dx%d%+d%+d} $width $height $x $y]
    $notebook configure -height [winfo reqheight $tab]
}
proc ::GX::CurveViewer::_formApply {w dialog expected apply values} {
    variable st
    _scope $w
    if {$st($w,spec) ne $expected || [info exists st($w,pendingHost)]} {error {The draft changed or is still preparing. Close this form and reopen the relevant inspector before applying.}}
    set result [uplevel #0 [list {*}$apply $values]]
    if {[winfo exists $dialog]} {destroy $dialog}
    return $result
}
proc ::GX::CurveViewer::_sourceDialog {w} {
    set ids [plotDatasetIds]
    if {$ids eq {}} {error {No published numeric Dataset is available. Publish or import a Dataset through the normal Session facilities first.}}
    set fields [dict create dataset [_field {Canonical Dataset ID} choice $ids]]
    _form $w chooseSource {Choose canonical Dataset} $fields [dict create dataset [lindex $ids 0]] [list ::GX::CurveViewer::_sourceChosen $w]
}
proc ::GX::CurveViewer::_sourceChosen {w values} {
    destroy $w.chooseSource
    _seriesDialog $w [dict get $values dataset]
}
proc ::GX::CurveViewer::_seriesLocation {w} {
    set parts [split [_selection $w] :]
    if {[lindex $parts 0] ne {series}} {error {Select one series in the source tree}}
    return [lrange $parts 1 2]
}
proc ::GX::CurveViewer::_panelIndex {w} {
    set parts [split [_selection $w] :]
    if {[lindex $parts 0] in {panel series axis} && [string is integer -strict [lindex $parts 1]]} {return [lindex $parts 1]}
    return 0
}
proc ::GX::CurveViewer::_seriesDialog {w dataset {location {}}} {
    variable st
    set ranks [expr {[_dimension $w] eq {3D} ? {1 2} : {1}}]
    set numeric [_variables $dataset 0 $ranks];set all [_variables $dataset 1 {1}]
    if {[llength $numeric]<2} {error {This Dataset needs at least two admitted numeric Variables}}
    set values [dict create dataset_id $dataset x_variable_id [lindex $numeric 0] y_variable_id [lindex $numeric 1] \
        z_variable_id [lindex $numeric 2] kind line axis left label $dataset enabled 1 family_variable_id {} color_variable_id {}]
    if {[_dimension $w] eq {3D}} {
        if {[llength $numeric]<3} {error {A genuine 3D Plot needs explicit X, Y and Z Variables}}
        if {[dict exists $st($w,spec) dataset_id]} {set values [dict merge $values $st($w,spec)];dict set values label [_get $st($w,spec) title $dataset]}
        dict set values kind [_scenePlotType $st($w,spec)]
    } elseif {$location eq {}} {
        dict set values label [_proposedSeriesLabel $st($w,spec) $dataset]
    } else {
        lassign $location pi si
        set series [lindex [dict get [lindex [dict get $st($w,spec) panels] $pi] series] $si]
        set values [dict merge $values $series]
        if {![dict exists $series label]} {dict set values label [_proposedSeriesLabel $st($w,spec) $dataset]}
        foreach key {x_error y_error} {
            foreach field {mode variable_id lower_variable_id upper_variable_id} {if {[dict exists $series $key $field]} {dict set values ${key}_$field [dict get $series $key $field]}}
        }
        foreach key {band bar_bounds} {foreach field {lower_variable_id upper_variable_id} {if {[dict exists $series $key $field]} {dict set values ${key}_$field [dict get $series $key $field]}}}
    }
    set fields {}
    dict set fields dataset_id [dict merge [_field {Canonical Dataset ID} choice [list $dataset]] {section source}]
    foreach role {x y} {dict set fields ${role}_variable_id [dict merge [_field "[string toupper $role] Variable ID" choice $numeric] {section source}]}
    dict set fields label [dict merge [_field {Series label / Plot title}] {section plot}]
    if {[_dimension $w] eq {3D}} {
        dict set fields z_variable_id [dict merge [_field {Z Variable ID} choice $numeric] {section source}]
        dict set fields color_variable_id [dict merge [_field {Independent scalar C Variable (optional)} choice [linsert $numeric 0 {}]] {section source}]
        dict set fields family_variable_id [dict merge [_field {Family Variable (optional)} choice [linsert $all 0 {}]] {section source}]
        dict set fields kind [dict merge [_field {Native 3D kind} choice [dict get [::GX::PlotDatasetAPIv4::apiInfo] supported_3d_kinds]] {section plot}]
    } else {
        set kinds [dict get [::GX::PlotDatasetAPIv4::apiInfo] supported_2d_kinds]
        set kinds [lsearch -all -inline -not -exact $kinds cell_field]
        dict set fields kind [dict merge [_field {Series kind} choice $kinds] {section plot}]
        dict set fields axis [dict merge [_field {Y axis} choice {left right}] {section plot}]
        dict set fields enabled [dict merge [_field {Visible} boolean] {section plot}]
        dict set fields family_variable_id [dict merge [_field {Family Variable (optional)} choice [linsert $all 0 {}]] {section source}]
        foreach key {x_error y_error} {
            dict set fields ${key}_mode [dict merge [_field "[string toupper [string index $key 0]] uncertainty mode" choice {none symmetric asymmetric}] {section errors default none}]
            foreach field {variable_id lower_variable_id upper_variable_id} {dict set fields ${key}_$field [dict merge [_field "$key · $field" choice [linsert $numeric 0 {}]] {section errors}]}
        }
        foreach key {band bar_bounds} {foreach field {lower_variable_id upper_variable_id} {dict set fields ${key}_$field [dict merge [_field "$key · $field" choice [linsert $numeric 0 {}]] {section errors}]}}
    }
    _form $w series {Dataset bindings and scientific Plot kind} $fields $values [list ::GX::CurveViewer::_seriesApply $w $location] \
        [dict create source {Source and family} plot Plot errors {Errors and exact bounds}]
}
proc ::GX::CurveViewer::_seriesApply {w location values} {
    variable st
    _scope $w
    set spec $st($w,spec)
    if {[_dimension $w] eq {3D}} {
        foreach field {dataset_id x_variable_id y_variable_id z_variable_id family_variable_id color_variable_id} {
            if {[dict get $values $field] eq {}} {dict unset spec $field} else {dict set spec $field [dict get $values $field]}
        }
        dict set spec config plot_type [dict get $values kind]
        dict set spec title [dict get $values label]
    } else {
        set pi [_panelIndex $w];set si -1
        if {$location ne {}} {lassign $location pi si}
        set panels [dict get $spec panels];set panel [lindex $panels $pi];set series [dict get $panel series]
        if {$si>=0} {set item [lindex $series $si]} else {set item [dict create id [_nextSeriesId $w]]}
        set previousItem $item
        foreach field {dataset_id x_variable_id y_variable_id kind axis label enabled family_variable_id} {
            set value [dict get $values $field]
            if {$value eq {} && $field eq {family_variable_id}} {dict unset item $field} else {dict set item $field $value}
        }
        foreach key {x_error y_error} {
            set mode [_get $values ${key}_mode none]
            if {$mode eq {none}} {dict unset item $key} else {
                set error [dict create mode $mode]
                foreach field [expr {$mode eq {symmetric} ? {variable_id} : {lower_variable_id upper_variable_id}}] {dict set error $field [dict get $values ${key}_$field]}
                dict set item $key $error
            }
        }
        foreach key {band bar_bounds} {
            if {[_get $values ${key}_lower_variable_id {}] eq {} && [_get $values ${key}_upper_variable_id {}] eq {}} {dict unset item $key} else {
                dict set item $key [dict create lower_variable_id [dict get $values ${key}_lower_variable_id] upper_variable_id [dict get $values ${key}_upper_variable_id]]
            }
        }
        set item [_seriesCompatibleDraft $w $previousItem $item]
        if {$si>=0} {lset series $si $item} else {lappend series $item}
        dict set panel series $series;lset panels $pi $panel;dict set spec panels $panels
    }
    if {[_dimension $w] eq {2D}} {set selectedPanelId [dict get $panel id]}
    _setSpec $w $spec {Edit canonical source and Plot kind} 1
    if {[_dimension $w] eq {2D} && $st($w,spec) eq $spec} {
        # A successful explicit Add follows the new stable series; editing an
        # existing source keeps that series. Never guess among other Datasets.
        set tree $w.body.sources.tree;set id [dict get $item id];set panelIndex 0
        foreach currentPanel [dict get $st($w,spec) panels] {
            set seriesIndex 0
            foreach currentSeries [dict get $currentPanel series] {
                if {[dict get $currentPanel id] eq $selectedPanelId && [dict get $currentSeries id] eq $id} {
                    set row series:$panelIndex:$seriesIndex
                    $tree selection set $row;$tree focus $row;$tree see $row
                    _inspect $w
                    return
                }
                incr seriesIndex
            }
            incr panelIndex
        }
    }
}
proc ::GX::CurveViewer::_seriesSectionApply {w location section values} {
    variable st
    lassign $location pi si
    set spec $st($w,spec);set panels [dict get $spec panels];set panel [lindex $panels $pi];set series [dict get $panel series];set item [lindex $series $si]
    set previousItem $item
    if {$section eq {style}} {set cleaned {};dict for {key value} $values {if {$value ne {}} {dict set cleaned $key $value}};dict set item style $cleaned} else {
        dict for {key value} $values {if {$value eq {}} {dict unset item $key} else {dict set item $key $value}}
    }
    set item [_seriesCompatibleDraft $w $previousItem $item]
    lset series $si $item;dict set panel series $series;lset panels $pi $panel;dict set spec panels $panels
    _setSpec $w $spec "Edit series $section" 0 1 [expr {$section eq {style}}]
}
proc ::GX::CurveViewer::_seriesCompatibleDraft {w previous item} {
    set kind [_get $item kind auto]
    if {[_get $previous kind auto] eq $kind && [_get $previous family_variable_id {}] eq [_get $item family_variable_id {}]} {return $item}
    # This is explicit UI transition intent, never scientific admission. The
    # resulting complete PlotSpec still passes the original public validator.
    set fields {}
    if {$kind in {histogram box_whisker}} {
        set fields {x_error y_error band bar_bounds step_mode bar_width bar_baseline family_variable_id family_label_prefix}
        if {$kind eq {histogram}} {lappend fields box_whisker_iqr box_show_outliers} else {lappend fields histogram_bins histogram_normalization}
    } elseif {[_get $item family_variable_id {}] ne {}} {
        if {$kind ni {auto line scatter line_marker step}} {set fields {family_variable_id family_label_prefix}} else {
            set fields {x_error y_error band bar_bounds bar_width bar_baseline histogram_bins histogram_normalization box_whisker_iqr box_show_outliers}
        }
    }
    set removed {}
    foreach field $fields {if {[dict exists $item $field]} {lappend removed $field}}
    if {$removed eq {}} {return $item}
    set names {};foreach field $removed {lappend names [string map {_ { }} $field]}
    if {[tk_messageBox -parent $w -title {Change series presentation} -type okcancel -default cancel -icon question -message "The selected kind/grouping does not support these current options:\n[join $names {, }].\n\nClear those options in this draft and continue? Undo restores the complete previous draft. Measured Dataset values remain unchanged."] ne {ok}} {
        error {Kind/grouping change cancelled. The previous draft and its options are unchanged.}
    }
    foreach field $removed {dict unset item $field}
    return $item
}
proc ::GX::CurveViewer::_edit {w section} {
    variable st
    _scope $w
    set spec $st($w,spec)
    if {$section eq {plot}} {return [_plotDialog $w]}
    if {$section eq {source}} {return [_sourceDialog $w]}
    if {$section eq {series}} {
        set location [_seriesLocation $w];lassign $location pi si
        return [_seriesDialog $w [dict get [lindex [dict get [lindex [dict get $spec panels] $pi] series] $si] dataset_id] $location]
    }
    if {$section eq {filters}} {return [_filtersDialog $w]}
    if {$section in {uncertainty}} {return [_edit $w series]}
    if {$section in {style distribution filters}} {
        set location [_seriesLocation $w];lassign $location pi si
        set series [lindex [dict get [lindex [dict get $spec panels] $pi] series] $si]
        if {$section eq {style}} {return [_styleDialog $w $location $series]}
        if {$section eq {distribution}} {return [_distributionDialog $w $location $series]}
        set fields {};set values $series
        if {$section eq {style}} {
            set values [_get $series style {}]
            foreach {key label type choices} {
                color Color string {} line_style {Line style} choice {auto inherit solid dashed dotted dashdot none}
                marker Marker choice {auto inherit none circle square diamond triangle_up triangle_down plus x star}
                marker_fill {Marker fill} choice {auto inherit none full}
                line_width {Line width} string {} marker_size {Marker size} string {} opacity Opacity string {}
            } {dict set fields $key [_field $label $type $choices]}
        } elseif {$section eq {distribution}} {
            foreach {key label type choices default} {
                step_mode {Step convention} choice {{} pre post mid} {}
                bar_width {Bar width (blank/auto or scientific X units)} string {} {}
                bar_baseline {Bar baseline (blank/auto or scientific Y value)} string {} {}
                histogram_bins {Histogram bins (auto or 2–512)} string {} {}
                histogram_normalization {Histogram normalization} choice {{} count probability density} {}
                box_whisker_iqr {Whisker IQR multiplier} string {} {}
                box_show_outliers {Box outlier visibility} choice {{} 0 1} {}
            } {dict set fields $key [dict merge [_field $label $type $choices] [dict create default $default]]}
        } else {
            set ids [_variables [dict get $series dataset_id] 1]
            foreach key {family_variable_id secondary_variable_id ordering_variable_id} {dict set fields $key [_field [string map {_ { }} $key] choice [linsert $ids 0 {}]]}
            dict set fields family_label_prefix [_field {Family label prefix}]
            dict set fields source_row_ordinals [_field {Exact source row ordinals (Tcl list; blank means all)}]
            dict set fields source_row_continuity [_field {Break lines at gaps in original rows} boolean]
            dict set fields row_filters [_field {Validated exact filter records (advanced)}]
        }
        return [_form $w editSeries "Series $section" $fields $values [list ::GX::CurveViewer::_seriesSectionApply $w $location $section]]
    }
    switch $section {
        axis {return [_axisDialog $w]}
        panel {return [_panelDialog $w]}
        annotation {return [_annotationDialog $w]}
        scene {return [_sceneDialog $w]}
        camera {return [_cameraDialog $w]}
        field {return [_cellFieldDialog $w]}
        advanced {return [_advancedDialog $w]}
        default {return [_presentationDialog $w $section]}
    }
}
proc ::GX::CurveViewer::_styleDialog {w location series} {
    variable st
    set original [_get $series style {}];set fields {};set values $original
    set effective {};lassign $location pi si
    set panel [lindex [dict get $st($w,spec) panels] $pi]
    if {![catch {set receipt [::GX::PlotDatasetAPIv4::widgetReceipt $w.body.view.native2d]}]} {
        foreach presentation [dict get $receipt series_presentation] {
            if {[dict get $presentation panel_id] eq [dict get $panel id] && [dict get $presentation source_series_id] eq [dict get $series id] && [dict exists $presentation style opacity]} {
                set opacity [dict get $presentation style opacity]
                if {[string is double -strict $opacity] && $opacity>=0 && $opacity<=1} {lappend effective $opacity}
            }
        }
    }
    set effective [lsort -unique $effective]
    foreach {key label choices section} {
        line_style {Line pattern} {{} auto inherit solid dashed dotted dashdot none} line
        marker {Marker shape} {{} auto inherit none circle square diamond triangle_up triangle_down plus x star} markers
        marker_fill {Marker fill} {{} auto inherit none full} markers
    } {dict set fields $key [dict merge [_field $label choice $choices] [dict create section $section]]}
    foreach {key label section default} {line_width {Line width (renderer pixels)} line 1.5 marker_size {Marker size (renderer pixels)} markers 4 opacity {Opacity (%)} color 100} {
        set current [_get $original $key {}]
        set keep "Keep current ([expr {$current eq {} ? {inherited} : $current}])"
        dict set fields ${key}__mode [dict merge [_field "$label setting" choice [list $keep Custom Automatic Inherit]] [dict create section $section]]
        dict set values ${key}__mode $keep
        set field [dict create label $label type number required 1 section $section min 0]
        if {$key eq {opacity} && [llength $effective]==1} {set default [expr {100.*[lindex $effective 0]}]}
        if {$key eq {opacity}} {dict set field max 100;set key opacity_percent}
        dict set fields $key $field
        set numeric [expr {[string is double -strict $current] ? $current : $default}]
        if {$key eq {opacity_percent} && [string is double -strict $current]} {set numeric [expr {100.*$current}]}
        dict set values $key $numeric
    }
    dict set fields color [dict merge [_field {Series color}] [dict create section color]]
    set dialog [_form $w editSeries {Series appearance} $fields $values [list ::GX::CurveViewer::_styleApply $w $location $original $values] [dict create line Line markers Markers color {Color and opacity}]]
    set opacity [dict get [::GX::uiFieldFormField $dialog opacity_percent] widget]
    set st($w,opacityPercent) [dict get $values opacity_percent]
    ttk::scale $opacity.scale -from 0 -to 100 -variable ::GX::CurveViewer::st($w,opacityPercent) -command [list ::GX::CurveViewer::_opacitySlide $w $dialog]
    grid $opacity.scale -row 1 -column 0 -columnspan 4 -sticky ew -pady 4
    set label {Accepted effective opacity: unavailable for this hidden/unprepared series}
    if {[llength $effective]==1} {set label "Accepted effective opacity: [format %.6g [expr {100.*[lindex $effective 0]}]]%"}
    if {[llength $effective]>1} {set label {Accepted effective opacity differs between family members}}
    ttk::label $opacity.effective -text $label -wraplength 330
    grid $opacity.effective -row 3 -column 0 -columnspan 4 -sticky ew -pady 3
    bind $opacity.entry <FocusOut> +[list ::GX::CurveViewer::_opacityTyped $w $dialog]
    foreach key {line_width opacity} {
        set mode [dict get [::GX::uiFieldFormField $dialog ${key}__mode] widget]
        bind $mode.entry <<ComboboxSelected>> +[list ::GX::CurveViewer::_styleNumberMode $dialog $key]
        _styleNumberMode $dialog $key
    }
    set marker [dict get [::GX::uiFieldFormField $dialog marker] widget]
    bind $marker.entry <<ComboboxSelected>> +[list ::GX::CurveViewer::_markerControls $dialog [dict get $series kind]]
    set markerMode [dict get [::GX::uiFieldFormField $dialog marker_size__mode] widget]
    bind $markerMode.entry <<ComboboxSelected>> +[list ::GX::CurveViewer::_markerControls $dialog [dict get $series kind]]
    _markerControls $dialog [dict get $series kind]
    ::GX::uiFieldFormNote $dialog {Keep current preserves the saved automatic or inherited setting. Custom widths and marker sizes must be positive. Opacity is 0% fully transparent to 100% opaque; moving the slider does not recalculate the Plot. Automatic colors are assigned by the native renderer. Apply accepts all changes once.}
    return $dialog
}
proc ::GX::CurveViewer::_styleNumberMode {dialog key} {
    set input [expr {$key eq {opacity} ? {opacity_percent} : $key}]
    set custom [expr {[::GX::uiFieldFormValue $dialog ${key}__mode] eq {Custom}}]
    ::GX::uiFieldComponentEnabled [dict get [::GX::uiFieldFormField $dialog $input] widget] field $custom
}
proc ::GX::CurveViewer::_opacitySlide {w dialog percentage} {
    if {![winfo exists $dialog]} return
    ::GX::uiFieldFormValue $dialog opacity_percent $percentage
    ::GX::uiFieldFormValue $dialog opacity__mode Custom
    _styleNumberMode $dialog opacity
}
proc ::GX::CurveViewer::_opacityTyped {w dialog} {
    variable st
    if {![winfo exists $dialog]} return
    if {![catch {set value [::GX::uiFieldNormalize {type number min 0 max 100} [::GX::uiFieldFormValue $dialog opacity_percent]]}]} {set st($w,opacityPercent) $value}
}
proc ::GX::CurveViewer::_markerControls {dialog kind} {
    set marker [::GX::uiFieldFormValue $dialog marker]
    set enabled [expr {$marker ni {none} && ($marker ni {{} auto inherit} || $kind in {scatter line_marker errorbar box_whisker})}]
    foreach key {marker_fill marker_size marker_size__mode} {
        set widget [dict get [::GX::uiFieldFormField $dialog $key] widget]
        set active $enabled
        if {$key eq {marker_size} && [::GX::uiFieldFormValue $dialog marker_size__mode] ne {Custom}} {set active 0}
        ::GX::uiFieldComponentEnabled $widget field $active
    }
}
proc ::GX::CurveViewer::_styleApply {w location original initial values} {
    set style $original
    foreach key {line_style marker marker_fill color} {
        set value [_get $values $key {}]
        if {$value ne [_get $original $key {}]} {
            if {$value eq {}} {dict unset style $key} else {dict set style $key $value}
        }
    }
    foreach key {line_width marker_size opacity} {
        set mode [dict get $values ${key}__mode]
        set input [expr {$key eq {opacity} ? {opacity_percent} : $key}]
        set number [dict get $values $input]
        if {[string match {Keep current*} $mode] && [string is double -strict $number] && $number==[dict get $initial $input]} continue
        if {[string match {Keep current*} $mode]} {set mode Custom}
        switch $mode {
            Automatic {dict set style $key auto}
            Inherit {dict set style $key inherit}
            Custom {
                if {![string is double -strict $number] || !($number>-Inf && $number<Inf)} {error "Enter a finite custom $key"}
                if {$key eq {opacity}} {
                    if {$number<0 || $number>100} {error {Opacity must be between 0% and 100%}}
                    set number [expr {$number/100.}]
                } elseif {$number<=0} {error {Line width and marker size must be positive}}
                dict set style $key $number
            }
        }
    }
    if {$style eq $original} {return}
    _seriesSectionApply $w $location style $style
}
proc ::GX::CurveViewer::_distributionDialog {w location series} {
    set kind [dict get $series kind];set fields {};set values $series;set note {}
    switch $kind {
        step {
            dict set fields step_mode [_field {Step transition convention} choice {{} pre post mid}]
            set note {Pre changes to the next Y before its X; Post keeps the previous Y until the next X; Mid changes halfway between adjacent X values. Blank uses the original default, Post.}
        }
        bar {
            set unit [dict get [::GX::datasetVariableV3ById [dict get $series dataset_id] [dict get $series y_variable_id]] unit]
            foreach key {bar_width bar_baseline} label [list {Custom width (fraction of minimum X spacing)} "Custom baseline (source Y unit: $unit)"] fallback {0.8 0} {
                set current [_get $series $key {}]
                set keep "Keep current ([expr {$current eq {} ? {default / unset} : $current}])"
                dict set fields ${key}__mode [_field "$label setting" choice [list $keep Custom Automatic {Use default (unset)}]]
                dict set values ${key}__mode $keep
                dict set fields $key [dict create label $label type number required 1]
                if {$key eq {bar_width}} {dict set fields $key min 0}
                dict set values $key [expr {[string is double -strict $current] ? $current : $fallback}]
            }
            set note {Width is a positive dimensionless fraction of the smallest distinct X spacing in the selected source rows, not a physical X width. Explicit Dataset-bound bar edges take precedence. Baseline is expressed in the source Y unit and converted by the existing coordinate owner.}
        }
        histogram {
            set bins [_get $series histogram_bins auto]
            set keep "Keep current ($bins)"
            dict set fields bins_mode [_field {Bin count setting} choice [list $keep Automatic Custom]]
            dict set values bins_mode $keep
            dict set fields histogram_bins [dict create label {Custom number of bins (2–512)} type integer min 2 max 512 required 1]
            dict set values histogram_bins [expr {[string is integer -strict $bins] ? $bins : 10}]
            dict set fields histogram_normalization [_field Normalization choice {{} count probability density}]
            set note {Count shows observations per bin. Probability divides by the sample count so the bin heights sum to one. Density also divides by bin width in the histogram's display unit so the total bin area is one; its vertical unit is the reciprocal display-value unit (for example 1/mV). Automatic bins use the original numerical engine. Source observations remain unchanged.}
        }
        box_whisker {
            dict set fields box_whisker_iqr [dict create label {Whisker length (positive IQR multiplier; blank = 1.5)} type number min 0 allow_inherit 1 required 0]
            dict set fields box_show_outliers [_field {Show actual outlier samples (blank = yes)} choice {{} 0 1}]
            set note {The box spans the first to third quartiles and the center line is the median. Whiskers end at actual samples within the selected IQR fences. Outliers are real samples outside those fences. Hiding them changes the display only.}
        }
        default {error {Select a Step, Bar, Histogram or Box-whisker series to edit its distribution options. Other series kinds do not use these controls.}}
    }
    set dialog [_form $w editDistribution "[string totitle [string map {_ { }} $kind]] options" $fields $values [list ::GX::CurveViewer::_distributionApply $w $location $series]]
    if {$kind eq {bar}} {
        foreach key {bar_width bar_baseline} {
            set enabled [expr {$key ne {bar_width} || ![dict exists $series bar_bounds]}]
            set selector [dict get [::GX::uiFieldFormField $dialog ${key}__mode] widget]
            ::GX::uiFieldComponentEnabled $selector field $enabled
            bind $selector.entry <<ComboboxSelected>> +[list ::GX::CurveViewer::_distributionNumberMode $dialog ${key}__mode $key $enabled]
            _distributionNumberMode $dialog ${key}__mode $key $enabled
        }
    }
    if {$kind eq {histogram}} {
        set selector [dict get [::GX::uiFieldFormField $dialog bins_mode] widget]
        bind $selector.entry <<ComboboxSelected>> +[list ::GX::CurveViewer::_distributionNumberMode $dialog bins_mode histogram_bins 1]
        _distributionNumberMode $dialog bins_mode histogram_bins 1
    }
    ::GX::uiFieldFormNote $dialog $note
    return $dialog
}
proc ::GX::CurveViewer::_distributionNumberMode {dialog mode key enabled} {
    set custom [expr {$enabled && [::GX::uiFieldFormValue $dialog $mode] eq {Custom}}]
    ::GX::uiFieldComponentEnabled [dict get [::GX::uiFieldFormField $dialog $key] widget] field $custom
}
proc ::GX::CurveViewer::_distributionApply {w location original values} {
    foreach key {bar_width bar_baseline} {
        if {![dict exists $values ${key}__mode]} continue
        set mode [dict get $values ${key}__mode];dict unset values ${key}__mode
        if {[string match {Keep current*} $mode]} {dict unset values $key} elseif {$mode eq {Automatic}} {dict set values $key auto} elseif {$mode eq {Use default (unset)}} {dict set values $key {}}
        if {$key eq {bar_width} && $mode eq {Custom} && [dict get $values $key]<=0} {error {Bar width must be a positive spacing fraction; values above one are permitted}}
    }
    if {[dict exists $values bins_mode]} {
        set mode [dict get $values bins_mode];dict unset values bins_mode
        if {[string match {Keep current*} $mode]} {
            if {[dict exists $original histogram_bins]} {dict set values histogram_bins [dict get $original histogram_bins]} else {dict unset values histogram_bins}
        } elseif {$mode eq {Automatic}} {dict set values histogram_bins auto}
    }
    if {[dict exists $values box_whisker_iqr] && [dict get $values box_whisker_iqr] ne {} && [dict get $values box_whisker_iqr]<=0} {error {The whisker IQR multiplier must be positive}}
    _seriesSectionApply $w $location distribution $values
}
proc ::GX::CurveViewer::_axisDialog {w} {
    variable st
    set selection [split [_selection $w] :]
    if {[_dimension $w] eq {3D}} {set axis [lindex $selection end];set values [_get [_get $st($w,spec) axes {}] $axis {}];set pi -1} else {
        lassign [lrange $selection 1 end] pi axis
        if {![string is integer -strict $pi]} {set pi 0;set axis x}
        set values [_get [_get [lindex [dict get $st($w,spec) panels] $pi] axes {}] $axis {}]
    }
    set fields {}
    foreach {key label type choices} {label Label string {} display_unit {Display unit (source or compatible unit)} string {} scale Scale choice {{} auto linear log} direction Direction choice {{} auto normal reverse} min Minimum string {} max Maximum string {} major_step {Major step (blank = auto)} string {}} {dict set fields $key [_field $label $type $choices]}
    if {$axis eq {x} && $pi>=0} {
        dict set fields tick_positions [_field {Exact custom X tick positions (semicolon-separated)}]
        dict set fields tick_labels [_field {Matching custom X labels (semicolon-separated)}]
        dict set fields minor_grid [_field {X minor grid} choice {{} off auto}]
    }
    set identity [_axisFormIdentity $st($w,spec) $pi]
    set dialog [_form $w axis "[string toupper $axis] axis and physical units" $fields $values [list ::GX::CurveViewer::_axisApplyFromForm $w $pi $axis $identity $values]]
    ::GX::uiFieldFormNote $dialog {Changing the display unit converts unchanged limits, linear steps and tick positions. Numbers edited in this form use the new unit. A logarithmic step remains in decades; 1 means a factor of 10. Leave the step blank for automatic spacing.}
}
proc ::GX::CurveViewer::_axisFormIdentity {spec pi} {
    set identity [list [_get $spec graph_type {}] [_get $spec graph_id {}]]
    if {$pi<0} {
        foreach field {dataset_id x_variable_id y_variable_id z_variable_id color_variable_id} {lappend identity [_get $spec $field {}]}
    } else {
        set panel [lindex [dict get $spec panels] $pi]
        lappend identity [_get $panel id {}] [_get $panel series {}]
    }
    return $identity
}
proc ::GX::CurveViewer::_axisApplyFromForm {w pi axis identity initial values} {
    variable st
    _scope $w
    set spec $st($w,spec)
    set owner [expr {$pi<0 ? $spec : [lindex [dict get $spec panels] $pi]}]
    if {[_axisFormIdentity $spec $pi] ne $identity ||
        [_get [_get $owner axes {}] $axis {}] ne $initial} {
        error {Axis settings changed while this form was open. Reopen Axis, units and bounds before applying it.}
    }
    _axisApply $w $pi $axis $values $initial
}
proc ::GX::CurveViewer::_axisDisplayUnit {spec pi axis unit} {
    set unit [string trim $unit]
    if {$unit ni {{} source auto inherit}} {return $unit}
    if {$pi<0} {
        return [dict get [::GX::datasetVariableV3ById [dict get $spec dataset_id] [dict get $spec ${axis}_variable_id]] unit]
    }
    set panel [lindex [dict get $spec panels] $pi]
    set axes [_get $panel axes {}]
    dict set axes $axis display_unit source
    set axes [::GX::PlotDatasetAPIv4::_commonAxes [dict get $panel series] $axes]
    return [_get [_get $axes $axis {}] display_unit {}]
}
proc ::GX::CurveViewer::_axisUnitFields {spec pi axis initial values} {
    set source [_get $initial display_unit source]
    set target [_get $values display_unit $source]
    if {[string trim $source] eq [string trim $target]} {return $values}
    set carry {}
    foreach field {min max tick_positions major_step} {
        set previous [_get $initial $field {}]
        if {$previous eq {} || ([dict exists $values $field] && [dict get $values $field] ne $previous)} continue
        if {$field eq {major_step}} {
            # A native automatic sentinel is policy, and a log step is decades.
            if {[_get $initial scale linear] eq {log} || [_get $values scale [_get $initial scale linear]] eq {log} ||
                ![string is double -strict $previous] || $previous<=0} continue
        } elseif {$field ne {tick_positions} && ![string is double -strict $previous]} continue
        lappend carry $field
    }
    if {$carry eq {}} {return $values}
    set source [_axisDisplayUnit $spec $pi $axis $source]
    set target [_axisDisplayUnit $spec $pi $axis $target]
    if {$source eq $target} {return $values}
    set plan [::GX::unitRegistryAffinePlan $source $target]
    if {![dict get $plan affine] || [dict get $plan scale]<=0 ||
        (([_get $initial scale linear] eq {log} || [_get $values scale [_get $initial scale linear]] eq {log}) && [dict get $plan offset]!=0)} {
        error {This unit transformation cannot automatically retain the stored axis range. Enter or clear its limits, step and tick positions explicitly. The previous draft is unchanged.}
    }
    foreach field $carry {
        set previous [dict get $initial $field]
        if {$field eq {major_step}} {
            dict set values $field [expr {abs([dict get $plan scale])*double($previous)}]
        } elseif {$field eq {tick_positions}} {
            set positions {}
            foreach pair [::GX::PlotDatasetAPIv2::_axisTickPairs $initial {Axis unit change}] {lappend positions [lindex $pair 0]}
            dict set values $field [join [::GX::unitRegistryConvertValues $source $target $positions] {;}]
        } else {
            dict set values $field [lindex [::GX::unitRegistryConvertValues $source $target [list $previous]] 0]
        }
    }
    return $values
}
proc ::GX::CurveViewer::_axisApply {w pi axis values {initial {}}} {
    variable st
    _scope $w
    set spec $st($w,spec)
    set owner [expr {$pi<0 ? $spec : [lindex [dict get $spec panels] $pi]}]
    set cleaned [_get [_get $owner axes {}] $axis {}]
    if {$initial eq {}} {set initial $cleaned}
    set values [_axisUnitFields $spec $pi $axis $initial $values]
    dict for {key value} $values {if {$value eq {}} {dict unset cleaned $key} else {dict set cleaned $key $value}}
    if {$pi<0} {dict set spec axes $axis $cleaned} else {
        set panels [dict get $spec panels];set panel [lindex $panels $pi];dict set panel axes $axis $cleaned;lset panels $pi $panel;dict set spec panels $panels
    }
    _setSpec $w $spec {Edit scientific axis presentation}
}
proc ::GX::CurveViewer::_sceneSettings {spec} {
    set config [_get $spec config {}]
    set values [dict merge $config [_get [_get $spec native_presentation {}] plot_config {}]]
    dict set values plot_type [_scenePlotType $spec]
    dict set values extra_format [_get $config extra_format none]
    return $values
}
proc ::GX::CurveViewer::_sceneDialog {w} {
    variable st
    set spec $st($w,spec);set fields {}
    foreach key [::GX::moduleGraphConfigKeys plot.dataset plot.dataset.xyz] {
        set type [::GX::moduleGraphConfigField plot.dataset plot.dataset.xyz $key type string]
        set choices [::GX::splitList [::GX::moduleGraphConfigField plot.dataset plot.dataset.xyz $key values {}]]
        set field [_field [::GX::moduleGraphConfigField plot.dataset plot.dataset.xyz $key label $key] [expr {$type eq {choice} ? {choice} : {string}}] [linsert $choices 0 {}]]
        dict set fields $key $field
    }
    set values [_sceneSettings $spec]
    dict set values title [_get $spec title {}]
    foreach axis {x y z} {dict set values ${axis}_label [_get [_get [_get $spec axes {}] $axis {}] label {}]}
    _form $w scene {Native 3D configuration} $fields $values [list ::GX::CurveViewer::_sceneApply $w]
    ::GX::uiFieldFormNote $w.scene {The title and axis labels edit the same accepted fields as the Plot and Axis Inspectors. Blank or auto axis labels use the bound Variable and display unit. Source values and units are unchanged.}
    set hasFamily [expr {[_get $spec family_variable_id {}] ne {}}]
    set kindWidget [dict get [::GX::uiFieldFormField $w.scene plot_type] widget]
    bind $kindWidget.entry <<ComboboxSelected>> +[list ::GX::CurveViewer::_sceneControls $w.scene $hasFamily]
    _sceneControls $w.scene $hasFamily
}
proc ::GX::CurveViewer::_sceneControls {dialog hasFamily} {
    if {![winfo exists $dialog]} return
    set kind [::GX::uiFieldFormValue $dialog plot_type]
    if {$kind eq {}} {set kind line3}
    foreach {key kinds} {contour_levels contour3 line_width {line3 mesh contour3} marker_size scatter3 point_order line3} {
        set widget [dict get [::GX::uiFieldFormField $dialog $key] widget]
        ::GX::uiFieldComponentEnabled $widget field [expr {$kind in $kinds}]
    }
    ::GX::uiFieldComponentEnabled [dict get [::GX::uiFieldFormField $dialog family_label_prefix] widget] field $hasFamily
}
proc ::GX::CurveViewer::_sceneApply {w values} {
    variable st
    set spec $st($w,spec)
    set cleaned [_get $spec config {}]
    set captured [_get [_get $spec native_presentation {}] plot_config {}]
    set displayed [_sceneSettings $spec]
    dict for {key value} $values {
        if {$key in {title x_label y_label z_label}} continue
        if {$value eq [_get $displayed $key {}]} continue
        if {$value eq {}} {dict unset cleaned $key} else {dict set cleaned $key $value}
        # A saved render captures effective settings. Editing a field releases
        # only its captured value so the next preparation uses the new setting.
        if {[dict exists $captured $key]} {dict unset spec native_presentation plot_config $key}
    }
    dict set spec config $cleaned
    dict set spec title [dict get $values title]
    foreach axis {x y z} {
        set label [dict get $values ${axis}_label]
        set fields [_get [_get $spec axes {}] $axis {}]
        if {$label eq {} || [string equal -nocase [string trim $label] auto]} {dict unset fields label} else {dict set fields label $label}
        if {$fields ne {} || [dict exists $spec axes $axis]} {dict set spec axes $axis $fields}
    }
    _setSpec $w $spec {Edit Native3D scene presentation}
}
proc ::GX::CurveViewer::_cameraDialog {w} {
    variable st
    set spec [_cameraCapture $w $st($w,spec)]
    set fields {}
    foreach key {camera_position camera_target camera_up projection orthographic_height near_clip far_clip vertical_fov_degrees} {
        dict set fields $key [_field [string map {_ { }} $key] [expr {$key eq {projection} ? {choice} : {string}}] {orthographic perspective}]
    }
    _form $w camera {Native3D camera · semicolon-separated XYZ vectors} $fields [_get [_get $spec native_presentation {}] camera {}] [list ::GX::CurveViewer::_presentationApply $w camera {}]
}
proc ::GX::CurveViewer::_presentationDialog {w section} {
    variable st
    set fields {};set values [_get [_get $st($w,spec) native_presentation {}] $section {}]
    set native3DGraphics [expr {$section eq {graphics} && [_dimension $w] eq {3D}}]
    set retainedCamera [expr {$native3DGraphics && [dict exists $st($w,spec) native_presentation camera]}]
    set angleFields {view_azimuth view_elevation}
    set presentedProjection {}
    set fieldNotes {}
    set axes [_get [_get $st($w,spec) native_presentation {}] axes {}]
    set enabled [_get $axes enabled 1]
    set gridOverride [expr {$section eq {graphics} && [dict exists $axes grid_color] &&
        (![string is boolean -strict $enabled] || $enabled)}]
    if {$gridOverride} {
        dict set values grid_color [dict get $axes grid_color]
        dict set fieldNotes grid_color {The technical Axes override supplies this color. Changing it here updates Graphics and releases the global Axes override. Individual panel settings keep their own colors.}
    }
    if {$section eq {legend}} {
        foreach {key label type choices} {
            placement Placement choice {{} inside below above left right manual none}
            inside_preset {Inside anchor} choice {{} northeast northwest southeast southwest north south east west center}
            layout Layout choice {{} auto row stacked wrapped} columns Columns string {}
            font_size {Legend font size} string {} font_unit {Font unit} choice {{} inherit px pt}
            alignment Alignment choice {{} start center end} margin_px {Legend margin (px)} string {}
            manual_x {Manual X (% of full Plot canvas, left to right)} number {} manual_y {Manual Y (% of full Plot canvas, bottom to top)} number {}
            background Background string {} border Border choice {{} inherit 0 1 on off true false} border_color {Border color} string {}
        } {dict set fields $key [_field $label $type $choices]}
        foreach key {manual_x manual_y} {
            dict set fields $key min 0;dict set fields $key max 100;dict set fields $key allow_inherit 1
            if {[dict exists $values $key] && [string is double -strict [dict get $values $key]]} {dict set values $key [expr {100.*[dict get $values $key]}]}
        }
    } else {
        set types [::GX::PlotDatasetAPIv4::renderSettingsFieldTypes $section [dict get $st($w,spec) graph_id]]
        dict for {key type} $types {
            set field [_field [string map {_ { }} $key]]
            if {$type eq {boolean}} {set field [_field [string map {_ { }} $key] choice {{} inherit 0 1}]}
            set choices [_get {font_unit {inherit px pt} legend_font_unit {inherit px pt} projection {inherit orthographic perspective} aspect_mode {inherit auto xy_equal data_equal manual} grid_mode {inherit none major minor both} legend_placement {inherit inside below above left right manual none} legend_inside_preset {inherit northeast northwest southeast southwest center} legend_layout {inherit auto row stacked wrapped} legend_alignment {inherit start center end}} $key {}]
            if {$choices ne {}} {set field [_field [string map {_ { }} $key] choice [linsert $choices 0 {}]]}
            if {[_dimension $w] eq {2D}} {
                switch -- $key {
                    layout_title_dist {
                        dict set field label {Title separation (px)}
                        dict set fieldNotes $key {Clear space beneath the chart or panel title. A blank or negative value uses automatic spacing.}
                    }
                    layout_legend_dist {
                        dict set field label {Above/below legend separation (px)}
                        dict set fieldNotes $key {Clear space between the external legend and the plot or axis captions. A blank or negative value uses automatic spacing.}
                    }
                    dpi {
                        dict set fieldNotes $key {Converts point-sized fonts to device units. Export width and height determine PNG pixels and PDF page size.}
                    }
                }
            }
            if {$key eq {layout_ylabel_x} && [_dimension $w] eq {2D}} {
                dict set field label {Left Y-label X (% of panel width)}
                dict set fieldNotes $key {Zero is the left plot edge. A per-axis label position takes precedence.}
            }
            if {$native3DGraphics && $key eq {projection}} {
                set captured [_cameraCapture $w $st($w,spec)]
                set presentedProjection [_get [_get [_get $captured native_presentation {}] camera {}] projection {}]
                if {$presentedProjection ne {}} {dict set values projection $presentedProjection}
                dict set fieldNotes projection {Changes apply to the Native camera and keep its pose. Inherit uses orthographic projection.}
            }
            if {$native3DGraphics && $key in $angleFields} {
                set note {Initial view angle in degrees.}
                if {$retainedCamera} {set note {The retained camera supplies this angle. Edit Native camera or orbit the view.}}
                dict set fieldNotes $key $note
            }
            if {$native3DGraphics && $key eq {grid_mode}} {
                set modes {{} inherit none major}
                set saved [_get $values grid_mode {}]
                set text {Native3D draws major tick lines only. Per-axis grid settings take precedence.}
                if {$saved ni $modes} {
                    lappend modes $saved
                    append text " The saved ‘$saved’ setting is retained for compatibility."
                }
                set field [_field {3D grid mode} choice $modes]
                dict set fieldNotes grid_mode $text
            }
            dict set fields $key $field
        }
    }
    # Explicit blank removes a draft override and lets the established owner
    # resolve inheritance; booleans retain meaningful 0 rather than Tcl truth.
    set dialog [_form $w presentation "[string totitle $section] · blank inherits" $fields $values [list ::GX::CurveViewer::_presentationApply $w $section $presentedProjection] {} $section]
    dict for {key note} $fieldNotes {
        set widget [dict get [::GX::uiFieldFormField $dialog $key] widget]
        ttk::label $widget.explanation -text $note -wraplength 300 -justify left
        grid $widget.explanation -row 1 -column 0 -sticky w -pady {2 4}
        if {$retainedCamera && $key in $angleFields} {::GX::uiFieldComponentEnabled $widget field 0}
    }
    if {$native3DGraphics} {
        ::GX::uiFieldFormNote $w.presentation {3D aspect uses displayed coordinate ranges. xy_equal gives X and Y equal numeric scale. data_equal also takes the Z range into account. Check the axis units when comparing different quantities. For manual, enter three positive X;Y;Z ratios.}
    }
    if {$section eq {legend}} {::GX::uiFieldFormNote $w.presentation {For a 2D Plot, drag the painted series legend to set Manual placement, or enter percentages here. X increases rightward; Y increases upward. Native full-box clamping keeps it readable. The existing setting is shared across panels and clamped separately in each panel. GX3DE manual placement remains a separate 3D owner operation; 2D dragging does not pick 3D legends.}}
}
proc ::GX::CurveViewer::_presentationApply {w section presentedProjection values} {
    variable st
    set spec $st($w,spec)
    set cleaned [_get [_get $spec native_presentation {}] $section {}]
    set previous $cleaned
    set releasedGrid 0
    if {$section eq {graphics} && [dict exists $spec native_presentation axes grid_color]} {
        set axes [dict get $spec native_presentation axes]
        set enabled [_get $axes enabled 1]
        if {![string is boolean -strict $enabled] || $enabled} {
            if {[string equal -nocase [dict get $values grid_color] [dict get $axes grid_color]]} {
                dict unset values grid_color
            } else {
                dict unset spec native_presentation axes grid_color
                set releasedGrid 1
            }
        }
    }
    set graphics3D [expr {$section eq {graphics} && [_dimension $w] eq {3D}}]
    set anglesChanged 0
    if {$graphics3D} {
        foreach key {view_azimuth view_elevation} {
            if {[dict exists $spec native_presentation camera]} {
                dict unset values $key
            } elseif {[_get $values $key {}] ne [_get $previous $key {}]} {
                set anglesChanged 1
            }
        }
    }
    set projectionChange {}
    if {$presentedProjection ne {}} {
        set requested [dict get $values projection]
        if {$requested eq $presentedProjection} {
            dict unset values projection
        } else {
            set projectionChange [expr {$requested in {{} inherit} ? {orthographic} : $requested}]
        }
    }
    dict for {key value} $values {
        if {$section eq {legend} && $key in {manual_x manual_y} && $value ne {}} {set value [expr {$value/100.}]}
        if {$value eq {}} {dict unset cleaned $key} else {dict set cleaned $key $value}
    }
    if {$section eq {camera}} {set cleaned [::GX::viewerCameraValidate $cleaned]}
    if {$cleaned eq $previous && $projectionChange eq {} && !$releasedGrid} {
        _scope $w
        set st($w,status) "The $section presentation is unchanged."
        return
    }
    dict set spec native_presentation schema GXTXT_NATIVE_GRAPH_PRESENTATION_v1;dict set spec native_presentation $section $cleaned
    if {$projectionChange ne {} && !$anglesChanged} {
        set spec [_cameraCapture $w $spec]
        dict set spec native_presentation camera projection $projectionChange
    }
    _setSpec $w $spec "Edit $section presentation" 0 [expr {$section ne {camera} && $projectionChange eq {} && !$anglesChanged}] 1
}
