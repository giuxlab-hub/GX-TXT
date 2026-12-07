# SPDX-License-Identifier: GPL-3.0-or-later
# Presentation controls project retained fit identities; they do not recalculate fits.
proc ::GX::DatasetCurveFit::_acceptedInspectIndex {w index} {
    variable state
    if {$index eq {} || $index<0 || $index>=[llength $state($w,records)]} return
    set list $w.left.viewport.content.accepted.list
    $list selection clear 0 end;$list selection set $index;$list activate $index;$list see $index
    set record [lindex $state($w,records) $index]
    set id [dict get $record fit_curve_id]
    if {[llength [info commands ::GX::DatasetCurveFit::_diagnosticSelect]]} {
        _diagnosticSelect $w accepted $id
    } else {set state($w,status) "Selected accepted fit $id; diagnostic owner is unavailable."}
    _acceptedHeadingRefresh $w
}
proc ::GX::DatasetCurveFit::_acceptedSelection {w} {
    set selected [$w.left.viewport.content.accepted.list curselection]
    if {[llength $selected]} {_acceptedInspectIndex $w [lindex $selected 0]}
}
proc ::GX::DatasetCurveFit::_acceptedPreview {w} {
    if {![llength [info commands ::GX::DatasetCurveFit::_diagnosticSelect]]} {error {Preview inspection is unavailable}}
    _diagnosticSelect $w preview
    $w.left.viewport.content.accepted.list selection clear 0 end
    _acceptedHeadingRefresh $w
}
proc ::GX::DatasetCurveFit::_acceptedHeadingRefresh {w} {
    variable state
    set text {No fit selected}
    if {[llength [info commands ::GX::DatasetCurveFit::_diagnosticRead]] && ![catch {set read [_diagnosticRead $w]}]} {
        set kind [dict get $read kind]
        if {$kind ne {none}} {
            set text [expr {$kind eq {accepted} ? "Accepted fit [dict get $read fit_id]" : {Preview fit}}]
            if {[dict exists $read title] && [dict get $read title] ne {}} {append text " — [dict get $read title]"}
            if {[dict exists $read source] && [dict get $read source] ne {}} {append text "\nSource: [dict get $read source]"}
            if {[dict exists $read report] && [dict get $read report] ne {}} {
                set report [dict get $read report]
                if {[dict exists $report model]} {append text " · Model: [dict get $report model]"}
                foreach {key label} {source_x_variable_id X source_y_variable_id Y} {if {[dict exists $report $key]} {append text " · $label: [dict get $report $key]"}}
                if {[dict exists $report source_axes]} {
                    foreach {axis label} {x X y Y} {
                        if {![dict exists $report source_axes $axis]} continue
                        set descriptor [dict get $report source_axes $axis]
                        set value [::GX::datasetPublicationV2DictDefault $descriptor display_label [::GX::datasetPublicationV2DictDefault $descriptor variable_id {}]]
                        set unit [::GX::datasetPublicationV2DictDefault $descriptor unit {}]
                        if {$value ne {}} {append text " · $label: $value";if {$unit ne {}} {append text " ($unit)"}}
                    }
                }
            }
        }
    }
    set state($w,diagnosticHeading) $text
    set button $w.left.viewport.content.accepted.preview
    if {[winfo exists $button]} {
        set available 0
        if {[llength [info commands ::GX::DatasetCurveFit::_diagnosticHasPreview]] && ![catch {_diagnosticHasPreview $w} value]} {set available [expr {!!$value}]}
        $button state [expr {$available?{!disabled}:{disabled}}]
    }
}
proc ::GX::DatasetCurveFit::_acceptedPointerMenu {w x y X Y} {
    set list $w.left.viewport.content.accepted.list
    set index [$list nearest $y];set box [$list bbox $index]
    if {$box eq {}} return
    lassign $box bx by bw bh
    if {$y<$by || $y>=$by+$bh} return
    _acceptedInspectIndex $w $index
    _acceptedMenu $w $X $Y
}
proc ::GX::DatasetCurveFit::_acceptedKeyboardMenu {w} {
    set list $w.left.viewport.content.accepted.list;set index [lindex [$list curselection] 0]
    if {$index eq {}} return
    _acceptedInspectIndex $w $index
    set box [$list bbox $index]
    if {$box eq {}} return
    lassign $box x y width height
    _acceptedMenu $w [expr {[winfo rootx $list]+$x}] [expr {[winfo rooty $list]+$y+$height}]
}
# An action owns the exact retained fit and Session from which its menu was
# built, including legacy records that lack a generated diagnostic identity.
proc ::GX::DatasetCurveFit::_acceptedTarget {w fitId} {
    variable state
    _assertSession $w
    set record [lindex $state($w,records) [_recordIndex $w $fitId]]
    set document $state($w,documentId);set revision {}
    if {$document ne {}} {
        set metadata [::GX::nativeWorkspaceMetadata $document]
        set revision [list [dict get $metadata generation] [dict get $metadata revision]]
    }
    return [dict create fit_id [dict get $record fit_curve_id] identity [_diagnosticFitIdentity $record] \
        native_id [dict get $record id] scene $state($w,scene) revision $revision \
        session $state($w,sessionToken) document $state($w,documentId) visible [dict get $record visible] \
        label_visible [_diagnosticLabelGet $w [dict get $record fit_curve_id]]]
}
proc ::GX::DatasetCurveFit::_acceptedRequire {w target} {
    variable state
    if {![winfo exists $w] || [catch {_assertSession $w}] || ![info exists state($w,scene)] || \
        $state($w,sessionToken) ne [dict get $target session] || $state($w,documentId) ne [dict get $target document] || \
        $state($w,scene) ne [dict get $target scene]} {error {The fit's Session or Workspace changed; reopen the action.}}
    set id [dict get $target fit_id]
    if {[catch {set index [_recordIndex $w $id]}]} {error {The selected fit no longer exists; reopen the action.}}
    set record [lindex $state($w,records) $index]
    if {[dict get $record fit_curve_id] ne $id || [dict get $record id] ne [dict get $target native_id] || \
        [_diagnosticFitIdentity $record] ne [dict get $target identity]} {
        error {The selected fit changed; reopen the action.}
    }
    if {[dict get $target document] ne {}} {
        set metadata [::GX::nativeWorkspaceMetadata [dict get $target document]]
        if {[list [dict get $metadata generation] [dict get $metadata revision]] ne [dict get $target revision]} {error {The fit Workspace changed; reopen the action.}}
    }
    return $index
}
proc ::GX::DatasetCurveFit::_acceptedAction {w action target} {
    variable state
    set index [_acceptedRequire $w $target]
    set id [dict get $target fit_id]
    switch -- $action {
        inspect {_acceptedInspectIndex $w $index}
        legend_context {
            _acceptedInspectIndex $w $index
            _acceptedMenu $w [dict get $target legend_x] [dict get $target legend_y]
        }
        visibility {
            if {[dict get [lindex $state($w,records) $index] visible] ne [dict get $target visible]} {error {Fit visibility changed; reopen the action.}}
            _uiFitAction $w visibility $target
        }
        label {
            if {[_diagnosticLabelGet $w $id] ne [dict get $target label_visible]} {error {Fit label visibility changed; reopen the action.}}
            _acceptedLabelToggle $w $id
        }
        csv {_uiExport $w $target}
        plot {_acceptedExportPlot $w $target}
        publish {_uiPublishAccepted $w $target}
        default {error {Unknown accepted-fit action}}
    }
}
proc ::GX::DatasetCurveFit::_acceptedMenu {w X Y} {
    variable state
    set index [lindex [$w.left.viewport.content.accepted.list curselection] 0]
    if {$index eq {}} return
    set record [lindex $state($w,records) $index];set id [dict get $record fit_curve_id]
    set target [_acceptedTarget $w $id]
    set menu $w.acceptedMenu;catch {destroy $menu};menu $menu -tearoff 0
    foreach {label action} [list {Inspect fit} inspect \
        [expr {[dict get $record visible]?{Hide fit}:{Show fit}}] visibility \
        [expr {[dict get $target label_visible]?{Hide curve label}:{Show curve label}}] label] {
        $menu add command -label $label -command [list ::GX::DatasetCurveFit::_uiSafe $w [list ::GX::DatasetCurveFit::_acceptedAction $w $action $target]]
    }
    $menu add separator
    foreach {label action} {{Export fit CSV…} csv {Export plot PNG…} plot {Publish fit as Dataset…} publish} {
        $menu add command -label $label -command [list ::GX::DatasetCurveFit::_uiSafe $w [list ::GX::DatasetCurveFit::_acceptedAction $w $action $target]]
    }
    ::GX::uiMenuPopup $menu $X $Y
}
proc ::GX::DatasetCurveFit::_acceptedLabelToggle {w id} {
    _diagnosticLabelSet $w $id [expr {![_diagnosticLabelGet $w $id]}]
    redraw $w
}
# Measure the original native text item at the unchanged physical fit point.
# Only its anchor may change; the common viewport clip remains authoritative.
proc ::GX::DatasetCurveFit::_acceptedAnnotationAnchor {w annotation} {
    variable state
    set scene $state($w,scene);set canvas $w.right.plot.canvas
    lassign [::GX::Native2D::core view $scene] width height left top right bottom
    set text [dict create position [::GX::Native2D::core device $scene [dict get $annotation point]] text [dict get $annotation text] anchor sw rotation 0 font_size [dict get $annotation font_size] color [::GX::uiFieldColorToRGBA [::GX::uiFieldColor [dict get $annotation color] 1]] annotation_id [dict get $annotation id]]
    set background [::GX::uiFieldColorComposite [::GX::uiFieldColorFromRGBA [::GX::Native2D::core background $scene]] #FFFFFF]
    set item [::GX::native2DCanvasTextDraw $canvas $text $background]
    try {
        foreach anchor {sw se nw ne w e s n center} {
            $canvas itemconfigure $item -anchor $anchor
            lassign [$canvas bbox $item] x0 y0 x1 y1
            if {$x0 >= $left+2 && $y0 >= $top+2 && $x1 <= $width-$right-2 && $y1 <= $height-$bottom-2} {return $anchor}
        }
        return {}
    } finally {$canvas delete $item}
}
# Return native annotation descriptors in physical coordinates, shared by the
# canvas painter and any native snapshot/export consumer.
proc ::GX::DatasetCurveFit::_acceptedAnnotationDescriptors {w {strict 0}} {
    variable state
    if {![llength [info commands ::GX::DatasetCurveFit::_diagnosticLabelGet]]} {return {}}
    set result {};set omitted 0;lassign $state($w,bounds) xmin xmax ymin ymax
    set ordinal 0;set total [llength $state($w,records)]
    foreach record $state($w,records) {
        incr ordinal
        set id [dict get $record fit_curve_id]
        if {![dict get $record visible] || ![_diagnosticLabelGet $w $id]} continue
        set points [dict get $record points];set candidates {}
        foreach point $points {lassign $point x y;if {$x >= $xmin && $x <= $xmax && $y >= $ymin && $y <= $ymax} {lappend candidates $point}}
        if {![llength $candidates]} continue
        set label [dict get $record label]
        while {[string bytelength $label]>256} {set label [string range $label 0 end-1]}
        set annotation [dict create id $id point [lindex $candidates [expr {min([llength $candidates]-1,int($ordinal*double([llength $candidates])/($total+1)))}]] text $label anchor sw font_size 12 color [_rgbHex [dict get $record color]]]
        set anchor [_acceptedAnnotationAnchor $w $annotation]
        if {$anchor eq {}} {incr omitted;continue}
        dict set annotation anchor $anchor
        lappend result $annotation
    }
    set state($w,labelPlacementOmitted) $omitted
    if {$strict && $omitted} {error {A curve label does not fit this export viewport. Enlarge the plot or hide its label before exporting.}}
    return $result
}
proc ::GX::DatasetCurveFit::_acceptedDrawLabels {w canvas background} {
    variable state
    foreach annotation [_acceptedAnnotationDescriptors $w] {
        set text [dict create position [::GX::Native2D::core device $state($w,scene) [dict get $annotation point]] text [dict get $annotation text] anchor [dict get $annotation anchor] rotation 0 font_size 12 color [::GX::uiFieldColorToRGBA [::GX::uiFieldColor [dict get $annotation color] 1]] annotation_id [dict get $annotation id]]
        set item [::GX::native2DCanvasTextDraw $canvas $text $background]
        lassign [$canvas bbox $item] x0 y0 x1 y1
        # Knock out only the text extent; retain every plotted point outside it.
        set plate [$canvas create rectangle [expr {$x0-1}] [expr {$y0-1}] [expr {$x1+1}] [expr {$y1+1}] -fill [dict get $background rgb] -outline {} -tags [list accepted_label_background accepted_label_background_[dict get $annotation id]]]
        $canvas lower $plate $item
    }
    set notice {A curve label does not fit this viewport. Enlarge the plot or hide its label.}
    if {[info exists state($w,labelPlacementOmitted)] && $state($w,labelPlacementOmitted)} {
        set state($w,status) $notice
    } elseif {[info exists state($w,status)] && $state($w,status) eq $notice} {
        set state($w,status) {Curve labels fit in the current viewport.}
    }
}

# The original export computes its own native view. Qualify label placement at
# that same scale, then restore the live view before returning to the caller.
proc ::GX::DatasetCurveFit::_acceptedExportAnnotations {w width height} {
    variable state
    set scene $state($w,scene);set saved [::GX::Native2D::core view_state $scene]
    try {
        ::GX::Native2D::core view $scene [::GX::Native2D::core preview_view $scene 0 $width $height .03]
        return [_acceptedAnnotationDescriptors $w 1]
    } finally {::GX::Native2D::core view_state $scene $saved}
}

proc ::GX::DatasetCurveFit::_acceptedExportPlot {w {target {}}} {
    variable state
    if {$target eq {}} {
        set index [lindex [$w.left.viewport.content.accepted.list curselection] 0]
        if {$index eq {}} {error {Select an accepted fit first}}
        set target [_acceptedTarget $w [dict get [lindex $state($w,records) $index] fit_curve_id]]
    }
    _acceptedRequire $w $target
    set path [::GX::workspaceSaveFile export_dir -parent $w -title {Export fit plot PNG} -defaultextension .png -filetypes {{{PNG image} {.png}}}]
    if {$path eq {}} return
    _acceptedRequire $w $target
    set canvas $w.right.plot.canvas
    set width [winfo width $canvas];set height [winfo height $canvas]
    if {$width<120 || $height<160} {error {Enlarge the fit plot before exporting}}
    set result [::GX::native2DCanvasPreview $state($w,scene) {} current [dict create width $width height $height output_file $path output_format png annotations 1 annotation_background 1 annotation_definitions [_acceptedExportAnnotations $w $width $height]]]
    set state($w,status) "Exported plot: [dict get $result path]"
}

# A real Plot legend uses CORE chrome and exact native-object hit regions.
# It never changes the scientific canvas camera or its mouse bindings.
proc ::GX::DatasetCurveFit::_acceptedLegendBounds {w} {
    variable state
    return [lrange [::GX::Native2D::core view $state($w,scene)] 0 5]
}
proc ::GX::DatasetCurveFit::_acceptedLegendRetire {w} {
    variable state
    unset -nocomplain state($w,legendRows) state($w,legendTargets)
    set host $w.right.plot.canvas
    if {[info exists ::GX::ViewportHost::hosts] && [dict exists $::GX::ViewportHost::hosts $host panels fit_legend]} {
        ::GX::native2DViewportPanelShow $host fit_legend 0
    }
}
proc ::GX::DatasetCurveFit::_acceptedLegendDraw {w} {
    variable state
    set host $w.right.plot.canvas
    _acceptedLegendRetire $w
    if {![winfo exists $host] || ![info exists state($w,records)] || ![llength $state($w,records)]} return
    if {[info exists state($w,loading)] && $state($w,loading)} return
    if {[catch {
        set rows {};set targets {};set ids [::GX::Native2D::core ids $state($w,scene)]
        foreach record $state($w,records) {
            set target [_acceptedTarget $w [dict get $record fit_curve_id]]
            set native [dict get $target native_id]
            if {$native ni $ids || [dict exists $targets $native]} {error {Accepted fit legend has an unavailable or ambiguous native identity; reopen the Workspace.}}
            dict set targets $native $target
            lappend rows [dict create target $target label [dict get $record label] color [_rgbHex [dict get $record color]] visible [dict get $record visible]]
        }
    } message]} {
        set state($w,status) "Fit legend unavailable: $message"
        return
    }
    set state($w,legendRows) $rows;set state($w,legendTargets) $targets
    if {![dict exists $::GX::ViewportHost::hosts $host]} {
        ::GX::native2DViewportHostCreate $w.right.plot $host {} {} [dict create presentation_bounds [list ::GX::DatasetCurveFit::_acceptedLegendBounds $w]]
    }
    if {![dict exists $::GX::ViewportHost::hosts $host panels fit_legend]} {
        set body [::GX::native2DViewportPanelCreate $host fit_legend {Fit legend} top-left {scroll 1 priority 0 max_width 300 max_height 320}]
        ttk::label $body.summary -anchor w;pack $body.summary -fill x -padx 4 -pady 2
        ttk::frame $body.rows;pack $body.rows -fill x
    } else {
        set body [::GX::native2DViewportPanelWidget $host fit_legend].body.scroll.content
    }
    set panel [::GX::native2DViewportPanelWidget $host fit_legend]
    $body.summary configure -text "[llength $rows] accepted fits — click to inspect"
    set index 0
    foreach row $rows {
        set canvas $body.rows.row$index
        if {![winfo exists $canvas]} {
            canvas $canvas -width 260 -height 24 -highlightthickness 0 -takefocus 1
            pack $canvas -fill x
            bind $canvas <Configure> [list ::GX::DatasetCurveFit::_acceptedLegendRowPaint $w $canvas $index]
            bind $canvas <Button-1> [list ::GX::DatasetCurveFit::_acceptedLegendEvent $w $canvas %x %y inspect %X %Y]
            bind $canvas <Button-3> [list ::GX::DatasetCurveFit::_acceptedLegendEvent $w $canvas %x %y legend_context %X %Y]
            foreach event {<Return> <space>} {bind $canvas $event [list ::GX::DatasetCurveFit::_acceptedLegendKey $w $index 0 inspect]}
            foreach event {<Key-Menu> <Shift-F10>} {bind $canvas $event [list ::GX::DatasetCurveFit::_acceptedLegendKey $w $index 0 legend_context]}
            bind $canvas <Up> [list ::GX::DatasetCurveFit::_acceptedLegendKey $w $index -1 inspect]
            bind $canvas <Down> [list ::GX::DatasetCurveFit::_acceptedLegendKey $w $index 1 inspect]
        }
        _acceptedLegendRowPaint $w $canvas $index
        incr index
    }
    foreach child [winfo children $body.rows] {
        if {[scan [winfo name $child] row%d ordinal]==1 && $ordinal>=$index} {destroy $child}
    }
    _acceptedLegendSize $w
}
proc ::GX::DatasetCurveFit::_acceptedLegendSize {w} {
    variable state
    set host $w.right.plot.canvas
    if {![info exists state($w,legendRows)] || ![dict exists $::GX::ViewportHost::hosts $host panels fit_legend]} return
    set panel [::GX::native2DViewportPanelWidget $host fit_legend];set body $panel.body.scroll.content
    set height [winfo reqheight $body.summary]
    for {set i 0} {$i<min(10,[llength $state($w,legendRows)])} {incr i} {
        set row $body.rows.row$i
        if {[winfo exists $row]} {incr height [expr {int([$row cget -height])}]}
    }
    $panel.body.scroll configure -width 280 -height [expr {$height+8}]
    ::GX::native2DViewportPanelShow $host fit_legend 1
}
proc ::GX::DatasetCurveFit::_acceptedLegendRowPaint {w canvas index} {
    variable state
    if {![winfo exists $canvas] || ![info exists state($w,legendRows)] || $index>=[llength $state($w,legendRows)]} return
    set row [lindex $state($w,legendRows) $index];set native [dict get $row target native_id]
    set color [ttk::style lookup TFrame -background]
    if {$color eq {}} {set color [$canvas cget -background]}
    set background [::GX::uiFieldColor $color 1]
    $canvas configure -background [dict get $background rgb]
    $canvas delete all
    set label [dict get $row label]
    if {![dict get $row visible]} {append label { (hidden)}}
    set width [expr {max(40,[winfo width $canvas]-48)}]
    set text [dict create object_id $native position {42 4} text $label anchor nw rotation 0 font_size 12 wrap_width $width color [::GX::uiFieldColorToRGBA [::GX::uiFieldColorReadableText $background]]]
    set item [::GX::native2DCanvasTextDraw $canvas $text $background]
    lassign [$canvas bbox $item] x0 y0 x1 y1
    set height [expr {max(24,$y1+4)}]
    set options [list -fill [dict get $row color] -width 3 -tags [list legend_swatch native_legend legend_object_$native]]
    if {![dict get $row visible]} {lappend options -dash {4 3}}
    $canvas create line 8 [expr {$height/2.0}] 33 [expr {$height/2.0}] {*}$options
    if {[$canvas cget -height]!=$height} {$canvas configure -height $height;_acceptedLegendSize $w}
}
proc ::GX::DatasetCurveFit::_acceptedLegendEvent {w canvas x y action X Y} {
    variable state
    if {![winfo exists $canvas] || ![info exists state($w,legendTargets)] || ([info exists state($w,loading)] && $state($w,loading))} return
    set hit [::GX::native2DLegendHit $canvas $x $y]
    if {![dict get $hit hit]} return
    set native [dict get $hit object_id]
    if {![dict exists $state($w,legendTargets) $native]} return
    set target [dict get $state($w,legendTargets) $native]
    if {$action eq {legend_context}} {dict set target legend_x $X;dict set target legend_y $Y}
    focus $canvas
    _uiSafe $w [list ::GX::DatasetCurveFit::_acceptedAction $w $action $target]
    if {[winfo exists $w.right.plot.canvas] && [info exists state($w,records)]} {_acceptedLegendDraw $w}
}
proc ::GX::DatasetCurveFit::_acceptedLegendKey {w index delta action} {
    variable state
    if {![info exists state($w,legendRows)] || ![llength $state($w,legendRows)]} return
    set index [expr {max(0,min([llength $state($w,legendRows)]-1,$index+$delta))}]
    set host $w.right.plot.canvas;set panel [::GX::native2DViewportPanelWidget $host fit_legend]
    set canvas $panel.body.scroll.content.rows.row$index
    if {![winfo exists $canvas]} return
    set native [dict get [lindex $state($w,legendRows) $index] target native_id]
    set box [$canvas bbox legend_object_$native]
    if {[llength $box]!=4} return
    lassign $box x0 y0 x1 y1
    _acceptedLegendEvent $w $canvas [expr {($x0+$x1)/2.0}] [expr {($y0+$y1)/2.0}] $action [winfo rootx $canvas] [expr {[winfo rooty $canvas]+[winfo height $canvas]}]
}
