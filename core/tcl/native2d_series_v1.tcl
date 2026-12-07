# SPDX-License-Identifier: GPL-3.0-or-later
# Public logical series authority. Original objects remain independent;
# generated members belong to a parametric container, never to a static group.
proc ::GX::native2DSeriesParameters {parameters} {
    set p [dict merge {rows 2 columns 2 step_u {5 0} step_v {0 5} include_origin 0} $parameters]
    foreach key [dict keys $p] {if {$key ni {rows columns step_u step_v include_origin}} {error "Unknown rectangular series parameter: $key"}}
    foreach key {rows columns} {
        set count [dict get $p $key]
        if {![string is entier -strict $count] || $count<1 || $count>9223372036854775807} {
            error "Series $key must be a positive representable integer"
        }
    }
    foreach key {step_u step_v} {
        if {[llength [dict get $p $key]]!=2} {error "Series $key requires two finite coordinates"}
        foreach v [dict get $p $key] {if {![string is double -strict $v]||!([expr {abs(double($v))}]<=1.7976931348623157e308)} {error "Series $key requires finite coordinates"}}
    }
    if {![string is boolean -strict [dict get $p include_origin]]} {error "include_origin must be boolean"}
    dict set p include_origin [expr {!![dict get $p include_origin]}]
    return $p
}
proc ::GX::native2DSeriesCompose {a b} {
    lassign $a a0 a1 a2 a3 a4 a5;lassign $b b0 b1 b2 b3 b4 b5
    return [list [expr {$a0*$b0+$a1*$b2}] [expr {$a0*$b1+$a1*$b3}] [expr {$a2*$b0+$a3*$b2}] [expr {$a2*$b1+$a3*$b3}] [expr {$a0*$b4+$a1*$b5+$a4}] [expr {$a2*$b4+$a3*$b5+$a5}]]
}
proc ::GX::native2DSeriesBuild {scene sources parameters {frame {1 0 0 1 0 0}}} {
    set p [native2DSeriesParameters $parameters]
    if {[llength $frame]!=6} {error "Series frame requires a six-number affine matrix"}
    if {[::GX::Native2D::core drag_active $scene]} {error "Finish the current Native2D gesture before updating a series"}
    if {$sources eq {}} {error "Choose at least one series source"}
    set columns [dict get $p columns]
    set rows [dict get $p rows]
    set first [expr {![dict get $p include_origin]}]
    set positions [expr {$rows*$columns-$first}]
    set created {}
    set parents {}
    set indices {}
    set cells {}
    if {$first} {dict set cells 0,0 {}}
    if {$positions} {
        set limits [dict create object_budget [configurationGet viewers.native2d.series_objects] \
            point_budget [configurationGet viewers.native2d.series_points]]
        set nativeParameters [dict merge $p $limits [dict create frame $frame]]
        lassign [dict get $p step_u] ux uy
        lassign [dict get $p step_v] vx vy
        lassign $frame a b c d tx ty
        # The previous series operation computed integer expressions exactly
        # before converting the resulting offsets to float64. Preserve that
        # behavior if terms can exceed the exact integer range of float64.
        set x [expr {($columns-1)*abs(double($ux))+($rows-1)*abs(double($vx))}]
        set y [expr {($columns-1)*abs(double($uy))+($rows-1)*abs(double($vy))}]
        set exactBound 4503599627370496.0
        if {$x>=$exactBound || $y>=$exactBound ||
            $x*abs(double($a))+$y*abs(double($b))+abs(double($tx))>=$exactBound ||
            $x*abs(double($c))+$y*abs(double($d))+abs(double($ty))>=$exactBound} {
            set objectBudget [dict get $limits object_budget]
            if {$positions>2147483647 || ($objectBudget && $positions>$objectBudget)} {
                error "Series exceeds the configured or representable object budget"
            }
            set translations {}
            for {set placement $first} {$placement<$rows*$columns} {incr placement} {
                set u [expr {$placement%$columns}]
                set v [expr {$placement/$columns}]
                set dx [expr {$u*$ux+$v*$vx}]
                set dy [expr {$u*$uy+$v*$vy}]
                lappend translations [list [expr {$a*$dx+$b*$dy+$tx}] [expr {$c*$dx+$d*$dy+$ty}]]
            }
            dict set nativeParameters translations $translations
        }
        set receipt [::GX::Native2D::core series $scene $sources $nativeParameters]
        set created [dict get $receipt object_ids]
        set parents [dict get $receipt source_ids]
        set perCell [expr {[llength $created]/$positions}]
        for {set placement $first;set cursor 0} {$placement<$rows*$columns} {incr placement;incr cursor $perCell} {
            set u [expr {$placement%$columns}]
            set v [expr {$placement/$columns}]
            set index [list $u $v]
            set ids [lrange $created $cursor [expr {$cursor+$perCell-1}]]
            foreach id $ids {lappend indices $index}
            dict set cells "$u,$v" $ids
        }
    } else {
        ::GX::Native2D::core expand_objects $scene $sources
    }
    return [dict create parameters $p frame $frame object_ids $created source_ids $parents logical_indices $indices cells $cells originals_preserved 1 origin_policy [expr {[dict get $p include_origin] ? "generated_copy" : "omitted_independent_original"}]]
}
proc ::GX::native2DSeriesRescaleRecord {record factor} {
    foreach key {step_u step_v} {dict set record parameters $key [lmap n [dict get $record parameters $key] {expr {$n*$factor}}]}
    set frame [dict get $record frame];lset frame 4 [expr {[lindex $frame 4]*$factor}];lset frame 5 [expr {[lindex $frame 5]*$factor}];dict set record frame $frame
    return $record
}
