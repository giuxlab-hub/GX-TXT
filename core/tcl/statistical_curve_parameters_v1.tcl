# SPDX-License-Identifier: GPL-3.0-or-later
# Interpret existing Numeric direct-curve identities in captured physical units.
# No model fitting, coefficient transformation or descriptor replacement.
proc ::GX::StatisticsV1::_curveParameterRows {modelId metadata context} {
    if {$modelId ni {math.numeric.fourier math.numeric.quadratic_bezier math.numeric.cubic_bezier}} {_error {Curve parameter metadata requires its declared model}}
    set kind [string range $modelId [string length math.numeric.] end]
    set fields {schema model parameter_ids parameter_labels unit_roles}
    set countField [expr {$kind eq "fourier"?{order}:{degree}}]
    _keys $metadata [concat $fields [list $countField]] curve_parameter_metadata
    foreach field [concat $fields [list $countField]] {if {![dict exists $metadata $field]} {_error "Curve parameter metadata lacks $field"}}
    if {[dict get $metadata schema] ne "gxtxt.curve_parameter_metadata.v1"||[dict get $metadata model] ne $kind} {_error {Curve parameter metadata model/schema differs}}
    set count [dict get $metadata $countField]
    if {![_finite $count]||$count!=floor($count)||$count<1} {_error {Invalid curve parameter order/degree}}
    set ids [dict get $metadata parameter_ids];set labels [dict get $metadata parameter_labels];set roles [dict get $metadata unit_roles]
    set expected [expr {$kind eq "fourier"?2*$count+1:2*($count+1)}]
    if {[llength $ids]!=$expected||[llength $labels]!=$expected||[llength $roles]!=$expected} {_error {Curve parameter metadata count differs from its declared order}}
    if {$kind ne "fourier"&&$count!=($kind eq "quadratic_bezier"?2:3)} {_error {Bezier control degree differs from its model}}
    set orientation [_get $context orientation y_of_x]
    set response [_get $context y_unit unspecified]
    if {$orientation eq "x_of_y"} {set response [_get $context x_unit unspecified]}
    if {$orientation eq "r_of_theta"} {set response [_get $context radial_unit unspecified]}
    set rows {};set index 0
    foreach id $ids label $labels role $roles {
        # These checks validate the Numeric owner's published order. They do
        # not derive/reorder coefficients or infer dimensions from display text.
        if {$kind eq "fourier"} {
            if {$index==0} {set expectedId constant;set expectedLabel C0} else {
                set harmonic [expr {($index+1)/2}]
                set component [expr {$index%2?{cos}:{sin}}]
                set expectedId ${component}_$harmonic;set expectedLabel C${component}_$harmonic
            }
            set expectedRole response;set unit $response
        } else {
            set axis [expr {$index<=$count?{x}:{y}}]
            set control [expr {$index%($count+1)}]
            set expectedId ${axis}_control_$control;set expectedLabel P${control}${axis}
            set expectedRole ${axis}_coordinate;set unit [_get $context ${axis}_unit unspecified]
        }
        if {$id ne $expectedId||$label ne $expectedLabel||$role ne $expectedRole} {_error {Curve parameter identity, label or axis role differs from its Numeric declaration}}
        if {$unit eq {}} {set unit unspecified}
        lappend rows [dict create id $id label $label unit $unit]
        incr index
    }
    return $rows
}
proc ::GX::StatisticsV1::_validateCurveParameters {modelId metadata context parameters} {
    set rows [_curveParameterRows $modelId $metadata $context]
    if {[llength $rows]!=[llength $parameters]} {_error {Curve parameter metadata differs from its estimates}}
    foreach row $rows parameter $parameters {
        foreach field {id label unit} {
            if {![dict exists $parameter $field]||[dict get $parameter $field] ne [dict get $row $field]} {_error "Curve parameter $field differs from its captured Numeric/physical meaning"}
        }
    }
}
