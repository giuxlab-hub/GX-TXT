# Source-occurrence formula viewport using the original Native2D Surface.
# Internal host component; it does not admit or evaluate mathematical sources.
# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::MathematicalCanvas {
    variable state
    variable selectedText
    variable status
    variable serial 0
}

proc ::GX::MathematicalCanvas::_fail {code message} {
    return -code error -errorcode [list GXTXT MathematicalCanvas $code] $message
}
proc ::GX::MathematicalCanvas::_alive {w} {
    variable state
    expr {[info exists state($w)] && [winfo exists $w]}
}
proc ::GX::MathematicalCanvas::_finite {value {minimum -1000000} {maximum 1000000}} {
    expr {[string is double -strict $value] && $value == $value && abs($value) < Inf && $value >= $minimum && $value <= $maximum}
}
proc ::GX::MathematicalCanvas::_keys {value keys} {
    if {[catch {dict keys $value} actual] || [lsort $actual] ne [lsort $keys]} {_fail Input {Unexpected formula-layout fields}}
}
proc ::GX::MathematicalCanvas::_same {a b} {
    if {[catch {dict keys $a} keys] || [catch {dict keys $b} other] || [lsort $keys] ne [lsort $other]} {return 0}
    foreach key $keys {if {[dict get $a $key] ne [dict get $b $key]} {return 0}}
    return 1
}

proc ::GX::MathematicalCanvas::create {w {pixelSize 24}} {
    variable state; variable selectedText; variable status; variable serial
    if {![_finite $pixelSize 8 96]} {_fail Input {Formula size must be finite within 8..96 pixels}}
    if {![llength [info commands ::gx::native2d::surface]]} {
        if {![llength [info commands ::GX::native2DEnsure]]} {_fail Unavailable {Original Native2D Surface is unavailable}}
        ::GX::native2DEnsure
    }
    ttk::frame $w
    set foreground [ttk::style lookup TLabel -foreground]
    set background [ttk::style lookup TEntry -fieldbackground]
    if {$foreground eq {}} {set foreground black}
    if {$background eq {}} {set background white}
    set state($w) [dict create id [incr serial] epoch 0 request 0 view 0 source {} pending {} scene {} nodes {} parents {} selected {} \
        pixel_size $pixelSize initial_size $pixelSize desired_size $pixelSize x 0.0 y 0.0 active 0 redraw {} finish {} resize {} drag {} \
        foreground $foreground background $background latex {} reading_width 0 restore {} zoomEdited 0 \
        positionEdited 0 sceneDrawn 0 drawZoom 0 authored {}]
    set selectedText($w) {}; set status($w) {No formula selected}
    ttk::frame $w.tools
    ttk::frame $w.tools.view
    ttk::frame $w.tools.clipboard
    pack $w.tools.view $w.tools.clipboard -fill x
    foreach {key label factor} {out {Zoom out} 0.8 fit {Fit selection} fit in {Zoom in} 1.25} {
        ttk::button $w.tools.$key -text $label -command [list ::GX::MathematicalCanvas::zoom $w $factor]
        pack $w.tools.$key -in $w.tools.view -side left -padx 2
    }
    ttk::button $w.tools.copy -text {Copy selected text} -command [list ::GX::MathematicalCanvas::copyText $w]
    ttk::button $w.tools.latex -text {Copy whole formula LaTeX} -command [list ::GX::MathematicalCanvas::copyLatex $w]
    pack $w.tools.copy $w.tools.latex -in $w.tools.clipboard -side left -padx 2
    pack $w.tools -fill x
    ttk::frame $w.body
    frame $w.body.view -background $background -takefocus 1 -highlightthickness 2 -highlightcolor $foreground -highlightbackground $background
    ::gx::native2d::surface $w.body.view.native -background $background
    pack $w.body.view.native -fill both -expand 1
    ttk::scrollbar $w.body.x -orient horizontal -command [list ::GX::MathematicalCanvas::scroll $w x]
    ttk::scrollbar $w.body.y -orient vertical -command [list ::GX::MathematicalCanvas::scroll $w y]
    grid $w.body.view -row 0 -column 0 -sticky nsew
    grid $w.body.y -row 0 -column 1 -sticky ns
    grid $w.body.x -row 1 -column 0 -sticky ew
    grid rowconfigure $w.body 0 -weight 1
    grid columnconfigure $w.body 0 -weight 1
    pack $w.body -fill both -expand 1
    ttk::label $w.selectionLabel -text {Selected expression:}
    ttk::entry $w.selection -state readonly -textvariable ::GX::MathematicalCanvas::selectedText($w)
    ttk::label $w.status -textvariable ::GX::MathematicalCanvas::status($w) -anchor w
    # Reserve the fixed readback/status before giving remaining space to the
    # viewport. Small windows must retain keyboard and selection feedback.
    pack $w.status -side bottom -fill x -before $w.body
    pack $w.selection -side bottom -fill x -before $w.body
    pack $w.selectionLabel -side bottom -fill x -before $w.body
    foreach target [list $w.body.view $w.body.view.native] {
        bind $target <Button-1> [list ::GX::MathematicalCanvas::pick $w %x %y]
        bind $target <Button-2> [list ::GX::MathematicalCanvas::_dragStart $w %x %y]
        bind $target <B2-Motion> [list ::GX::MathematicalCanvas::_dragMove $w %x %y]
        bind $target <ButtonRelease-2> [list ::GX::MathematicalCanvas::_dragEnd $w]
        bind $target <MouseWheel> [list ::GX::MathematicalCanvas::_wheel $w y %D]
        bind $target <Shift-MouseWheel> [list ::GX::MathematicalCanvas::_wheel $w x %D]
        bind $target <Button-4> [list ::GX::MathematicalCanvas::scroll $w y scroll -3 units]
        bind $target <Button-5> [list ::GX::MathematicalCanvas::scroll $w y scroll 3 units]
        foreach {event direction} {<Left> previous <Right> next <Up> parent <Down> child <Home> root} {
            bind $target $event [list ::GX::MathematicalCanvas::navigate $w $direction]
        }
        bind $target <Prior> [list ::GX::MathematicalCanvas::scroll $w y scroll -1 pages]
        bind $target <Next> [list ::GX::MathematicalCanvas::scroll $w y scroll 1 pages]
        bind $target <Control-plus> [list ::GX::MathematicalCanvas::zoom $w 1.25]
        bind $target <Control-equal> [list ::GX::MathematicalCanvas::zoom $w 1.25]
        bind $target <Control-minus> [list ::GX::MathematicalCanvas::zoom $w 0.8]
        bind $target <Control-0> [list ::GX::MathematicalCanvas::zoom $w fit]
        bind $target <Control-c> [list ::GX::MathematicalCanvas::copyText $w]
        bind $target <Escape> [list ::GX::MathematicalCanvas::select $w {}]
        bind $target <Tab> [list ::GX::MathematicalCanvas::_forwardTab $w %s]
    }
    bind $w.body.view.native <FocusIn> [list ::GX::MathematicalCanvas::_surfaceFocus $w]
    bind $w.body.view.native <Configure> [list ::GX::MathematicalCanvas::_resize $w]
    bind $w.body.view.native <Map> [list ::GX::MathematicalCanvas::_schedule $w]
    bind $w.body.view.native <Unmap> [list ::GX::MathematicalCanvas::_unmap $w]
    bind $w <Destroy> [list ::GX::MathematicalCanvas::_destroy $w %W]
    _buttons $w
    return $w
}
proc ::GX::MathematicalCanvas::_surfaceFocus {w} {
    if {[_alive $w] && [winfo ismapped $w.body.view]} {focus $w.body.view}
}
proc ::GX::MathematicalCanvas::_forwardTab {w modifiers} {
    # Leave modified notebook navigation to the original outer host.
    if {$modifiers & 4} return
    focus [tk_focusNext $w.body.view.native]
    return -code break
}

