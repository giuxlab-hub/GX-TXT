# SPDX-License-Identifier: GPL-3.0-only
proc ::GX::AssemblyWorkbench::canvasBindings {w canvas} {
    set h [dict get $::GX::AssemblyWorkbench::windows $w viewport]
    bind $canvas <ButtonPress-2> [list ::GX::AssemblyWorkbench::startPan $w $canvas %x %y]
    bind $canvas <B2-Motion> [list ::GX::AssemblyWorkbench::pan $w %x %y]
    bind $canvas <ButtonRelease-2> [list ::GX::AssemblyWorkbench::finishPan $w %x %y]
    bind $canvas <ButtonPress-3> [list ::GX::AssemblyWorkbench::contextPick $w %x %y %X %Y]
    bind $canvas <Button-4> [list ::GX::native3DViewportNavigate $h zoom 1 0]
    bind $canvas <Button-5> [list ::GX::native3DViewportNavigate $h zoom -1 0]
    foreach key {plus equal KP_Add minus KP_Subtract} {
        set step [expr {$key in {minus KP_Subtract} ? -1 : 1}]
        bind $canvas <Key-$key> [list ::GX::native3DViewportNavigate $h zoom $step 0]
    }
    foreach key {h H f F} {
        set preset [expr {$key in {f F} ? {fit_scene} : {home}}]
        bind $canvas <Key-$key> [list ::GX::AssemblyWorkbench::navigatePreset $w $preset]
    }
    set tag GXAssemblyRouting$w
    bindtags $canvas [linsert [bindtags $canvas] 0 $tag]
    bind $tag <ButtonPress-1> [format {if {[::GX::AssemblyWorkbench::routePress %s %%x %%y %%s]} {break}} [list $w]]
    bind $tag <B1-Motion> [format {if {[::GX::AssemblyWorkbench::routeMove %s %%x %%y]} {break}} [list $w]]
    bind $tag <ButtonRelease-1> [format {if {[::GX::AssemblyWorkbench::routeMove %s %%x %%y 1]} {break}} [list $w]]
    bind $tag <Escape> [list ::GX::AssemblyWorkbench::stopRouteCanvas $w]
    bind $canvas <Destroy> +[list ::GX::AssemblyWorkbench::routeCanvasDestroyed $w $tag $canvas %W]
}
proc ::GX::AssemblyWorkbench::routeCanvasDestroyed {w tag canvas actual} {
    if {$canvas ne $actual} return
    stopRouteCanvas $w
    foreach sequence [bind $tag] {bind $tag $sequence {}}
}
proc ::GX::AssemblyWorkbench::startPan {w canvas x y} {
    focus $canvas
    dict set ::GX::AssemblyWorkbench::windows $w pan_at [list $x $y]
}
proc ::GX::AssemblyWorkbench::pan {w x y} {
    variable windows
    if {![dict exists $windows $w pan_at]} return
    lassign [dict get $windows $w pan_at] lastX lastY
    dict set windows $w pan_at [list $x $y]
    if {$x!=$lastX||$y!=$lastY} {
        ::GX::native3DViewportNavigate [dict get $windows $w viewport] pan [expr {$x-$lastX}] [expr {$y-$lastY}]
    }
}
proc ::GX::AssemblyWorkbench::finishPan {w x y} {
    pan $w $x $y
    dict unset ::GX::AssemblyWorkbench::windows $w pan_at
}
proc ::GX::AssemblyWorkbench::navigatePreset {w preset} {
    variable windows
    if {![dict get $windows $w scene_ready]} return
    set host [widget $w viewport]
    focus $host.canvas.canvas
    set h [dict get $windows $w viewport]
    ::GX::native3DViewportCommand $h preset $preset
}
proc ::GX::AssemblyWorkbench::viewMenu {w} {
    set menu $w.canvasViews
    if {![winfo exists $menu]} {
        menu $menu -tearoff 0
        foreach {label preset} {Front front Top top} {
            $menu add command -label $label -command [list ::GX::AssemblyWorkbench::navigatePreset $w $preset]
        }
        $menu add separator
        foreach hint {{Middle drag · Pan} {Arrows · Rotate} {+ / − · Zoom} {H · Reset} {F · Fit}} {
            $menu add command -label $hint -state disabled
        }
    }
    set button [widget $w view_presets]
    tk_popup $menu [winfo rootx $button] [expr {[winfo rooty $button]+[winfo height $button]}]
}
proc ::GX::AssemblyWorkbench::contextPick {w x y rootX rootY} {
    variable windows
    if {![dict get $windows $w scene_ready]||[dict exists $windows $w context_at]} return
    set handle [routeHandle $w $x $y]
    if {$handle ne {}} {
        set menu $w.routeHandleMenu
        if {[winfo exists $menu]} {destroy $menu}
        menu $menu -tearoff 0
        $menu add command -label {Remove waypoint} -command [list ::GX::AssemblyWorkbench::removeCanvasWaypoint $w $handle]
        tk_popup $menu $rootX $rootY
        return
    }
    set h [dict get $windows $w viewport]
    dict set windows $w context_at [list $rootX $rootY]
    if {[catch {::GX::native3DViewportPick $h $x $y context_menu} reason]} {
        dict unset windows $w context_at
        status $w $reason
    }
}
proc ::GX::AssemblyWorkbench::objectMenu {w x y} {
    variable windows
    set id [dict get $windows $w selected]
    if {$id eq {}||![dict get $windows $w scene_ready]} return
    set menu $w.canvasObject
    if {[winfo exists $menu]} {destroy $menu}
    menu $menu -tearoff 0
    $menu add command -label {Analyze…} -command [list ::GX::AssemblyWorkbench::inspectSelected $w $id]
    set item [assemblyObject $w $id]
    if {[dict get $item kind] eq {cable}} {
        $menu add command -label {Edit waypoints in 3D} -command [list ::GX::AssemblyWorkbench::startRouteCanvas $w $id]
        set surface [::GX::CircuitAssembly::get [dict get $windows $w] pick_world]
        if {[llength $surface]==3&&[dict exists $windows $w scene cable_routes $id controls_mm]} {
            $menu add command -label {Insert waypoint here} -command [list ::GX::AssemblyWorkbench::insertCanvasWaypoint $w $id $surface]
        }
    } elseif {[dict exists $item mechanical]} {
        $menu add command -label {Mechanical properties…} -command [list ::GX::AssemblyWorkbench::mechanicalForm $w {} $id]
    }
    $menu add command -label Hide -command [list ::GX::AssemblyWorkbench::hideObject $w $id]
    tk_popup $menu $x $y
}
proc ::GX::AssemblyWorkbench::hideObject {w id} {
    variable windows
    if {![exists $w]} return
    dict set windows $w hidden $id 1
    if {[dict get $windows $w selected] eq $id} {
        selectObject $w {}
        [table $w objects] selection set {}
    } else {
        applyDisplay $w
    }
    updateCanvasControls $w
}
proc ::GX::AssemblyWorkbench::updateCanvasControls {w} {
    variable windows
    set ready [dict get $windows $w scene_ready]
    foreach id {fit_3d reset_3d view_presets} {
        [widget $w $id] state [expr {$ready ? {!disabled} : {disabled}}]
    }
    set scene [::GX::CircuitAssembly::get [dict get $windows $w] scene]
    set enclosure 0
    set board 0
    foreach layer [::GX::CircuitAssembly::get $scene layers] {
        if {[::GX::CircuitAssembly::get $layer role] eq {enclosure}} {set enclosure 1}
        if {[::GX::CircuitAssembly::get $layer mask_available 0]} {set board 1}
    }
    [widget $w solder_mask] state [expr {$ready&&$board ? {!disabled} : {disabled}}]
    [widget $w enclosure] state [expr {$ready&&$enclosure ? {!disabled} : {disabled}}]
    set show [dict get $windows $w show_enclosure]
    [widget $w enclosure] configure -text [expr {$show ? {Hide enclosure} : {Show enclosure}}]
    set anyHidden [expr {![dict get $windows $w show_enclosure] || [dict size [dict get $windows $w hidden]]}]
    [widget $w show_all] state [expr {$ready&&$anyHidden ? {!disabled} : {disabled}}]
}
proc ::GX::AssemblyWorkbench::displayAction {w action} {
    variable windows
    if {![exists $w]||![dict get $windows $w scene_ready]} return
    switch -- $action {
        show_all {
            dict set windows $w show_enclosure 1
            dict set windows $w hidden {}
        }
        enclosure {
            set show [expr {![dict get $windows $w show_enclosure]}]
            dict set windows $w show_enclosure $show
            if {!$show} {
                set selected [dict get $windows $w selected]
                set scene [dict get $windows $w scene]
                foreach layer [dict get $scene layers] {
                    if {[::GX::CircuitAssembly::get $layer role] eq {enclosure} &&
                        [dict get $scene pick [dict get $layer id]] eq $selected} {
                        selectObject $w {}
                        [table $w objects] selection set {}
                        break
                    }
                }
            }
        }
        solder_mask {
            set color [tk_chooseColor -parent $w -title {Solder mask color} -initialcolor [dict get $windows $w mask_color]]
            if {$color eq {}||![exists $w]} return
            dict set windows $w mask_color $color
        }
    }
    applyDisplay $w
    updateCanvasControls $w
    focus [widget $w viewport].canvas.canvas
}
proc ::GX::AssemblyWorkbench::applyDisplay {w} {
    variable windows
    if {![exists $w]||![dict get $windows $w scene_ready]} return
    set record [dict get $windows $w]
    set scene [dict get $record scene]
    set pick [dict get $scene pick]
    set selected [dict get $record selected]
    set hidden [dict get $record hidden]
    set color [dict get $record mask_color]
    set tint {}
    if {$color ne {#225849}} {
        set tint [join [lmap channel [winfo rgb $w $color] {expr {$channel/65535.0}}] {;}]
    }
    set rules {}
    foreach layer [dict get $scene layers] {
        set id [dict get $layer id]
        set rule {}
        set object [::GX::CircuitAssembly::get $pick $id]
        if {($object ne {}&&[dict exists $hidden $object]) ||
            (![dict get $record show_enclosure]&&[::GX::CircuitAssembly::get $layer role] eq {enclosure})} {
            dict set rule hidden 1
        } elseif {$object ne {}&&$object eq $selected} {
            dict set rule highlighted 1
        }
        foreach cell [::GX::CircuitAssembly::get $layer cells] {
            set object [dict get $pick $cell]
            if {[dict exists $hidden $object]} {
                dict lappend rule hidden_cells $cell
            } elseif {$object eq $selected} {
                dict lappend rule highlighted_cells $cell
            }
        }
        if {$tint ne {}&&[::GX::CircuitAssembly::get $layer mask_available 0]} {dict set rule mask_color $tint}
        if {[dict size $rule]} {dict set rules $id $rule}
    }
    if {$rules eq [::GX::CircuitAssembly::get $record display_rules]} return
    if {[catch {::GX::native3DViewportDisplayObjects [dict get $record viewport] $rules} reason]} {
        status $w $reason
    } else {
        dict set windows $w display_rules $rules
    }
}
