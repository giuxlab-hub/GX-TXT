# SPDX-License-Identifier: GPL-3.0-or-later
# Native2D presents the two endpoints from the registered Study Job.
proc ::GX::PiecewiseStudy::circleResult {calculation} {
    set result [dict get $calculation results]
    set unit [dict get $calculation angle_unit]
    if {$unit ni {deg rad}} {error {The unit-circle calculation has an unknown angle unit.}}
    set endpoints [dict create unit $unit angle [dict get $calculation inputs first] phase [dict get $calculation inputs second]]
    foreach {name xKey yKey} {original original_cosine original_sine shifted cosine sine} {
        set x [::GX::MathematicsExplorer::finiteNumber [dict get $result $xKey] Cosine]
        set y [::GX::MathematicsExplorer::finiteNumber [dict get $result $yKey] Sine]
        if {abs(hypot($x,$y)-1.0) > 1e-12} {error {The reported sine and cosine do not define a point on the unit circle.}}
        dict set endpoints $name [list $x $y]
    }
    return $endpoints
}

proc ::GX::PiecewiseStudy::openCircle {d} {
    set w $d.circle
    if {[winfo exists $w]} {raise $w;focus $w.controls.shifted;return}
    toplevel $w
    wm title $w {Unit circle}
    wm transient $w $d
    ttk::frame $w.controls -padding {8 5}
    ttk::label $w.controls.title -text {Project}
    pack $w.controls.title -side left -padx {0 6}
    foreach {id label} {original {○ Original angle} shifted {◆ Angle + phase}} {
        ttk::radiobutton $w.controls.$id -text $label -value $id -variable ::GX::PiecewiseStudy::input($d,projection) \
            -command [list ::GX::PiecewiseStudy::drawCircle $d]
        pack $w.controls.$id -side left -padx {0 6}
    }
    ttk::label $w.caption -padding {8 2} -anchor w
    canvas $w.plot -width 360 -height 295 -highlightthickness 0
    ttk::frame $w.coordinates
    grid columnconfigure $w.coordinates 1 -weight 1
    foreach {row key label} {0 x {Cosine (X)} 1 y {Sine (Y)}} {
        ttk::label $w.coordinates.${key}Label -text $label
        ttk::entry $w.coordinates.$key -state readonly -textvariable ::GX::PiecewiseStudy::input($d,circle_$key)
        grid $w.coordinates.${key}Label -row $row -column 0 -sticky w -padx {0 6}
        grid $w.coordinates.$key -row $row -column 1 -sticky ew
    }
    ttk::button $w.close -text Close -command [list destroy $w]
    pack $w.controls $w.caption -side top -fill x
    pack $w.close -side bottom -anchor e -padx 8 -pady 5
    pack $w.coordinates -side bottom -fill x -padx 8
    pack $w.plot -fill both -expand 1
    bind $w.plot <Button-1> [list ::GX::PiecewiseStudy::pickCircleEndpoint $d %x %y]
    bind $w.plot <Configure> [list ::GX::PiecewiseStudy::drawCircle $d]
    bind $w.plot <<ThemeChanged>> [list ::GX::PiecewiseStudy::drawCircle $d]
    bind $w <Escape> [list destroy $w]
    update idletasks
    set controlWidth [winfo reqwidth $w.controls]
    set chromeHeight [expr {[winfo reqheight $w] - [winfo reqheight $w.plot]}]
    set diagramHeight [expr {max(200, 14 * [font metrics TkDefaultFont -linespace])}]
    wm minsize $w [expr {max(340, $controlWidth, [winfo reqwidth $w.coordinates])}] \
        [expr {$chromeHeight + $diagramHeight}]
    focus $w.controls.shifted
    drawCircle $d
}

proc ::GX::PiecewiseStudy::pickCircleEndpoint {d x y} {
    variable states
    variable input
    if {[dict get $states($d) circleResult] eq {}} return
    set canvas $d.circle.plot
    if {[$canvas find withtag native_sprite_scene] eq {}} return
    foreach id [::GX::native2DSpriteSceneHit $canvas [list $x $y] 4] {
        if {$id in {original shifted}} {
            set input($d,projection) $id
            drawCircle $d
            return
        }
    }
    # A hollow marker is selectable inside its ring as well as on its stroke.
    set anchor [::GX::native2DSpriteSceneAnchor $canvas original endpoint]
    lassign [dict get $anchor position] cx cy
    if {hypot($x - $cx, $y - $cy) <= 7} {
        set input($d,projection) original
        drawCircle $d
    }
}