proc ::GX::MathematicalCanvas::_cancel {w key} {
    variable state
    set timer [dict get $state($w) $key]
    if {$timer ne {}} {after cancel $timer; dict set state($w) $key {}}
}
proc ::GX::MathematicalCanvas::_destroy {w actual} {
    variable state; variable selectedText; variable status
    if {$w ne $actual || ![info exists state($w)]} return
    foreach key {redraw finish resize} {_cancel $w $key}
    unset state($w) selectedText($w) status($w)
}
proc ::GX::MathematicalCanvas::_dimensions {w} {
    list [expr {max(1,[winfo width $w.body.view.native])}] [expr {max(1,[winfo height $w.body.view.native])}]
}
proc ::GX::MathematicalCanvas::_unmap {w} {
    variable state; variable selectedText; variable status
    if {![_alive $w]} return
    _cancel $w finish
    dict incr state($w) view
    dict set state($w) active 0
    set selectedText($w) {}; set status($w) {Formula view is hidden}
    _buttons $w
    if {[string first "${w}." [focus]]==0} {focus [winfo toplevel $w]}
    event generate $w <<MathematicalCanvasHidden>> -when tail
}
proc ::GX::MathematicalCanvas::_buttons {w} {
    variable state
    set active [dict get $state($w) active]
    foreach key {out fit in} {$w.tools.$key configure -state [expr {[dict get $state($w) source] eq {} ? {disabled} : {normal}}]}
    $w.tools.fit configure -state [expr {$active ? {normal} : {disabled}}]
    $w.tools.copy configure -state [expr {$active && [dict get $state($w) selected] ne {} ? {normal} : {disabled}}]
    $w.tools.latex configure -state [expr {$active && [dict get $state($w) latex] ne {} ? {normal} : {disabled}}]
}

