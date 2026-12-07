# Script Bridge operation policy: native3d_compact_preview_v1.script_bridge_policy.json (exact operation scope; no runtime registration).
# SPDX-License-Identifier: GPL-3.0-or-later
# Shared extension of the existing read-only Dataset host, worker and RAM frame.
# Two embedded owners at most; one retained source per owner. No Documents.
namespace eval ::GX::Native3DPreview {variable hosts {};variable serial 0;variable iconAfter {};variable iconRootHook 0}
proc ::GX::native3DPreviewLayer {} {
    return [dict create kind surface source_mode artifact format vtp visible 1 opacity 1 colormap viridis scalar_range {} scalar_array {} vector_array {} radius_array {} opacity_array {} color_array {} sphere_glyphs 0 tube_radius 0 isovalues {} volume_transfer {} volume_sample_distance .05 layer_order 0 representation surface base_color {0.0;0.447;0.741} line_width 1 point_size 4 backface_culling 0 scalar_coloring 0 local_transform {}]
}
proc ::GX::native3DPreviewAcquire {parent id key check prepare {options {}}} {
    variable ::GX::Native3DPreview::hosts
    variable ::GX::DatasetViewer::state
    if {[dict exists $hosts $parent]} {
        set w [dict get $hosts $parent]
        if {[info exists state($w,id)] && $state($w,sourceKey) eq $key && ![catch {datasetViewerCheck $w}]} {
            set state($w,active) 1
            if {[dict exists $options controls_visible]} {native3DPreviewSetControls $w [dict get $options controls_visible]}
            native3DPreviewShow $w
            incr state($w,warmReturns)
            return $w
        }
        datasetViewerClose $w
    }
    if {[dict size $hosts]>=2} {datasetViewerClose [dict get $hosts [lindex [dict keys $hosts] 0]]}
    catch {destroy $parent.native3dError}
    set canvas $parent.native3d
    if {![winfo exists $canvas]} {canvas $canvas -background white -highlightthickness 0}
    set w [meshDatasetViewerOpen $id {} [dict create compactCanvas $canvas sourceKey $key sourceCheck $check active 1 geometryBuilds 0 warmReturns 0 caption {Preparing interactive preview…} toolsY [datasetPublicationV2DictDefault $options tools_y 8]]]
    set state($w,sourceScientificIdentity) [datasetViewerScientificIdentity $id]
    dict set hosts $parent $w
    set state($w,embeddedCanvas) $canvas;set state($w,hostParent) $parent
    set state($w,controlsVisible) [datasetPublicationV2DictDefault $options controls_visible 1]
    if {[dict exists $options prepared_scene]} {set state($w,preparedScene) [dict get $options prepared_scene]}
    set state($w,started) [clock milliseconds]
    native3DPreviewControls $w
    native3DPreviewShow $w
    if {[catch {uplevel #0 [list {*}$prepare $w]} message]} {native3DPreviewFailure $w $message}
    return $w
}
proc ::GX::native3DPreviewControls {w} {
    variable ::GX::DatasetViewer::state
    set c $state($w,compactCanvas)
    catch {destroy $c.tools}
    ttk::frame $c.tools
    foreach {name glyph row col action tip} {
        ccw ↶ 0 0 ccw {Roll counterclockwise}
        up ▲ 0 1 up {Rotate upward}
        cw ↷ 0 2 cw {Roll clockwise}
        left ◀ 1 0 left {Rotate left}
        reset ■ 1 1 reset {Restore original camera, roll and projection}
        right ▶ 1 2 right {Rotate right}
        down ▼ 2 1 down {Rotate downward}
    } {
        ttk::button $c.tools.$name -text $glyph -width 3 -command [list ::GX::native3DPreviewCamera $w $action]
        grid $c.tools.$name -row $row -column $col -padx 1 -pady 1
        native2DViewportTooltip $c.tools.$name $tip
    }
    ttk::button $c.tools.axes -text ▦ -width 3 -command [list ::GX::native3DPreviewAxes $w]
    grid $c.tools.axes -row 2 -column 0 -padx 1 -pady 1
    native2DViewportTooltip $c.tools.axes {Show / Hide Scientific Axes & Grid}
    ttk::button $c.tools.exit -text ✕ -width 3 -command [list ::GX::native3DPreviewExit $w]
    grid $c.tools.exit -row 2 -column 2 -padx 1 -pady 1
    native2DViewportTooltip $c.tools.exit {Exit / Close interactive view}
    ttk::button $c.tools.fit -text Fit -command [list ::GX::native3DPreviewCamera $w fit]
    grid $c.tools.fit -row 3 -column 0 -columnspan 3 -sticky ew -padx 1 -pady 1
    native2DViewportTooltip $c.tools.fit {Fit the complete source geometry in the current view}
    if {![info exists state($w,scientificFigure)]} {$c.tools.axes configure -state disabled}
    bind $c <ButtonPress-1> [list ::GX::meshDatasetDrag $w start orbit %x %y]
    bind $c <B1-Motion> [list ::GX::meshDatasetDrag $w move orbit %x %y]
    bind $c <ButtonPress-2> [list ::GX::meshDatasetDrag $w start pan %x %y]
    bind $c <B2-Motion> [list ::GX::meshDatasetDrag $w move pan %x %y]
    bind $c <Button-4> [list ::GX::meshDatasetNavigate $w zoom 1 0]
    bind $c <Button-5> [list ::GX::meshDatasetNavigate $w zoom -1 0]
    bind $c <Double-1> [list ::GX::native3DPreviewEnlarge $w]
    native3DPreviewSetControls $w $state($w,controlsVisible)
    bind $c <Map> [list ::GX::native3DPreviewMap $w]
    bind $c <Configure> [list ::GX::native3DPreviewResize $w]
    bind $c <Destroy> [list ::GX::native3DPreviewDestroyed $w %W]
}
proc ::GX::native3DPreviewSetControls {w visible} {
    variable ::GX::DatasetViewer::state
    datasetViewerCheck $w
    if {![string is boolean -strict $visible]} {error {Camera control visibility must be boolean}}
    set state($w,controlsVisible) [expr {!!$visible}]
    set c $state($w,compactCanvas)
    if {$state($w,controlsVisible)} {place $c.tools -relx 1 -x -8 -y $state($w,toolsY) -anchor ne} else {place forget $c.tools}
}
proc ::GX::native3DPreviewShow {w} {
    variable ::GX::DatasetViewer::state
    set c $state($w,compactCanvas)
    if {[info exists state($w,largeWindow)]} {raise $state($w,largeWindow);return}
    place $c -relwidth 1 -relheight 1
    if {[info exists state($w,hostParent)] && [winfo exists $state($w,hostParent).interactive]} {place forget $state($w,hostParent).interactive}
    raise $c;raise $c.tools
    native3DPreviewDisplay $w
}
proc ::GX::native3DPreviewMap {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,id)] || !$state($w,active)} return
    if {[catch {datasetViewerCheck $w} message]} {native3DPreviewFailure $w $message;return}
    native3DPreviewDisplay $w
    if {$state($w,ready) && $state($w,image) eq {}} {meshDatasetRender $w}
}
proc ::GX::native3DPreviewResize {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,id)] || !$state($w,active) || !$state($w,ready)} return
    set c $state($w,compactCanvas)
    set size [list [expr {max(320,min(4096,[winfo width $c]))}] [expr {max(240,min(4096,[winfo height $c]))}]]
    if {[info exists state($w,previewRenderSize)] && $size eq $state($w,previewRenderSize)} return
    if {[info exists state($w,drawJob)]} {after cancel $state($w,drawJob)}
    set state($w,drawJob) [after 150 [list ::GX::meshDatasetRender $w]]
}
proc ::GX::native3DPreviewDisplay {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,id)]} return
    set c $state($w,compactCanvas)
    if {![winfo exists $c]} return
    if {[llength [info commands ::GX::datasetPreviewLiveRefreshStatus]]} {datasetPreviewLiveRefreshStatus}
    $c delete all
    if {$state($w,image) ne {}} {$c create image 0 0 -anchor nw -image $state($w,image);set state($w,frameReadyMs) [expr {[clock milliseconds]-$state($w,started)}]}
    if {[info exists state($w,scientificFigure)]} {raise $c.tools;return}
    $c create text 8 8 -anchor nw -text $state($w,caption) -width [expr {max(140,[winfo width $c]-150)}] -fill #202020 -tags caption
    if {[info exists state($w,colorbar)] && [dict get $state($w,colorbar) visible]} {
        set bar $state($w,colorbar);set colors [dict get $bar palette]
        set height [expr {max(40,min(180,[winfo height $c]-210))}];set x [expr {[winfo width $c]-76}];set y [expr {[winfo height $c]-$height-30}]
        set n [llength $colors];set i 0
        foreach color $colors {
            set top [expr {$y+$height*(1.0-($i+1.0)/$n)}];set bottom [expr {$y+$height*(1.0-$i/double($n))}]
            $c create rectangle $x $top [expr {$x+14}] $bottom -fill $color -outline {};incr i
        }
        lassign [dict get $bar range] lo hi
        $c create text [expr {$x+18}] $y -anchor nw -text [format %.5g $hi]
        $c create text [expr {$x+18}] [expr {$y+$height}] -anchor sw -text [format %.5g $lo]
        $c create text [expr {$x+14}] [expr {$y+$height+8}] -anchor n -text [dict get $bar label] -width 140
    }
    raise $c.tools
}
proc ::GX::native3DPreviewCamera {w action} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,initialCamera)]} return
    switch $action {
        left {meshDatasetNavigate $w orbit -24 0}
        right {meshDatasetNavigate $w orbit 24 0}
        up {meshDatasetNavigate $w orbit 0 -24}
        down {meshDatasetNavigate $w orbit 0 24}
        cw {meshDatasetNavigate $w roll 24 0}
        ccw {meshDatasetNavigate $w roll -24 0}
        fit {meshDatasetPreset $w fit_scene}
        reset {meshDatasetRequest $w [list camera $state($w,initialCamera) [file join $state($w,temp) render.png]]}
    }
}
proc ::GX::native3DPreviewExit {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,id)]} return
    if {[info exists state($w,largeWindow)]} {native3DPreviewLargeClose $w;return}
    set state($w,active) 0
    place forget $state($w,compactCanvas)
    native3DPreviewXYZRestoreTab $w
    # An in-flight preparation is cancelled; completed frames/scenes are retained.
    if {![info exists state($w,initialCamera)]} {datasetViewerClose $w}
    native3DPreviewPlotIcon
    if {[llength [info commands ::GX::datasetPreviewLiveRefreshStatus]]} {datasetPreviewLiveRefreshStatus}
}
proc ::GX::native3DPreviewClosed {w} {
    variable ::GX::Native3DPreview::hosts
    variable ::GX::DatasetViewer::state
    native3DPreviewXYZRestoreTab $w
    if {[info exists state($w,largeWindow)]} {set large $state($w,largeWindow);unset state($w,largeWindow);catch {destroy $large}}
    if {[info exists state($w,exportDialog)]} {catch {destroy $state($w,exportDialog)}}
    set c $state($w,compactCanvas)
    if {[info exists state($w,embeddedCanvas)]} {set c $state($w,embeddedCanvas)}
    if {[winfo exists $c]} {place forget $c;catch {destroy $c.tools};$c delete all}
    if {[info exists state($w,hostParent)]} {native3DPreviewIconSchedule}
    dict for {parent host} $hosts {if {$host eq $w} {dict unset hosts $parent}}
    if {[llength [info commands ::GX::datasetPreviewLiveRefreshStatus]]} {datasetPreviewLiveRefreshStatus}
}
proc ::GX::native3DPreviewRelease {parent} {
    variable ::GX::Native3DPreview::hosts
    if {[dict exists $hosts $parent]} {datasetViewerClose [dict get $hosts $parent]}
}
proc ::GX::native3DPreviewFailure {w message} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,id)]} return
    set c $state($w,compactCanvas);set parent [winfo parent $c]
    datasetViewerClose $w
    native3DPreviewDiagnostic $parent $message
}
proc ::GX::native3DPreviewDiagnostic {parent message} {
    if {$parent eq {.top.nb.preview.live.panes.plot} && [winfo exists $parent]} {
        variable ::GX::Native3DPreview::xyzDiagnostic
        set notebook [winfo parent $parent]
        set selected [$notebook select]
        if {$selected ne {}} {set parent $selected}
        native3DPreviewXYZClearDiagnostic
        set xyzDiagnostic [list $parent.native3dError $message]
    }
    if {[winfo exists $parent]} {
        catch {destroy $parent.native3dError}
        ttk::label $parent.native3dError -text "Interactive preview unavailable: $message" -wraplength 650
        place $parent.native3dError -x 8 -y 8
        # Follow the existing preview parent when the main window is resized.
        set tag GXNative3DPreviewDiagnostic
        if {$tag ni [bindtags $parent]} {bindtags $parent [linsert [bindtags $parent] end $tag]}
        bind $tag <Configure> {::GX::native3DPreviewDiagnosticWrap %W}
        native3DPreviewDiagnosticWrap $parent
    }
    setStatus "Native3D preview: $message" 100
}
proc ::GX::native3DPreviewDiagnosticWrap {parent} {
    if {![winfo exists $parent.native3dError]} return
    set width [winfo width $parent]
    if {$width > 16} {
        $parent.native3dError configure -wraplength [expr {min(650,$width-16)}]
    }
}
proc ::GX::native3DPreviewDestroyed {w widget} {
    variable ::GX::DatasetViewer::state
    if {[info exists state($w,embeddedCanvas)] && $state($w,embeddedCanvas) eq $widget} {datasetViewerClose $w}
}
proc ::GX::native3DPreviewPrepared {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,preparePipe)]} return
    set pipe $state($w,preparePipe)
    while {[gets $pipe line]>=0} {append state($w,prepareLog) "$line\n"}
    if {![eof $pipe]} return
    fileevent $pipe readable {}
    unset state($w,preparePipe)
    if {[catch {close $pipe} message] || ![file isfile [file join $state($w,temp) scene.tcldict]]} {
        native3DPreviewFailure $w "Scientific scene export failed: $state($w,prepareLog) $message";return
    }
    if {[catch {
        datasetViewerCheck $w
        ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
        if {[info exists state($w,preparedScene)]} {
            set descriptor [uplevel #0 [list {*}$state($w,preparedScene) $state($w,temp)]]
        } else {
            set descriptor [::GX::PlotDatasetAPIv4::consultationScene [dict get $state($w,sourceInfo) plot_ref] $state($w,plotV4SourceKey) $state($w,temp)]
        }
        set state($w,plotV4Receipt) [dict create renderer_owner [dict get $descriptor renderer_owner] source_key [dict get $descriptor source_key] source_info [dict get $descriptor source_info]]
        set state($w,compactLayers) [dict get $descriptor layers]
        set state($w,view) [dict merge [viewerSceneDefaults] [dict get $descriptor view]]
        set state($w,caption) [dict get $descriptor caption]
        if {[info exists state($w,sourceInfo)] && [datasetPublicationV2DictDefault $state($w,sourceInfo) draft 0]} {
            append state($w,caption) "\nDataset: $state($w,id) · Unpublished Plot draft"
        } elseif {[info exists state($w,sourceInfo)] && [dict exists $state($w,sourceInfo) plot_ref]} {
            set ref [dict get $state($w,sourceInfo) plot_ref]
            set variant [dict get $ref variant_id];if {$variant eq {}} {set variant base}
            append state($w,caption) "\nDataset: $state($w,id) · Graph: [dict get $ref module_id] / [dict get $ref graph_id] · Variant: $variant"
        }
        if {[dict exists $descriptor scientific_figure]} {set state($w,scientificFigure) [dict get $descriptor scientific_figure];set state($w,presentation) [dict get $descriptor presentation];$state($w,compactCanvas).tools.axes configure -state normal}
        if {[dict exists $descriptor colorbar]} {set state($w,colorbar) [dict get $descriptor colorbar]}
        meshDatasetWorkerStart $w
    } message]} {native3DPreviewFailure $w $message}
}
proc ::GX::native3DPreviewPlotKey {ref} {
    ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    return [dict get [::GX::PlotDatasetAPIv4::consultationSource $ref] source_key]
}
proc ::GX::native3DPreviewPlotPrepare {ref w} {
    variable ::GX::DatasetViewer::state
    ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    set resolved [::GX::PlotDatasetAPIv4::consultationSource $ref]
    set state($w,sourceInfo) [dict get $resolved source_info]
    set state($w,plotV4SourceKey) [dict get $resolved source_key]
    set state($w,plotV4SourceReceipt) $resolved
    set command [::GX::PlotDatasetAPIv4::consultationExportCommand $ref $state($w,temp)]
    set state($w,prepareLog) {}
    # Original trusted Plot preparation inherits the process's OS allowance.
    if {[auto_execok setsid] ne {}} {set command [concat [list [auto_execok setsid]] $command];set state($w,prepareGroup) 1}
    set state($w,preparePipe) [open [concat [list |] $command [list 2>@1]] r]
    fconfigure $state($w,preparePipe) -blocking 0 -buffering line
    fileevent $state($w,preparePipe) readable [list ::GX::native3DPreviewPrepared $w]
}
proc ::GX::native3DPreviewPlotActivate {} {
    if {[catch {
        set ref [graphResourceRefForPath [currentGraphPath]]
        ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
        set resolved [::GX::PlotDatasetAPIv4::consultationSource $ref]
        set info [dict get $resolved source_info]
        set key [native3DPreviewPlotKey $ref]
        native3DPreviewAcquire .top.nb.graphs.preview.img [dict get $info source_dataset_id] $key [list ::GX::native3DPreviewPlotKey $ref] [list ::GX::native3DPreviewPlotPrepare $ref]
    } message]} {native3DPreviewDiagnostic .top.nb.graphs.preview.img $message}
}
proc ::GX::native3DPreviewPlotSelection {} {
    variable ::GX::Native3DPreview::hosts
    set parent .top.nb.graphs.preview.img
    native3DPreviewPlotIcon
    if {![dict exists $hosts $parent]} return
    set w [dict get $hosts $parent]
    variable ::GX::DatasetViewer::state
    if {[catch {set ref [graphResourceRefForPath [currentGraphPath]]}] || $ref ne [lindex $state($w,sourceCheck) 1]} {native3DPreviewRelease $parent}
}
proc ::GX::native3DPreviewXYZKey {id axes} {
    set selectors {}
    foreach axis {x y z} {if {[info exists ::GX::ui(previewMap,$axis)]} {lappend selectors $::GX::ui(previewMap,$axis)}}
    set sourceStamp [scientificDatasetCoordinateSourceStamp [datasetViewerStamp $id [datasetResolvePath $::GX::currentSession $id]]]
    set predicates [scientificDatasetFilterSelectionPredicates $::GX::ui(previewMap,dimensions) $::GX::ui(previewMap,filters)]
    # Independent 2D grouping/order do not alter unfiltered XYZ geometry.
    # Meaningful row predicates still retire that unfiltered presentation;
    # activation explains the unsupported filtered-XYZ request explicitly.
    return [list $selectors [interactiveDocumentSessionToken] $sourceStamp [datasetViewerScientificIdentity $id] $axes $predicates]
}
proc ::GX::native3DPreviewXYZParent {id} {
    # The retained Preview owns a separate Plot pane. Its Source image Text
    # remains available, but it may be hidden when XYZ is requested.
    set parent .top.nb.preview.txt
    set plot .top.nb.preview.live.panes.plot
    if {[winfo exists $plot] && [info exists ::GX::PreviewLive::active] &&
        [dict exists $::GX::PreviewLive::active id] && [dict exists $::GX::PreviewLive::active token] &&
        [dict get $::GX::PreviewLive::active id] eq $id &&
        [dict get $::GX::PreviewLive::active token] eq [interactiveDocumentSessionToken]} {
        set parent $plot
    }
    return $parent
}
proc ::GX::native3DPreviewXYZClearDiagnostic {} {
    variable ::GX::Native3DPreview::xyzDiagnostic
    if {![info exists xyzDiagnostic]} return
    lassign $xyzDiagnostic label message
    unset xyzDiagnostic
    if {[winfo exists $label] && [$label cget -text] eq "Interactive preview unavailable: $message"} {
        destroy $label
    }
    if {[info exists ::GX::ui(status)] && $::GX::ui(status) eq "Native3D preview: $message"} {
        setStatus {}
    }
}
proc ::GX::native3DPreviewXYZSelectTab {w plot} {
    variable ::GX::DatasetViewer::state
    set notebook [winfo parent $plot]
    if {![info exists state($w,xyzTab)]} {
        set previous [$notebook select]
        set original absent
        if {$plot in [$notebook tabs]} {set original [$notebook tab $plot -state]}
        set state($w,xyzTab) [list $plot $original $previous]
    }
    $notebook add $plot -text Plot -state normal
    $notebook select $plot
}
proc ::GX::native3DPreviewXYZRestoreTab {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,xyzTab)]} return
    lassign $state($w,xyzTab) plot original previous
    unset state($w,xyzTab)
    if {![winfo exists $plot]} return
    set notebook [winfo parent $plot]
    if {$plot ni [$notebook tabs]} return
    if {[$notebook select] eq $plot && $previous ne $plot &&
        $previous in [$notebook tabs] && [$notebook tab $previous -state] eq {normal}} {
        $notebook select $previous
    }
    switch -- $original {
        absent   {$notebook forget $plot}
        hidden   {$notebook hide $plot}
        disabled {$notebook tab $plot -state disabled}
    }
}
proc ::GX::native3DPreviewXYZActivate {} {
    set parent .top.nb.preview.txt
    if {[catch {
        lassign [datasetInspectionParseChoice $::GX::variableDatasetChoice] mode id
        if {$mode ne "imported"} {error {Activate a canonical numerical Dataset.}}
        set parent [native3DPreviewXYZParent $id]
        set axes [list $::GX::ui(previewMap,x) $::GX::ui(previewMap,y) $::GX::ui(previewMap,z)]
        if {{} in $axes || [llength [lsort -unique $axes]]!=3} {error {Select three explicit, distinct canonical X/Y/Z variable IDs.}}
        set predicates [scientificDatasetFilterSelectionPredicates $::GX::ui(previewMap,dimensions) $::GX::ui(previewMap,filters)]
        if {[llength $predicates]} {error {3D XYZ displays the unfiltered Dataset. Clear the configured row predicates first; 2D series grouping and row order do not affect 3D XYZ.}}
        # XYZ activation owns the current mapping. Keep the last static 2D
        # content intact; an explicit 2D Render remains its generation action.
        # Source changes still invalidate through the common stamp/watch.
        set ::GX::ui(previewSignature) [datasetPreviewCacheSignature]
        set key [native3DPreviewXYZKey $id $axes]
        set w [native3DPreviewAcquire $parent $id $key [list ::GX::native3DPreviewXYZKey $id $axes] [list ::GX::native3DPreviewXYZPrepare $id $axes] [dict create tools_y 50]]
        # Synchronous preparation can close the host and report a scientific refusal.
        variable ::GX::Native3DPreview::hosts
        if {[dict exists $hosts $parent] && [dict get $hosts $parent] eq $w &&
            $parent eq {.top.nb.preview.live.panes.plot}} {
            native3DPreviewXYZSelectTab $w $parent
            native3DPreviewXYZClearDiagnostic
        }
        if {[llength [info commands ::GX::datasetPreviewLiveRefreshStatus]]} {datasetPreviewLiveRefreshStatus}
    } message]} {native3DPreviewDiagnostic $parent $message}
}
proc ::GX::native3DPreviewXYZStatus {parent id} {
    variable ::GX::Native3DPreview::hosts
    variable ::GX::DatasetViewer::state
    if {![dict exists $hosts $parent]} {return {}}
    set w [dict get $hosts $parent]
    if {![info exists state($w,xyzAxes)] || ![info exists state($w,active)] || !$state($w,active) ||
        ![info exists state($w,id)] || $state($w,id) ne $id} {return {}}
    if {[catch {datasetViewerCheck $w}]} {return {Previous 3D XYZ render — source or XYZ mapping changed; select 3D XYZ to refresh}}
    if {!$state($w,ready) || $state($w,image) eq {}} {return {Preparing source-verified 3D XYZ}}
    if {$state($w,busy)} {return {3D XYZ — source verified; updating view}}
    return {3D XYZ — source verified; 2D Render applies separately}
}
proc ::GX::native3DPreviewXYZPrepare {id axes w} {
    ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    return [::GX::PlotDatasetAPIv4::xyzConsultationPrepare $id $axes $w]
}
proc ::GX::native3DPreviewXYZChunk {w} {
    ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    return [::GX::PlotDatasetAPIv4::xyzConsultationChunk $w]
}
# Compatibility entry point; the public Plot v4 owner now constructs scientific
# coordinate presentation from the same canonical context and source triples.
proc ::GX::native3DPreviewXYZPresentation {context axes canonicalPoints} {
    ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    return [::GX::PlotDatasetAPIv4::xyzCoordinatePresentation $context $axes $canonicalPoints]
}