proc ::GX::PiecewiseStudy::drawCircle {d} {
    variable states
    variable input
    set w $d.circle
    if {![winfo exists $w.plot]} return
    set canvas $w.plot
    $canvas delete circle_axis_label
    set circle [dict get $states($d) circleResult]
    if {$circle eq {}} {
        ::GX::native2DSpriteSceneDispose $canvas
        $w.caption configure -text {Choose Calculate in the Study to draw the current angles.}
        set input($d,circle_x) {}
        set input($d,circle_y) {}
        foreach id {original shifted} {$w.controls.$id state disabled}
        return
    }
    foreach id {original shifted} {$w.controls.$id state !disabled}
    set selected $input($d,projection)
    lassign [dict get $circle $selected] x y
    set unit [dict get $circle unit]
    $w.caption configure -text "Angle: [dict get $circle angle] $unit    Phase shift: [dict get $circle phase] $unit"
    set input($d,circle_x) $x
    set input($d,circle_y) $y
    if {[catch {paintCircle $canvas $circle $selected} reason]} {
        ::GX::native2DSpriteSceneDispose $canvas
        $canvas delete circle_axis_label
        $w.caption configure -text "Unit-circle drawing unavailable: $reason" -wraplength [expr {max(220,[winfo width $canvas]-16)}]
    }
}

proc ::GX::PiecewiseStudy::paintCircle {canvas circle selected} {
    set width [winfo width $canvas]
    set height [winfo height $canvas]
    set cx [expr {$width / 2.0}]
    set cy [expr {$height / 2.0}]
    # Leave room for both signed axis names and endpoint markers in compact views.
    set pad [expr {max(42,[font measure TkDefaultFont {−X}]+22)}]
    set radius [expr {min($cx,$cy)-$pad}]
    if {$radius < 2} {::GX::native2DSpriteSceneDispose $canvas;return}
    set bg [ttk::style lookup TFrame -background {} white]
    set ink [ttk::style lookup TLabel -foreground {} black]
    $canvas configure -background $bg
    lassign [winfo rgb $canvas $bg] red green blue
    if {0.2126*$red+0.7152*$green+0.0722*$blue < 32768} {
        set originalColor #70c8ff
        set shiftedColor #ffbd79
    } else {
        set originalColor #15568b
        set shiftedColor #913e15
    }
    set left [expr {$cx-$radius}]
    set right [expr {$cx+$radius}]
    set top [expr {$cy-$radius}]
    set bottom [expr {$cy+$radius}]
    ::GX::native2DSpriteSceneBegin $canvas
    ::GX::native2DSpriteSceneAppend $canvas circle [list [dict create kind ellipse points [list [list $left $top] [list $right $bottom]] stroke $ink]]
    ::GX::native2DSpriteSceneAppend $canvas axes [list \
        [dict create kind line points [list [list $left $cy] [list $right $cy]] stroke $ink] \
        [dict create kind line points [list [list $cx $bottom] [list $cx $top]] stroke $ink]]
    foreach name {original shifted} {
        lassign [dict get $circle $name] x y
        set px($name) [expr {$cx+$radius*$x}]
        set py($name) [expr {$cy-$radius*$y}]
    }
    set x $px($selected)
    set y $py($selected)
    set color [expr {$selected eq {original} ? $originalColor : $shiftedColor}]
    ::GX::native2DSpriteSceneAppend $canvas projections [list [dict create kind line \
        points [list [list $x $cy] [list $x $y] [list $cx $y]] stroke $color width 2 dash {2 3}]]
    foreach {name color dash} [list original $originalColor {7 3} shifted $shiftedColor {}] {
        ::GX::native2DSpriteSceneAppend $canvas radius_$name [list [dict create kind line \
            points [list [list $cx $cy] [list $px($name) $py($name)]] stroke $color width 2 dash $dash]]
    }
    set x $px(original)
    set y $py(original)
    ::GX::native2DSpriteSceneAppend $canvas original [list [dict create kind ellipse points [list \
        [list [expr {$x-7}] [expr {$y-7}]] [list [expr {$x+7}] [expr {$y+7}]]] stroke $originalColor width 2]] \
        [dict create endpoint [dict create position [list $x $y] direction [list [expr {$x-$cx}] [expr {$y-$cy}]]]]
    set x $px(shifted)
    set y $py(shifted)
    ::GX::native2DSpriteSceneAppend $canvas shifted [list [dict create kind polygon points [list \
        [list $x [expr {$y-4}]] [list [expr {$x+4}] $y] [list $x [expr {$y+4}]] [list [expr {$x-4}] $y]] \
        stroke $shiftedColor fill $shiftedColor]] [dict create endpoint [dict create position [list $x $y] direction [list [expr {$x-$cx}] [expr {$y-$cy}]]]]
    ::GX::native2DSpriteSceneEnd $canvas
    $canvas create text [expr {$right+6}] $cy -anchor w -text +X -fill $ink -tags circle_axis_label
    $canvas create text $cx [expr {$top-8}] -anchor s -text +Y -fill $ink -tags circle_axis_label
    $canvas create text [expr {$left-8}] $cy -anchor e -text −X -fill $ink -tags circle_axis_label
    $canvas create text $cx [expr {$bottom+8}] -anchor n -text −Y -fill $ink -tags circle_axis_label
}
