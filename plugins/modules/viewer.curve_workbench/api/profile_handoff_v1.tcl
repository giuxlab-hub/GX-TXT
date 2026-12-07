# SPDX-License-Identifier: GPL-3.0-or-later
# Direct handoff of the owning Curve Workbench's retained Native2D geometry.
namespace eval ::GX::CurveWorkbench::ProfileHandoff {}

proc ::GX::CurveWorkbench::ProfileHandoff::apiInfo {} {
    return {api_id CURVE_WORKBENCH_PROFILE_HANDOFF_API_v1 api_version 1 operations {list capture validate} authority viewer.curve_workbench original_geometry retained_native2d implicit_dataset_publication 0}
}

proc ::GX::CurveWorkbench::ProfileHandoff::list {} {
    ::GX::modulePublicApiActivate viewer.curve_workbench CURVE_WORKBENCH_API_v1
    variable ::GX::CurveWorkbench::st
    set token [::GX::interactiveDocumentSessionToken]
    set rows {}
    foreach key [array names st *,document] {
        set w [string range $key 0 end-9]
        if {$st($key) eq {} || ![info exists st($w,token)] || $st($w,token) ne $token ||
            ![info exists st($w,curves)]} continue
        dict for {id record} $st($w,curves) {
            set definition [::GX::Native2D::core sketch_definition $st($w,scene) [dict get $record native]]
            set family [expr {$definition eq {} ? {native_curve} : [dict get $definition family]}]
            lappend rows [dict create document_id $st($key) curve_id $id name [dict get $record name] family $family                 coordinate_units [::GX::CurveWorkbench::_coordinateUnits $record] window $w]
        }
    }
    return $rows
}

# Capture and validation already know the Document and logical object ID.
# Look up the owning window without enumerating unrelated native geometry.
proc ::GX::CurveWorkbench::ProfileHandoff::_window {document} {
    variable ::GX::CurveWorkbench::st
    if {$document eq {}} {return {}}
    set token [::GX::interactiveDocumentSessionToken]
    foreach key [array names st *,document] {
        set w [string range $key 0 end-9]
        if {$st($key) eq $document && [info exists st($w,token)] && $st($w,token) eq $token} {return $w}
    }
    return {}
}
proc ::GX::CurveWorkbench::ProfileHandoff::_locate {document curve} {
    variable ::GX::CurveWorkbench::st
    set w [_window $document]
    if {$w ne {} && [dict exists $st($w,curves) $curve]} {
        return [dict create window $w document_id $document curve_id $curve]
    }
    error {Save and open the source Curve Workbench Workspace, then choose a current primitive or profile.}
}

# Keep the handoff's freshness check separate from measurement identity.
proc ::GX::CurveWorkbench::ProfileHandoff::_semantics {w curve} {
    variable ::GX::CurveWorkbench::st
    set record [::GX::CurveWorkbench::_record $w $curve]
    set scene $st($w,scene)
    set native [dict get $record native]
    set signature [dict create geometry_role [::GX::Native2D::core identity_geometry_role $scene $native]         coordinate_units [::GX::CurveWorkbench::_coordinateUnits $record]         coordinate_relations [::GX::CurveWorkbench::_coordinateSourceRelations $record]]
    foreach key [lsort [dict keys $record]] {
        if {[string match coordinate_* $key] || [string match sketch_* $key] || $key in {working_unit source_assumed_units}} {
            dict set signature record.$key [dict get $record $key]
        }
    }
    dict set signature native_definition [::GX::Native2D::core sketch_definition $scene $native]
    return $signature
}

proc ::GX::CurveWorkbench::ProfileHandoff::_captureResource {w curve owner semantics} {
    variable ::GX::CurveWorkbench::st
    set scene $st($w,scene)
    set native [dict get [::GX::CurveWorkbench::_record $w $curve] native]
    set units [dict get $semantics coordinate_units]
    set definition [dict get $semantics native_definition]
    # Simple retained definitions determine the full sampled geometry. Raw
    # curves and compositions still serialize through their native owner.
    set reusable [expr {$definition ne {} && [dict get $definition family] in {point line rectangle circle arc ellipse quadratic_bezier cubic_bezier path polyline spline}}]
    if {$reusable} {
        set key [::list [dict get $owner generation] $scene $native $semantics             [::GX::Native2D::core count $scene $native]             [::GX::Native2D::core identity_attributes $scene $native]             [::GX::Native2D::core direction_marker $scene $native]]
        if {[info exists st($w,profileResource,$curve)]} {
            lassign $st($w,profileResource,$curve) previous resource
            if {$previous eq $key && ![catch {::GX::interactiveDocumentResourceInfo $resource}]} {return $resource}
        }
    }
    set frame [dict create coordinate_units $units coordinate_relations [dict get $semantics coordinate_relations]]
    if {[lindex $units 0] eq [lindex $units 1]} {dict set frame working_unit [lindex $units 0]}
    set resource [::GX::interactiveDocumentNative2DStore $st($w,document) $scene $native         [dict create source_kind curve_workbench_profile source_curve_id $curve column_units $units geometry_metadata $frame]]
    if {$reusable} {set st($w,profileResource,$curve) [::list $key $resource]}
    return $resource
}