proc ::GX::MathematicalCanvas::setSource {w identities {entryView inherit}} {
    variable state; variable selectedText; variable status
    if {![_alive $w]} {_fail State {Formula viewport is closed}}
    _keys $identities {source_definition_sha256 source_metadata_sha256 source_view_sha256 source_projection_id object_schema_id mathematical_admission}
    foreach key {source_definition_sha256 source_metadata_sha256 source_view_sha256} {
        if {![regexp {^[0-9a-f]{64}$} [dict get $identities $key]]} {_fail Input {Expected source identity hashes}}
    }
    foreach key {source_projection_id object_schema_id mathematical_admission} {
        if {[string length [dict get $identities $key]] > 256} {_fail Input {Source identity metadata exceeds its bound}}
    }
    if {$entryView ni {inherit {}}} {validatePresentation [dict get $identities source_view_sha256] $entryView}
    foreach key {redraw finish resize} {_cancel $w $key}
    dict unset state($w) fitFloor
    dict incr state($w) epoch
    foreach {key value} {scene {} nodes {} parents {} selected {} latex {} active 0 x 0.0 y 0.0 restore {}} {dict set state($w) $key $value}
    dict set state($w) source $identities
    dict set state($w) zoomEdited 0
    dict set state($w) positionEdited 0
    dict set state($w) sceneDrawn 0
    dict set state($w) drawZoom 0
    dict set state($w) authored {}
    if {$entryView ne {inherit}} {
        dict set state($w) desired_size [dict get $state($w) initial_size]
        if {$entryView ne {}} {
            dict set state($w) restore $entryView
            dict set state($w) desired_size [dict get $entryView pixel_size]
        }
    }
    set selectedText($w) {}; set status($w) {Preparing formula}
    $w.body.view.native draw {}
    _request $w
    _schedule $w
    return [requestInfo $w]
}
proc ::GX::MathematicalCanvas::clear {w} {
    variable state; variable selectedText; variable status
    if {![_alive $w]} return
    foreach key {redraw finish resize} {_cancel $w $key}
    dict unset state($w) fitFloor
    dict incr state($w) epoch
    foreach {key value} {source {} pending {} scene {} nodes {} parents {} selected {} latex {} active 0 x 0.0 y 0.0 restore {} zoomEdited 0 positionEdited 0 sceneDrawn 0 drawZoom 0 authored {}} {dict set state($w) $key $value}
    set selectedText($w) {}; set status($w) {No formula selected}
    $w.body.view.native draw {}
    _buttons $w
}
proc ::GX::MathematicalCanvas::_request {w} {
    variable state
    if {![_alive $w] || [dict get $state($w) source] eq {}} return
    lassign [_dimensions $w] width height
    dict set state($w) reading_width [expr {max(100,min(4096,$width))}]
    dict incr state($w) request
    set token [join [list [dict get $state($w) id] [dict get $state($w) epoch] [dict get $state($w) request]] :]
    dict set state($w) pending [dict create token $token source_identities [dict get $state($w) source] \
        pixel_size [dict get $state($w) desired_size] reading_width [dict get $state($w) reading_width]]
    if {[dict exists $state($w) fitFloor]} {
        dict set state($w) pending fit_floor [dict get $state($w) fitFloor]
    }
    event generate $w <<MathematicalCanvasLayoutRequested>> -when tail
}
proc ::GX::MathematicalCanvas::requestInfo {w} {
    variable state
    if {![_alive $w]} {_fail State {Formula viewport is closed}}
    return [dict get $state($w) pending]
}
proc ::GX::MathematicalCanvas::_resize {w} {
    variable state
    if {![_alive $w]} return
    _schedule $w
    _cancel $w resize
    dict set state($w) resize [after 150 [list ::GX::MathematicalCanvas::_resizeRequest $w]]
}
proc ::GX::MathematicalCanvas::_resizeRequest {w} {
    variable state
    if {![_alive $w]} return
    dict set state($w) resize {}
    lassign [_dimensions $w] width height
    if {max(100,min(4096,$width)) != [dict get $state($w) reading_width]} {_request $w}
}

