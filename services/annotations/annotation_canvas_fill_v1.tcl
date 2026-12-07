# SPDX-License-Identifier: GPL-3.0-or-later
# Disposable, canvas-owned alpha photos from the original Pillow shape painter.
# Original annotation dictionaries/JSON and canvas primitives remain authoritative.
namespace eval ::GX {variable annotationFillViews {};variable annotationFillSerial 0}
proc ::GX::annotationFillView {canvas} {
    variable annotationFillViews
    if {[dict exists $annotationFillViews $canvas]} return
    dict set annotationFillViews $canvas [dict create cache {} order {} bytes 0 after {} viewport {} xscrollcommand [$canvas cget -xscrollcommand] yscrollcommand [$canvas cget -yscrollcommand]]
    $canvas configure -xscrollcommand [list ::GX::annotationFillScroll $canvas x] -yscrollcommand [list ::GX::annotationFillScroll $canvas y]
    bind $canvas <Configure> +[list ::GX::annotationFillViewportChanged $canvas]
    bind $canvas <Destroy> +[list ::GX::annotationFillDisposed $canvas %W]
}
proc ::GX::annotationFillDisposed {canvas actual} {
    variable annotationFillViews
    if {$actual ne $canvas || ![dict exists $annotationFillViews $canvas]} return
    set view [dict get $annotationFillViews $canvas]
    if {[dict get $view after] ne {}} {after cancel [dict get $view after]}
    dict for {key entry} [dict get $view cache] {catch {image delete [dict get $entry photo]}}
    dict unset annotationFillViews $canvas
}
proc ::GX::annotationFillCacheTrim {{allUnused 0}} {
    variable annotationFillViews
    dict for {canvas view} $annotationFillViews {
        set order {}
        foreach key [dict get $view order] {
            set entry [dict get $view cache $key]
            set photo [dict get $entry photo]
            if {![image inuse $photo] && ($allUnused || [dict size [dict get $view cache]]>32 || [dict get $view bytes]>16777216)} {
                image delete $photo
                dict incr view bytes -[dict get $entry bytes]
                dict unset view cache $key
            } else {lappend order $key}
        }
        dict set view order $order
        dict set annotationFillViews $canvas $view
    }
}
proc ::GX::annotationFillViewport {canvas} {
    return [list [$canvas canvasx 0] [$canvas canvasy 0] [$canvas canvasx [winfo width $canvas]] [$canvas canvasy [winfo height $canvas]]]
}
proc ::GX::annotationFillScroll {canvas axis args} {
    variable annotationFillViews
    if {![dict exists $annotationFillViews $canvas]} return
    set callback [dict get $annotationFillViews $canvas ${axis}scrollcommand]
    if {$callback ne {}} {uplevel #0 [list {*}$callback {*}$args]}
    annotationFillViewportChanged $canvas
}
proc ::GX::annotationFillViewportChanged {canvas} {
    variable annotationFillViews
    if {![winfo exists $canvas] || ![dict exists $annotationFillViews $canvas]} return
    set viewport [annotationFillViewport $canvas]
    if {$viewport eq [dict get $annotationFillViews $canvas viewport]} return
    dict set annotationFillViews $canvas viewport $viewport
    if {[dict get $annotationFillViews $canvas after] eq {}} {
        dict set annotationFillViews $canvas after [after idle [list ::GX::annotationFillViewportRender $canvas]]
    }
}
proc ::GX::annotationFillViewportRender {canvas} {
    variable annotationFillViews
    if {![winfo exists $canvas] || ![dict exists $annotationFillViews $canvas]} return
    dict set annotationFillViews $canvas after {}
    if {[info exists ::GX::ui(annCanvas)] && $canvas eq $::GX::ui(annCanvas)} {
        annotationEditorRender
    } elseif {[info exists ::GX::ui(graphPreview)] && $canvas eq $::GX::ui(graphPreview)} {
        $canvas delete annLayer
        annotationDrawPreviewOverlay
    }
    annotationFillCacheTrim
}
proc ::GX::annotationFillPhoto {canvas type x1 y1 x2 y2 ox oy iw ih fill opacity} {
    variable annotationFillViews;variable annotationFillSerial
    annotationFillView $canvas
    lassign [annotationFillViewport $canvas] vx1 vy1 vx2 vy2
    # Bounds come from the actual image and visible viewport, independently of
    # finite off-canvas normalized coordinates in the original annotation.
    set left [expr {max(min($x1,$x2),$ox,$vx1-1)}]
    set top [expr {max(min($y1,$y2),$oy,$vy1-1)}]
    set right [expr {min(max($x1,$x2),$ox+$iw,$vx2+1)}]
    set bottom [expr {min(max($y1,$y2),$oy+$ih,$vy2+1)}]
    if {$left>$right || $top>$bottom} {return {}}
    set left [expr {int(floor($left))}];set top [expr {int(floor($top))}]
    set width [expr {int(ceil($right))-$left+1}];set height [expr {int(ceil($bottom))-$top+1}]
    set box [list [format %.6f [expr {min($x1,$x2)-$left}]] [format %.6f [expr {min($y1,$y2)-$top}]] [format %.6f [expr {max($x1,$x2)-$left}]] [format %.6f [expr {max($y1,$y2)-$top}]]]
    lassign [winfo rgb $canvas $fill] red green blue
    set fill [format {#%02x%02x%02x} [expr {$red/257}] [expr {$green/257}] [expr {$blue/257}]]
    set key [list $type $width $height $box $fill $opacity]
    set view [dict get $annotationFillViews $canvas]
    if {[dict exists $view cache $key]} {
        set photo [dict get $view cache $key photo]
        set order [dict get $view order]
        dict set view order [concat [lsearch -all -inline -not -exact $order $key] [list $key]]
        dict set annotationFillViews $canvas $view
        return [list $photo $left $top]
    }
    annotationFillCacheTrim
    set data [exec [runtimeToolRequired python] -B [annotationRendererPath] --fill-preview $type $width $height {*}$box $fill $opacity]
    set photo ::GX::annotationFillPhoto[incr annotationFillSerial]
    image create photo $photo -data $data -format png
    set view [dict get $annotationFillViews $canvas]
    set bytes [expr {$width*$height*4}]
    dict set view cache $key [dict create photo $photo bytes $bytes]
    dict lappend view order $key
    dict incr view bytes $bytes
    dict set annotationFillViews $canvas $view
    return [list $photo $left $top]
}
