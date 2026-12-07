# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::MagneticFieldPreview {
    variable root [file dirname [file dirname [info script]]]
    variable mounts {}
}

proc ::GX::MagneticFieldPreview::get {data key {default {}}} {
    if {[dict exists $data $key]} {return [dict get $data $key]}
    return $default
}

proc ::GX::MagneticFieldPreview::classify {context} {
    set md [dict get $context metadata]
    if {[get $md em.kind] eq {magnetostatic_2d} &&
        [get $md em.cells_dataset_id] eq [dict get $context dataset_id] &&
        [get $md em.formulation] eq {planar_2d}} {return planar}
    if {[get $md field.coordinate_system] eq {cartesian} &&
        [regexp -nocase {^(b|h)([- ]field)?$|^magnetic (field|flux density)} [get $md field.quantity]]} {return volume}
    return {}
}

proc ::GX::MagneticFieldPreview::preview {context} {
    set tabs {}
    if {[classify $context] ne {}} {lappend tabs [dict create id magnetic_field label {Magnetic Field} kind gui]}
    return [dict create tabs $tabs]
}

proc ::GX::MagneticFieldPreview::guiMount {host context} {
    variable root
    variable mounts
    set type [classify $context]
    set design [::GX::viewerGuiDesignRead [file join $root source design.gxtxt-viewer]]
    ::GX::viewerGuiDesignPreviewMount $design $host ::GX::MagneticFieldPreview::action
    set parent [::GX::datasetPreviewGuiControlConfigure $host field_panel {}]
    # Renderers fit the available viewport instead of requesting their full
    # default surface height from the Dataset Browser's split pane.
    pack propagate $parent 0
    $parent configure -height 200
    dict set mounts $host [dict create context $context type $type parent $parent pending {} viewport {} allocation {} active {}]
    ::GX::datasetPreviewGuiControlSet $host source_label [expr {$type eq {planar} ? {Planar FEM mesh} : {3D Cartesian grid}}]
    set origin [expr {$type eq {planar} ? {model origin} : {grid center}}]
    ::GX::datasetPreviewGuiControlSet $host reference "Rotate the XY reference plane around the axis vector. Positive angles follow the right-hand rule. Offset starts at the $origin."
    status $host {Choose a view and select Render.}
}

proc ::GX::MagneticFieldPreview::status {host message} {
    ::GX::datasetPreviewGuiControlSet $host status $message
}

proc ::GX::MagneticFieldPreview::action {host event} {
    variable mounts
    if {![dict exists $mounts $host]} return
    set control [dict get $event control_id]
    if {$control eq {view}} {
        set is2d [expr {[::GX::datasetPreviewGuiControlGet $host view] eq {2D}}]
        foreach field {axis_x axis_y axis_z angle offset} {
            ::GX::datasetPreviewGuiControlState $host $field [dict create enabled $is2d]
        }
        if {[dict get $mounts $host pending] eq {}} {status $host {Select Render to apply the view.}}
        return
    }
    if {$control ne {render_button} || [dict get $mounts $host pending] ne {}} return
    if {[catch {
        set mode [::GX::datasetPreviewGuiControlGet $host view]
        set plane {}
        if {$mode eq {2D}} {
            foreach field {axis_x axis_y axis_z angle offset} {
                set value [::GX::datasetPreviewGuiControlGet $host $field]
                if {[catch {expr {double($value)}} value] || ![expr {abs($value)<Inf}]} {
                    error {Enter finite numbers for the rotation axis, angle and offset.}
                }
                lappend plane [expr {$value==0 ? 0.0 : $value}]
            }
            set plane [list [lrange $plane 0 2] {*}[lrange $plane 3 4]]
        }
    } message]} {status $host $message; return}
    ::GX::datasetPreviewGuiControlState $host render_button {enabled 0}
    status $host {Preparing magnetic field…}
    # Let Tk show progress before entering the bounded readers and renderers.
    dict set mounts $host pending [after 20 [list ::GX::MagneticFieldPreview::render $host $mode $plane]]
}