proc ::GX::MathematicalCanvas::_validate {layout} {
    set retained [expr {[dict get $layout schema] eq {gxtxt.mathematics.retained-layout.v1}}]
    set ast [expr {[dict get $layout schema] eq {gxtxt.mathematics.ast-layout.v1}}]
    set c03 [expr {$retained || $ast}]
    set fields {schema source_identities root_id width height primitives occurrences accessible_text mathematical_admission layout_complete_for_all_operators}
    if {$c03} {lappend fields notation_source}
    _keys $layout $fields
    if {$c03} {
        set origin [dict get $layout notation_source]
        _keys $origin {schema serializer adapter}
        if {[dict get $origin schema] ne {gxtxt.mathematical.notation.proposal.v4}} {_fail Input {Unsupported retained notation version}}
        set serializer [dict get $origin serializer];set adapter [dict get $origin adapter]
        _keys $serializer {id version implementation_sha256};_keys $adapter {id implementation_sha256}
        if {$retained} {
            set serializerID gxtxt.retained-polynomial.notation.v1
            set adapterID gxtxt.retained-c03.layout-adapter.v1
        } else {
            set serializerID [dict get $serializer id]
            set adapterID gxtxt.ast-c03.layout-adapter.v1
            if {$serializerID eq {gxtxt.koren-static-6bx7.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics koren_static_function_v1.py]
                if {[dict get $serializer implementation_sha256] ne [::GX::sha256File $owner]} {
                    _fail Input {The Koren notation serializer differs from its installed source}
                }
            } elseif {$serializerID eq {gxtxt.declared-physical-surface.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics declared_physical_surface_v1.py]
                if {[dict get $serializer implementation_sha256] ne [::GX::sha256File $owner]} {
                    _fail Input {The physical surface notation serializer differs from its installed source}
                }
                set layoutOwner [file join $::GX::scriptDir core mathematics ast_c03_layout_v1.py]
                if {[dict get $adapter implementation_sha256] ne [::GX::sha256File $layoutOwner]} {
                    _fail Input {The physical surface notation adapter differs from its installed source}
                }
            } elseif {$serializerID eq {gxtxt.retained-fourier.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics retained_fourier_function_v1.py]
                if {[dict get $serializer implementation_sha256] ne [::GX::sha256File $owner]} {
                    _fail Input {The Fourier notation serializer differs from its installed source}
                }
            } elseif {$serializerID in {gxtxt.accepted-exponential.notation.v1 gxtxt.accepted-callback-descriptor.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics accepted_fitted_models_v1.py]
            } elseif {$serializerID eq {gxtxt.accepted-pchip.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics accepted_curve_function_v1.py]
            } elseif {$serializerID eq {gxtxt.accepted-polynomial.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics accepted_polynomial_function_v1.py]
                if {[dict get $serializer implementation_sha256] ne [::GX::sha256File $owner]} {
                    _fail Input {The accepted fit notation serializer differs from its installed source}
                }
                set layoutOwner [file join $::GX::scriptDir core mathematics ast_c03_layout_v1.py]
                if {[dict get $adapter implementation_sha256] ne [::GX::sha256File $layoutOwner]} {
                    _fail Input {The accepted fit notation adapter differs from its installed source}
                }
            } elseif {$serializerID eq {gxtxt.nested-source-reference.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics nested_reference_notation_v1.py]
                set layoutOwner [file join $::GX::scriptDir core mathematics nested_c03_layout_v1.py]
                if {[dict get $serializer implementation_sha256] ne [::GX::sha256File $owner] ||
                    [dict get $adapter implementation_sha256] ne [::GX::sha256File $layoutOwner]} {
                    _fail Input {Nested Function notation differs from the installed serializer or adapter}
                }
                set adapterID gxtxt.nested-source-reference.layout-adapter.v1
            } elseif {$serializerID eq {gxtxt.pointwise-reference.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics pointwise_reference_notation_v1.py]
                set layoutOwner [file join $::GX::scriptDir core mathematics pointwise_c03_layout_v1.py]
                if {[dict get $serializer implementation_sha256] ne [::GX::sha256File $owner] ||
                    [dict get $adapter implementation_sha256] ne [::GX::sha256File $layoutOwner]} {
                    _fail Input {The mixed Function notation differs from its installed serializer or adapter}
                }
                set adapterID gxtxt.pointwise-reference.layout-adapter.v1
            } elseif {$serializerID eq {gxtxt.formal-chart-family.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics formal_chart_function_v1.py]
                set layoutOwner [file join $::GX::scriptDir core mathematics formal_chart_c03_layout_v1.py]
                if {[dict get $serializer implementation_sha256] ne [::GX::sha256File $owner] ||
                    [dict get $adapter implementation_sha256] ne [::GX::sha256File $layoutOwner]} {
                    _fail Input {The formal chart notation differs from its installed serializer or adapter}
                }
                set adapterID gxtxt.formal-chart.layout-adapter.v1
            } elseif {$serializerID eq {gxtxt.laplace-pulse.notation.v1}} {
                set owner [file join $::GX::scriptDir core mathematics laplace_pulse_notation_v1.py]
                if {[dict get $serializer implementation_sha256] ne [::GX::sha256File $owner]} {
                    _fail Input {The Laplace notation serializer differs from its installed source}
                }
                set adapterID gxtxt.laplace-pulse.layout-adapter.v1
                set layoutOwner [file join $::GX::scriptDir core mathematics laplace_pulse_layout_v1.py]
                if {[dict get $adapter implementation_sha256] ne [::GX::sha256File $layoutOwner]} {
                    _fail Input {The Laplace notation adapter differs from its installed source}
                }
            } elseif {$serializerID ni {gxtxt.ast-function.notation.v1 gxtxt.ast-indexed-function.notation.v1}} {
                _fail Input {Unsupported AST notation serializer}
            }
        }
        if {[dict get $serializer id] ne $serializerID || [dict get $serializer version] ne {1.0.0} ||
            [dict get $adapter id] ne $adapterID} {_fail Input {Unsupported Function notation presentation owner}}
        foreach record [list $serializer $adapter] {
            if {![regexp {^[a-f0-9]{64}$} [dict get $record implementation_sha256]]} {_fail Input {Invalid retained presentation source identity}}
        }
    } elseif {[dict get $layout schema] ne {gxtxt.mathematics.layout.proposal.v1}} {_fail Input {Unsupported formula layout version}}
    if {![string is false -strict [dict get $layout mathematical_admission]]} {_fail Input {Formula layout cannot grant mathematical admission}}
    set width [dict get $layout width]; set height [dict get $layout height]
    if {![_finite $width 1 16384] || ![_finite $height 1 16384] || ceil($width)*ceil($height)>100000000} {_fail Input {Formula dimensions exceed the original Native2D profile}}
    set primitives [dict get $layout primitives]
    if {[llength $primitives] > 32768} {_fail Input {Formula primitive count exceeds its profile}}
    if {[string length [encoding convertto utf-8 [dict get $layout accessible_text]]]>262144} {_fail Input {Formula accessible text exceeds its profile}}
    set maxFont 0
    foreach primitive $primitives {
        switch -- [dict get $primitive type] {
            text {_keys $primitive {type coords text font_family font_size anchor text_engine text_engine_version fill}}
            math_glyph {
                set fields {type coords anchor font_family font_size unicode_scalar math_variant_index math_direction font_context fill}
                if {[dict exists $primitive math_assembly_part_index]} {
                    lappend fields math_assembly_part_index
                    set part [dict get $primitive math_assembly_part_index]
                    if {![string is integer -strict $part] || $part<0 || $part>127 || [dict get $primitive math_variant_index]!=-1} {_fail Input {Invalid actual MATH assembly part selector}}
                }
                _keys $primitive $fields
            }
            line {_keys $primitive {type coords width stroke}}
            default {_fail Input {Unsupported formula primitive}}
        }
        set coords [dict get $primitive coords]
        set count [expr {[dict get $primitive type] eq {line} ? 4 : 2}]
        if {[llength $coords]!=$count} {_fail Input {Invalid formula primitive coordinate shape}}
        foreach value $coords {if {![_finite $value]} {_fail Input {Formula coordinates must be finite and bounded}}}
        if {[dict exists $primitive font_size]} {set size [dict get $primitive font_size]; if {![_finite $size 1 256]} {_fail Input {Invalid formula font size}}; set maxFont [expr {max($maxFont,$size)}]}
    }
    set nodes {}; set parents {}; set textBytes 0
    if {[llength [dict get $layout occurrences]] > 8192} {_fail Input {Formula occurrence count exceeds its profile}}
    foreach occurrence [dict get $layout occurrences] {
        set fields {notation_node_id primary_source bounds depth accessible_text children}
        if {$c03} {
            lappend fields context_sources
            if {[llength [dict get $occurrence context_sources]]>32 ||
                [string bytelength [dict get $occurrence context_sources]]>16384} {_fail Input {Retained source contexts exceed their profile}}
            foreach anchor [dict get $occurrence context_sources] {
                if {[catch {dict size $anchor}]} {_fail Input {Malformed retained source context}}
            }
        }
        _keys $occurrence $fields
        set id [dict get $occurrence notation_node_id]
        if {$id eq {} || [string length $id]>128 || [dict exists $nodes $id]} {_fail Input {Formula occurrence IDs must be unique and bounded}}
        set depth [dict get $occurrence depth]
        if {![string is integer -strict $depth] || $depth<0 || $depth>64} {_fail Input {Invalid formula occurrence depth}}
        set bounds [dict get $occurrence bounds]
        if {[llength $bounds]!=4} {_fail Input {Invalid formula occurrence bounds}}
        lassign $bounds x0 y0 x1 y1
        if {![_finite $x0 0 $width] || ![_finite $x1 $x0 $width] || ![_finite $y0 0 $height] || ![_finite $y1 $y0 $height]} {_fail Input {Formula occurrence bounds exceed its scene}}
        incr textBytes [string length [encoding convertto utf-8 [dict get $occurrence accessible_text]]]
        set childLimit [expr {$c03?256:128}]
        if {$textBytes>2097152 || [string length [dict get $occurrence primary_source]]>16384 || [llength [dict get $occurrence children]]>$childLimit} {_fail Input {Formula occurrence metadata exceeds its profile}}
        dict set nodes $id $occurrence
    }
    set root [dict get $layout root_id]
    if {![dict exists $nodes $root] || [dict get $nodes $root depth]!=0} {_fail Input {Formula root occurrence is absent}}
    dict for {id occurrence} $nodes {
        foreach child [dict get $occurrence children] {
            if {![dict exists $nodes $child] || [dict exists $parents $child] || [dict get $nodes $child depth] != [dict get $occurrence depth]+1} {_fail Input {Formula occurrence hierarchy is inconsistent}}
            lassign [dict get $occurrence bounds] a b c d
            lassign [dict get $nodes $child bounds] x0 y0 x1 y1
            if {$x0<$a-0.000001 || $y0<$b-0.000001 || $x1>$c+0.000001 || $y1>$d+0.000001} {_fail Input {Formula child geometry escapes its parent occurrence}}
            dict set parents $child $id
        }
    }
    if {[dict exists $parents $root] || [dict size $parents] != [dict size $nodes]-1} {_fail Input {Formula occurrences must form one tree}}
    return [list $nodes $parents $maxFont]
}

