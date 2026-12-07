# SPDX-License-Identifier: GPL-3.0-only
# Retain the painted board. The native model supplies the footprints and routes
# in millimetres. Tk owns the viewport, picking, and display item lifetimes.
proc ::GX::PerfboardUI::planarMount {w} {
    variable views
    set host [dict get [::GX::viewerGuiComponentHost $w placement_surface] widget]
    set c $host.board
    canvas $c -background #17212b -highlightthickness 0 -borderwidth 0 -takefocus 1 -confine 0
    pack $c -fill both -expand 1
    dict set views $w planar_canvas $c
    bind $c <Map> [list after idle [list ::GX::PerfboardUI::planarRender $w]]
    bind $c <ButtonPress-1> [list ::GX::PerfboardUI::planarPick $w %x %y 0 %X %Y]
    bind $c <ButtonPress-3> [list ::GX::PerfboardUI::planarPick $w %x %y 1 %X %Y]
    bind $c <ButtonPress-2> [list $c scan mark %x %y]
    bind $c <B2-Motion> [list $c scan dragto %x %y 1]
    bind $c <MouseWheel> [list ::GX::PerfboardUI::planarZoom $w %x %y %D]
    bind $c <Button-4> [list ::GX::PerfboardUI::planarZoom $w %x %y 1]
    bind $c <Button-5> [list ::GX::PerfboardUI::planarZoom $w %x %y -1]
    bind $c <Escape> [list ::GX::PerfboardUI::placementCancel $w]
    bind $c <Key-f> [list ::GX::PerfboardUI::planarFit $w]
}
proc ::GX::PerfboardUI::planarFit {w} {
    variable views
    dict unset views $w planar_transform
    planarRender $w
}
proc ::GX::PerfboardUI::planarXY {transform point} {
    lassign $transform x0 y0 sx sy
    lassign $point x y
    return [list [expr {$x0+$sx*$x}] [expr {$y0+$sy*$y}]]
}
proc ::GX::PerfboardUI::planarOval {c x y r args} {
    $c create oval [expr {$x-$r}] [expr {$y-$r}] [expr {$x+$r}] [expr {$y+$r}] {*}$args
}
proc ::GX::PerfboardUI::planarBase {c board transform side} {
    # Match the board model: copper is on the solder face. Through-bores
    # remain visible and selectable from either face of the substrate.
    set copperVisible [expr {$side eq {bottom}}]
    set n [dict get $board rows];set m [dict get $board columns]
    set p [dict get $board pitch_mm];set e [expr {$p/2.}]
    lassign [planarXY $transform [list -$e -$e]] x0 y0
    lassign [planarXY $transform [list [expr {$m*$p-$e}] [expr {$n*$p-$e}]]] x1 y1
    $c create rectangle $x0 $y0 $x1 $y1 -fill [dict get $board color] -outline #8da49e -tags board_base
    set scale [expr {abs([lindex $transform 2])}]
    set pad [expr {[dict get $board pad_mm]*$scale/2.}]
    set bore [expr {[dict get $board hole_mm]*$scale/2.}]
    set cu #bf9251
    set cuts {}
    foreach cut [dict get $board cuts] {dict set cuts $cut 1}
    set id [dict get $board id]
    foreach r [dict get $board strips] {
        set y [expr {($r-1)*$p}]
        for {set col 1} {$col<$m} {incr col} {
            if {($r in [list 1 $n] && $col in [list 1 [expr {$m-1}]] ) || [dict exists $cuts $id:$r:$col]} continue
            $c create line {*}[planarXY $transform [list [expr {($col-1)*$p}] $y]] \
                {*}[planarXY $transform [list [expr {$col*$p}] $y]] -fill $cu -width [expr {$pad*1.25}] -tags board_base
        }
    }
    for {set r 1} {$r<=$n} {incr r} {
        set y [expr {($r-1)*$p}]
        for {set col 1} {$col<=$m} {incr col} {
            lassign [planarXY $transform [list [expr {($col-1)*$p}] $y]] px py
            if {$r in [list 1 $n] && $col in [list 1 $m]} {
                planarOval $c $px $py [expr {min(1.1,$e-.1)*$scale}] -fill #17212b -outline #a4af9c -tags board_base
            } else {
                if {$copperVisible} {
                    planarOval $c $px $py $pad -fill $cu -outline {} -tags board_base
                }
                planarOval $c $px $py $bore -fill #17212b -outline {} -tags board_base
            }
        }
    }
    $c lower board_base
}
proc ::GX::PerfboardUI::planarPart {c row transform side tag draft} {
    set color [dict get $row color]
    if {$draft} {set color #418b82}
    set polygon {}
    set center [planarXY $transform [dict get $row center]]
    set pins [dict get $row pins]
    set onSide [expr {[dict get $row side] eq $side}]
    if {$onSide} {
        foreach p [dict get $row outline] {lappend polygon {*}[planarXY $transform $p]}
        foreach pin $pins {
            $c create line {*}$center {*}[planarXY $transform [dict get $pin point]] -fill #e4ecf1 -width 3 -tags $tag
        }
        if {[llength $polygon]} {
            $c create polygon {*}$polygon -fill $color -outline #becbd4 -tags [list $tag body:[string range $tag 5 end]]
            if {abs([lindex $transform 2])>=2.0} {
                $c create text {*}$center -text [dict get $row id] -fill [expr {$color eq {#d6b77c} ? {#202833} : {#f0f3f5}}] \
                    -font TkSmallCaptionFont -tags $tag
            }
        }
    }
    set r [expr {max(1.2,min(3.,.21*abs([lindex $transform 2])))}]
    set first 1
    foreach pin $pins {
        lassign [planarXY $transform [dict get $pin point]] x y
        planarOval $c $x $y $r -outline {} -fill [expr {$first ? {#eef2dc} : {#aebcc7}}] -tags $tag
        set first 0
    }
}
proc ::GX::PerfboardUI::planarDecorations {w} {
    variable views
    set state [dict get $views $w]
    if {![dict exists $state planar_transform] || ![dict exists $state planar_data]} return
    set c [dict get $state planar_canvas];set transform [dict get $state planar_transform]
    set side [dict get $state board_side]
    set data [dict get $state planar_data]
    set previous [value $state planar_highlight]
    set selected [value $state active_part]
    if {$previous ne {} && $previous ne $selected} {$c itemconfigure body:$previous -outline #becbd4 -width 1}
    if {$selected ne {}} {$c itemconfigure body:$selected -outline #78e2cf -width 2}
    dict set views $w planar_highlight $selected
    $c delete board_guide
    set plan [value $state placement_plan]
    if {$plan ne {}} {
        planarPart $c [dict get $plan projection] $transform $side board_guide 1
    }
    set pins {}
    if {$selected ne {} && [dict exists $data parts $selected]} {
        foreach pin [dict get $data parts $selected pins] {
            if {[dict get $pin pin] eq [value $state active_pin]} {lappend pins [dict get $pin hole]}
        }
    }
    set allowed [value $plan eligible [value [value $state move_options] eligible]]
    set board [dict get $data board]
    set pitch [dict get $board pitch_mm]
    set radius [expr {max(2.5,abs([lindex $transform 2])*[dict get $board pad_mm]*.56)}]
    set anchor [lindex [value $state placement_holes] 0]
    foreach hole [concat $allowed $pins [list $anchor]] {
        lassign [split $hole :] id row col
        if {$id ne [dict get $board id]} continue
        lassign [planarXY $transform [list [expr {($col-1)*$pitch}] [expr {($row-1)*$pitch}]]] x y
        if {$hole eq $anchor} {
            planarOval $c $x $y [expr {max(2.5,$radius*.37)}] -fill #65e7ff -outline #17333d -width 1 -tags board_guide
        } else {
            planarOval $c $x $y $radius -outline #80f4cb -width 3 -tags board_guide
        }
    }
}
proc ::GX::PerfboardUI::planarRender {w} {
    variable views
    if {![dict exists $views $w] || ![value [dict get $views $w] placement_mode 0]} return
    set state [dict get $views $w]
    set c [dict get $state planar_canvas]
    if {![winfo viewable $c] || [winfo width $c]<2 || [winfo height $c]<2} return
    set side [dict get $state board_side]
    if {$side ne [value $state planar_heading]} {
        dict set views $w planar_heading $side
    }
    set key [list [dict get $state placement_board] $side [dict get $state model_revision]]
    if {$key ne [value $state planar_key]} {
        set request [dict create board [list text [lindex $key 0]] side [list text $side] model [dict get $state typed_model]]
        set data [::GX::Perfboard::decode [::GX::Perfboard::native planar [::GX::nativeWorkspaceJsonEncode [list object $request]]]]
        dict set views $w planar_key $key
        dict set views $w planar_data $data
    } else {set data [dict get $state planar_data]}
    set board [dict get $data board]
    set baseKey [list $side $board]
    set previous [value $state planar_painted]
    if {![dict exists $state planar_transform]} {
        set rows [dict get $board rows];set columns [dict get $board columns];set pitch [dict get $board pitch_mm]
        set width [winfo width $c];set height [winfo height $c]
        set scale [expr {max(.05,min(($width-34.)/($columns*$pitch),($height-34.)/($rows*$pitch)))}]
        set sx $scale
        set sy [expr {$side eq {top} ? -$scale : $scale}]
        set left [expr {$width/2.-$sx*($columns-1)*$pitch/2.}]
        set top [expr {$height/2.-$sy*($rows-1)*$pitch/2.}]
        $c xview moveto 0
        $c yview moveto 0
        set transform [list [expr {$left+[$c canvasx 0]}] [expr {$top+[$c canvasy 0]}] $sx $sy]
        dict set views $w planar_transform $transform
        $c delete all
        set previous {}
    } else {set transform [dict get $state planar_transform]}
    if {[value $previous base] ne $baseKey} {
        $c delete board_base
        planarBase $c $board $transform $side
    }
    # Keep untouched item IDs. Each edit replaces only the changed footprint
    # or route, and the guide never touches the substrate or drawing scale.
    foreach {kind tag} {routes wire parts part} {
        set old [value $previous $kind]
        set next [dict get $data $kind]
        dict for {id row} $old {
            if {![dict exists $next $id]} {$c delete $tag:$id}
        }
        dict for {id row} $next {
            if {[value $old $id] eq $row} continue
            $c delete $tag:$id
            if {$kind eq {parts}} {
                planarPart $c $row $transform $side part:$id 0
                $c addtag board_parts withtag part:$id
            } else {
                set scale [expr {abs([lindex $transform 2])}]
                set stroke [expr {max(1.,[dict get $row width]*$scale)}]
                foreach span [dict get $row spans] {
                    set points {}
                    foreach p $span {lappend points {*}[planarXY $transform $p]}
                    $c create line {*}$points -fill [dict get $row color] -capstyle round -joinstyle round \
                        -width $stroke -tags [list wire:$id board_routes]
                }
                set joint [expr {max(2.,$scale*min(.8,[dict get $board pad_mm]*.4))}]
                foreach point [dict get $row joints] {
                    lassign [planarXY $transform $point] x y
                    planarOval $c $x $y $joint -fill #d8dfe5 -outline #667883 -tags [list wire:$id board_routes]
                }
            }
        }
    }
    if {[$c find withtag board_routes] ne {}} {$c raise board_routes board_base}
    if {[$c find withtag board_parts] ne {}} {$c raise board_parts}
    dict set views $w planar_painted [dict create base $baseKey parts [dict get $data parts] routes [dict get $data routes]]
    planarDecorations $w
}
proc ::GX::PerfboardUI::planarZoom {w x y direction} {
    variable views
    if {![dict exists $views $w planar_transform]} return
    set c [dict get $views $w planar_canvas]
    set x [$c canvasx $x];set y [$c canvasy $y]
    lassign [dict get $views $w planar_transform] x0 y0 sx sy
    set factor [expr {$direction>0?1.18:1./1.18}]
    if {$sx*$factor<.15 || $sx*$factor>100.} return
    $c scale all $x $y $factor $factor
    dict set views $w planar_transform [list [expr {$x+($x0-$x)*$factor}] [expr {$y+($y0-$y)*$factor}] \
        [expr {$sx*$factor}] [expr {$sy*$factor}]]
    planarDecorations $w
}
proc ::GX::PerfboardUI::planarPick {w x y context screenX screenY} {
    variable views
    set state [dict get $views $w]
    if {![value $state placement_mode 0] || ![dict exists $state planar_transform]} return
    set c [dict get $state planar_canvas]
    focus $c
    set x [$c canvasx $x];set y [$c canvasy $y]
    lassign [dict get $state planar_transform] x0 y0 sx sy
    set board [dict get $state planar_data board]
    set pitch [dict get $board pitch_mm]
    set wx [expr {($x-$x0)/$sx}];set wy [expr {($y-$y0)/$sy}]
    set col [expr {round($wx/$pitch)+1}];set r [expr {round($wy/$pitch)+1}]
    set n [dict get $board rows];set m [dict get $board columns]
    set hole {}
    if {$r>=1 && $r<=$n && $col>=1 && $col<=$m && !($r in [list 1 $n] && $col in [list 1 $m]) &&
        hypot($wx-($col-1)*$pitch,$wy-($r-1)*$pitch)<=[dict get $board pad_mm]/2.+.10} {
        set hole "[dict get $board id]:$r:$col"
    }
    set part {}
    foreach item [lreverse [$c find overlapping $x $y $x $y]] {
        foreach tag [$c gettags $item] {
            if {[string match part:* $tag]} {set part [string range $tag 5 end];break}
        }
        if {$part ne {}} break
    }
    if {[catch {placementSelection $w $hole $part $context $screenX $screenY} reason]} {status $w $reason}
}