proc ::GX::MagneticFieldPreview::planarSpec {id} {
    ::GX::modulePublicApiActivate math.electromagnetic_simulation ELECTROMAGNETIC_SIMULATION_API_v1
    set info [::GX::ElectromagneticSimulation::fieldDescribe $id]
    set roles [dict get $info roles]
    set binding [dict create schema GXTXT_CELL_FIELD_BINDING_v1 nodes_dataset_id [dict get $info nodes_dataset_id]]
    foreach {field role} {
        node_id_variable_id node_id_variable_id x_variable_id node_x_variable_id y_variable_id node_y_variable_id
        cell_id_variable_id cell_id_variable_id node_variable_ids node_variable_ids scalar_variable_id scalar_variable_id
    } {dict set binding $field [dict get $roles $role]}
    return [::GX::PlotDatasetAPIv4::cellFieldSpec $id [dict get $roles cell_x_variable_id] \
        [dict get $roles cell_y_variable_id] $binding {Magnetic flux density |B|}]
}

proc ::GX::MagneticFieldPreview::axisName {variable} {
    foreach field {semantic_role name canonical variable_id} {
        if {[regexp -nocase {^(?:coordinate[._ -])?([xyz])(?:[._ -]coordinate)?(?:_m)?$} [get $variable $field] -> name]} {
            return [string tolower $name]
        }
    }
    return {}
}

proc ::GX::MagneticFieldPreview::magneticUnitScale {unit kind} {
    set unit [string map {μ u µ u { } {}} $unit]
    set family [expr {$kind eq {H} ? {A/m} : {T}}]
    # The Unit registry handles supported synonyms. Common magnetic prefixes
    # also need explicit factors on older P012 registries that lack them.
    if {[string match "*$family" $unit]} {
        set prefix [string range $unit 0 end-[string length $family]]
        set prefixes {{} 1.0 k 1e3 m 1e-3 u 1e-6 n 1e-9 p 1e-12}
        if {[dict exists $prefixes $prefix]} {return [dict get $prefixes $prefix]}
    }
    if {$kind eq {B} && $unit eq {G}} {return 1e-4}
    if {$unit ne {} && ![catch {::GX::unitRegistryConvertValues $unit $family {1}} converted]} {
        return [lindex $converted 0]
    }
    error "Unit '$unit' is incompatible with magnetic quantity $kind ($family)."
}

proc ::GX::MagneticFieldPreview::magneticQuantity {metadata variables} {
    set quantity [dict get $metadata field.quantity]
    if {[regexp -nocase {^h([- ]field)?$|^magnetic field (strength|intensity)} $quantity]} {return H}
    if {[regexp -nocase {^b([- ]field)?$|^magnetic flux density} $quantity]} {return B}
    set units [list [get $metadata field.unit]]
    if {[lindex $units 0] eq {}} {
        foreach v $variables {if {[get $v rank] eq {3}} {lappend units [get $v unit]}}
    }
    set kinds {}
    foreach unit [lsort -unique $units] {
        foreach kind {B H} {if {![catch {magneticUnitScale $unit $kind}]} {dict set kinds $kind 1}}
    }
    if {[dict size $kinds]!=1} {error {Declare whether the magnetic field is flux density B or field strength H.}}
    return [lindex [dict keys $kinds] 0]
}