proc ::GX::MathematicalCanvas::present {w token layout latex} {
    variable state; variable status
    if {![_alive $w]} {_fail State {Formula viewport is closed}}
    set pending [dict get $state($w) pending]
    if {$pending eq {} || $token ne [dict get $pending token]} {_fail Stale {Formula view request is no longer current}}
    if {![_same [dict get $layout source_identities] [dict get $state($w) source]]} {_fail Stale {Formula source changed while laying out the view}}
    if {[string length [encoding convertto utf-8 $latex]]>262144} {_fail Input {LaTeX clipboard text exceeds its profile}}
    lassign [_validate $layout] nodes parents maxFont
    if {[dict exists $pending fit_floor]} {
        if {$maxFont < [dict get $pending fit_floor] || $maxFont > [dict get $pending pixel_size]} {
            _fail Input {Formula font size falls outside the requested fit range}
        }
    } elseif {$maxFont != [dict get $pending pixel_size]} {_fail Input {Formula font size differs from the requested view}}
    set selected [dict get $state($w) selected]
    if {![dict exists $nodes $selected]} {
        set selected [dict get $layout root_id]
        set children [dict get $nodes $selected children]
        if {[llength $children]} {set selected [lindex $children 0]}
    }
    # Preserve gestures against the frame they affected while its geometry is
    # still available. The replacement frame becomes current for persistence
    # only after its native draw receipt has been verified.
    authoredPresentation $w
    dict set state($w) sceneDrawn 0
    if {[dict get $state($w) zoomEdited]} {
        dict set state($w) drawZoom 1
        dict set state($w) zoomEdited 0
    }
    dict set state($w) scene $layout
    dict set state($w) nodes $nodes
    dict set state($w) parents $parents
    dict set state($w) selected $selected
    dict set state($w) latex $latex
    dict unset state($w) fitFloor
    dict set state($w) pixel_size $maxFont
    dict set state($w) desired_size $maxFont
    dict set state($w) pending {}
    set status($w) {Drawing formula}
    set restored [dict get $state($w) restore]
    if {$restored eq {}} {_see $w $selected} else {
        set anchor [dict get $restored selected_primary_source]
        if {[dict exists $restored occurrence_path]} {
            set path [dict get $restored occurrence_path]
            set id [expr {[llength $path] ? [dict get $layout root_id] : {}}]
            foreach index [lrange $path 1 end] {
                set id [lindex [dict get $nodes $id children] $index]
                if {$id eq {}} break
            }
            if {$id ne {} && ![_same [dict get $nodes $id primary_source] $anchor]} {set id {}}
        } else {
            set matched {}
            dict for {id node} $nodes {if {[_same [dict get $node primary_source] $anchor]} {lappend matched $id}}
            set id [expr {[llength $matched]==1 ? [lindex $matched 0] : {}}]
        }
        dict set state($w) selected $id
        foreach axis {x y} {dict set state($w) $axis [dict get $restored $axis]}
        dict set state($w) restore {}
    }
    _schedule $w
}
proc ::GX::MathematicalCanvas::_schedule {w} {
    variable state; variable selectedText
    if {![_alive $w]} return
    # Revoke the old completion before another idle generation can run it.
    # Waiting until _draw lets an old native frame activate a newer packet.
    _cancel $w finish
    dict incr state($w) view
    dict set state($w) active 0
    set selectedText($w) {}
    _buttons $w
    if {[dict get $state($w) redraw] eq {}} {dict set state($w) redraw [after idle [list ::GX::MathematicalCanvas::_draw $w]]}
}
proc ::GX::MathematicalCanvas::_clamp {w} {
    variable state
    set scene [dict get $state($w) scene]
    lassign [_dimensions $w] width height
    foreach axis {x y} visible [list $width $height] field {width height} {
        set total [expr {$scene eq {} ? $visible : [dict get $scene $field]}]
        set pos [expr {max(0.0,min([dict get $state($w) $axis],max(0.0,$total-$visible)))}]
        dict set state($w) $axis $pos
        $w.body.$axis set [expr {$pos/$total}] [expr {min(1.0,($pos+$visible)/$total)}]
    }
}
proc ::GX::MathematicalCanvas::_draw {w} {
    variable state; variable status; variable selectedText
    if {![_alive $w]} return
    dict set state($w) redraw {}
    _cancel $w finish
    dict set state($w) active 0
    set selectedText($w) {}
    _buttons $w
    _clamp $w
    set scene [dict get $state($w) scene]
    if {$scene eq {}} {$w.body.view.native draw {}; return}
    set x [dict get $state($w) x]; set y [dict get $state($w) y]
    lassign [_dimensions $w] width height
    set primitives {}
    foreach primitive [dict get $scene primitives] {
        set coords {}; foreach {px py} [dict get $primitive coords] {lappend coords [expr {$px-$x}] [expr {$py-$y}]}
        dict set primitive coords $coords
        dict set primitive clip [list 0 0 $width $height]
        if {[dict get $primitive type] eq {line}} {dict set primitive stroke [dict get $state($w) foreground]} else {dict set primitive fill [dict get $state($w) foreground]}
        lappend primitives $primitive
    }
    set selected [dict get $state($w) selected]
    if {$selected ne {}} {
        lassign [dict get $state($w) nodes $selected bounds] a b c d
        lappend primitives [dict create type rectangle coords [list [expr {$a-$x}] [expr {$b-$y}] [expr {$c-$x}] [expr {$d-$y}]] \
            fill {} stroke [dict get $state($w) foreground] width 2 clip [list 0 0 $width $height]]
    }
    set before [dict get [$w.body.view.native receipt] draws]
    if {[catch {$w.body.view.native draw $primitives} message]} {set status($w) "Unable to display formula: [string range $message 0 512]"; return}
    dict set state($w) finish [after idle [list ::GX::MathematicalCanvas::_finish $w [dict get $state($w) epoch] [dict get $state($w) view] $before]]
}
proc ::GX::MathematicalCanvas::_finish {w epoch view before} {
    variable state; variable selectedText; variable status
    if {![_alive $w] || [dict get $state($w) epoch]!=$epoch || [dict get $state($w) view]!=$view} return
    dict set state($w) finish {}
    if {![winfo ismapped $w.body.view.native]} {set status($w) {Formula view is hidden}; return}
    if {[dict get [$w.body.view.native receipt] draws]<=$before} {set status($w) {Renderer did not commit the formula}; return}
    dict set state($w) active 1
    set id [dict get $state($w) selected]
    set selectedText($w) [expr {$id eq {} ? {} : [dict get $state($w) nodes $id accessible_text]}]
    set status($w) {Ready}
    dict set state($w) sceneDrawn 1
    if {[dict get $state($w) drawZoom] || [dict get $state($w) positionEdited]} {
        dict set state($w) authored [presentation $w 1]
        dict set state($w) drawZoom 0
        dict set state($w) positionEdited 0
    }
    _buttons $w
    event generate $w <<MathematicalCanvasSelectionChanged>> -when tail
}

