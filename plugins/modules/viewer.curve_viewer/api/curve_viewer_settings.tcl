# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::CurveViewer {}
source [file join [file dirname [info script]] plot_viewer_commands_v2.tcl]
proc ::GX::CurveViewer::_shortcutsValidate {values} {::GX::viewerShortcutsValidate viewer.curve_viewer $values}
proc ::GX::CurveViewer::_shortcutFields {} {::GX::viewerShortcutFields viewer.curve_viewer}
proc ::GX::CurveViewer::_labelFields {} {
    return [dict create strategy [dict create type choice label {Automatic series label} values {family source_name dataset} default family] max_length [dict create type number label {Automatic series label character limit} min 8 max 160 default 32] legend_visible [dict create type boolean label {Show legend} default 1]]
}
proc ::GX::CurveViewer::_labelValidate {values} {
    if {[catch {dict size $values}]} {error {Labels must be a dictionary}}
    set result {}
    dict for {id field} [_labelFields] {dict set result $id [::GX::uiFieldNormalize $field [::GX::datasetPublicationV2DictDefault $values $id [dict get $field default]]]}
    foreach id [dict keys $values] {if {![dict exists $result $id]} {error {Unknown label configuration field}}}
    return $result
}
proc ::GX::CurveViewer::_displayLabel {record {preferences {}}} {
    set manual [::GX::datasetPublicationV2DictDefault $record presentation_label {}]
    if {$manual ne {}} {return $manual}
    if {$preferences eq {}} {set preferences [dict get [::GX::configurationResolve modules.curve_viewer.labels] effective]}
    set values [_labelValidate $preferences]
    set label [dict get $record name];set request [dict get $record request]
    if {[dict get $values strategy] eq "dataset"} {set label [dict get $request dataset_id]}
    if {[dict get $values strategy] eq "family"} {
        set labels {}
        foreach filter [::GX::datasetPublicationV2DictDefault $request filters {}] {
            set vid [dict get $filter filter_variable_id]
            if {[catch {::GX::datasetVariableV3ById [dict get $request dataset_id] $vid} variable]} continue
            if {$vid ne [::GX::datasetPublicationV2DictDefault $record manual_family {}] && [dict get $variable semantic_role] ni {member_identity family family_identity group_identity trace_identity trace_index sweep_identity}} continue
            if {[dict get $filter predicate] eq "in_set"} {set parts [dict get $filter values]} elseif {[dict get $filter predicate] eq "exact_equal"} {set parts [list [dict get $filter value]]} else continue
            if {[llength $parts]==1} {lappend labels [lindex $parts 0]} else {lappend labels "$vid: [llength $parts] values"}
        }
        if {$labels ne {}} {set label [join $labels { / }]}
    }
    set limit [expr {int([dict get $values max_length])}]
    if {[string length $label]>$limit} {set label "[string range $label 0 [expr {$limit-2}]]…"}
    return $label
}
# Propose a display label before the form opens. The user's submitted label
# remains authoritative, including labels longer than the automatic limit.
proc ::GX::CurveViewer::_proposedSeriesLabel {spec dataset} {
    set preferences [dict get [::GX::configurationResolve modules.curve_viewer.labels] effective]
    set name [::GX::datasetField $dataset metadata_display_name {}]
    if {$name eq {}} {set name [::GX::datasetField $dataset display_name $dataset]}
    if {$name eq {}} {set name $dataset}
    set record [dict create name $name request [dict create dataset_id $dataset]]
    set base [_displayLabel $record $preferences]
    set used {}
    foreach panel [dict get $spec panels] {
        foreach series [dict get $panel series] {
            if {[dict exists $series label]} {dict set used [dict get $series label] 1}
        }
    }
    set limit [expr {int([dict get $preferences max_length])}]
    set label $base
    set ordinal 1
    while {[dict exists $used $label]} {
        set suffix " · [incr ordinal]"
        set label "[string range $base 0 [expr {$limit-[string length $suffix]-1}]]$suffix"
    }
    return $label
}
proc ::GX::CurveViewer::_chosenLabels {w} {
    variable st
    set result {};set counts {};set indexes {}
    dict for {id record} $st($w,records) {
        set label [_displayLabel $record $st($w,labelPreferences)];dict set result $id $label
        if {[::GX::datasetPublicationV2DictDefault $record presentation_label {}] eq {}} {dict incr counts $label}
    }
    dict for {id record} $st($w,records) {
        set label [dict get $result $id]
        if {[::GX::datasetPublicationV2DictDefault $record presentation_label {}] eq {} && [dict get $counts $label]>1} {
            dict incr indexes $label;dict set result $id "$label · [dict get $indexes $label]"
        }
    }
    return $result
}