proc ::GX::MagneticFieldPreview::gridBinding {context} {
    set md [dict get $context metadata]
    set unit [get $md field.unit]
    set variables [dict get $context variables]
    set kind [magneticQuantity $md $variables]
    if {$unit eq {}} {
        set unit [expr {$kind eq {H} ? {A/m} : {T}}]
    }
    set targetScale [magneticUnitScale $unit $kind]
    # Admit only real rank-three variables with declared coordinate identities.
    set all {};set fields {};set groups {};set scales {};set unitError {}
    foreach v $variables {
        set id [dict get $v variable_id]
        dict set all $id $v
        if {[get $v rank] != 3 || [get $v dtype] ni {float16 float32 float64 int16 int32 int64 uint16 uint32}} continue
        if {[catch {magneticUnitScale [get $v unit] $kind} scale]} {set unitError $scale;continue}
        dict set scales $id [expr {$scale/$targetScale}]
        set group [get $v group_id]
        if {$group eq {}} {lappend fields $id} else {dict lappend groups $group $id}
    }
    if {[llength $fields]==1 && ![dict size $groups]} {
        set selected $fields
    } elseif {![llength $fields] && [dict size $groups]==1 && [llength [lindex [dict values $groups] 0]]==3 &&
        [get $md field.component_basis] eq {cartesian}} {
        set selected [lindex [dict values $groups] 0]
    } else {
        if {$unitError ne {}} {error $unitError}
        error {Expected one magnetic scalar or one Cartesian vector group with three real components.}
    }
    set first [dict get $all [lindex $selected 0]]
    set shape [::GX::datasetSchemaV3SplitIds [dict get $first shape]]
    set axes [::GX::datasetSchemaV3SplitIds [dict get $first coordinate_variable_ids]]
    set dims [::GX::datasetSchemaV3SplitIds [dict get $first dimension_ids]]
    if {[llength $shape]!=3 || [llength $axes]!=3 || [llength $dims]!=3 || [llength [lsort -unique $dims]]!=3} {
        error {The magnetic grid requires three independent coordinate axes.}
    }
    set count 1;set names {}
    foreach n $shape axis $axes dim $dims {
        set v [dict get $all $axis]
        if {$n<2 || [get $v rank]!=1 || [::GX::datasetSchemaV3SplitIds [dict get $v shape]] ne [list $n] ||
            [::GX::datasetSchemaV3SplitIds [dict get $v dimension_ids]] ne [list $dim]} {
            error {A coordinate variable does not match its declared grid dimension.}
        }
        lappend names [axisName $v]
        set count [expr {$count*$n}]
    }
    if {$count>262144} {error {This preview supports up to 262144 regular grid nodes.}}
    if {[lsort $names] ne {x y z}} {error {Declare the Cartesian X, Y and Z coordinate axes in the grid schema.}}
    foreach id $selected {
        foreach key {shape coordinate_variable_ids dimension_ids} {
            if {[dict get $all $id $key] ne [dict get $first $key]} {error {Magnetic components must share the same grid.}}
        }
    }
    return [dict create variables $all axes $axes names $names fields $selected shape $shape unit $unit scales $scales]
}

proc ::GX::MagneticFieldPreview::readGrid {context} {
    set binding [gridBinding $context]
    set id [dict get $context dataset_id]
    set handle [::GX::datasetAccessOpen [dict get $context session] $id]
    try {
        set axes {};set fields {}
        foreach axis [dict get $binding axes] n [dict get $binding shape] {
            set item [::GX::datasetAccessReadHyperslab $handle $axis {0} [list $n]]
            lappend axes [::GX::unitRegistryConvertValues [dict get $binding variables $axis unit] m [dict get $item values]]
        }
        foreach v [dict get $binding fields] {
            set item [::GX::datasetAccessReadHyperslab $handle $v {0 0 0} [dict get $binding shape]]
            set values [dict get $item values]
            set scale [dict get $binding scales $v]
            if {$scale!=1.0} {set values [lmap value $values {expr {$scale*$value}}]}
            lappend fields $values
        }
    } finally {::GX::datasetAccessClose $handle}
    return [dict merge $binding [dict create coordinates $axes values $fields]]
}

proc ::GX::MagneticFieldPreview::sourceCurrent {host context} {
    # Render's presentation turn validates the full mount at both boundaries.
    # Each derived model separately fences its canonical scientific inputs.
    set active [dict get [::GX::_datasetPreviewGuiPresentationRequire $host] context]
    if {[dict get $active token] ne [dict get $context token] || [dict get $active dataset_id] ne [dict get $context dataset_id]} {
        error {The field Dataset changed. Reopen its Preview.}
    }
}

proc ::GX::MagneticFieldPreview::surfaceModel {section series unit} {
    set series [dict merge $series [dict create id section kind cell_field axis left points {} \
        mesh_nodes [dict get $section nodes] mesh_cells [dict get $section cells] scalar_unit $unit]]
    set axes {x {label {Plane U (m)}} left {label {Plane V (m)}}}
    set panel [dict create id section aspect xy_equal axes $axes series [list $series]]
    return [dict create title {Magnetic field section} panels [list $panel]]
}

proc ::GX::MagneticFieldPreview::profileModel {section source unit} {
    set points {};set breaks {};set rows {};set k 0
    foreach segment [lsort -real -index 0 [dict get $section segments]] {
        lassign $segment lo hi value row
        lappend points [list $lo $value] [list $hi $value]
        lappend breaks [expr {$k+1}];incr k 2
        lappend rows $row $row
    }
    set data [dict create id intersection kind line axis left points $points breaks $breaks source_rows $rows \
        source_descriptors [dict get $source source_descriptors] style {line_width 2}]
    set axes [dict create x [dict create label {Distance along intersection (m)}] left [dict create label "Magnetic flux density |B| ($unit)"]]
    return [dict create title {Field along the plane intersection} panels [list [dict create id intersection axes $axes series [list $data]]]]
}

