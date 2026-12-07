# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::SectionExtrusion {variable handoff {};variable primitiveScene {};variable nativeChoices {};variable primitiveFrame {};variable inspectionSerial 0}
proc ::GX::SectionExtrusion::nativeApi {} {
 if {[catch {::GX::modulePublicApiActivate viewer.curve_workbench CURVE_WORKBENCH_PROFILE_HANDOFF_API_v1} e]} {error "Direct native profile input requires Curve Workbench with the profile handoff API: $e"}
}
proc ::GX::SectionExtrusion::nativeList {} {
 variable nativeChoices;set nativeChoices {};set labels {}
 nativeApi
 foreach item [::GX::CurveWorkbench::ProfileHandoff::list] {
  set label "[dict get $item name] ([dict get $item family]) · [dict get $item curve_id] @ [dict get $item document_id]"
  dict set nativeChoices $label $item;lappend labels $label
 }
 .section_extrusion.native.choice configure -values $labels
 if {![llength $labels]} {error {Open a saved native primitive/profile in Curve Workbench. Editing remains with that owner; no CSV export is needed.}}
}
proc ::GX::SectionExtrusion::nativeCapture {} {
    variable ui
    variable nativeChoices
    variable handoff
    nativeApi
    if {![dict exists $nativeChoices $ui(native_choice)]} {error {Refresh and choose an open, saved Curve Workbench primitive or profile.}}
    set item [dict get $nativeChoices $ui(native_choice)]
    set captured [::GX::CurveWorkbench::ProfileHandoff::capture [dict get $item document_id] [dict get $item curve_id]]
    set previous $handoff
    set previousChoice [list $ui(source_kind) $ui(native_document) $ui(native_curve)]
    set stage [stageNativeInspection $captured]
    try {
        set handoff $captured
        set ui(source_kind) native
        set ui(native_document) [dict get $captured document_id]
        set ui(native_curve) [dict get $captured curve_id]
        save
    } on error {message options} {
        set handoff $previous
        lassign $previousChoice ui(source_kind) ui(native_document) ui(native_curve)
        lassign $stage next frame
        ::GX::native2DGeometryClose $next
        destroy $frame
        return -options $options $message
    }
    adoptNativeInspection $stage
    return "Imported [dict get $captured name] for inspection. Coordinate units: [dict get $captured coordinate_units]."
}

proc ::GX::SectionExtrusion::stageNativeInspection {captured} {
    variable inspectionSerial
    # Stage an independent view. The disposable native scene is scoped to the
    # retained resource owner. Saving the receiving Workspace leaves it valid.
    set resource [dict get $captured geometry_resource]
    set next {}
    set frame .section_extrusion.views.native.inspection[incr inspectionSerial]
    try {
        set next [::GX::native2DGeometryOpen [dict get $resource document_id]]
        set object [::GX::native2DGeometryCall $next restore_resource [dict create resource $resource]]
        # Native geometry defaults to white. Set a contrasting style only on
        # the disposable inspector object and preserve its scientific role.
        ::GX::native2DGeometryCall $next style [dict create object_token [dict get $object object_token] \
            properties [dict create color {.1 .3 .62 1} line_width 2 marker 0 selectable 0]]
        ttk::frame $frame
        canvas $frame.canvas -width 500 -height 210 -background white -highlightthickness 0
        pack $frame.canvas -fill both -expand 1
        ::GX::native2DGeometryCall $next fit_all {}
        set presentation [dict create include_construction_reference 1]
        foreach axis {x y} unit [dict get $captured coordinate_units] {
            if {$unit ne {}} {dict set presentation ${axis}_label "[string toupper $axis] ($unit)"}
        }
        ::GX::native2DGeometryViewportAttach $next $frame $frame.canvas {} $presentation
        return [list $next $frame]
    } on error {message options} {
        if {$next ne {}} {catch {::GX::native2DGeometryClose $next}}
        if {[winfo exists $frame]} {destroy $frame}
        return -options $options $message
    }
}

proc ::GX::SectionExtrusion::adoptNativeInspection {stage} {
    variable primitiveScene
    variable primitiveFrame
    if {$primitiveScene ne {}} {::GX::native2DGeometryClose $primitiveScene}
    if {$primitiveFrame ne {} && [winfo exists $primitiveFrame]} {destroy $primitiveFrame}
    lassign $stage primitiveScene primitiveFrame
    pack $primitiveFrame -fill both -expand 1
    .section_extrusion.views select .section_extrusion.views.native
}