proc ::GX::MathematicalCanvas::selection {w} {
    variable state
    if {![_alive $w] || ![dict get $state($w) active] || [dict get $state($w) selected] eq {}} {return {}}
    return [dict get $state($w) nodes [dict get $state($w) selected]]
}
proc ::GX::MathematicalCanvas::select {w id {reveal 1}} {
    variable state
    if {![_alive $w]} return
    if {$id ne {} && ![dict exists $state($w) nodes $id]} {_fail Input {Unknown formula occurrence}}
    dict set state($w) selected $id
    if {$id ne {} && $reveal} {_see $w $id}
    dict set state($w) positionEdited 1
    _schedule $w
}
proc ::GX::MathematicalCanvas::pick {w px py} {
    variable state
    focus $w.body.view
    if {![_alive $w] || ![dict get $state($w) active]} return
    set px [expr {$px+[dict get $state($w) x]}]; set py [expr {$py+[dict get $state($w) y]}]
    set found {}; set depth -1
    dict for {id node} [dict get $state($w) nodes] {
        lassign [dict get $node bounds] a b c d
        if {$a<=$px && $px<=$c && $b<=$py && $py<=$d && [dict get $node depth]>$depth} {set found $id; set depth [dict get $node depth]}
    }
    select $w $found 0
}
proc ::GX::MathematicalCanvas::navigate {w direction} {
    variable state
    if {![_alive $w] || ![dict get $state($w) active]} return
    set id [dict get $state($w) selected]
    set root [dict get $state($w) scene root_id]
    if {$id eq {} || $direction eq {root}} {set id $root} else {
        switch -- $direction {
            parent {if {[dict exists $state($w) parents $id]} {set id [dict get $state($w) parents $id]}}
            child {set children [dict get $state($w) nodes $id children]; if {[llength $children]} {set id [lindex $children 0]}}
            previous - next {
                if {[dict exists $state($w) parents $id]} {
                    set children [dict get $state($w) nodes [dict get $state($w) parents $id] children]
                    set ordinal [lsearch -exact $children $id]
                    incr ordinal [expr {$direction eq {next} ? 1 : -1}]
                    if {$ordinal>=0 && $ordinal<[llength $children]} {set id [lindex $children $ordinal]}
                }
            }
            default {_fail Input {Unknown formula navigation direction}}
        }
    }
    select $w $id
}
proc ::GX::MathematicalCanvas::_see {w id} {
    variable state
    lassign [_dimensions $w] width height
    lassign [dict get $state($w) nodes $id bounds] a b c d
    foreach axis {x y} lo [list $a $b] hi [list $c $d] visible [list $width $height] {
        set position [dict get $state($w) $axis]
        if {$lo<$position} {set position $lo} elseif {$hi>$position+$visible} {set position [expr {$hi-$visible}]}
        if {$hi-$lo>$visible} {set position $lo}
        dict set state($w) $axis $position
    }
}
proc ::GX::MathematicalCanvas::scroll {w axis args} {
    variable state
    if {![_alive $w] || $axis ni {x y} || [dict get $state($w) scene] eq {}} return
    set field [expr {$axis eq {x} ? {width} : {height}}]
    lassign [_dimensions $w] width height
    set visible [expr {$axis eq {x} ? $width : $height}]
    switch -- [lindex $args 0] {
        moveto {set fraction [lindex $args 1]; if {[llength $args]!=2 || ![_finite $fraction 0 1]} {_fail Input {Invalid formula scroll fraction}}; set position [expr {$fraction*[dict get $state($w) scene $field]}]}
        scroll {lassign $args op count kind; if {[llength $args]!=3 || ![string is integer -strict $count] || $kind ni {units pages}} {_fail Input {Invalid formula scroll step}}; set position [expr {[dict get $state($w) $axis]+$count*($kind eq {pages} ? 0.9*$visible : 30)}]}
        default {_fail Input {Use moveto or scroll for the formula viewport}}
    }
    dict set state($w) $axis $position
    dict set state($w) positionEdited 1
    _schedule $w
}
proc ::GX::MathematicalCanvas::_wheel {w axis delta} {scroll $w $axis scroll [expr {$delta>0 ? -3 : 3}] units}
proc ::GX::MathematicalCanvas::_dragStart {w x y} {
    variable state
    focus $w.body.view
    dict set state($w) drag [list $x $y [dict get $state($w) x] [dict get $state($w) y]]
}
proc ::GX::MathematicalCanvas::_dragMove {w x y} {
    variable state
    if {![_alive $w] || [dict get $state($w) drag] eq {}} return
    lassign [dict get $state($w) drag] a b sx sy
    dict set state($w) x [expr {$sx+$a-$x}]; dict set state($w) y [expr {$sy+$b-$y}]
    dict set state($w) positionEdited 1
    _schedule $w
}
proc ::GX::MathematicalCanvas::_dragEnd {w} {variable state; if {[_alive $w]} {dict set state($w) drag {}}}
proc ::GX::MathematicalCanvas::zoom {w factor} {
    variable state
    if {![_alive $w] || [dict get $state($w) source] eq {}} return
    set fit [expr {$factor eq {fit}}]
    if {$fit} {
        if {[dict get $state($w) scene] eq {}} return
        set id [dict get $state($w) selected]
        if {$id eq {}} {set id [dict get $state($w) scene root_id]}
        if {$id eq {}} return
        lassign [dict get $state($w) nodes $id bounds] a b c d
        lassign [_dimensions $w] width height
        set factor [expr {min($width/max(1.0,$c-$a),$height/max(1.0,$d-$b))}]
        set base [dict get $state($w) pixel_size]
    } else {
        if {![_finite $factor 0.1 10]} {_fail Input {Invalid formula zoom factor}}
        set base [dict get $state($w) desired_size]
    }
    set target [expr {max(8.0,min(96.0,$base*$factor))}]
    dict unset state($w) fitFloor
    if {$fit && $target > $base} {dict set state($w) fitFloor $base}
    dict set state($w) desired_size $target
    dict set state($w) zoomEdited 1
    _request $w
}
proc ::GX::MathematicalCanvas::copyText {w} {
    set selected [selection $w]
    if {$selected eq {}} return
    clipboard clear -displayof $w
    clipboard append -displayof $w -- [dict get $selected accessible_text]
}
proc ::GX::MathematicalCanvas::retireLatex {w} {
    variable state
    if {![_alive $w]} return
    dict set state($w) latex {}
    _buttons $w
}
proc ::GX::MathematicalCanvas::copyLatex {w} {
    variable state
    if {![_alive $w] || ![dict get $state($w) active]} return
    clipboard clear -displayof $w
    clipboard append -displayof $w -- [dict get $state($w) latex]
}
proc ::GX::MathematicalCanvas::view {w} {
    variable state
    if {![_alive $w]} {_fail State {Formula viewport is closed}}
    set result {}
    foreach key {id epoch request view pixel_size desired_size x y active selected pending} {dict set result $key [dict get $state($w) $key]}
    return $result
}
proc ::GX::MathematicalCanvas::presentation {w {includeOccurrence 0}} {
    variable state
    if {![_alive $w] || [dict get $state($w) scene] eq {}} {_fail State {No formula presentation exists}}
    set id [dict get $state($w) selected]
    set anchor [expr {$id eq {} ? {} : [dict get $state($w) nodes $id primary_source]}]
    set result [dict create schema gxtxt.mathematics.canvas_view.v1 source_view_sha256 [dict get $state($w) source source_view_sha256] \
        pixel_size [dict get $state($w) pixel_size] x [dict get $state($w) x] y [dict get $state($w) y] selected_primary_source $anchor]
    if {$includeOccurrence} {
        # The first zero denotes the root. An empty path is an explicit deselection.
        set path {}
        if {$id ne {}} {
            while {[dict exists $state($w) parents $id]} {
                set parent [dict get $state($w) parents $id]
                lappend path [lsearch -exact [dict get $state($w) nodes $parent children] $id]
                set id $parent
            }
            lappend path 0
        }
        dict set result schema gxtxt.mathematics.canvas_view.v2
        dict set result occurrence_path [lreverse $path]
    }
    return $result
}