proc ::GX::MagneticFieldPreview::clearView {host} {
    variable mounts
    set h [dict get $mounts $host viewport]
    if {$h ne {}} {catch {::GX::native3DViewportRelease $h};dict set mounts $host viewport {}}
    set alloc [dict get $mounts $host allocation]
    if {$alloc ne {}} {catch {::GX::resourceManagementRelease [dict get $alloc id]};dict set mounts $host allocation {}}
    set parent [dict get $mounts $host parent]
    if {[winfo exists $parent]} {foreach child [winfo children $parent] {destroy $child}}
}

proc ::GX::MagneticFieldPreview::present {host mode note} {
    variable mounts
    set parent [dict get $mounts $host parent]
    set view [expr {$mode eq {2D} ? {section} : {volume}}]
    set previous [dict get $mounts $host active]
    if {$previous ne {} && $previous ne $view} {pack forget $parent.$previous}
    if {![winfo ismapped $parent.$view]} {pack $parent.$view -fill both -expand 1}
    dict set mounts $host active $view
    status $host $note
}

proc ::GX::MagneticFieldPreview::show3D {host source} {
    variable mounts
    set path [dict get $mounts $host parent].volume
    set h [::GX::native3DViewportCreate $path {axes_world 1 height 200 width 320}]
    dict set mounts $host viewport $h
    try {
        ::GX::native3DViewportBind $h $source
    } on error {message options} {
        catch {::GX::native3DViewportRelease $h}
        if {[dict exists $mounts $host]} {dict set mounts $host viewport {}}
        return -options $options $message
    }
}

proc ::GX::MagneticFieldPreview::sectionIdentity {host context} {
    variable mounts
    set id [dict get $context dataset_id]
    if {[dict get $mounts $host type] eq {planar}} {
        return [::GX::PlotDatasetAPIv4::cellFieldSourceIdentity [planarSpec $id]]
    }
    return [list [::GX::sessionInspectionDatasetPayload $id [dict get $context session]] \
        [::GX::datasetViewerScientificIdentity $id]]
}

proc ::GX::MagneticFieldPreview::prepareSection {host context plane identity} {
    variable mounts
    set type [dict get $mounts $host type]
    if {$type eq {planar}} {
        if {![dict exists $mounts $host planar] || [dict get $mounts $host planar_identity] ne $identity} {
            set spec [dict get $identity spec]
            set series [lindex [dict get [lindex [dict get $spec panels] 0] series] 0]
            set axes {x {display_unit m} left {display_unit m}}
            dict set mounts $host planar [::GX::PlotDatasetAPIv4::_cellFieldSeries $series $axes [dict get $identity sources]]
            dict set mounts $host planar_identity $identity
        }
        set series [dict get $mounts $host planar]
        set unit [dict get $series scalar_unit]
        set section [::gxtxt_magnetic_section mesh {*}$plane [dict get $series mesh_nodes] [dict get $series mesh_cells]]
    } else {
        set grid [currentGrid $host $context $identity]
        set unit [dict get $grid unit]
        set series {}
        set section [::gxtxt_magnetic_section grid {*}$plane [dict get $grid coordinates] [dict get $grid values] [dict get $grid names]]
    }
    sourceCurrent $host $context
    if {[sectionIdentity $host $context] ne $identity} {error {The field Dataset changed during preparation. Reopen its Preview.}}
    switch -- [dict get $section kind] {
        empty {return [dict create model {} note {No drawable intersection at this plane and offset.}]}
        profile {
            set model [profileModel $section $series $unit]
            set note {The plane cuts a line through the planar FEM mesh. Each segment retains its original cell value.}
        }
        surface {
            set model [surfaceModel $section $series $unit]
            set note [expr {$type eq {planar} ? {Coplanar section of the original FEM mesh.} :
                {Trilinearly sampled section. Display cells are clipped to the source grid.}}]
        }
    }
    return [dict create model $model note $note]
}

