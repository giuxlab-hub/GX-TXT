# SPDX-License-Identifier: GPL-3.0-only
proc ::GX::AssemblyWorkbench::routeVector {a b {scale 1}} {
    lmap x $a y $b {expr {$x+$scale*$y}}
}
proc ::GX::AssemblyWorkbench::routeDot {a b} {
    lassign $a x y z
    lassign $b u v w
    expr {$x*$u+$y*$v+$z*$w}
}
proc ::GX::AssemblyWorkbench::routeUnit {a} {
    set n [expr {sqrt([routeDot $a $a])}]
    if {$n<1e-12} {error {Camera plane is unavailable.}}
    lmap x $a {expr {$x/$n}}
}
proc ::GX::AssemblyWorkbench::routePlane {snapshot origin} {
    set u [routeUnit [dict get $snapshot depth1_dx]]
    set v [routeUnit [dict get $snapshot depth1_dy]]
    lassign $u x y z
    lassign $v i j k
    dict create origin $origin u_axis $u v_axis $v normal [routeUnit [list [expr {$y*$k-$z*$j}] \
        [expr {$z*$i-$x*$k}] [expr {$x*$j-$y*$i}]]]
}
proc ::GX::AssemblyWorkbench::routeCanvasPoint {snapshot origin} {
    ::GX::native3DProjectionEnsure
    set mapping [::GX3DEProjection::create $snapshot [routePlane $snapshot $origin]]
    try {return [lindex [dict get [$mapping map to_screen {{0 0}}] points] 0]} finally {$mapping dispose}
}
proc ::GX::AssemblyWorkbench::startRouteCanvas {w id} {
    variable windows
    if {![exists $w]||![dict get $windows $w scene_ready]} return
    set object [assemblyObject $w $id]
    if {$object eq {}||[dict get $object kind] ne {cable}} {stopRouteCanvas $w;return}
    dict set windows $w route_canvas $id
    set h [dict get $windows $w viewport]
    if {![dict exists $windows $w route_surface]} {
        set surface [::GX::native3DViewportSurface $h]
        dict set windows $w route_surface $surface
        $surface attach {} [list ::GX::AssemblyWorkbench::routeOverlay $w]
    } else {
        set surface [dict get $windows $w route_surface]
        catch {routeOverlay $w $surface [$surface frame]}
    }
    status $w {Drag a waypoint. Shift-drag moves free points together. Right-click adds or removes points.}
}
proc ::GX::AssemblyWorkbench::fitRouteCanvas {w id} {
    variable windows
    if {![exists $w]} return
    set state [dict get $windows $w]
    if {![dict get $state scene_ready]} {
        dict set windows $w route_fit $id
        return
    }
    if {![dict exists $state scene cable_routes $id points_mm]} return
    set points [dict get $state scene cable_routes $id points_mm]
    if {![llength $points]} return
    set viewport [dict get $state viewport]
    set camera [::GX::native3DViewportCamera $viewport]
    if {$camera eq {}} return
    set low [lindex $points 0]
    set high $low
    foreach point $points {
        set low [lmap a $low b $point {expr {min($a,$b)}}]
        set high [lmap a $high b $point {expr {max($a,$b)}}]
    }
    set size [routeVector $high $low -1]
    set target [lmap a $low b $high {expr {($a+$b)/2.0}}]
    set radius [expr {max(2.,sqrt([routeDot $size $size])/2.)}]
    set canvas [widget $w viewport].canvas.canvas
    set aspect [expr {max(0.1,min(1.0,double([winfo width $canvas])/max(1,[winfo height $canvas])))}]
    set direction [routeUnit [routeVector [dict get $camera camera_position] [dict get $camera camera_target] -1]]
    set fov [dict get $camera vertical_fov_degrees]
    set distance [expr {1.25*$radius/($aspect*tan($fov*acos(-1.)/360.))}]
    dict set camera camera_position [routeVector $target $direction $distance]
    dict set camera camera_target $target
    dict set camera near_clip [expr {max(.00001,min([dict get $camera near_clip],$distance*.001))}]
    if {[dict get $camera projection] eq {orthographic}} {
        dict set camera orthographic_height [expr {2.65*$radius/$aspect}]
    }
    ::GX::native3DViewportCamera $viewport $camera
}
proc ::GX::AssemblyWorkbench::stopRouteCanvas {w {remember 0}} {
    variable windows
    if {![dict exists $windows $w]} return
    if {[dict exists $windows $w route_drag mapping]} {
        catch {[dict get $windows $w route_drag mapping] dispose}
    }
    dict unset windows $w route_drag
    if {[dict exists $windows $w route_surface]} {
        set surface [dict get $windows $w route_surface]
        if {[info object isa object $surface]} {
            if {![catch {$surface canvas} c]&&[winfo exists $c]} {$c delete route_handle route_ghost}
            $surface destroy
        }
        dict unset windows $w route_surface
    }
    if {!$remember} {dict unset windows $w route_canvas}
}
proc ::GX::AssemblyWorkbench::routeOverlay {w surface frame} {
    variable windows
    if {![exists $w]||![dict exists $windows $w route_canvas]} return
    set c [$surface canvas]
    $c delete route_handle
    if {[dict exists $windows $w route_drag]} {
        # A camera change invalidates the screen-to-world mapping of the gesture.
        set d [dict get $windows $w route_drag]
        if {[dict get $d frame] eq [dict get $frame frame_id]} return
        [dict get $d mapping] dispose
        dict unset windows $w route_drag
        $c delete route_ghost
    }
    set id [dict get $windows $w route_canvas]
    set record [::GX::CircuitAssembly::get [dict get $windows $w scene cable_routes] $id]
    if {[::GX::CircuitAssembly::get $record status] ne {registered}} return
    set points [lrange [dict get $record controls_mm] 1 end-1]
    set placements [routeWaypoints [dict get [assemblyObject $w $id] route]]
    set visible {}
    for {set index 0} {$index<[llength $points]} {incr index} {
        set point [lindex $points $index]
        if {[catch {routeCanvasPoint $frame $point} screen]||[llength $screen]!=2} continue
        lassign $screen x y
        set fixed [dict exists [lindex $placements $index] object]
        set fill [expr {$fixed?{#cc9b58}:{#73cfec}}]
        $c create rectangle [expr {$x-5}] [expr {$y-5}] [expr {$x+5}] [expr {$y+5}] -fill $fill -outline #172939 -width 2 -tags route_handle
        dict set visible $index [dict create world $point screen $screen fixed $fixed]
    }
    dict set windows $w route_handles $visible
    $c raise route_handle
}
proc ::GX::AssemblyWorkbench::routeHandle {w x y} {
    variable windows
    if {![dict exists $windows $w route_canvas]} {return {}}
    set picked {};set nearest 100
    dict for {key handle} [::GX::CircuitAssembly::get [dict get $windows $w] route_handles] {
        lassign [dict get $handle screen] u v
        set d [expr {($x-$u)**2+($y-$v)**2}]
        if {$d<$nearest} {set picked $key;set nearest $d}
    }
    return $picked
}
proc ::GX::AssemblyWorkbench::routePress {w x y state} {
    variable windows
    set index [routeHandle $w $x $y]
    if {$index eq {}} {return 0}
    set handle [dict get $windows $w route_handles $index]
    if {[dict get $handle fixed]} {status $w {Move the guide accessory to reposition this attached waypoint.};return 1}
    set surface [dict get $windows $w route_surface]
    set snapshot [$surface frame]
    if {$snapshot eq {}} {return 1}
    set origin [dict get $handle world]
    set plane [routePlane $snapshot $origin]
    set map [::GX3DEProjection::create $snapshot $plane]
    set start [lindex [dict get [$map map to_plane [list [list $x $y]]] points] 0]
    if {[llength $start]!=2} {$map dispose;return 1}
    dict set windows $w route_drag [dict create index $index mapping $map start $start origin $origin \
        plane $plane frame [dict get $snapshot frame_id] generation [dict get $windows $w generation] shift [expr {$state&1}]]
    return 1
}
proc ::GX::AssemblyWorkbench::routeMove {w x y {commit 0}} {
    variable windows
    if {![dict exists $windows $w route_drag]} {return 0}
    set drag [dict get $windows $w route_drag]
    set map [dict get $drag mapping]
    set surface [dict get $windows $w route_surface]
    set c [$surface canvas]
    set local [lindex [dict get [$map map to_plane [list [list $x $y]]] points] 0]
    if {[llength $local]!=2} {
        if {$commit} {$map dispose;dict unset windows $w route_drag;$c delete route_ghost}
        return 1
    }
    lassign $local ax ay
    lassign [dict get $drag start] bx by
    set plane [dict get $drag plane]
    set delta [routeVector [routeVector {0 0 0} [dict get $plane u_axis] [expr {$ax-$bx}]] \
        [dict get $plane v_axis] [expr {$ay-$by}]]
    $c delete route_ghost
    if {!$commit} {
        set id [dict get $windows $w route_canvas]
        set points [dict get $windows $w scene cable_routes $id controls_mm]
        set i [expr {[dict get $drag index]+1}]
        foreach neighbor [list [expr {$i-1}] [expr {$i+1}]] {
            if {![catch {routeCanvasPoint [$surface frame] [lindex $points $neighbor]} screen]&&[llength $screen]==2} {
                $c create line {*}$screen $x $y -fill #83d8ef -dash {5 3} -width 2 -tags route_ghost
            }
        }
        $c create oval [expr {$x-6}] [expr {$y-6}] [expr {$x+6}] [expr {$y+6}] -fill #acdcf1 -outline #203344 -width 2 -tags route_ghost
        return 1
    }
    $map dispose
    dict unset windows $w route_drag
    if {[dict get $drag generation]!=[dict get $windows $w generation]||[routeDot $delta $delta]<1e-10} {return 1}
    set id [dict get $windows $w route_canvas]
    set points [routeWaypoints [dict get [assemblyObject $w $id] route]]
    for {set i 0} {$i<[llength $points]} {incr i} {
        set p [lindex $points $i]
        if {[dict exists $p xyz]&&([dict get $drag shift]||$i==[dict get $drag index])} {
            lset points $i [dict create xyz [routeVector [dict get $p xyz] $delta]]
        }
    }
    editCanvasRoute $w $id $points
    return 1
}
proc ::GX::AssemblyWorkbench::editCanvasRoute {w id waypoints} {
    variable windows
    set item [assemblyObject $w $id]
    set route [dict remove [dict get $item route] via]
    dict set route waypoints $waypoints
    set command [dict create operation cable_route id $id resource_id [dict get $item resource] label [dict get $item label] route $route]
    if {[catch {
        set json [::GX::CircuitAssembly::edit [dict get $windows $w json] $command]
        setGraph $w $json 1 1
    } reason]} {status $w $reason}
}
proc ::GX::AssemblyWorkbench::insertCanvasWaypoint {w id point} {
    variable windows
    if {[llength $point]!=3} return
    set scene [dict get $windows $w scene cable_routes $id]
    set controls [dict get $scene controls_mm]
    set nearest Inf
    set vertex {}
    for {set i 0} {$i<[llength $controls]-1} {incr i} {
        set a [lindex $controls $i]
        set b [lindex $controls $i+1]
        set ab [routeVector $b $a -1]
        set ap [routeVector $point $a -1]
        set squared [routeDot $ab $ab]
        if {$squared<1e-8} continue
        set part [expr {min(.96,max(.04,[routeDot $ab $ap]/$squared))}]
        set hit [routeVector $a $ab $part]
        set diff [routeVector $point $hit -1]
        set d [routeDot $diff $diff]
        if {$d<$nearest} {set nearest $d;set position $i;set vertex $hit}
    }
    if {$vertex eq {}} return
    set previous [routeWaypoints [dict get [assemblyObject $w $id] route]]
    startRouteCanvas $w $id
    editCanvasRoute $w $id [linsert $previous $position [dict create xyz $vertex]]
}
proc ::GX::AssemblyWorkbench::removeCanvasWaypoint {w index} {
    set id [dict get $::GX::AssemblyWorkbench::windows $w route_canvas]
    set points [routeWaypoints [dict get [assemblyObject $w $id] route]]
    editCanvasRoute $w $id [lreplace $points $index $index]
}