proc ::GX::MathematicalCanvas::authoredPresentation {w} {
    variable state
    if {![_alive $w] || [dict get $state($w) source] eq {}} {return {}}
    # Selection and scrolling act on the admitted scene immediately. Save or
    # another selection can arrive before its next idle redraw. A pending zoom
    # only contributes its new size after layout validation and native drawing.
    if {[dict get $state($w) positionEdited] && [dict get $state($w) sceneDrawn]} {
        _clamp $w
        dict set state($w) authored [presentation $w 1]
        dict set state($w) positionEdited 0
    }
    return [dict get $state($w) authored]
}

proc ::GX::MathematicalCanvas::validatePresentation {sourceDigest value} {
    set fields {schema source_view_sha256 pixel_size x y selected_primary_source}
    set version [dict get $value schema]
    if {$version eq {gxtxt.mathematics.canvas_view.v2}} {
        lappend fields occurrence_path
        set path [dict get $value occurrence_path]
        if {[llength $path]>65 || ([llength $path] && [lindex $path 0] ne {0}) ||
            (![llength $path] && [dict get $value selected_primary_source] ne {})} {_fail Input {Invalid saved occurrence path}}
        foreach index $path {
            if {![string is integer -strict $index] || $index<0 || $index>=256} {_fail Input {Invalid saved occurrence index}}
        }
    } elseif {$version ne {gxtxt.mathematics.canvas_view.v1}} {_fail Input {Unsupported formula view version}}
    _keys $value $fields
    if {[dict get $value source_view_sha256] ne $sourceDigest} {_fail Stale {Saved formula view belongs to another source}}
    if {![_finite [dict get $value pixel_size] 8 96] || ![_finite [dict get $value x] 0 16384] || ![_finite [dict get $value y] 0 16384] || [string length [dict get $value selected_primary_source]]>16384} {_fail Input {Saved formula view exceeds its profile}}
    if {[catch {dict size [dict get $value selected_primary_source]}]} {_fail Input {Invalid selected source anchor}}
}

proc ::GX::MathematicalCanvas::restorePresentation {w value} {
    variable state
    if {![_alive $w] || [dict get $state($w) source] eq {}} {_fail State {Select the formula source before restoring its view}}
    validatePresentation [dict get $state($w) source source_view_sha256] $value
    dict set state($w) authored {}
    dict set state($w) zoomEdited 0
    dict set state($w) drawZoom 0
    dict set state($w) positionEdited 0
    dict unset state($w) fitFloor
    dict set state($w) restore $value
    dict set state($w) desired_size [dict get $value pixel_size]
    _request $w
    return [requestInfo $w]
}
proc ::GX::MathematicalCanvas::colors {w foreground background} {
    variable state
    if {![_alive $w]} {_fail State {Formula viewport is closed}}
    winfo rgb $w $foreground
    winfo rgb $w $background
    dict set state($w) foreground $foreground
    dict set state($w) background $background
    $w.body.view configure -background $background -highlightcolor $foreground -highlightbackground $background
    $w.body.view.native configure -background $background
    _schedule $w
}