proc ::GX::CurveWorkbench::ProfileHandoff::capture {document curve} {
    variable ::GX::CurveWorkbench::st
    set w [dict get [_locate $document $curve] window]
    ::GX::CurveWorkbench::_cancelGesture $w
    ::GX::CurveWorkbench::_pointSyncApply $w
    ::GX::CurveWorkbench::_flushWorkspace $w
    if {[_window $document] ne $w} {error {Source Workspace changed while saving. Select the primitive again.}}
    set record [::GX::CurveWorkbench::_record $w $curve]
    set semantics [_semantics $w $curve]
    set owner [::GX::interactiveDocumentMetadata $document]
    set resource [_captureResource $w $curve $owner $semantics]
    set metrics {}
    catch {set metrics [::GX::Native2D::core metrics $st($w,scene) [dict get $record native]]}
    return [dict create api_id CURVE_WORKBENCH_PROFILE_HANDOFF_API_v1 api_version 1         session_token [::GX::interactiveDocumentSessionToken] source_session [::GX::CurveWorkbench::_session]         document_id $document generation [dict get $owner generation] revision [dict get $owner revision]         curve_id $curve name [dict get $record name] coordinate_units [dict get $semantics coordinate_units]         coordinate_relations [dict get $semantics coordinate_relations] definition [dict get $semantics native_definition]         geometry_resource $resource geometry_role [dict get $semantics geometry_role] metrics $metrics         fingerprint [::GX::CurveWorkbench::_measurementFingerprint $w $curve] handoff_semantics $semantics         source_frame {Native2D world coordinates with the retained definition transform applied by its owner}]
}

proc ::GX::CurveWorkbench::ProfileHandoff::validate {receipt} {
    variable ::GX::CurveWorkbench::st
    if {[dict get $receipt api_id] ne {CURVE_WORKBENCH_PROFILE_HANDOFF_API_v1} || [dict get $receipt api_version]!=1 ||
        [file normalize [dict get $receipt source_session]] ne [file normalize [::GX::sessionInspectionCurrentSession]]} {
        error {Native profile belongs to another Session or contract}
    }
    set document [dict get $receipt document_id]
    set curve [dict get $receipt curve_id]
    set owner [::GX::interactiveDocumentMetadata $document]
    if {[dict get $owner generation] ne [dict get $receipt generation] || [dict get $owner revision]!=[dict get $receipt revision]} {
        error {Source Curve Workbench changed. Capture the primitive again.}
    }
    if {![dict exists $receipt handoff_semantics]} {
        error {Historical native capture lacks complete freshness information. Capture the primitive again.}
    }
    set resource [dict get $receipt geometry_resource]
    if {[dict get $resource document_id] ne $document || [dict get $resource owner_generation] ne [dict get $owner generation] ||
        [dict get $resource metadata source_curve_id] ne $curve} {
        error {Native profile resource belongs to another source}
    }
    set w [_window $document]
    if {$w ne {}} {
        if {![dict exists $st($w,curves) $curve]} {error {Source native primitive was removed. Select another source.}}
        if {[::GX::CurveWorkbench::_historyBrowsing $w] || [::GX::Native2D::core drag_active $st($w,scene)]} {
            error {Return to the latest Workspace state and finish any drag before using the captured profile.}
        }
        if {[_semantics $w $curve] ne [dict get $receipt handoff_semantics]} {
            error {Source native role, geometry or coordinate calibration changed. Capture the primitive again.}
        }
        if {[::GX::CurveWorkbench::_measurementFingerprint $w $curve] ne [dict get $receipt fingerprint]} {
            error {Source native primitive changed before saving. Capture the primitive again.}
        }
    }
    ::GX::interactiveDocumentResourceInfo $resource
    return [dict create status current source_document_id $document source_curve_id $curve]
}
