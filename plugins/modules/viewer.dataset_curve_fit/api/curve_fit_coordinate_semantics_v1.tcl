# SPDX-License-Identifier: GPL-3.0-or-later
# Preserve only explicitly bound numeric elapsed-time independent coordinates.
# The physical role never comes from a unit, variable name or display label.
proc ::GX::DatasetCurveFit::_publishedCoordinateSemantics {lineage result axis spec} {
    if {![dict exists $lineage source_kind] || [dict get $lineage source_kind] ne {dataset}} {return $spec}
    foreach field {model orientation parametric grid_kind translation} {if {![dict exists $result $field]} {return $spec}}
    if {[dict get $result model] ni {linear polynomial exponential power_law gaussian components regions formula rational pchip smoothing_spline akima bspline fourier registered}} {return $spec}
    set orientation [dict get $result orientation]
    if {$orientation ni {y_of_x x_of_y} || ![string is boolean -strict [dict get $result parametric]] || [dict get $result parametric]} {return $spec}
    if {[dict get $result grid_kind] ni {source range}} {return $spec}
    if {[dict exists $result coordinate_mode] && [dict get $result coordinate_mode] ne {cartesian}} {return $spec}
    foreach field {implicit_model_state complex_binding polar_frame} {if {[dict exists $result $field] && [dict get $result $field] ne {}} {return $spec}}
    set independent [expr {$orientation eq {x_of_y} ? {y} : {x}}]
    if {$axis ne $independent} {return $spec}
    foreach path [list [list source_dataset_id] [list source_${axis}_variable_id] [list source_axes $axis]] {if {![dict exists $lineage {*}$path]} {return $spec}}
    set source [dict get $lineage source_axes $axis]
    foreach field {variable_id unit semantic_role value_kind time_reference time_origin} {if {![dict exists $source $field]} {return $spec}}
    if {[dict get $source semantic_role] ne {elapsed_time} || [dict get $source value_kind] ne {number}} {return $spec}
    # Compatibility is a guard after explicit source classification, never an
    # inference rule. No coordinate values or units are converted here.
    if {[catch {::GX::unitRegistryConversionPlan [dict get $source unit] s}]} {return $spec}
    set dataset [dict get $lineage source_dataset_id];set variable [dict get $lineage source_${axis}_variable_id]
    if {$dataset eq {} || $variable eq {} || [dict get $source variable_id] ne $variable || [dict get $source unit] ne [dict get $spec unit]} {return $spec}
    set reference [dict get $source time_reference]
    if {$reference ni {elapsed absolute} ||
        ($reference eq "absolute" && [string trim [dict get $source time_origin]] eq "")} {return $spec}

    # The inverse-fit receipt only undoes the solver's translation. When a
    # virtual source was explicitly transformed, admit row-only operations
    # whose single source, coordinate IDs and values remain the same.
    set transform [::GX::datasetPublicationV2DictDefault $lineage source_transform_manifest {}]
    if {$transform ne {} && ![_timeCoordinatePreservedByTransform $transform $dataset]} {return $spec}

    # Both source and generated range grids are original physical coordinates.
    # Internal fitting translations may be nonzero, but must have been inverted.
    set mapping [dict get $result translation]
    foreach field {version algorithm inverse_applied orientation coefficient_space residual_space source_dataset_id u} {if {![dict exists $mapping $field]} {return $spec}}
    if {[dict get $mapping version] ne {1} || [dict get $mapping algorithm] ne {additive_positive_v1} || [dict get $mapping inverse_applied] ne {1} || [dict get $mapping orientation] ne $orientation || [dict get $mapping coefficient_space] ne {translated_fit} || [dict get $mapping residual_space] ne {original_physical} || [dict get $mapping source_dataset_id] ne $dataset} {return $spec}
    set query [dict get $mapping u]
    foreach field {physical_axis variable_id unit} {if {![dict exists $query $field]} {return $spec}}
    if {[dict get $query physical_axis] ne $axis || [dict get $query variable_id] ne $variable || [dict get $query unit] ne [dict get $source unit]} {return $spec}
    dict set spec semantic_role elapsed_time
    dict set spec semantic_source plugin
    dict set spec semantic_reason "Source $dataset/$variable declares elapsed_time on the original physical independent coordinate."
    foreach field {value_kind time_reference time_origin} {dict set spec $field [dict get $source $field]}
    return $spec
}


proc ::GX::DatasetCurveFit::_timeCoordinatePreservedByTransform {manifest dataset} {
    if {![dict exists $manifest operation] ||
        [dict get $manifest operation] ni {concat_rows sort_rows subset_rows project_variables} ||
        ![dict exists $manifest sources] || [llength [dict get $manifest sources]] != 1} {return 0}
    set source [lindex [dict get $manifest sources] 0]
    if {![dict exists $source dataset_id] || [dict get $source dataset_id] ne $dataset} {return 0}
    foreach {fields allowed} [list $source {
        dataset_id member_id variable_ids x_variable_id y_variable_id start count rows
        row_operation row_filters selection_filters selection_operation selection_id order_variable_ids reverse
    } [::GX::datasetPublicationV2DictDefault $manifest options {}] {
        include_lineage lineage_prefix order_variable_ids
    }] {
        foreach field [dict keys $fields] {
            if {$field ni $allowed && [dict get $fields $field] ne {}} {return 0}
        }
    }
    return 1
}
