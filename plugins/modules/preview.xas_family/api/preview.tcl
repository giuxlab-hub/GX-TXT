# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::XasFamilyPreview {}

proc ::GX::XasFamilyPreview::acquired {context field} {
    set key xas.$field
    set record [dict get $context contributors $key]
    if {![dict get $record verified] || [dict get $record last_contributor] ne {module:acq.xas}} {
        error "The acquisition origin of XAS field '$field' cannot be verified."
    }
    return [dict get $context metadata $key]
}

proc ::GX::XasFamilyPreview::preview {context} {
    if {[dict get $context contract] ne {spectrum.family} || ![dict get $context availability table] ||
        ![dict get $context availability source] || [acquired $context input_mode] ne {processed_family}} {
        return [dict create tabs {}]
    }
    set id [dict get $context dataset_id]
    set columns {}
    foreach variable [dict get $context variables] {
        if {[dict get $variable enabled]} {dict set columns [dict get $variable variable_id] $variable}
    }
    set projection {member_id parameter_value spectral_x spectral_y}
    foreach column $projection role {member_identity parameter independent measured} {
        if {![dict exists $columns $column] || [dict get $columns $column semantic_role] ne $role} {
            error "The XAS spectral-family column '$column' lacks its declared scientific role."
        }
    }
    set energyUnit [acquired $context energy_unit]
    set parameterUnit [acquired $context family_parameter_unit]
    if {$energyUnit eq {} || [dict get $columns spectral_x unit] ne $energyUnit || [dict get $columns spectral_y unit] ne {1} ||
        [dict get $columns spectral_y coordinate_variable_ids] ne {spectral_x} ||
        [dict get $columns parameter_value unit] ne $parameterUnit} {
        error {The XAS family coordinate binding or units differ from the acquisition record.}
    }
    set values [dict create Dataset $id {Energy coordinate} "spectral_x ($energyUnit)" \
        {Measured ordinate} "spectral_y ([dict get $columns spectral_y unit])" \
        {Family coordinate} "[acquired $context family_parameter_quantity] ($parameterUnit)" \
        {Acquired members} [acquired $context member_count] \
        {Non-finite input policy} [acquired $context nonfinite_policy] \
        {Omitted energy rows} [acquired $context omitted_energy_rows] \
        {Omitted spectral samples} [acquired $context omitted_nonfinite_samples]]
    set sha [::GX::datasetField $id canonical_sha256 [::GX::datasetField $id sha256 {}]]
    if {$sha ne {}} {dict set values {Canonical payload SHA-256} $sha}
    return [dict create tabs [list \
        [dict create id acquisition label {XAS acquisition} kind metadata metadata $values] \
        [dict create id samples label {XAS member samples} kind table dataset_id $id variable_ids $projection count 64] \
        [dict create id plot label {XAS member plot} kind gui]]]
}

# The host pins the current Dataset while this pane is active. Plot only the
# admitted page and retain its source row IDs for Native2D hit inspection.
proc ::GX::XasFamilyPreview::guiMount {host context} {
    ::GX::datasetPreviewGuiControlCreate $host notice status {text {Loading canonical XAS samples…}} \
        [dict create layout {row 0 column 0 sticky ew}]
    ::GX::datasetPreviewGuiControlCreate $host plotarea panel {} \
        [dict create layout {row 1 column 0 sticky nsew weight 1}]
    set options [dict create start 0 count 64 variable_ids {member_id parameter_value spectral_x spectral_y}]
    ::GX::datasetPreviewGuiCachedPageRequest $host $options [list ::GX::XasFamilyPreview::pageReady $host]
}

proc ::GX::XasFamilyPreview::pageReady {host receipt} {
    if {[dict get $receipt status] ne {ready}} {
        ::GX::datasetPreviewGuiControlSet $host notice [dict get $receipt message]
        return
    }
    set context [::GX::datasetPreviewGuiContext $host]
    if {[dict get $receipt dataset_id] ne [dict get $context dataset_id]} {return}
    if {[catch {draw $host $context [dict get $receipt page]} message]} {
        ::GX::datasetPreviewGuiControlSet $host notice "XAS member plot: $message"
    } else {
        ::GX::datasetPreviewGuiControlSet $host notice "Canonical rows displayed: [llength [dict get $receipt page rows]]"
    }
}

proc ::GX::XasFamilyPreview::draw {host context page} {
    variable plots
    set id [dict get $context dataset_id]
    set rows [dict get $page rows]
    set indices [dict get $page source_rows]
    if {![dict get $page available] || ![llength $rows] || [llength $rows] > 64 || [llength $rows] != [llength $indices]} {
        error {The source has no complete, bounded XAS sample page.}
    }
    set groups {}
    set xValues {}
    set yValues {}
    foreach row $rows index $indices {
        lassign $row member parameter x y
        if {[llength $row] != 4 || $member eq {} || ![string is double -strict $x] ||
            ![string is double -strict $y] || [catch {expr {abs($x) < Inf && abs($y) < Inf}} finite] || !$finite} {
            error {The canonical page contains an invalid member or non-finite XAS sample.}
        }
        dict lappend groups $member [list $index $x $y]
        lappend xValues $x
        lappend yValues $y
    }
    set series {}
    dict for {member samples} $groups {
        set points {}
        set sourceRows {}
        foreach sample $samples {
            lassign $sample index x y
            lappend points [list $x $y]
            lappend sourceRows $index
        }
        lappend series [dict create id member[llength $series] label $member axis left kind scatter \
            points $points source_rows $sourceRows style {color auto line_style none marker circle}]
    }
    set unit [acquired $context energy_unit]
    set axes {}
    foreach key {x left} values [list $xValues $yValues] label [list "Energy ($unit)" {Measured signal (1)}] {
        set lo [tcl::mathfunc::min {*}$values]
        set hi [tcl::mathfunc::max {*}$values]
        set pad [expr {$lo == $hi ? max(1e-9, abs($lo)*0.03) : ($hi-$lo)*0.03}]
        dict set axes $key [dict create label $label scale linear min [expr {$lo-$pad}] max [expr {$hi+$pad}]]
    }
    set title "$id · first [llength $rows] canonical samples"
    set model [dict create title $title panels [list [dict create id xas axes $axes series $series]]]
    ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    set area [::GX::datasetPreviewGuiControlConfigure $host plotarea {}]
    grid rowconfigure [winfo parent $area] 1 -weight 1
    grid columnconfigure [winfo parent $area] 0 -weight 1
    set plot $area.nativeplot
    ::GX::PlotDatasetAPIv4::widgetCreate $plot $model [dict create prepared_model 1 retain_presentation 1]
    set plots($host) $plot
    pack $plot -fill both -expand 1
}

proc ::GX::XasFamilyPreview::guiDispose {host context reason} {
    variable plots
    if {[info exists plots($host)]} {
        try {::GX::PlotDatasetAPIv4::widgetDestroy $plots($host)} finally {unset plots($host)}
    }
}