proc ::GX::MagneticFieldPreview::presentSection {host result key} {
    variable mounts
    set section [dict get $mounts $host parent].section
    if {![winfo exists $section]} {ttk::frame $section}
    if {[get [dict get $mounts $host] section_key] ne $key} {
        # Build a changed plot before retiring the currently visible one.
        set old [get [dict get $mounts $host] section_plot]
        set plot {}
        if {[dict get $result model] ne {}} {
            set plot [expr {$old eq "$section.a" ? "$section.b" : "$section.a"}]
            ::GX::PlotDatasetAPIv4::widgetCreate $plot [dict get $result model] {prepared_model 1 retain_presentation 1}
        }
        if {$old ne {}} {destroy $old}
        if {$plot ne {}} {pack $plot -fill both -expand 1}
        dict set mounts $host section_plot $plot
        dict set mounts $host section_key $key
        dict set mounts $host section_note [dict get $result note]
    }
    present $host 2D [dict get $mounts $host section_note]
}

proc ::GX::MagneticFieldPreview::render {host mode plane {attempt 0}} {
    variable mounts
    if {![dict exists $mounts $host]} return
    dict set mounts $host pending {}
    if {[catch {::GX::_datasetPreviewGuiPresentationCall $host [list renderCurrent $host $mode $plane $attempt]} message options] &&
        [dict exists $mounts $host] && [get $options -errorcode] ne {GX PREVIEW GUI RETIRED_AFTER_CALLBACK}} {
        catch {status $host $message}
        catch {::GX::datasetPreviewGuiControlState $host render_button {enabled 1}}
    }
}