proc ::GX::SectionExtrusion::nativeUnits {s receipt} {
 if {[dict exists $receipt coordinate_relations] && [dict size [dict get $receipt coordinate_relations]]} {error {Variable-specific native coordinate calibration is retained for inspection; normalize it through the owning native tools before physical extrusion. It is not silently replaced by a unit label.}}
 set out {};set declared 0
 foreach unit [dict get $receipt coordinate_units] {
  if {$unit in {{} 1}} {
   set unit [dict get $s declared_input_unit];set declared 1
   if {$unit in {{} 1}} {error {Native drawing lacks a physical length unit. Explicitly declare its input length unit and scale; no metres are assumed.}}
  }
  ::GX::unitRegistryConversionPlan $unit [dict get $s working_unit]
  lappend out $unit
 }
 positive [dict get $s input_scale] {Declared input scale}
 return [dict create units $out explicitly_declared_missing_unit $declared input_scale [dict get $s input_scale]]
}
proc ::GX::SectionExtrusion::nativeProfile {scene s} {
 variable handoff;variable owner
 if {$handoff eq {}} {error {Capture a native primitive/profile first}}
 nativeApi;::GX::CurveWorkbench::ProfileHandoff::validate $handoff
 if {[dict get $handoff document_id] ne [dict get $s native_document] || [dict get $handoff curve_id] ne [dict get $s native_curve]} {error {Native source choice changed; capture it explicitly}}
 if {[dict get $handoff geometry_role] ne {regular}} {error {Native construction/reference geometry is inspectable, but must be explicitly promoted in Curve Workbench before solid extrusion}}
 if {![dict exists $handoff metrics closed] || ![dict get $handoff metrics closed]} {error {Imported native primitive is open or unbounded: inspection is supported, but no solid caps or closure are invented. Close/join the profile in Curve Workbench.}}
 set units [nativeUnits $s $handoff]
 set n [dict get $s native_samples]
 if {![string is entier -strict $n] || $n<4 || $n>65536} {error {Native primitive sampling count must be4..65536}}
 set source [dict get $handoff geometry_resource]
 set definition [dict get $handoff definition]
 set policy [dict create method exact_existing_polyline requested_samples $n certified_chord_error_bound 0]
 set factors {}
 foreach unit [dict get $units units] {
     set factor [lindex [::GX::unitRegistryConvertValues $unit [dict get $s working_unit] {1}] 0]
     lappend factors [expr {$factor*[dict get $s input_scale]}]
 }
 dict set policy coordinate_factors $factors
 lassign $factors fx fy
 positive $fx {Native X coordinate factor}
 positive $fy {Native Y coordinate factor}
 # A raw Native2D capture already records its breaks as a typed dependency.
 # Check that resource rather than creating and hashing a second probe copy.
 foreach dependency [::GX::datasetPublicationV2DictDefault [dict get $source metadata] dependencies {}] {
     if {[dict exists $dependency metadata role] && [dict get $dependency metadata role] eq {native2d.raw_breaks.v1}} {
         error {Native profile has disconnected parts or gaps. Inspection is available. Extrusion requires one closed connected path.}
     }
 }

 set working [dict get $s working_unit]
 set metadata [dict create dependencies [list $source] working_unit $working source_kind derived_native_profile]
 if {$definition eq {} && $fx==1 && $fy==1 && [dict get $handoff coordinate_units] eq [list $working $working]} {
     # The original XY resource is already the complete polygon in the
     # requested physical units. Pass its exact bytes to the Native3D owner.
     set meshInput $source
 } else {
     set native [::GX::native2DGeometryOpen $owner]
     set request [dict create coordinate_units [lrepeat 2 $working] working_unit $working]
     try {
         set captured [::GX::native2DGeometryCall $native restore_resource [dict create resource $source]]
         set token [dict get $captured object_token]
         if {$definition ne {} && [dict get $definition family] eq {path}} {
             set path [::GX::native2DGeometryCall $native path_vertices [dict create object_token $token repeat_endpoint 0]]
             set points [dict get $path points]
             dict set policy method authoritative_native_path_vertices
             dict set policy note {Exact retained linear path vertices. The sampling count does not apply to this family.}
         } else {
             if {$definition ne {}} {
                 # Materialize the restored native object, preserving its
                 # direction and the native connected-composition checks.
                 set sample [::GX::native2DGeometryCall $native sketch_materialize                      [dict create object_token $token first 0 last 1 total $n]]
                 set token [dict get $sample object_token]
                 dict set policy method native_uniform_parameter_materialization
                 dict set policy note {Explicit uniform parameter sampling. The original analytic resource is retained. The extrusion uses a polygon approximation.}
             }
             set description [::GX::native2DGeometryCall $native describe [dict create object_token $token]]
             set count [dict get $description point_count]
             if {$count>65536} {error {Converted native profiles require at most 65536 points per polygon. Choose a smaller materialization or a matching working unit.}}
             set page [::GX::native2DGeometryCall $native points_page [dict create object_token $token start 0 count $count]]
             set points [dict get $page points]
         }
         # The receiving polygon is disposable until the affine conversion has
         # produced coordinates in its declared output frame.
         set polygon [::GX::native2DGeometryCall $native curve [dict merge $request [dict create points $points]]]
         set object [dict get $polygon object_token]
         if {$fx!=1 || $fy!=1} {
             ::GX::native2DGeometryCall $native affine [dict create object_tokens [list $object] matrix [list $fx 0 0 $fy 0 0] copy 0]
         }
         set meshInput [::GX::native2DGeometryCall $native export_resource [dict create object_token $object metadata $metadata]]
     } finally {::GX::native2DGeometryClose $native}
 }
 dict set policy actual_points [dict get $meshInput metadata point_count]
 set contour [dict create xy_resource $meshInput closed 1]
 set profile [::GX::native3DGeometryCall $scene profile [dict create contours [list $contour] plane [frame $s] tolerance [dict get $s tolerance]]]
 dict set profile native_policy $policy
 dict set profile native_units $units
 dict set profile input_resource $meshInput
 return $profile
}
