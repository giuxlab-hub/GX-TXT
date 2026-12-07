# Script Bridge operation policy: native3d_gui_host_v2.script_bridge_policy.json (exact operation scope; no runtime registration).
# SPDX-License-Identifier: GPL-3.0-or-later
# Component lifetime over the existing isolated CORE VTK renderer, never Engine3D state.
namespace eval ::GX::Native3DCanvas {variable instances {};variable retiring {};variable serial 0;variable events {ready view_changed selected error released source_changed}}
source [file join [file dirname [info script]] native3d_managed_artifact_v2.tcl]
proc ::GX::native3DGuiHostApiInfoV2 {} {
    set info [dict create api_id NATIVE_3D_GUI_HOST_API_v2 api_version 2 operations {create configure bind unbind update navigate camera command pick display_objects subscribe unsubscribe inspect release open_historical_document} commands {native3DViewportCreate native3DViewportConfigure native3DViewportBind native3DViewportUnbind native3DViewportUpdate native3DViewportNavigate native3DViewportCamera native3DViewportCommand native3DViewportPick native3DViewportDisplayObjects native3DViewportSubscribe native3DViewportUnsubscribe native3DViewportInspect native3DViewportRelease native3DScenePrepare native3DViewportSurface native3DGuiHostSurface native3DOpenHistoricalPlotDocument} source_kinds {demo scientific scientific_document managed_artifact managed_layers retained_layers cell_field cad_sketch} instance_limit [configurationGet viewers.native3d.viewport_workers] retiring_workers [dict size $::GX::Native3DCanvas::retiring] worker_ownership per_instance renderer NATIVE_3D_ENGINE_API_v1 events $::GX::Native3DCanvas::events demo display_only_RAM scientific_source VIEWER_PROVIDER_API_v1 cell_field_source PLOT_DATASET_API_v4 publication 0]
    dict set info host_operation_contracts native3DOpenHistoricalPlotDocument [dict create command ::GX::native3DOpenHistoricalPlotDocument arguments {id {parent .}} parameters {id {type {current Session Document ID} description {Original plot_dataset_3d / gxtxt.plot_dataset.interactive_scene 1.0 record; never relabeled as v4.}} parent {type {live Tk owner} description {Optional existing GUI parent, default root.}}} result {type {owned Tk window} description {Existing isolated Native3D component consulting retained artifacts; no saved camera, registry, Dataset or Document writes.}} context {Trusted GUI host only. Original public Workspace/Viewer artifact authority and current Session/revision guards; no Script Bridge grant or source migration.}]
    return $info
}
proc ::GX::native3DViewportCreate {widget {options {}}} {
    variable ::GX::Native3DCanvas::instances
    set limit [configurationGet viewers.native3d.viewport_workers]
    if {$limit && [dict size $instances]+[dict size $::GX::Native3DCanvas::retiring]>=$limit} {
        error "Native3D viewport limit reached ($limit). Adjust Independent Native 3D viewports in Graphics Memory and Resources."
    }
    if {[winfo exists $widget]} {error {Native3D widget already exists}}
    set handle n3d:[pid]:[incr ::GX::Native3DCanvas::serial]:[clock clicks]
    ttk::frame $widget
    ttk::frame $widget.tools
    foreach {id label action} {fit Fit fit_scene reset Reset isometric front Front front top Top top} {
        ttk::button $widget.tools.$id -text $label -command [list ::GX::native3DViewportCommand $handle preset $action]
        $widget.tools.$id state disabled
        pack $widget.tools.$id -side left -padx 2 -pady 3
    }
    ttk::label $widget.tools.hint -text {Drag or arrow keys: orbit · Shift-drag: pan · Wheel: zoom}
    pack $widget.tools.hint -side left -padx 8 -fill x -expand 1
    bind $widget.tools <Configure> [list ::GX::_native3DViewportHint $handle %w]
    # Keep source context independent of transient activity. Alternating a long
    # wrapped source caption with "Rendering…" changes the canvas height and
    # can start an endless Configure -> resize -> Ready -> Configure cycle.
    ttk::label $widget.sourceCaption -text {No source — bind a scientific scene or a display-only RAM demo} -anchor w -wraplength 480
    ttk::label $widget.status -text {} -anchor w -wraplength 480
    canvas $widget.canvas -background #1f242e -highlightthickness 1 -highlightbackground #777777 -takefocus 1 -width 560 -height 360
    pack $widget.tools -side top -fill x
    pack $widget.status -side bottom -fill x -padx 4 -pady 3
    pack $widget.sourceCaption -side bottom -fill x -padx 4
    pack $widget.canvas -fill both -expand 1
    set dir [file join [configurationCacheDirectory] native3d_components [string map {: _} $handle]]
    file mkdir $dir
    dict set instances $handle [dict create widget $widget status empty generation 0 worker {} ready 0 busy {} queue {} timer {} resize {} guard {} start {} scene {} source {} context {} subscribers {} photo {} directory $dir camera {} result {} error {} options {} software_retry 0 hardware_error {} frame_presented 0 active_request {} worker_log {} worker_policy {} frame_transport png]
    bind $widget <Destroy> [list ::GX::_native3DViewportDestroyed $handle %W]
    bind $widget.canvas <Configure> [list ::GX::_native3DViewportResize $handle]
    bind $widget.canvas <Expose> [list ::GX::_native3DViewportExposed $handle]
    bind $widget.canvas <Map> +[list ::GX::_native3DViewportExposed $handle]
    bind $widget.canvas <ButtonPress-1> [list ::GX::_native3DViewportPress $handle %x %y]
    bind $widget.canvas <B1-Motion> [list ::GX::_native3DViewportDrag $handle orbit %x %y 0]
    bind $widget.canvas <Shift-B1-Motion> [list ::GX::_native3DViewportDrag $handle pan %x %y 0]
    bind $widget.canvas <ButtonRelease-1> [list ::GX::_native3DViewportDrag $handle orbit %x %y 1]
    bind $widget.canvas <Shift-ButtonRelease-1> [list ::GX::_native3DViewportDrag $handle pan %x %y 1]
    bind $widget.canvas <Button-4> [list ::GX::native3DViewportNavigate $handle zoom -1 0]
    bind $widget.canvas <Button-5> [list ::GX::native3DViewportNavigate $handle zoom 1 0]
    bind $widget.canvas <Key-f> [list ::GX::native3DViewportCommand $handle preset fit_scene]
    bind $widget.canvas <Key-r> [list ::GX::native3DViewportCommand $handle preset isometric]
    bind $widget.canvas <Left> [list ::GX::native3DViewportNavigate $handle orbit -20 0]
    bind $widget.canvas <Right> [list ::GX::native3DViewportNavigate $handle orbit 20 0]
    bind $widget.canvas <Up> [list ::GX::native3DViewportNavigate $handle orbit 0 -20]
    bind $widget.canvas <Down> [list ::GX::native3DViewportNavigate $handle orbit 0 20]
    try {native3DViewportConfigure $handle $options} on error {message opts} {native3DViewportRelease $handle;return -options $opts $message}
    return $handle
}
proc ::GX::_native3DViewportHint {h width} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} return
    set w [dict get $::GX::Native3DCanvas::instances $h widget]
    set buttons 0;foreach id {fit reset front top} {incr buttons [expr {[winfo reqwidth $w.tools.$id]+4}]}
    $w.tools.hint configure -wraplength [expr {max(80,$width-$buttons-20)}]
}
proc ::GX::_native3DViewportRecord {h} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} {error {Released or unknown Native3D component handle}}
    return [dict get $::GX::Native3DCanvas::instances $h]
}
proc ::GX::native3DViewportConfigure {h options} {
    set r [_native3DViewportRecord $h];set w [dict get $r widget]
    dict for {key value} $options {
        switch -- $key {
            width - height {if {![string is integer -strict $value]||$value<160} {error {Invalid Native3D viewport dimension}};$w.canvas configure -$key $value}
            pick_marker - compact_chrome - direct_presentation {
                if {![string is boolean -strict $value]} {error "$key must be boolean"}
                set value [expr {!!$value}]
                if {$key eq {compact_chrome}} {
                    if {$value} {
                        pack forget $w.tools $w.sourceCaption $w.status
                    } else {
                        pack $w.tools -before $w.canvas -side top -fill x
                        pack $w.status -before $w.canvas -side bottom -fill x -padx 4 -pady 3
                        pack $w.sourceCaption -before $w.canvas -side bottom -fill x -padx 4
                    }
                }
            }
            projection {if {$value ni {perspective orthographic}} {error {Projection must be perspective or orthographic}}}
            background_rgb {
                set bytes [lmap component [split [viewerTriple $value {Native3D background RGB}] {;}] {
                    if {$component<0 || $component>1} {error {Background RGB components must be in 0..1.}}
                    expr {round(255*$component)}
                }]
                $w.canvas configure -background [::format {#%02x%02x%02x} {*}$bytes]
            }
            lighting_ambient {
                if {![string is double -strict $value] || ![expr {$value>=0 && $value<=1}]} {
                    error {Ambient light must be between zero and one.}
                }
            }
            orbit_enabled {if {![string is boolean -strict $value]} {error "$key must be boolean"};set value [expr {!!$value}]}
            context_picking {
                if {![string is boolean -strict $value]} {error "$key must be boolean"}
                set value [expr {!!$value}]
                set binding {}
                if {$value} {set binding [list ::GX::native3DViewportPick $h %x %y context_menu]}
                bind $w.canvas <ButtonRelease-3> $binding
            }
            optical_zoom - axes_world - navigation_cube_visible {if {![string is boolean -strict $value]} {error "$key must be boolean"};set value [expr {!!$value}]}
            camera_position - camera_target - camera_up {viewerTriple $value $key}
            default {error "Unknown Native3D component property: $key"}
        }
        dict set r options $key $value
    }
    dict set ::GX::Native3DCanvas::instances $h $r
    if {[dict get $r scene] ne {} && [dict size [dict remove $options orbit_enabled context_picking]]} {native3DViewportUpdate $h}
    return [dict get $r options]
}
proc ::GX::_native3DViewportDemo {} {
    set view [viewerSceneDefaults];dict set view axes_world 1
    set layer [dict create source_mode memory_geometry provenance display_only_RAM dataset_id {} layer_order 0 visible 1 opacity 1 representation surface_edges base_color {0.16;0.58;0.91} line_width 1.5 point_size 4 backface_culling 0 scalar_coloring 0 scalar_array {} local_transform {} texture {} vertices {{-1 -1 -1} {1 -1 -1} {1 1 -1} {-1 1 -1} {-1 -1 1} {1 -1 1} {1 1 1} {-1 1 1}} triangles {{0 2 1} {0 3 2} {4 5 6} {4 6 7} {0 1 5} {0 5 4} {1 2 6} {1 6 5} {2 3 7} {2 7 6} {3 0 4} {3 4 7}}]
    return [dict create layers [dict create ram_cube $layer] view $view provenance display_only_RAM publication 0]
}
proc ::GX::_native3DViewportScientificIdentity {scene} {
    set result [dict create layers [dict get $scene layers]]
    foreach key {field_definitions timeline_definitions} {dict set result $key [dict get $scene view $key]}
    set datasets {}
    dict for {id layer} [dict get $scene layers] {
        foreach key {dataset_id source_dataset_id} {
            set dataset [datasetPublicationV2DictDefault $layer $key {}]
            if {$dataset ne {}} {dict set datasets $dataset [datasetViewerScientificIdentity $dataset]}
        }
    }
    dict set result datasets $datasets
    return $result
}
proc ::GX::_native3DCellFieldWatch {spec} {
    if {![_interactiveDocumentCacheEnsure]} {return {}}
    # Arm the fast path only for two local canonical datasets. The proof still
    # comes from Plot v4. These identities tell us when to repeat that proof.
    if {[catch {
        set session $::GX::currentSession
        set registry [datasetRegistryPath $session]
        set watch [dict create $registry [::GX::NativeDocument::snapshotCache identity $registry]]
        set series [lindex [dict get [lindex [dict get $spec panels] 0] series] 0]
        foreach id [list [dict get $series dataset_id] [dict get $series cell_field nodes_dataset_id]] {
            if {[datasetProviderFor $id] ni {csv hdf5}} {return {}}
            set payload [dict get [sessionInspectionDatasetLocation $id $session] path]
            lassign [_datasetMetadataPath $session $id] relative metadata
            foreach path [list $payload $metadata] {
                dict set watch $path [::GX::NativeDocument::snapshotCache identity $path]
            }
        }
    }]} {
        return {}
    }
    if {![_native3DCellFieldWatchCurrent $watch]} {return {}}
    return $watch
}
proc ::GX::_native3DCellFieldWatchCurrent {watch} {
    if {[dict size $watch]==0 || [_datasetRegistryMetadataViewActive $::GX::currentSession]} {return 0}
    dict for {path expected} $watch {
        if {[catch {::GX::NativeDocument::snapshotCache identity $path} current] || $current ne $expected} {return 0}
    }
    return 1
}
proc ::GX::_native3DCellFieldWatchProven {watch identity} {
    # Linked sources have independent authority and are revalidated in full.
    dict for {id source} [dict get $identity sources] {
        if {[llength [dict get $source scientific_identity]]!=6} {return {}}
    }
    if {![_native3DCellFieldWatchCurrent $watch]} {return {}}
    return $watch
}
proc ::GX::native3DViewportBind {h source} {
    set r [_native3DViewportRecord $h]
    set mode [dict get $source kind]
    set initialCamera {}
    set omittedLayers {}
    if {$mode eq {retained_layers} && [dict exists $source initial_camera]} {
        set initialCamera [dict get $source initial_camera]
        _native3DViewportCameraView $initialCamera
    }
    set cellFieldWatch {}
    if {$mode eq {demo}} {
        if {[lsort [dict keys $source]] ne {kind}} {error {Demo binding accepts only kind=demo; no scientific identities}}
        set scene [_native3DViewportDemo];set context {}
    } elseif {$mode eq {managed_artifact}} {
        set prepared [_native3DManagedArtifactScene $source]
        set scene [dict get $prepared scene];set scientificSnapshot [dict get $prepared identity];set context {}
    } elseif {$mode eq {managed_layers}} {
        set prepared [_native3DManagedLayerScene $source]
        set scene [dict get $prepared scene]
        set scientificSnapshot [dict remove $prepared scene]
        set context [datasetPublicationV2DictDefault $source session_token {}]
    } elseif {$mode eq {retained_layers}} {
        set prepared [_native3DRetainedLayerScene $source]
        set scene [dict get $prepared scene]
        set omittedLayers [dict get $prepared omitted_layers]
        if {$scene eq {}} {
            native3DViewportUnbind $h
            return [dict merge [native3DViewportInspect $h] [dict create omitted_layers $omittedLayers]]
        }
        set scientificSnapshot [dict remove $prepared scene omitted_layers]
        set context [interactiveDocumentSessionToken]
    } elseif {$mode eq {scientific_document}} {
        set prepared [_native3DHistoricalDocumentSnapshot $source]
        set scene [dict get $prepared scene];set scientificSnapshot [dict get $prepared identity]
        set context [interactiveDocumentSessionToken]
    } elseif {$mode eq {scientific}} {
        if {[lsort [dict keys $source]] ne {kind module provider}} {error {Scientific binding requires public module/provider identity}}
        set context [interactiveDocumentSessionToken]
        set scientificSnapshot [viewerSceneResolve [dict get $source module] [dict get $source provider]]
        set scene [native3DScenePrepare $scientificSnapshot]
    } elseif {$mode eq {cell_field}} {
        if {[lsort [dict keys $source]] ne {kind spec}} {error {Cell-field binding requires its complete public Plot v4 spec}}
        modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
        set context [interactiveDocumentSessionToken]
        set spec [dict get $source spec]
        set cellFieldWatch [_native3DCellFieldWatch $spec]
        set scene [::GX::PlotDatasetAPIv4::cellFieldNativeScene $spec]
        set scientificSnapshot [dict get $scene source_identity]
        set cellFieldWatch [_native3DCellFieldWatchProven $cellFieldWatch $scientificSnapshot]
    } elseif {$mode eq {cad_sketch}} {
        if {[lsort [dict keys $source]] ne {kind sketch} || ![nativeCadSketchIsManaged [dict get $source sketch]]} {error {Sketch binding requires an existing public managed CAD Sketch}}
        set context [interactiveDocumentSessionToken]
        set scene [[dict get $source sketch] presentation_scene]
        set scientificSnapshot [dict create document_id [dict get $scene document_id] generation [dict get $scene generation] session_token [dict get $scene session_token]]
    } else {error {Unsupported Native3D source kind.}}
    _native3DViewportStop $h
    set r [_native3DViewportRecord $h]
    dict incr r generation;dict set r scene $scene;dict set r source $source;dict set r context $context;dict set r camera $initialCamera;dict set r result {};dict set r error {}
    if {$initialCamera ne {}} {dict unset r projection_snapshot}
    dict set r software_retry 0;dict set r hardware_error {};dict set r frame_presented 0;dict set r direct_retry 0
    dict set r recovery_attempted 0;dict set r recovering 0;dict set r last_render_request {}
    dict set r status loading
    dict set r cell_field_watch $cellFieldWatch
    dict set r scientific_snapshot [expr {$mode eq {scientific} ? [_native3DViewportScientificIdentity $scientificSnapshot] : ($mode in {scientific_document cell_field cad_sketch managed_artifact managed_layers retained_layers} ? $scientificSnapshot : {})}]
    dict set ::GX::Native3DCanvas::instances $h $r
    [dict get $r widget].sourceCaption configure -text [_native3DViewportSourceLabel $r]
    if {$mode eq {cell_field}} {_native3DViewportQueue $h capabilities [list capabilities]}
    native3DViewportUpdate $h
    _native3DViewportEmit $h source_changed [dict create kind $mode generation [dict get $r generation]]
    set receipt [native3DViewportInspect $h]
    if {$omittedLayers ne {}} {dict set receipt omitted_layers $omittedLayers}
    return $receipt
}
proc ::GX::native3DViewportUnbind {h} {
    _native3DViewportStop $h
    set r [_native3DViewportRecord $h];dict incr r generation
    foreach key {scene source context camera result error cell_field_watch render_receipt} {dict set r $key {}}
    dict set r frame_presented 0
    dict set r status empty;set w [dict get $r widget];$w.canvas delete all
    $w.sourceCaption configure -text {No source — bind a scientific scene or a display-only RAM demo}
    $w.status configure -text {}
    foreach id {fit reset front top} {$w.tools.$id state disabled}
    dict set ::GX::Native3DCanvas::instances $h $r
}
proc ::GX::_native3DViewportValid {h} {
    set r [_native3DViewportRecord $h]
    if {[dict get $r source] ne {} && [dict get $r source kind] eq {managed_artifact}} {
        if {[catch {set current [_native3DManagedArtifactIdentity [dict get $r source]]}] || $current ne [dict get $r scientific_snapshot]} {
            _native3DViewportFail $h {Managed geometry or its source allocation changed or was released; explicitly rebind.} stale_source
            return 0
        }
        return 1
    }
    if {[dict get $r source] ne {} && [dict get $r source kind] eq {managed_layers}} {
        set source [dict get $r source]
        set snapshot [dict get $r scientific_snapshot]
        if {[dict get $r context] ne {} &&
            ([catch {interactiveDocumentSessionToken} token] || $token ne [dict get $r context])} {
            _native3DViewportFail $h {The scene belongs to a previous Session.} stale_source
            return 0
        }
        set paths [dict get $snapshot paths]
        if {[dict get $snapshot witness] ne {} &&
            ![catch {_datasetPreviewFileWitness $paths 1} witness] && $witness eq [dict get $snapshot witness]} {return 1}
        if {![catch {_native3DManagedLayerScene $source} prepared] &&
            [dict get $prepared identities] eq [dict get $snapshot identities]} {
            dict set ::GX::Native3DCanvas::instances $h scientific_snapshot [dict remove $prepared scene]
            return 1
        }
        _native3DViewportFail $h {Managed scene geometry changed or its allocation was released.} stale_source
        return 0
    }
    if {[dict get $r context] eq {}} {return 1}
    if {[catch {set token [interactiveDocumentSessionToken]}]||$token ne [dict get $r context]} {
        _native3DViewportFail $h {Scientific source belongs to a previous Session; explicitly rebind the viewport.} stale_source
        return 0
    }
    set source [dict get $r source]
    if {[dict get $source kind] eq {retained_layers}} {
        set snapshot [dict get $r scientific_snapshot]
        if {[dict get $snapshot witness] ne {} &&
            ![catch {_datasetPreviewFileWitness [dict get $snapshot paths]} updated] &&
            $updated eq [dict get $snapshot witness]} {return 1}
        if {![catch {_native3DRetainedLayerScene $source} prepared] &&
            [datasetPublicationV2DictDefault $prepared identity {}] eq [dict get $snapshot identity]} {
            dict set ::GX::Native3DCanvas::instances $h scientific_snapshot [dict remove $prepared scene omitted_layers]
            return 1
        }
        _native3DViewportFail $h {Retained geometry changed. Refresh the scene to use the current sources.} stale_source
        return 0
    } elseif {[dict get $source kind] eq {scientific_document}} {
        set failed [catch {set current [dict get [_native3DHistoricalDocumentSnapshot $source] identity]}]
    } elseif {[dict get $source kind] eq {cell_field}} {
        if {[_native3DCellFieldWatchCurrent [dict get $r cell_field_watch]]} {return 1}
        set spec [dict get $source spec]
        set watch [_native3DCellFieldWatch $spec]
        set failed [catch {set current [::GX::PlotDatasetAPIv4::cellFieldSourceIdentity $spec]}]
        if {!$failed && $current eq [dict get $r scientific_snapshot]} {
            dict set ::GX::Native3DCanvas::instances $h cell_field_watch [_native3DCellFieldWatchProven $watch $current]
        }
    } elseif {[dict get $source kind] eq {cad_sketch}} {
        set failed [catch {
            if {![nativeCadSketchIsManaged [dict get $source sketch]]} {error {Sketch closed}}
        set state [[dict get $source sketch] presentationIdentity]
            set current [dict create document_id [dict get $state document_id] generation [dict get $state generation] session_token [dict get $state session_token]]
        }]
    } else {
        set failed [catch {set current [_native3DViewportScientificIdentity [viewerSceneResolve [dict get $source module] [dict get $source provider]]]}]
    }
    if {$failed||$current ne [dict get $r scientific_snapshot]} {
        _native3DViewportFail $h {Scientific source or scene changed; explicitly rebind the viewport.} stale_source
        return 0
    }
    return 1
}
proc ::GX::native3DViewportUpdate {h} {
    set r [_native3DViewportRecord $h]
    if {[dict get $r scene] eq {}||![_native3DViewportValid $h]} {return}
    if {[dict get $r source kind] eq {cad_sketch}} {
        # A live native Sketch changes within the same Document generation.
        # Refresh its bounded display projection without replacing the worker,
        # camera or authoritative two-dimensional scientific geometry.
        set scene [[dict get $r source sketch] presentation_scene]
        dict for {key value} [dict get $r camera] {
            if {$key in {camera_position camera_target camera_up projection vertical_fov_degrees near_clip far_clip orthographic_height}} {
                if {$key in {camera_position camera_target camera_up}} {set value [join $value {;}]}
                dict set scene view $key $value
            }
        }
        dict set ::GX::Native3DCanvas::instances $h scene $scene
    } else {set scene [dict get $r scene]}
    set options [dict get $r options]
    foreach key {projection camera_position camera_target camera_up axes_world navigation_cube_visible optical_zoom lighting_ambient background_rgb} {if {[dict exists $options $key]} {dict set scene view $key [dict get $options $key]}}
    if {[dict exists $options background_rgb]} {
        dict set scene view background_bottom_rgb [dict get $options background_rgb]
        dict set scene view background_gradient 0
    }
    if {![datasetPublicationV2DictDefault $options orbit_enabled 1]} {dict set scene view navigation_cube_visible 0}
    # Explicit retained cameras apply to the first presented frame, and
    # continue to own full redraws after user pan or zoom.
    if {[dict exists $r source initial_camera]} {
        dict set scene view [dict merge [dict get $scene view] [_native3DViewportCameraView [dict get $r camera]]]
        dict unset scene view initial_fit_scene
    }
    dict set scene graphics_policy [native3dGraphicsPolicy]
    set w [dict get $r widget];set width [expr {max(160,[winfo width $w.canvas])}];set height [expr {max(160,[winfo height $w.canvas])}]
    set png [file join [dict get $r directory] frame.png]
    _native3DViewportQueue $h render [list render $scene $png $width $height full]
}
proc ::GX::native3DViewportNavigate {h mode dx dy} {
    if {$mode ni {orbit pan zoom roll}} {error {Unsupported Native3D camera navigation}}
    foreach value [list $dx $dy] {if {![string is double -strict $value]||abs($value)>4096} {error {Native3D navigation delta exceeds bounds}}}
    set r [_native3DViewportRecord $h]
    if {[dict get $r scene] eq {}||![_native3DViewportValid $h]} {return}
    if {$mode in {orbit roll} && ![datasetPublicationV2DictDefault [dict get $r options] orbit_enabled 1]} {return}
    _native3DViewportQueue $h navigate [list navigate $mode $dx $dy [file join [dict get $r directory] frame.png]]
}
proc ::GX::_native3DViewportCameraView {camera} {
    if {[lsort [dict keys [dict remove $camera orthographic_height]]] ne {camera_position camera_target camera_up far_clip near_clip projection vertical_fov_degrees}} {error {Camera requires the complete public camera receipt}}
    if {[dict exists $camera orthographic_height]} {set n [dict get $camera orthographic_height];if {![string is double -strict $n] || ![expr {$n>0 && $n<1e15}]} {error {Invalid orthographic height}}}
    foreach key {camera_position camera_target camera_up} {viewerTriple [join [dict get $camera $key] {;}] $key;dict set camera $key [join [dict get $camera $key] {;}]}
    if {[dict get $camera projection] ni {perspective orthographic}} {error {Invalid camera projection}}
    foreach key {near_clip far_clip vertical_fov_degrees} {set n [dict get $camera $key];if {![string is double -strict $n]||[catch {expr {$n>0&&$n<1e15}} ok]||!$ok} {error {Camera numeric fields must be finite positive values}}}
    return $camera
}
proc ::GX::native3DViewportCamera {h {camera {}}} {
    set r [_native3DViewportRecord $h]
    if {$camera eq {}} {return [dict get $r camera]}
    if {![_native3DViewportValid $h]||[dict get $r scene] eq {}} {error {Bind a current source before restoring a camera}}
    set camera [_native3DViewportCameraView $camera]
    _native3DViewportQueue $h camera [list camera $camera [file join [dict get $r directory] frame.png]]
}
proc ::GX::native3DViewportCommand {h operation value} {
    set r [_native3DViewportRecord $h]
    if {[dict get $r scene] eq {}||![_native3DViewportValid $h]} return
    if {$operation ne {preset}||$value ni {fit_scene home isometric front top}} {error {Unsupported Native3D component command}}
    if {$value in {home isometric front} && ![datasetPublicationV2DictDefault [dict get $r options] orbit_enabled 1]} {return}
    set w [dict get $r widget]
    _native3DViewportQueue $h camera [list preset $value {} [file join [dict get $r directory] frame.png] [winfo width $w.canvas] [winfo height $w.canvas]]
}
proc ::GX::_native3DViewportCommand {h operation value} {return [native3DViewportCommand $h $operation $value]}
proc ::GX::native3DViewportPick {h x y {intent select}} {
    set r [_native3DViewportRecord $h];set w [dict get $r widget]
    foreach value [list $x $y] {if {![string is integer -strict $value]||$value<0} {error {Pick coordinates must be viewport pixels}}}
    if {[dict get $r scene] eq {}||![_native3DViewportValid $h]} {return}
    if {$x>=[winfo width $w.canvas]||$y>=[winfo height $w.canvas]} {error {Pick lies outside the native viewport}}
    if {$intent ni {select context_menu}} {error {Unsupported Native3D pick intent}}
    set kind [expr {$intent eq {context_menu} ? {context_pick} : {pick}}]
    _native3DViewportQueue $h $kind [_native3DViewportPickRequest $r $x $y]
}
proc ::GX::_native3DViewportPickRequest {r x y} {
    if {![datasetPublicationV2DictDefault [dict get $r options] pick_marker 1]} {
        return [list pick $x $y {} 0]
    }
    return [list pick $x $y [file join [dict get $r directory] frame.png]]
}
proc ::GX::native3DViewportDisplayObjects {h layers} {
    set r [_native3DViewportRecord $h]
    if {[dict get $r source kind] ne {retained_layers}||![_native3DViewportValid $h]} return
    dict for {id fields} $layers {
        if {![dict exists $r scene layers $id]} {error "Unknown retained layer: $id"}
        foreach key [dict keys $fields] {
            if {$key ni {hidden highlighted hidden_cells highlighted_cells mask_color}} {
                error "Invalid object presentation property: $key"
            }
        }
    }
    _native3DViewportQueue $h object_display [list display_objects $layers [file join [dict get $r directory] frame.png]]
}
proc ::GX::_native3DViewportQueue {h kind request} {
    set r [_native3DViewportRecord $h]
    # A failed/stale renderer needs an explicit source rebind. Wheel/Configure
    # events must not turn an unsupported driver into repeated worker restarts.
    if {[dict get $r status] in {error stale_source}} {return}
    if {$kind eq {navigate} && [llength [dict get $r queue]] && [lindex [lindex [dict get $r queue] end] 0] eq {navigate}} {
        set previous [lindex [dict get $r queue] end 1]
        set steps [expr {[lindex $previous 0] eq {navigate_batch} ? [lindex $previous 1] : [list [lrange $previous 1 3]]}]
        if {[llength $steps]>=4096} {error {Native3D navigation buffer is full; wait for the current frame}}
        lappend steps [lrange $request 1 3]
        dict set r queue [lreplace [dict get $r queue] end end [list navigate [list navigate_batch $steps [lindex $request 4]]]]
        dict set ::GX::Native3DCanvas::instances $h $r
        if {[dict get $r worker] eq {}} {_native3DViewportStart $h} else {_native3DViewportNext $h}
        return
    }
    # Opt-in full-state visual requests supersede older pending equivalents;
    # relative navigation and user commands retain their original order.
    if {[::GX::datasetPublicationV2DictDefault $r projection_users 0] && $kind in {render resize}} {
        set retained {};foreach row [dict get $r queue] {if {[lindex $row 0] ne $kind} {lappend retained $row}}
        dict set r queue $retained
    }
    if {$kind eq {object_display}&&[lindex [lindex [dict get $r queue] end] 0] eq {object_display}} {
        dict set r queue [lreplace [dict get $r queue] end end]
    }
    if {[llength [dict get $r queue]]>=8} {error {Native3D input queue is full; wait for rendering}}
    dict lappend r queue [list $kind $request]
    dict set ::GX::Native3DCanvas::instances $h $r
    if {[dict get $r worker] eq {}} {_native3DViewportStart $h} else {_native3DViewportNext $h}
}
proc ::GX::_native3DViewportStart {h {generation {}}} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} return
    set r [_native3DViewportRecord $h]
    if {$generation ne {}&&$generation!=[dict get $r generation]} return
    if {[dict get $r start] ne {}} {after cancel [dict get $r start];dict set r start {};dict set ::GX::Native3DCanvas::instances $h $r}
    if {[dict get $r worker] ne {}||[dict get $r scene] eq {}} return
    set workers [dict size $::GX::Native3DCanvas::retiring];set sameDirectory 0
    dict for {other record} $::GX::Native3DCanvas::instances {if {[dict get $record worker] ne {}} {incr workers}}
    dict for {token record} $::GX::Native3DCanvas::retiring {if {[dict get $record directory] eq [dict get $r directory]} {set sameDirectory 1}}
    set limit [configurationGet viewers.native3d.viewport_workers]
    if {($limit && $workers>=$limit)||$sameDirectory} {
        dict set r start [after 25 [list ::GX::_native3DViewportStart $h [dict get $r generation]]]
        dict set r status loading;dict set ::GX::Native3DCanvas::instances $h $r
        [dict get $r widget].status configure -text {Waiting for owned native renderer cleanup…}
        return
    }
    set tool [auto_execok tclsh];if {$tool eq {}} {error {Native3D requires Tcl worker runtime}}
    set command [list env LIBGL_ALWAYS_INDIRECT=0 $tool [file join $::GX::scriptDir core native3d renderer_worker.tcl] [file join $::GX::scriptDir core native3d bin libgx3de_viewer_tcl.so] readonly]
    set policy [native3dGraphicsPolicy]
    dict set r worker_policy $policy
    # Select the Mesa GLX vendor as well as its software driver. Otherwise an
    # installed NVIDIA GLVND vendor can ignore these Mesa-only driver hints.
    if {[dict get $policy execution] eq {Software} || [dict get $r software_retry]} {set command [concat [list env __GLX_VENDOR_LIBRARY_NAME=mesa LIBGL_ALWAYS_SOFTWARE=1 LIBGL_ALWAYS_INDIRECT=0 MESA_LOADER_DRIVER_OVERRIDE=llvmpipe GALLIUM_DRIVER=llvmpipe] $command]}
    # The trusted viewport inherits OS memory limits; input helpers and explicit
    # export Jobs retain their separate original resource policies.
    set log [file join [dict get $r directory] [expr {[dict get $r software_retry] ? {worker.software.log} : {worker.log}}]]
    dict set r worker_log $log
    set command [_native3dWorkerLaunch $command]
    dict set ::GX::Native3DCanvas::instances $h $r
    if {[catch {set ch [open [concat | $command [list 2>$log]] r+]} message]} {_native3DViewportFail $h $message;return}
    fconfigure $ch -blocking 0 -buffering line -encoding utf-8 -translation lf
    dict set r worker $ch;dict set r ready 0;dict set r status loading
    dict set r timer [after 45000 [list ::GX::_native3DViewportTimeout $h [dict get $r generation]]]
    dict set r guard [after 1000 [list ::GX::_native3DViewportGuard $h]]
    dict set ::GX::Native3DCanvas::instances $h $r
    fileevent $ch readable [list ::GX::_native3DViewportReadable $h [dict get $r generation]]
    [dict get $r widget].status configure -text {Loading native renderer…}
}
proc ::GX::_native3DViewportNext {h} {
    set r [_native3DViewportRecord $h]
    if {![dict get $r ready]||[dict get $r busy] ne {}||![llength [dict get $r queue]]} return
    lassign [lindex [dict get $r queue] 0] kind request
    if {$kind eq {navcube_probe}} {dict set r navcube_pointer [lrange $request 1 2]}
    if {$kind eq {render}} {dict set r last_render_request $request}
    dict set r queue [lrange [dict get $r queue] 1 end];dict set r busy $kind;dict set r active_request $request;dict set r status rendering
    after cancel [dict get $r timer]
    dict set r timer [after 45000 [list ::GX::_native3DViewportTimeout $h [dict get $r generation]]]
    dict set ::GX::Native3DCanvas::instances $h $r
    [dict get $r widget].status configure -text {Rendering…}
    if {[catch {puts [dict get $r worker] $request;flush [dict get $r worker]} message]} {_native3DViewportFail $h $message}
}
proc ::GX::_native3DViewportStepDiagnostic {record line} {
    if {[string length $line]>512 || [datasetPublicationV2DictDefault [dict get $record source] format {}] ne {step}} {return 0}
    set cleaned [regsub -all {\x1b\[[0-9;]*m} $line {}]
    if {![regexp {^\*\*\* ERR StepReaderData : Unresolved Reference : Fails Count : [0-9]+ \*\*\*$} $cleaned]} {return 0}
    catch {
        set f [open [dict get $record worker_log] a]
        try {puts $f $cleaned} finally {close $f}
    }
    return 1
}
proc ::GX::_native3DViewportReadable {h generation} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} return
    set r [_native3DViewportRecord $h]
    if {$generation!=[dict get $r generation]||[dict get $r worker] eq {}} return
    set ch [dict get $r worker]
    if {[catch {set count [gets $ch line]} message]} {_native3DViewportFail $h $message;return}
    if {$count<0} {
        if {[eof $ch]} {
            set message {Native3D renderer exited; rebind to recover.}
            if {![_native3DViewportRetryFrameTransport $h] && ![_native3DViewportRecover $h] && ![_native3DViewportSoftwareRetry $h $message 1]} {
                set detail [_native3DViewportLogTail $r]
                if {$detail ne {}} {append message "\n" $detail}
                if {[datasetPublicationV2DictDefault [dict get $r worker_policy] execution {}] eq {Hardware}} {
                    append message "\nHardware rendering could not complete in the current display/driver environment. Select Auto or Software in Configuration → Viewers and reopen the Viewer. The application and scientific source remain available."
                }
                _native3DViewportFail $h $message
            }
        }
        return
    }
    # OCCT's STEP reader writes this bounded diagnostic to the native stdout.
    # Preserve it in the worker log without consuming the protocol response.
    if {[dict get $r ready] && [dict get $r busy] eq {render} &&
        [_native3DViewportStepDiagnostic $r $line]} {return}
    after cancel [dict get $r timer];dict set r timer {}
    if {![dict get $r ready]} {
        if {$line ne {GX3DE_VIEWER_WORKER_READY}} {_native3DViewportFail $h {Invalid Native3D worker greeting};return}
        dict set r ready 1
        set transport [list frame_transport [_native3dGuiFrameTransport]]
        if {$::tcl_platform(os) eq {Linux} && [tk windowingsystem] eq {x11} &&
            [dict get $r source kind] eq {managed_layers} &&
            [datasetPublicationV2DictDefault [dict get $r options] direct_presentation 0] &&
            ![datasetPublicationV2DictDefault $r direct_retry 0]} {
            set transport [list frame_transport native_x11 [winfo id [dict get $r widget].canvas]]
        }
        dict set r transport_requested [lindex $transport 1]
        dict set r queue [linsert [dict get $r queue] 0 [list transport $transport]]
        dict set ::GX::Native3DCanvas::instances $h $r
        _native3DViewportNext $h;return
    }
    if {([dict get $r busy] ne {sketch_resources} && [string length $line]>4194304) ||
        [catch {llength $line} n] || $n!=2} {
        _native3DViewportFail $h {Invalid Native3D worker response; rebind to recover.}
        return
    }
    if {[lindex $line 0] ne {ok}} {
        set diagnostic [string range [lindex $line 1] 0 1800]
        set message "Native renderer: $diagnostic"
        set source [dict get $r source]
        if {[dict get $r busy] eq {render} &&
            [datasetPublicationV2DictDefault $source unavailable_policy strict] eq {omit} &&
            [regexp {^3D layer ([^ ]+) \(} $diagnostic -> layer] &&
            [dict exists $r scene layers $layer]} {
            # A decoder rejected a specific layer. A different graphics backend
            # cannot repair the source, so report its identity to the owner.
            _native3DViewportFail $h $message error [dict create failed_layer $layer]
            return
        }
        if {[dict get $r busy] eq {sketch_resources} && [dict get $r frame_presented]} {
            dict set r busy {};dict set r active_request {};dict set r status ready
            dict set r sketch_resource_error $message
            dict set ::GX::Native3DCanvas::instances $h $r
            [dict get $r widget].status configure -text $message
            _native3DViewportNext $h
            return
        }
        if {[dict get $r busy] eq {navigate} && [dict get $r frame_presented] &&
            [regexp {^Native renderer: (dolly camera: INVALID_ARGUMENT|zoom orthographic camera: RANGE)$} $message]} {
            # The worker rolls back an invalid camera batch before replying.
            # Keep the last frame and let the next valid command proceed.
            dict set r busy {};dict set r active_request {};dict set r status ready
            dict set ::GX::Native3DCanvas::instances $h $r
            [dict get $r widget].status configure -text {Zoom limit reached. Reverse zoom or choose Fit.}
            _native3DViewportNext $h
            return
        }
        if {![_native3DViewportRetryFrameTransport $h] && ![_native3DViewportSoftwareRetry $h $message 0]} {_native3DViewportFail $h $message}
        return
    }
    if {![_native3DViewportValid $h]} return
    set r [_native3DViewportRecord $h]
    set result [lindex $line 1];set kind [dict get $r busy];set w [dict get $r widget]
    set request [dict get $r active_request]
    dict set r active_request {}
    if {![catch {dict get $result projection_snapshot} snapshot]} {dict set r projection_snapshot $snapshot}
    if {$kind eq {transport}} {
        if {![dict exists $result frame_transport] || ![dict exists $result lossless] || ![dict get $result lossless]} {_native3DViewportFail $h {Native renderer rejected lossless frame transport; install matching CORE binary.};return}
        dict set r frame_transport [dict get $result frame_transport]
        dict set r busy {};dict set ::GX::Native3DCanvas::instances $h $r
        _native3DViewportNext $h;return
    }
    if {$kind eq {navcube_probe}} {
        lassign [dict get $r navcube_pointer] x y
        dict set r busy {};dict set ::GX::Native3DCanvas::instances $h $r
        if {$result>0} {set next camera;set request [list navcube_click $x $y [file join [dict get $r directory] frame.png]]} else {set next pick;set request [_native3DViewportPickRequest $r $x $y]}
        ::GX::_native3DViewportQueue $h $next $request
        return
    }
    if {$kind eq {projection}} {
        dict set r busy {};dict set r status ready;dict set ::GX::Native3DCanvas::instances $h $r
        if {[dict exists $r projection_snapshot]} {event generate $w.canvas <<GXNative3DFrame>>}
        _native3DViewportNext $h;return
    }
    if {$kind eq {capabilities}} {
        if {{exact_planar_cell_field} ni $result} {_native3DViewportFail $h {The installed Native3D binary lacks exact planar cell-field support; install a compatible precompiled CORE.};return}
        dict set r busy {};dict set ::GX::Native3DCanvas::instances $h $r
        _native3DViewportNext $h;return
    }
    if {$kind in {pick context_pick}} {
        # Consumers can project a miss, or a hit through a model aperture,
        # into their own logical picking plane using the actual pointer.
        dict set result view_pixel [lrange $request 1 2]
        if {[dict get $r source kind] eq {cell_field} && [dict get $result hit]} {
            set layer [dict get $r scene layers canonical_cell_field]
            foreach {native rows idkey datasetkey} {cell_index mesh_cells source_cell_id dataset_id point_index mesh_nodes source_node_id source_dataset_id} {
                if {![dict exists $result $native] || [dict get $result $native]<0} continue
                set index [dict get $result $native];set records [dict get $layer $rows]
                if {$index>=[llength $records]} {_native3DViewportFail $h {Native pick exceeds the retained canonical mesh; rebind explicitly.};return}
                dict set result $idkey [lindex [lindex $records $index] 0]
                dict set result ${idkey}_dataset_id [dict get $layer $datasetkey]
                dict set result ${idkey}_row_ordinal $index
            }
        }
        if {[datasetPublicationV2DictDefault [dict get $r options] pick_marker 1] &&
            [catch {set r [_native3DViewportPresentFrame $r]} message]} {_native3DViewportFail $h $message;return}
        dict set r selection $result;dict set r busy {};dict set r status ready
        dict set ::GX::Native3DCanvas::instances $h $r
        $w.status configure -text [expr {[dict get $result hit]?{Geometry selected}:{No geometry at pointer}}]
        set intent [expr {$kind eq {context_pick} ? {context_menu} : {select}}]
        _native3DViewportEmit $h selected [dict create native_pick $result generation $generation source [dict get $r source] intent $intent]
        if {[dict exists $::GX::Native3DCanvas::instances $h]} {_native3DViewportNext $h}
        return
    }
    if {[dict get $r recovering] && $kind eq {render}} {
        # The previous image stays visible until the recovered camera renders.
        dict set r busy {};dict set ::GX::Native3DCanvas::instances $h $r
        _native3DViewportNext $h
        return
    }
    if {[catch {set r [_native3DViewportPresentFrame $r]} message]} {_native3DViewportFail $h $message;return}
    if {[dict get $r recovering]} {dict set r recovering 0}
    foreach key {camera_position camera_target camera_up projection vertical_fov_degrees near_clip far_clip orthographic_height} {
        if {![dict exists $result $key]} continue
        set value [dict get $result $key]
        if {$key in {camera_position camera_target camera_up} && [string first {;} $value]>=0} {set value [split $value {;}]}
        dict set r camera $key $value
    }
    if {$kind eq {render}} {dict set r render_receipt $result;dict set r frame_presented 1}
    if {$kind eq {sketch_resources}} {
        dict set r sketch_resource_receipt $result
        dict unset r sketch_resource_error
    }
    dict set r result $result;dict set r busy {};dict set r status ready
    dict set ::GX::Native3DCanvas::instances $h $r
    if {[dict exists $r projection_snapshot]} {event generate $w.canvas <<GXNative3DFrame>>}
    $w.status configure -text [expr {[dict get $r software_retry] ? {Ready · Mesa software fallback} : {Ready}}]
    foreach id {fit reset front top} {$w.tools.$id state !disabled}
    _native3DViewportEmit $h [expr {$kind eq {render} ? {ready} : {view_changed}}] [dict create camera [dict get $r camera] generation $generation]
    if {[dict exists $::GX::Native3DCanvas::instances $h]} {_native3DViewportNext $h}
}
proc ::GX::_native3DViewportRetryFrameTransport {h} {
    set r [_native3DViewportRecord $h]
    if {[datasetPublicationV2DictDefault $r transport_requested {}] ne {native_x11} ||
        [dict get $r direct_retry] || [dict get $r frame_presented]} {return 0}
    set queue [dict get $r queue]
    if {[dict get $r busy] eq {render}} {
        set queue [linsert $queue 0 [list render [dict get $r active_request]]]
    }
    _native3DViewportStop $h
    dict set ::GX::Native3DCanvas::instances $h direct_retry 1
    dict set ::GX::Native3DCanvas::instances $h queue $queue
    _native3DViewportStart $h
    return 1
}
proc ::GX::_native3DViewportRecover {h} {
    set r [_native3DViewportRecord $h]
    if {![dict get $r frame_presented] || [dict get $r recovery_attempted] ||
        [dict get $r last_render_request] eq {} || [dict get $r camera] eq {} ||
        [dict get $r source kind] ni {cell_field managed_artifact managed_layers demo}} {return 0}
    if {![_native3DViewportValid $h]} {return 1}
    set request [dict get $r last_render_request]
    set photo [dict get $r photo]
    if {$photo ne {}} {lset request 3 [image width $photo];lset request 4 [image height $photo]}
    # Retry only presentation, never the action that was interrupted.
    # A configured Hardware worker restarts with that same graphics policy.
    _native3DViewportStop $h
    dict set ::GX::Native3DCanvas::instances $h recovery_attempted 1
    dict set ::GX::Native3DCanvas::instances $h recovering 1
    dict set ::GX::Native3DCanvas::instances $h status loading
    if {[dict get $r source kind] eq {cell_field}} {_native3DViewportQueue $h capabilities [list capabilities]}
    if {[datasetPublicationV2DictDefault $r projection_users 0]} {_native3DViewportQueue $h projection [list projection enable 1]}
    _native3DViewportQueue $h render $request
    native3DViewportCamera $h [dict get $r camera]
    return 1
}
# Auto may retry an initial read-only frame once using the existing Software
# execution policy. Never replay a camera/edit command or a completed frame.
proc ::GX::_native3DViewportSoftwareRetry {h message exited} {
    set r [_native3DViewportRecord $h]
    if {[dict get $r software_retry] || [dict get $r frame_presented] ||
        ![dict get $r ready] || [dict get $r busy] ne {render} ||
        [dict get [native3dGraphicsPolicy] execution] ne {Auto}} {return 0}
    # A dead initial renderer is safe to retry: this worker admits only the
    # read-only scene protocol. Structured scientific errors are not retried.
    if {!$exited && ![regexp -nocase {^Native renderer: (render scene:|create pixel target:).*\m(OpenGL|GLX|MSAA|framebuffer|depth peeling|shadow)\M} $message]} {return 0}
    if {![_native3DViewportValid $h]} {return 1}
    set request [dict get $r active_request]
    if {[lindex $request 0] ne {render}} {return 0}
    set diagnostic [_native3DViewportLogTail $r]
    if {$diagnostic ne {}} {append message "\n" $diagnostic}
    set pending [dict get $r queue]
    _native3DViewportStop $h
    set r [_native3DViewportRecord $h]
    dict set r software_retry 1;dict set r hardware_error $message
    set initial {}
    if {[dict get $r source kind] eq {cell_field}} {lappend initial [list capabilities [list capabilities]]}
    if {[datasetPublicationV2DictDefault $r projection_users 0]} {lappend initial [list projection [list projection enable 1]]}
    lappend initial [list render $request]
    dict set r queue [concat $initial $pending];dict set r status loading
    dict set ::GX::Native3DCanvas::instances $h $r
    [dict get $r widget].status configure -text {Retrying with Mesa software rendering…}
    _native3DViewportStart $h
    return 1
}
proc ::GX::_native3DViewportLogTail {r} {
    set path [dict get $r worker_log]
    if {$path eq {} || ![file isfile $path]} {return {}}
    if {[catch {
        set f [open $path r]
        try {seek $f [expr {max(0,[file size $path]-4096)}];set text [read $f 4096]} finally {close $f}
    }]} {return {}}
    return [string trim $text]
}
proc ::GX::_native3DViewportPresentFrame {r} {
    if {[dict get $r frame_transport] eq {native_x11}} {return $r}
    set png [file join [dict get $r directory] frame.png]
    if {![::GX::Engine3D::pngComplete $png]} {error {Renderer returned an incomplete frame}}
    if {[dict get $r photo] eq {}} {dict set r photo [image create photo]}
    [dict get $r photo] configure -file $png
    set w [dict get $r widget]
    $w.canvas delete native_frame
    $w.canvas create image 0 0 -anchor nw -image [dict get $r photo] -tags native_frame
    if {[::GX::datasetPublicationV2DictDefault $r projection_users 0]} {$w.canvas lower native_frame}
    return $r
}
proc ::GX::_native3DViewportSourceLabel {record} {
    switch -- [dict get $record source kind] {
        demo {return {RAM demo · display only · no Dataset}}
        cell_field {return [dict get $record scene caption]}
        cad_sketch {return [dict get $record scene caption]}
        managed_artifact - managed_layers {return [dict get $record scene caption]}
        retained_layers {return [dict get $record scene caption]}
        scientific_document {return [dict get $record scene caption]}
        default {return {Scientific scene · public Viewer Provider binding}}
    }
}
proc ::GX::_native3DViewportStop {h} {
    set r [_native3DViewportRecord $h]
    foreach key {timer resize guard start} {if {[dict get $r $key] ne {}} {after cancel [dict get $r $key];dict set r $key {}}}
    set ch [dict get $r worker]
    if {$ch ne {}} {
        fileevent $ch readable {}
        # The channel owns exactly this component's isolated worker processes.
        set token retiring:[incr ::GX::Native3DCanvas::serial]
        set processes [pid $ch]
        dict set ::GX::Native3DCanvas::retiring $token [dict create channel $ch pids $processes directory [dict get $r directory] cleanup 0 timer [after 1000 [list ::GX::_native3DViewportRetireKill $token]]]
        foreach process $processes {catch {exec kill -TERM -- $process}}
        fileevent $ch readable [list ::GX::_native3DViewportRetireReadable $token]
    }
    dict set r worker {};dict set r ready 0;dict set r busy {};dict set r active_request {};dict set r queue {}
    dict set ::GX::Native3DCanvas::instances $h $r
}
proc ::GX::_native3DViewportRetireKill {token} {
    if {![dict exists $::GX::Native3DCanvas::retiring $token]} return
    set record [dict get $::GX::Native3DCanvas::retiring $token]
    foreach process [dict get $record pids] {catch {exec kill -KILL -- $process}}
}
proc ::GX::_native3DViewportRetireReadable {token} {
    if {![dict exists $::GX::Native3DCanvas::retiring $token]} return
    set record [dict get $::GX::Native3DCanvas::retiring $token];set ch [dict get $record channel]
    catch {read $ch 65536}
    if {![eof $ch]} return
    fileevent $ch readable {};after cancel [dict get $record timer]
    # Same existing CORE process-channel pattern: EOF makes the blocking close
    # a wait/reap of an exited child, never a wait on native computation.
    fconfigure $ch -blocking 1;catch {close $ch}
    dict unset ::GX::Native3DCanvas::retiring $token
    if {[dict get $record cleanup]} {
        set pending 0
        dict for {other item} $::GX::Native3DCanvas::retiring {if {[dict get $item directory] eq [dict get $record directory]} {set pending 1}}
        if {!$pending} {catch {file delete -force -- [dict get $record directory]}}
    }
}
proc ::GX::_native3DViewportFail {h message {status error} {detail {}}} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} return
    set r [_native3DViewportRecord $h]
    if {$status eq {error} && [dict get $r software_retry] && ![dict get $r frame_presented]} {
        set detail [_native3DViewportLogTail $r]
        set message "Hardware initialization failed: [dict get $r hardware_error]\nMesa software initialization failed: $message"
        if {$detail ne {}} {append message "\n" $detail}
    }
    _native3DViewportStop $h
    dict set ::GX::Native3DCanvas::instances $h status $status
    dict set ::GX::Native3DCanvas::instances $h error $message
    set w [dict get $::GX::Native3DCanvas::instances $h widget]
    if {[winfo exists $w]} {$w.status configure -text $message;foreach id {fit reset front top} {$w.tools.$id state disabled}}
    _native3DViewportEmit $h error [dict merge $detail [dict create message $message status $status]]
}
proc ::GX::_native3DViewportTimeout {h generation} {if {[dict exists $::GX::Native3DCanvas::instances $h]&&[dict get $::GX::Native3DCanvas::instances $h generation]==$generation} {_native3DViewportFail $h {Native3D request timed out after 45 seconds; rebind to recover.}}}
proc ::GX::_native3DViewportGuard {h} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]||![_native3DViewportValid $h]} return
    set r [_native3DViewportRecord $h]
    if {[dict get $r worker] ne {}} {
        set log [dict get $r worker_log]
        if {[file exists $log]&&[file size $log]>4194304} {_native3DViewportFail $h {Native3D worker exceeded the diagnostic output budget};return}
        dict set ::GX::Native3DCanvas::instances $h guard [after 1000 [list ::GX::_native3DViewportGuard $h]]
    }
}
proc ::GX::_native3DViewportExposed {h} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} return
    set r [_native3DViewportRecord $h]
    # Repaint revealed X11 pixels promptly. A real resize already scheduled
    # by Configure keeps its own debounce and takes priority.
    if {[dict get $r frame_transport] eq {native_x11} && [dict get $r resize] eq {}} {
        dict set ::GX::Native3DCanvas::instances $h resize [after idle [list ::GX::_native3DViewportSized $h]]
    }
}
proc ::GX::_native3DViewportResize {h} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} return
    set r [_native3DViewportRecord $h]
    if {[dict get $r resize] ne {}} {after cancel [dict get $r resize]}
    dict set ::GX::Native3DCanvas::instances $h resize [after 180 [list ::GX::_native3DViewportSized $h]]
}
proc ::GX::_native3DViewportSized {h} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} return
    dict set ::GX::Native3DCanvas::instances $h resize {}
    set r [_native3DViewportRecord $h];set w [dict get $r widget]
    if {[dict get $r scene] eq {}||![winfo ismapped $w]||[dict get $r status] in {error stale_source}} return
    if {[dict get $r busy] ne {}||[llength [dict get $r queue]]} {_native3DViewportResize $h;return}
    if {[dict get $r ready]} {_native3DViewportQueue $h resize [list viewport [expr {max(160,[winfo width $w.canvas])}] [expr {max(160,[winfo height $w.canvas])}] [file join [dict get $r directory] frame.png]]}
}
proc ::GX::_native3DViewportPress {h x y} {set r [_native3DViewportRecord $h];focus [dict get $r widget].canvas;dict set ::GX::Native3DCanvas::instances $h press [list $x $y 0]}
proc ::GX::_native3DViewportDrag {h mode x y released} {
    set r [_native3DViewportRecord $h]
    if {![dict exists $r press]} return
    lassign [dict get $r press] px py moved
    set dx [expr {$x-$px}];set dy [expr {$y-$py}]
    if {$released} {dict unset ::GX::Native3DCanvas::instances $h press}
    if {!$moved && abs($dx)+abs($dy)<4} {
        if {!$released} return
        if {![_native3DViewportValid $h]} return
        if {[datasetPublicationV2DictDefault [dict get $r options] orbit_enabled 1]} {
            _native3DViewportQueue $h navcube_probe [list navcube_pick $x $y]
        } else {
            native3DViewportPick $h $x $y
        }
    } elseif {$dx!=0 || $dy!=0} {
        # Submit incremental moves. The worker queue batches moves that arrive
        # during a frame and applies them in order to the retained scene.
        if {!$released} {dict set ::GX::Native3DCanvas::instances $h press [list $x $y 1]}
        native3DViewportNavigate $h $mode $dx $dy
    }
}
proc ::GX::native3DViewportSubscribe {h event callback} {
    _native3DViewportRecord $h
    if {$event ni $::GX::Native3DCanvas::events||![llength $callback]} {error {Invalid Native3D event or callback prefix}}
    set token sub:[incr ::GX::Native3DCanvas::serial]
    dict set ::GX::Native3DCanvas::instances $h subscribers $token [list $event $callback]
    return $token
}
proc ::GX::native3DViewportUnsubscribe {h token} {_native3DViewportRecord $h;dict unset ::GX::Native3DCanvas::instances $h subscribers $token}
proc ::GX::_native3DViewportEmit {h event detail} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} return
    dict for {token subscriber} [dict get $::GX::Native3DCanvas::instances $h subscribers] {
        lassign $subscriber wanted callback
        if {$wanted eq $event} {catch {{*}$callback $h $event $detail}}
    }
}
proc ::GX::native3DViewportInspect {h} {
    set r [_native3DViewportRecord $h];set worker [dict get $r worker]
    return [dict create api_id NATIVE_3D_GUI_HOST_API_v2 handle $h widget [dict get $r widget] status [dict get $r status] generation [dict get $r generation] source [dict get $r source] camera [dict get $r camera] selection [datasetPublicationV2DictDefault $r selection {}] result [dict get $r result] error [dict get $r error] software_retry [dict get $r software_retry] hardware_error [dict get $r hardware_error] worker_policy [dict get $r worker_policy] frame_transport [dict get $r frame_transport] render_receipt [datasetPublicationV2DictDefault $r render_receipt {}] worker_log [dict get $r worker_log] pending [llength [dict get $r queue]] busy [dict get $r busy] worker_pids [expr {$worker eq {} ? {} : [pid $worker]}] publication 0]
}
proc ::GX::_native3DViewportDestroyed {h widget} {if {[dict exists $::GX::Native3DCanvas::instances $h]&&$widget eq [dict get $::GX::Native3DCanvas::instances $h widget]} {native3DViewportRelease $h}}
proc ::GX::native3DViewportRelease {h} {
    if {![dict exists $::GX::Native3DCanvas::instances $h]} return
    if {[dict exists $::GX::Native3DCanvas::instances $h closing]} return
    dict set ::GX::Native3DCanvas::instances $h closing 1
    _native3DViewportStop $h
    set r [_native3DViewportRecord $h]
    _native3DViewportEmit $h released [dict create generation [dict get $r generation]]
    dict unset ::GX::Native3DCanvas::instances $h
    if {[dict get $r photo] ne {}} {catch {image delete [dict get $r photo]}}
    set pending 0
    dict for {token record} $::GX::Native3DCanvas::retiring {
        if {[dict get $record directory] eq [dict get $r directory]} {dict set ::GX::Native3DCanvas::retiring $token cleanup 1;set pending 1}
    }
    if {!$pending} {catch {file delete -force -- [dict get $r directory]}}
    catch {destroy [dict get $r widget]}
}