proc ::GX::MagneticFieldPreview::renderCurrent {host mode plane attempt} {
    variable root
    variable mounts
    set context [dict get $mounts $host context]
    set id [dict get $context dataset_id]
    set type [dict get $mounts $host type]
    try {
        sourceCurrent $host $context
        ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
        if {![llength [info commands ::gxtxt_magnetic_section]]} {
            load [file join $root native libgxmagneticpreview.so] Gxmagneticpreview
        }
        if {$mode eq {3D}} {
            set h [dict get $mounts $host viewport]
            if {$h ne {}} {
                set view [::GX::native3DViewportInspect $h]
                if {[dict get $view status] ni {error stale_source} && [::GX::_native3DViewportValid $h]} {
                    present $host 3D [dict get $mounts $host volume_note]
                    return
                }
                set camera [dict get $view camera]
                ::GX::native3DViewportRelease $h
                dict set mounts $host viewport {}
            }
            if {$type eq {planar}} {
                set spec [planarSpec $id]
                dict set spec native_presentation {schema GXTXT_NATIVE_GRAPH_PRESENTATION_v1 graphics {background #f5f7fa cell_edges 0}}
                show3D $host [dict create kind cell_field spec $spec]
                set note {Planar FEM data in 3D at Z = 0. Color represents the original cell values.}
            } else {
                set note [showGrid3D $host $context [sectionIdentity $host $context]]
            }
            dict set mounts $host volume_note $note
            present $host 3D $note
            if {[info exists camera] && $camera ne {} && [dict get $view status] ne {stale_source}} {
                ::GX::native3DViewportCamera [dict get $mounts $host viewport] $camera
            }
            return
        }
        set identity [sectionIdentity $host $context]
        set key [list magnetic_section_v1 $type $plane $identity]
        if {[get [dict get $mounts $host] section_key] eq $key} {
            present $host 2D [dict get $mounts $host section_note]
            return
        }
        set result [::GX::datasetPreviewDerivedCache [dict get $context session] preview.magnetic_field $id $key \
            [list prepareSection $host $context $plane $identity]]
        sourceCurrent $host $context
        presentSection $host $result $key
    } on error {message options} {
        if {![dict exists $mounts $host]} return
        if {[get $options -errorcode] eq {GXTXT SCIENTIFIC_READ BUSY} && $attempt < 200} {
            # The standard Preview may still be releasing a shared read. Keep
            # one cancellable retry owned by this mount and its original inputs.
            catch {status $host {Waiting for the current Dataset read…}}
            dict set mounts $host pending [after 100 [list ::GX::MagneticFieldPreview::render $host $mode $plane [expr {$attempt+1}]]]
        } else {
            set parent [dict get $mounts $host parent]
            if {[winfo exists $parent.section] || [winfo exists $parent.volume]} {append message { Showing the previous rendering.}}
            catch {status $host $message}
        }
    } finally {
        if {[dict exists $mounts $host] && [dict get $mounts $host pending] eq {}} {
            catch {::GX::datasetPreviewGuiControlState $host render_button {enabled 1}}
        }
    }
}

proc ::GX::MagneticFieldPreview::currentGrid {host context identity} {
    variable mounts
    if {![dict exists $mounts $host grid] || [dict get $mounts $host grid_identity] ne $identity} {
        set id [dict get $context dataset_id]
        set key [list magnetic_grid_samples_v1 $identity]
        set grid [::GX::datasetPreviewDerivedCache [dict get $context session] preview.magnetic_field $id $key \
            [list prepareGrid $host $context $identity]]
        dict set mounts $host grid $grid
        dict set mounts $host grid_identity $identity
    }
    return [dict get $mounts $host grid]
}
proc ::GX::MagneticFieldPreview::prepareGrid {host context identity} {
    set grid [readGrid $context]
    if {[sectionIdentity $host $context] ne $identity} {error {The source grid changed while it was read. Reopen its Preview.}}
    return $grid
}

proc ::GX::MagneticFieldPreview::prepareGrid3D {host context identity path} {
    set grid [currentGrid $host $context $identity]
    set result [::gxtxt_magnetic_section points [dict get $grid coordinates] [dict get $grid values] [dict get $grid names] $path]
    if {[sectionIdentity $host $context] ne $identity} {error {The source grid changed during preparation. Reopen its Preview.}}
    # Keep one portable cache record with both the VTP and its scalar range.
    return [dict merge $result [dict create unit [dict get $grid unit] data [binary encode base64 [::GX::resourceLifecycleReadBytes $path]]]]
}

proc ::GX::MagneticFieldPreview::showGrid3D {host context identity} {
    variable mounts
    set old [dict get $mounts $host allocation]
    if {$old ne {}} {
        catch {::GX::resourceManagementRelease [dict get $old id]}
        dict set mounts $host allocation {}
    }
    set allocation [::GX::resourceManagementAllocate magnetic_preview [dict create kind directory \
        session [dict get $context session] lifetime computation]]
    dict set mounts $host allocation $allocation
    try {
        set file [file join [dict get $allocation path] volume.vtp]
        set id [dict get $context dataset_id]
        set result [::GX::datasetPreviewDerivedCache [dict get $context session] preview.magnetic_field $id \
            [list magnetic_grid_points_v1 $identity] [list prepareGrid3D $host $context $identity $file]]
        if {![file exists $file]} {::GX::resourceLifecycleWriteBytes $file [binary decode base64 -strict [dict get $result data]]}
        lassign [dict get $result range] observedLo observedHi
        lassign [list $observedLo $observedHi] lo hi
        if {$lo==$hi} {set pad [expr {.05*max(abs($lo),1e-300)}];set lo [expr {$lo-$pad}];set hi [expr {$hi+$pad}]}
        set hash [dict get [lindex $identity 0] sha256]
        set source [dict create kind managed_artifact module viewer.engine_3d provider engine_3d format vtp path $file \
            sha256 [::GX::sha256File $file] allocation_id [dict get $allocation id] \
            source_identity [dict create api_id CANONICAL_DATASET_API_v2 reference $id sha256 $hash] \
            layer [dict create scalar_array magnetic_field scalar_coloring 1 colormap viridis scalar_range "$lo;$hi" representation points point_size 4] \
            view {background_rgb {0.96;0.97;0.98} background_gradient 0 lighting 0}]
        show3D $host $source
        return "[dict get $result count] original grid points. XYZ in m. Shown values [format %.6g $observedLo] to [format %.6g $observedHi] [dict get $result unit]."
    } on error {message options} {
        catch {::GX::resourceManagementRelease [dict get $allocation id]}
        dict set mounts $host allocation {}
        return -options $options $message
    }
}

proc ::GX::MagneticFieldPreview::guiDispose {host args} {
    variable mounts
    if {![dict exists $mounts $host]} return
    set pending [dict get $mounts $host pending]
    if {$pending ne {}} {after cancel $pending}
    clearView $host
    dict unset mounts $host
}
