# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::NmrCalibrationPreview {}

proc ::GX::NmrCalibrationPreview::header {context field} {
    set key nmr_multi.$field
    set record [dict get $context contributors $key]
    if {![dict get $record verified] || [dict get $record last_contributor] ne {module:acq.nmr_multidimensional}} {
        error "The acquisition origin of NMR header field '$field' cannot be verified."
    }
    return [dict get $context metadata $key]
}

proc ::GX::NmrCalibrationPreview::number {value} {
    if {![string is double -strict $value] || [catch {expr {abs($value) < Inf}} finite] || !$finite} {
        error {The NMR calibration contains a non-finite number.}
    }
    return $value
}

proc ::GX::NmrCalibrationPreview::preview {context} {
    if {[dict get $context contract] ne {spectrum.nmr_multidimensional} || ![dict get $context availability source]} {
        return [dict create tabs {}]
    }
    set id [dict get $context dataset_id]
    set dimensions [header $context dimensions]
    set shape [split [header $context shape] ,]
    if {$dimensions ni {2 3} || [llength $shape] != $dimensions} {error {Inconsistent NMR dimensionality or shape.}}
    set source [header $context source_sha256]
    set payload [::GX::datasetField $id canonical_sha256 [::GX::datasetField $id sha256 {}]]
    if {![regexp {^[0-9a-f]{64}$} $source] || $source ne $payload} {
        error {The acquired NMR header and the current canonical payload have different identities.}
    }
    set values [dict create Dataset $id {Array shape} [join $shape { × }] {Source SHA-256} $source]
    for {set axis 1} {$axis <= $dimensions} {incr axis} {
        set points [header $context axis_${axis}_points]
        if {![string is entier -strict $points] || $points < 1 || $points ne [lindex $shape [expr {$axis-1}]]} {
            error "NMR F$axis point count differs from the registered shape."
        }
        set nucleus [header $context axis_${axis}_nucleus]
        set label [header $context axis_${axis}_label]
        set first [number [header $context axis_${axis}_ppm_first]]
        set last [number [header $context axis_${axis}_ppm_last]]
        set frequency [number [header $context axis_${axis}_frequency_mhz]]
        dict set values "F$axis header label" $label
        if {$nucleus ne {}} {dict set values "F$axis recorded nucleus" $nucleus}
        dict set values "F$axis observed frequency (MHz)" $frequency
        if {$frequency <= 0 || $label eq {} || $nucleus eq {} || ($points > 1 && $first == $last)} {
            error "Incomplete NMRPipe calibration for F$axis."
        }
        if {![dict exists $context metadata nmr_multi.axis_${axis}_spectral_width_hz]} {
            dict set values "F$axis calibration" {The historical acquisition did not record the spectral width needed to verify its ppm endpoints.}
            continue
        }
        set width [number [header $context axis_${axis}_spectral_width_hz]]
        if {$width <= 0} {error "F$axis has no positive NMRPipe spectral width."}
        dict set values "F$axis spectral width (Hz)" $width
        dict set values "F$axis chemical shift (ppm), first → last" "$first → $last"
    }
    set low [number [header $context minimum]]
    set high [number [header $context maximum]]
    if {$high < $low} {error {The recorded NMR intensity range is reversed.}}
    dict set values {Minimum intensity (acquisition, NaN omitted)} $low
    dict set values {Maximum intensity (acquisition, NaN omitted)} $high
    return [dict create tabs [list [dict create id calibration label {NMR calibration} kind metadata metadata $values]]]
}
