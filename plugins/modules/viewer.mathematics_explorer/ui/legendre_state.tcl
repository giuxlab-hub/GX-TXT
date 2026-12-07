# SPDX-License-Identifier: GPL-3.0-or-later
# Editable Cartesian pairs in their scientific order; the registered Job owns the transform.
proc ::GX::PiecewiseStudy::legendreTable {d} {
    variable states
    set table $d.inputs.coordinates
    ttk::frame $table
    ttk::frame $table.headings
    grid $table.headings -row 0 -column 0 -sticky ew
    set c $table.canvas
    canvas $c -width 440 -height 60 -highlightthickness 0 -takefocus 0
    ttk::scrollbar $table.scroll -orient vertical -command [list $c yview]
    $c configure -yscrollcommand [list $table.scroll set]
    grid $c -row 1 -column 0 -sticky nsew
    grid $table.scroll -row 1 -column 1 -sticky ns
    grid columnconfigure $table 0 -weight 1
    ttk::frame $c.rows
    $c create window 0 0 -window $c.rows -anchor nw -tags fields
    bind $c <Configure> [list $c itemconfigure fields -width %w]
    set column 0
    foreach field {label position velocity mass stiffness} caption {{Label} {q (m)} {v (m/s)} {m (kg)} {k (N/m)}} {
        ttk::label $table.headings.$field -text $caption
        grid $table.headings.$field -row 0 -column $column -sticky w -padx 2
        grid columnconfigure $table.headings $column -weight 1 -uniform columns
        grid columnconfigure $c.rows $column -weight 1 -uniform columns
        incr column
    }
    ttk::frame $table.actions
    ttk::button $table.actions.add -text {Add coordinate} -command [list ::GX::PiecewiseStudy::legendreRow $d add]
    ttk::button $table.actions.remove -text {Remove last} -command [list ::GX::PiecewiseStudy::legendreRow $d remove]
    pack $table.actions.add $table.actions.remove -side left -padx {0 5}
    grid $table.actions -row 2 -column 0 -sticky w -pady {3 0}
    dict set states($d) coordinateCount 0
    legendreRow $d initial
}

proc ::GX::PiecewiseStudy::legendreRow {d action} {
    variable states
    variable input
    if {[dict get $states($d) active] ne {}} return
    set count [dict get $states($d) coordinateCount]
    set c $d.inputs.coordinates.canvas
    if {$action eq {remove}} {
        if {$count <= 1} return
        foreach field {label position velocity mass stiffness} {
            destroy $c.rows.${field}$count
            unset input($d,$field,$count)
        }
        incr count -1
    } else {
        if {$count >= 32} return
        incr count
        set column 0
        foreach field {label position velocity mass stiffness} value [list q$count 1 0 1 1] {
            set input($d,$field,$count) $value
            ttk::entry $c.rows.${field}$count -width 7 -textvariable ::GX::PiecewiseStudy::input($d,$field,$count)
            grid $c.rows.${field}$count -row [expr {$count-1}] -column $column -sticky ew -padx 2 -pady 1
            bind $c.rows.${field}$count <FocusIn> [list ::GX::PiecewiseStudy::legendreReveal $c $count]
            trace add variable input($d,$field,$count) write [list ::GX::PiecewiseStudy::edited $d]
            incr column
        }
    }
    dict set states($d) coordinateCount $count
    update idletasks
    set rowHeight [expr {[winfo reqheight $c.rows.label1]+2}]
    $c configure -height [expr {min($count,4)*$rowHeight+2}] -scrollregion [$c bbox fields]
    if {$count <= 4} {grid remove $d.inputs.coordinates.scroll} else {grid $d.inputs.coordinates.scroll}
    if {$action ne {initial}} {
        focus $c.rows.label$count
        $c yview moveto 1
        edited $d
    }
}

proc ::GX::PiecewiseStudy::legendreReveal {c index} {
    set field $c.rows.label$index
    set bounds [$c bbox fields]
    if {[llength $bounds]!=4 || [lindex $bounds 3]<=0} return
    set top [$c canvasy 0]
    set y [winfo y $field]
    set height [winfo height $c]
    set bottom [expr {$y+[winfo height $field]}]
    if {$y < $top} {$c yview moveto [expr {double($y)/[lindex $bounds 3]}]}
    if {$bottom > $top+$height} {$c yview moveto [expr {double($bottom-$height)/[lindex $bounds 3]}]}
}

proc ::GX::PiecewiseStudy::legendreControls {d busy} {
    variable states
    set count [dict get $states($d) coordinateCount]
    set table $d.inputs.coordinates
    $table.actions.add configure -state [expr {$busy || $count>=32 ? {disabled} : {normal}}]
    $table.actions.remove configure -state [expr {$busy || $count<=1 ? {disabled} : {normal}}]
    for {set i 1} {$i<=$count} {incr i} {
        foreach key {label position velocity mass stiffness} {
            $table.canvas.rows.${key}$i configure -state [expr {$busy ? {disabled} : {normal}}]
        }
    }
}

proc ::GX::PiecewiseStudy::legendreInputs {d} {
    variable states
    variable input
    set labels {}
    set rows {}
    for {set i 1} {$i <= [dict get $states($d) coordinateCount]} {incr i} {
        set label [string trim $input($d,label,$i)]
        if {$label eq {} || [string length $label]>32 || ![string is print -strict $label] || $label in $labels} {
            error {Each coordinate needs a unique printable label of 1–32 characters.}
        }
        lappend labels $label
        set row [dict create label [list text $label]]
        foreach field {position velocity mass stiffness} {
            set value [::GX::MathematicsExplorer::finiteNumber $input($d,$field,$i) "$label $field"]
            if {$field eq {mass} && $value<=0} {error "Mass for $label must be positive."}
            dict set row $field [list real $value]
        }
        lappend rows [list object $row]
    }
    return [dict create calculation {text legendre} coordinates [list array $rows]]
}