# Same shared host/worker/source; an enlarged viewport never prepares another scene.
proc ::GX::native3DPreviewIconRootDestroyed {actual} {
    if {$actual ne {.}} return
    variable ::GX::Native3DPreview::iconAfter
    if {$iconAfter ne {}} {after cancel $iconAfter;set iconAfter {}}
}
proc ::GX::native3DPreviewIconSchedule {} {
    variable ::GX::Native3DPreview::iconAfter
    variable ::GX::Native3DPreview::iconRootHook
    if {[catch {winfo exists .top.nb.graphs.preview.img.interactive} alive] || !$alive} return
    if {!$iconRootHook} {bind . <Destroy> +[list ::GX::native3DPreviewIconRootDestroyed %W];set iconRootHook 1}
    if {$iconAfter ne {}} {after cancel $iconAfter}
    set iconAfter [after idle ::GX::native3DPreviewIconRefresh]
}
proc ::GX::native3DPreviewIconRefresh {} {
    set ::GX::Native3DPreview::iconAfter {}
    native3DPreviewPlotIcon
}
proc ::GX::native3DPreviewPlotIcon {} {
    set parent .top.nb.graphs.preview.img
    if {[catch {winfo exists $parent.interactive} alive] || !$alive} return
    place forget $parent.interactive
    if {[dict exists $::GX::Native3DPreview::hosts $parent]} {
        set w [dict get $::GX::Native3DPreview::hosts $parent]
        if {[info exists ::GX::DatasetViewer::state($w,active)] && $::GX::DatasetViewer::state($w,active)} return
    }
    if {[catch {
        set ref [graphResourceRefForPath [currentGraphPath]]
        ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
        ::GX::PlotDatasetAPIv4::consultationSource $ref
    } message options]} {
        set ::GX::ui(native3DEligibility) $message
        if {[dict get $options -errorcode] eq {GX PLOT LEGACY_LOG_STEP}} {
            set expected "Interactive preview unavailable: $message"
            if {![winfo exists $parent.native3dError] || [$parent.native3dError cget -text] ne $expected} {
                native3DPreviewDiagnostic $parent $message
            }
            native3DPreviewDiagnosticWrap $parent
            set ::GX::ui(native3DLogStepDiagnostic) 1
        } elseif {[info exists ::GX::ui(native3DLogStepDiagnostic)]} {
            catch {destroy $parent.native3dError}
            unset ::GX::ui(native3DLogStepDiagnostic)
        }
        return
    }
    if {[info exists ::GX::ui(native3DLogStepDiagnostic)]} {
        catch {destroy $parent.native3dError}
        unset ::GX::ui(native3DLogStepDiagnostic)
    }
    set ::GX::ui(native3DEligibility) supported
    place $parent.interactive -relx 1 -x -8 -y 8 -anchor ne
    raise $parent.interactive
}
proc ::GX::native3DPreviewAxes {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,scientificFigure)] || $state($w,busy)} return
    set visible [expr {![dict get $state($w,scientificFigure) axes_grid_visible]}]
    dict set state($w,scientificFigure) axes_grid_visible $visible
    meshDatasetRequest $w [list scientific_axes $visible [file join $state($w,temp) render.png]]
}
proc ::GX::native3DPreviewEnlarge {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,initialCamera)] || $state($w,busy)} return
    datasetViewerCheck $w
    if {[info exists state($w,largeWindow)]} {raise $state($w,largeWindow);return}
    set large .gxNative3DLarge[incr ::GX::Native3DPreview::serial]
    toplevel $large;wm title $large {GX-TXT — Interactive scientific 3D}
    wm geometry $large 1200x820;wm minsize $large 720 480
    wm protocol $large WM_DELETE_WINDOW [list ::GX::native3DPreviewLargeClose $w]
    ttk::frame $large.bar;pack $large.bar -side bottom -fill x
    ttk::button $large.bar.save -text {Save High-Resolution Image as Dataset…} -command [list ::GX::native3DPreviewSaveDialog $w]
    pack $large.bar.save -side left -padx 8 -pady 5
    ttk::label $large.bar.hint -text {Drag: orbit · Middle drag: pan · Wheel: zoom}
    pack $large.bar.hint -side right -padx 8
    canvas $large.canvas -background white -highlightthickness 0;pack $large.canvas -fill both -expand 1
    set state($w,largeWindow) $large
    place forget $state($w,embeddedCanvas)
    set state($w,compactCanvas) $large.canvas
    native3DPreviewControls $w
    native3DPreviewDisplay $w
    after idle [list ::GX::native3DPreviewResize $w]
}
proc ::GX::native3DPreviewLargeClose {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,largeWindow)]} return
    set large $state($w,largeWindow);unset state($w,largeWindow)
    if {[info exists state($w,exportDialog)]} {catch {destroy $state($w,exportDialog)};unset state($w,exportDialog)}
    set state($w,compactCanvas) $state($w,embeddedCanvas)
    destroy $large
    native3DPreviewShow $w
    native3DPreviewResize $w
}
proc ::GX::native3DPreviewSaveDialogLayout {d width} {
    set body $d.viewport.canvas.body
    if {![winfo exists $body]} return
    set wrap [expr {max(160,$width-24)}]
    foreach name {info status} {$body.$name configure -wraplength $wrap}
}
proc ::GX::native3DPreviewSaveDialog {w} {
    variable ::GX::DatasetViewer::state
    if {$state($w,busy)} {setStatus {Wait for the current Native3D render before saving.} 100;return}
    if {![info exists state($w,sourceInfo)] || ![info exists state($w,scientificFigure)]} {setStatus {High-resolution Dataset publication requires an identified scientific graph.} 100;return}
    if {[info exists state($w,exportDialog)] && [winfo exists $state($w,exportDialog)]} {raise $state($w,exportDialog);return}
    set d $state($w,largeWindow).save
    set width [expr {min(760,max(360,[winfo screenwidth $state($w,largeWindow)]-60))}]
    set height [expr {min(520,max(300,[winfo screenheight $state($w,largeWindow)]-120))}]
    uiFieldDialogCreate $d $state($w,largeWindow) {Save Native3D image Dataset} ${width}x${height}
    set state($w,exportDialog) $d
    set state($w,exportId) "native3d.[dict get $state($w,sourceInfo) plot_ref variant_id].[clock seconds]"
    set state($w,exportResolution) {Full HD — 1920 × 1080}
    set state($w,exportStatus) {}
    # Keep submission/Close outside the changing status text's scroll region.
    # Scientific render/publication state and commands retain their owners.
    ttk::frame $d.footer
    pack $d.footer -side bottom -fill x -padx 8 -pady 8
    ttk::button $d.footer.save -text {Render & Publish Dataset} -command [list ::GX::native3DPreviewSave $w]
    ttk::button $d.footer.close -text Close -command [list destroy $d]
    bind $d.footer <Configure> [list ::GX::uiFieldControlsLayout $d.footer %w [list $d.footer.save $d.footer.close]]
    set body [scrollableDialogBody $d]
    grid columnconfigure $body 0 -weight 1
    ttk::label $body.idLabel -text {New Dataset ID:}
    ttk::entry $body.id -textvariable ::GX::DatasetViewer::state($w,exportId) -width 1
    ttk::label $body.resLabel -text {Image resolution:}
    ttk::combobox $body.resolution -textvariable ::GX::DatasetViewer::state($w,exportResolution) -state readonly -values {{Full HD — 1920 × 1080} {4K — 3840 × 2160}} -width 1
    ttk::label $body.info -text "Current camera, scientific presentation and graphics supersampling policy.\nExisting Dataset IDs are preserved. Native3D resource budgets apply." -wraplength [expr {$width-50}]
    ttk::label $body.status -textvariable ::GX::DatasetViewer::state($w,exportStatus) -wraplength [expr {$width-50}]
    set row 0
    foreach name {idLabel id resLabel resolution info status} {
        grid $body.$name -row $row -column 0 -sticky ew -padx 8 -pady 6
        incr row
    }
    bind $d.viewport.canvas <Configure> +[list ::GX::native3DPreviewSaveDialogLayout $d %w]
    uiFieldScrollAreaAttach $d.viewport.canvas $body
    foreach name {id resolution} {bind $body.$name <FocusIn> +[list ::GX::uiFieldScrollSee $d.viewport.canvas $body $body.$name]}
    uiFieldDialogPresent $d $body.id
}
proc ::GX::native3DPreviewSave {w} {
    variable ::GX::DatasetViewer::state
    if {$state($w,busy)} return
    if {[catch {
        datasetViewerCheck $w
        set id [datasetPublicationV2ValidateId dataset [string trim $state($w,exportId)]]
        if {[datasetField $id id {}] ne {}} {error "Dataset '$id' already exists; choose a new ID."}
        set size [expr {[string match {4K*} $state($w,exportResolution)]?{3840 2160}:{1920 1080}}]
        set requestedPolicy [native3dGraphicsPolicy];set policy $requestedPolicy
        if {[info exists state($w,previewSoftware)] && $state($w,previewSoftware)} {dict set policy execution Software}
        set factor [dict get $policy export_supersampling]
        lassign $size width height
        if {$width*$height*4*$factor*$factor>268435456} {error "Requested image exceeds Native3D's 256 MiB pixel budget at ${factor}× supersampling; choose Full HD or change the existing graphics export policy."}
        set source $state($w,sourceInfo)
        set sources {};set hashes {}
        dict for {role binding} [dict get $source bindings] {
            if {$binding eq {}} continue
            set ds [dict get $binding dataset_id]
            lappend sources $ds
            dict set hashes $ds [dict get [sessionInspectionDatasetPayload $ds] sha256]
        }
        set state($w,exportRequest) [dict create dataset_id $id dimensions $size camera $state($w,view) scientific_figure $state($w,scientificFigure) presentation $state($w,presentation) source $source source_dataset_ids [lsort -unique $sources] source_sha256 $hashes graphics_policy $policy requested_graphics_policy $requestedPolicy]
        set state($w,exportStatus) {Rendering high-resolution scientific image…}
        file delete -force [file join $state($w,temp) screenshot.png]
        meshDatasetRequest $w [list export_png [file join $state($w,temp) screenshot.png] $width $height $policy]
    } message]} {set state($w,exportStatus) $message}
}
proc ::GX::native3DPreviewExportReady {w status result} {
    variable ::GX::DatasetViewer::state
    if {$status ne "ok"} {
        set state($w,exportStatus) "Image rendering failed: $result";unset -nocomplain state($w,exportRequest)
        file delete -force [file join $state($w,temp) screenshot.png]
        meshDatasetNext $w
        return
    }
    if {[catch {
        datasetViewerCheck $w
        set request $state($w,exportRequest);unset state($w,exportRequest)
        set path [file join $state($w,temp) screenshot.png]
        set photo [image create photo -file $path]
        set dimensions [list [image width $photo] [image height $photo]];image delete $photo
        if {$dimensions ne [dict get $request dimensions]} {error {Native3D image dimensions do not match the completed export.}}
        set metadata [dict create image.width [lindex $dimensions 0] image.height [lindex $dimensions 1] rendering.engine Native3D rendering.settings [dict get $request graphics_policy] rendering.requested_settings [dict get $request requested_graphics_policy] rendering.camera [dict get $request camera] rendering.scientific_figure [dict get $request scientific_figure] rendering.plot_presentation [dict get $request presentation] source.plot_reference [dict get $request source plot_ref] source.plot_fingerprint [dict get $request source fingerprint] source.dataset_sha256 [dict get $request source_sha256] source.bindings [dict get $request source bindings]]
        # Reuse captured Numeric metadata's lossless portable UTF-8 convention.
        # The original one-field-per-line metadata guard remains authoritative.
        dict for {key value} $metadata {
            if {[regexp {[\r\n]} $value]} {
                dict set metadata $key [datasetB64Encode $value]
                dict set metadata ${key}.encoding base64-utf8
            }
        }
        set before [sha256File $path]
        set receipt [datasetFilePublicationPublish $::GX::currentSession core.native3d [dict create dataset_id [dict get $request dataset_id] contract image.raster format png source_file $path storage_kind binary media_type image/png producer_version $::GX::version source_dataset_ids [dict get $request source_dataset_ids] source {Native3D scientific graph screenshot} provenance "Current Native3D camera and calibrated presentation of [dict get $request source plot_ref]" structured_metadata $metadata]]
        if {[dict get $receipt sha256] ne $before} {error {Published image SHA-256 verification failed.}}
        set state($w,lastPublication) $receipt
        set state($w,exportStatus) "Published Dataset [dict get $receipt dataset_id] — [join $dimensions ×] PNG; SHA-256 verified."
        catch {refreshDatasetInspectionChoices};catch {refreshNativeVariablesGui}
        setStatus $state($w,exportStatus) 100
    } message]} {set state($w,exportStatus) "Image publication failed: $message"}
    meshDatasetNext $w
}
