# SPDX-License-Identifier: GPL-3.0-or-later
# The registered Study supplies the samples. Plot v4 owns their native presentation.
proc ::GX::PiecewiseStudy::periodicResult {curves circle} {
    set count [dict get $curves samples_per_turn]
    set period [::GX::MathematicsExplorer::finiteNumber [dict get $curves period] Period]
    if {$count ne {64} || $period != [dict get $circle period] ||
        [dict get $curves angle_unit] ne [dict get $circle unit] || [dict get $curves value_unit] ne {1}} {
        error {The periodic curves do not match the reviewed units or sampling grid.}
    }
    set offsets [dict get $curves offset]
    if {[llength $offsets] != 2*$count+1} {error {The periodic curve grid is incomplete.}}
    set i -$count
    foreach value $offsets {
        set delta [::GX::MathematicsExplorer::finiteNumber $value {Angular displacement}]
        if {$delta != $i*($period/$count)} {error {Unexpected angular displacement in the periodic curve grid.}}
        incr i
    }
    set series {}
    foreach family {sine cosine} coordinate {1 0} {
        foreach id {original shifted} {
            set values [dict get $curves ${id}_$family]
            if {[llength $values] != [llength $offsets]} {error {The periodic series has an incomplete sample grid.}}
            set points {}
            foreach x $offsets y $values {
                set y [::GX::MathematicsExplorer::finiteNumber $y $family]
                if {abs($y)>1.0+1e-14} {error {A periodic sine or cosine lies outside the unit range.}}
                lappend points [list $x $y]
            }
            set anchor [lindex [dict get $circle $id] $coordinate]
            foreach index [list 0 $count end] {
                if {[lindex $points $index 1] != $anchor} {error {The sampled curve differs from its reviewed endpoint.}}
            }
            dict set series $family $id $points
        }
    }
    return $series
}
proc ::GX::PiecewiseStudy::periodicCurrent {d} {
    variable states
    if {[info exists states($d)] && [current $d [dict get $states($d) token]]} {return 1}
    # A cached native model belongs to the Session that registered the review.
    if {[winfo exists $d.periodic]} {destroy $d.periodic}
    return 0
}
proc ::GX::PiecewiseStudy::openPeriodic {d} {
    variable states
    variable input
    if {![periodicCurrent $d]} return
    set w $d.periodic
    if {![winfo exists $w]} {
        toplevel $w
        wm title $w {Periodic curves}
        wm transient $w $d
        ttk::frame $w.controls -padding {8 4}
        foreach {id label} {sine Sine cosine Cosine} {
            ttk::radiobutton $w.controls.$id -text $label -value $id -variable ::GX::PiecewiseStudy::input($d,periodicFamily) \
                -command [list ::GX::PiecewiseStudy::drawPeriodic $d]
            pack $w.controls.$id -side left -padx 3
        }
        ttk::button $w.controls.fit -text {Fit view} -command [list ::GX::PlotDatasetAPIv4::widgetView $w.plot.native fit]
        pack $w.controls.fit -side right
        ttk::label $w.caption -padding {8 3} -anchor w -wraplength 410
        ttk::frame $w.plot -width 550 -height 280
        ttk::frame $w.values -padding {8 4}
        grid columnconfigure $w.values 1 -weight 1
        foreach {row id caption} {0 original {Solid at δ = 0} 1 shifted {Dashed at δ = 0}} {
            ttk::label $w.values.${id}Label -text $caption
            ttk::entry $w.values.$id -state readonly -width 20 -textvariable ::GX::PiecewiseStudy::input($d,periodic_$id)
            grid $w.values.${id}Label -row $row -column 0 -sticky w -padx {0 8}
            grid $w.values.$id -row $row -column 1 -sticky ew
        }
        ttk::button $w.close -text Close -command [list destroy $w]
        pack $w.close -in $w.controls -side right -after $w.controls.fit -padx 4
        pack $w.values -side bottom -fill x
        pack $w.controls $w.caption -side top -fill x
        pack $w.plot -fill both -expand 1
        wm minsize $w 420 330
        wm geometry $w 590x430
        bind $w <Escape> [list destroy $w]
        bind $w <Destroy> [list ::GX::PiecewiseStudy::periodicClosed $d %W]
    }
    raise $w
    if {[dict get $states($d) periodicSeries] eq {} && [dict get $states($d) active] eq {} &&
        [dict get $states($d) revision] ne {}} {
        submit $d periodic
    }
    drawPeriodic $d
    if {[$w.controls.sine instate disabled]} {focus $w.close} else {focus $w.controls.$input($d,periodicFamily)}
}
proc ::GX::PiecewiseStudy::periodicClosed {d actual} {
    variable states
    if {$actual ne "$d.periodic" || ![info exists states($d)] || ![winfo exists $d.status]} return
    if {[dict exists $states($d) active action] && [dict get $states($d) active action] eq {periodic}} {
        cancel $d
    }
}
proc ::GX::PiecewiseStudy::drawPeriodic {d} {
    variable states
    variable input
    set w $d.periodic
    if {![winfo exists $w.plot] || ![periodicCurrent $d]} return
    set series [dict get $states($d) periodicSeries]
    set path $w.plot.native
    foreach id {sine cosine fit} {$w.controls.$id configure -state [expr {$series eq {} ? {disabled} : {normal}}]}
    if {$series eq {}} {
        if {[winfo exists $path]} {destroy $path}
        foreach id {original shifted} {set input($d,periodic_$id) {}}
        set pending [expr {[dict exists $states($d) active action] && [dict get $states($d) active action] eq {periodic}}]
        $w.caption configure -text [expr {$pending ? {Calculating periodic curves…} : {Choose Calculate and then Periodic curves in the Study.}}]
        return
    }
    set circle [dict get $states($d) circleResult]
    set unit [dict get $circle unit]
    set family $input($d,periodicFamily)
    set symbol [dict get {sine sin cosine cos} $family]
    set curves {}
    foreach {id term style} {original {θ + δ} {color #2166ac line_style solid line_width 2.5} shifted {θ + φ + δ} {color #ae520e line_style dashed line_width 2}} {
        set points [dict get $series $family $id]
        set input($d,periodic_$id) [lindex $points 64 1]
        lappend curves [dict create id $id label "${symbol}($term)" kind line axis left points $points style $style]
    }
    set axes [dict create x [dict create label "Angular displacement δ ($unit)"] left [dict create label "[string totitle $family] (1)"]]
    set model [dict create title {} panels [list [dict create id periodic axes $axes series $curves annotations {}]] \
        native_presentation [dict create schema GXTXT_NATIVE_GRAPH_PRESENTATION_v1 legend {placement none}]]
    if {[catch {
        ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
        if {[winfo exists $path]} {
            ::GX::PlotDatasetAPIv4::widgetConfigure $path $model {prepared_model 1}
        } else {
            ::GX::PlotDatasetAPIv4::widgetCreate $path $model {prepared_model 1}
            pack $path -fill both -expand 1
        }
        $w.caption configure -text "θ = [dict get $circle angle] $unit     φ = [dict get $circle phase] $unit\nSolid: ${symbol}(θ + δ)     Dashed: ${symbol}(θ + φ + δ)"
    } reason]} {
        if {[winfo exists $path]} {destroy $path}
        $w.controls.fit state disabled
        $w.caption configure -text "Periodic curve display unavailable. $reason"
    }
}