# Read-only compatibility projection of the genuine historical producer
# contract. This is an existing component's weak source snapshot; it creates
# no Scene/Layer registry, Dataset, editable Document or migrated payload.
proc ::GX::_native3DHistoricalDocumentSnapshot {source} {
    if {[lsort [dict keys $source]] ne {document_id kind} || [dict get $source kind] ne {scientific_document}} {error {Historical binding requires only kind=scientific_document and document_id}}
    modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    set provider [viewerProviderDefinition viewer.engine_3d engine_3d]
    if {$provider eq {}} {error {Historical consultation requires enabled Viewer Provider viewer.engine_3d/engine_3d}}
    set item [sessionWorkspaceGet [dict get $source document_id]]
    if {[dict get $item module_id] ne {plot.dataset} || [dict get $item provider_id] ne {plot_dataset_3d} || [dict get $item format] ne {gxtxt.plot_dataset.interactive_scene} || [dict get $item format_version] ne {1.0}} {
        error {Historical consultation requires plot_dataset_3d / gxtxt.plot_dataset.interactive_scene 1.0; this Document has another producer contract}
    }
    set payload [dict get $item payload]
    set view [viewerSceneValidate viewer.engine_3d engine_3d [dict get $payload viewer_scene]]
    set layers {}
    dict for {id fields} [dict get $payload layers] {
        if {[dict get $fields source_mode] ne {artifact}} {error "Historical layer $id lacks the retained artifact contract; no Dataset conversion was performed"}
        set layer [viewerLayerPrepare viewer.engine_3d engine_3d $id [dict remove $fields absolute_path attributes]]
        dict set layer absolute_path [viewerArtifactResolve [dict get $layer resource_path] [dict get $layer sha256]]
        dict set layer attributes {}
        dict set layers $id $layer
    }
    set scene [dict create provider $provider view $view layers $layers publication 0 caption "Historical Plot 3D: [dict get $item name] — read-only retained scene. Camera changes are temporary; the original Workspace and source data remain unchanged."]
    set identity [dict create document_id [dict get $item id] generation [dict get $item generation] revision [dict get $item revision] sha256 [dict get $item sha256] payload $payload layers $layers]
    return [dict create scene [native3DScenePrepare $scene] identity $identity]
}
proc ::GX::_native3DHistoricalWindowClosed {window handle actual} {
    if {$actual eq $window} {catch {native3DViewportRelease $handle}}
}
proc ::GX::native3DOpenHistoricalPlotDocument {id {parent .}} {
    if {![llength [info commands winfo]] || ![winfo exists $parent]} {error {Historical 3D consultation requires a live Tcl/Tk host; nativeWorkspaceGet remains available for read-only data}}
    set source [dict create kind scientific_document document_id $id]
    _native3DHistoricalDocumentSnapshot $source
    set digest [datasetStorageSha256Text $::GX::currentSession [list [interactiveDocumentSessionToken] $id]]
    set window .historicalPlot3D_[string range $digest 0 23]
    if {[winfo exists $window]} {raise $window;return $window}
    uiFieldDialogCreate $window $parent {Historical Plot 3D — read-only}
    wm geometry $window 820x600;wm minsize $window 420 280
    set handle [native3DViewportCreate $window.viewport]
    ttk::button $window.close -text {Close read-only view} -command [list destroy $window]
    pack $window.close -side bottom -anchor e -padx 8 -pady 6
    pack $window.viewport -fill both -expand 1
    bind $window <Destroy> +[list ::GX::_native3DHistoricalWindowClosed $window $handle %W]
    if {[catch {native3DViewportBind $handle $source} message options]} {destroy $window;return -options $options $message}
    uiFieldDialogPresent $window $window.viewport.canvas
    return $window
}
