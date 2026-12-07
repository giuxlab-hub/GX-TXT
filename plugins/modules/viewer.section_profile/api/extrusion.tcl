# SPDX-License-Identifier: GPL-3.0-or-later
# Native geometry, units, managed resources and publication retain authority.
namespace eval ::GX::SectionExtrusion {variable handoff {};variable ui;variable owner {};variable result {};variable view {};variable allocation {};variable ownerReceipt {};variable ownerSession {}}
proc ::GX::SectionExtrusion::defaults {} {
 return {source_kind dataset native_document {} native_curve {} native_samples 257 declared_input_unit {} input_scale 1 dataset_id {} x_variable_id {} y_variable_id {} working_unit m distance .01 axis Z origin {0 0 0} closed 0 tolerance 1e-8 linear_deflection .01 angular_deflection .3 weld_tolerance 1e-8 first_row 0 row_count -1 output_id section_extrusion}
}
proc ::GX::SectionExtrusion::positive {value name {nonzero 0}} {
 if {![string is double -strict $value] || ![expr {abs(double($value))<Inf}] || ($nonzero ? $value==0 : $value<=0)} {error "$name must be finite and [expr {$nonzero?{nonzero}:{positive}}]"}
 return $value
}
proc ::GX::SectionExtrusion::finiteDiagnostics {d} {
 foreach key {volume surface_area} {positive [dict get $d $key] "Mesh $key"}
 foreach key {bounds_min bounds_max} {::GX::SectionProfile::_vec [dict get $d $key]}
}
proc ::GX::SectionExtrusion::settings {} {variable ui;set out {};foreach key [dict keys [defaults]] {dict set out $key $ui($key)};return $out}
proc ::GX::SectionExtrusion::check {s} {
 foreach key [dict keys [defaults]] {if {![dict exists $s $key]} {error "Missing extrusion field $key"}}
 if {[dict get $s source_kind] ni {dataset native}} {error {Choose Dataset or native Curve Workbench source}}
 if {![dict get $s closed]} {error {Open profile: extrusion would be nonwatertight. This closed-profile CORE path requires explicit closure and end caps; no points were joined automatically.}}
 foreach key {tolerance linear_deflection angular_deflection weld_tolerance} {positive [dict get $s $key] $key}
 positive [dict get $s distance] {Signed extrusion length} 1
 if {[dict get $s axis] ni {X Y Z}} {error {Choose extrusion axis X, Y or Z}}
 ::GX::SectionProfile::_parseVec [dict get $s origin]
 foreach {key low} {first_row 0 row_count -1} {if {![string is entier -strict [dict get $s $key]] || [dict get $s $key]<$low || ($key eq {row_count} && [dict get $s $key]==0)} {error "Invalid $key"}}
 ::GX::unitRegistryConversionPlan [dict get $s working_unit] mm
 if {[dict get $s source_kind] eq {dataset} && [dict get $s x_variable_id] eq [dict get $s y_variable_id]} {error {Select distinct profile X/Y variables}}
 return $s
}
proc ::GX::SectionExtrusion::frame {s} {
 set origin [::GX::SectionProfile::_parseVec [dict get $s origin]]
 switch [dict get $s axis] {Z {set n {0 0 1};set u {1 0 0}} X {set n {1 0 0};set u {0 1 0}} Y {set n {0 1 0};set u {0 0 1}}}
 return [dict create origin $origin normal $n u_axis $u]
}
proc ::GX::SectionExtrusion::save {} {
 variable handoff;variable owner;variable result;variable ownerReceipt;variable ownerSession
 if {$owner ne {} && $ownerSession ne [::GX::interactiveDocumentSessionToken]} {error {Workspace belongs to another Session; reopen explicitly}}
 set p [dict create settings [settings] provenance {} resources {}]
 if {$handoff ne {} && [dict get $p settings source_kind] eq {native}} {dict set p provenance native_handoff $handoff;dict set p resources native_source [dict get $handoff geometry_resource]}
 if {$result ne {} && [dict get $result settings] eq [dict get $p settings]} {
  dict set p provenance [dict merge [dict get $p provenance] [dict get $result provenance]];dict set p resources [dict merge [dict get $p resources] [dict get $result resources]]
 }
 if {$owner eq {}} {
     set name [::GX::sessionWorkspaceAvailableName {Section Profiles extrusion}]
     set r [::GX::sessionWorkspaceCreate section_extrusion $name $p]
     set owner [dict get $r id]
     set ownerSession [::GX::interactiveDocumentSessionToken]
 } else {
     set r [::GX::sessionWorkspaceUpdate $owner $p $ownerReceipt]
 }
 set ownerReceipt [dict create id $owner generation [dict get $r generation] revision [dict get $r revision]]
 return $owner
}
proc ::GX::SectionExtrusion::guardResult {} {
 variable result;variable owner
 if {$result eq {} || [dict get $result settings] ne [settings]} {error {Build the current profile before export/publication}}
 if {[dict get $result session] ne [::GX::interactiveDocumentSessionToken]} {error {Session changed; rebuild the profile explicitly}}
 if {[dict get $result settings source_kind] eq {native}} {
  nativeApi;::GX::CurveWorkbench::ProfileHandoff::validate [dict get $result provenance native_handoff]
 } else {
  set binding [dict get $result source_descriptor]
  set status [::GX::curveSourceValidateSnapshot [::GX::sessionInspectionCurrentSession] $binding]
  if {![dict get $status valid]} {error {Profile source changed; preserve previous mesh and explicitly rebuild}}
 }
 if {$owner eq {}} {error {Saved mesh owner is missing}}
 return $result
}
proc ::GX::SectionExtrusion::build {} {
 variable handoff;variable owner;variable result
 set s [check [settings]];set session [::GX::sessionInspectionCurrentSession]
 set target [dict get $s working_unit]
 set nativeMode [expr {[dict get $s source_kind] eq {native}}]
 set id {};set descriptor {};set manifest {}
 if {!$nativeMode} {
 set id [dict get $s dataset_id];set ids [list [dict get $s x_variable_id] [dict get $s y_variable_id]]
 set schema {};foreach v [::GX::datasetVariableSchemaV3 $id] {dict set schema [dict get $v variable_id] $v}
 foreach v $ids {
  if {![dict exists $schema $v]} {error "Unknown profile Variable $v"}
  set unit [dict get $schema $v unit]
  if {$unit eq {} || $unit eq {1}} {error "Profile $v lacks a physical length unit; establish its actual source unit through native Variables first"}
  ::GX::unitRegistryConversionPlan $unit [dict get $s working_unit]
 }
 # Multiple Section Profiles segments must not be silently concatenated.
 set all [::GX::datasetAccessOpen $session $id]
 try {
  if {[dict exists $schema segment_id]} {
   set data [::GX::datasetAccessReadVariables $all {segment_id}]
   set seg [dict get $data segment_id values];set a [dict get $s first_row];set count [dict get $s row_count]
   set end [expr {$count<0? [llength $seg]-1 : $a+$count-1}]
   if {[llength [lsort -unique [lrange $seg $a $end]]]>1} {error {Multiple contour segments selected. Select one contiguous segment with First row / Row count; holes and multiple loops are not supported by this UI.}}
  }
 } finally {::GX::datasetAccessClose $all}
 set target [dict get $s working_unit]
 set manifest [dict create api_version 1 operation convert_units sources [list [dict create dataset_id $id variable_ids $ids]] options [dict create target_units [dict create [lindex $ids 0] $target [lindex $ids 1] $target]]]
 set req [dict create dataset_id $id x_variable_id [lindex $ids 0] y_variable_id [lindex $ids 1] start [dict get $s first_row] count [dict get $s row_count] transform_manifest $manifest]
 } else {
  if {$handoff eq {}} {error {Capture the native primitive/profile first}}
  set manifest [dict create native_handoff $handoff]
 }

 set source {};set scene {}
 # Save settings first, providing an actual native resource/geometry owner.
 save
 try {
  if {$nativeMode} {
   set scene [::GX::native3DGeometryOpen $owner]
   set profile [nativeProfile $scene $s]
  } else {
   set source [::GX::curveSourceOpen $session $req]
   set descriptor [::GX::curveSourceDescribe $source]
   set scene [::GX::native3DGeometryOpen $owner]
   set profile [::GX::native3DGeometryProfileFromSources $scene [list [dict create source_token $source closed 1]] [frame $s] [dict get $s tolerance]]
  }
  set solid [::GX::native3DGeometryCall $scene extrude [dict create profile_token [dict get $profile profile_token] distance [dict get $s distance]]]
  finiteDiagnostics $solid
  if {![dict get $solid closed] || ![dict get $solid topology_valid]} {error {CORE rejected solid closure/topology}}
  set mesh [::GX::native3DGeometryCall $scene mesh [dict create object_token [dict get $solid object_token] linear_deflection [dict get $s linear_deflection] angular_deflection [dict get $s angular_deflection] weld_tolerance [dict get $s weld_tolerance] max_triangles 1000000 max_output_bytes 134217728]]
  finiteDiagnostics $mesh
  foreach k {boundary_edges nonmanifold_edges orientation_conflicts} {if {[dict get $mesh $k]!=0} {error "Mesh is not an oriented watertight boundary: $k=[dict get $mesh $k]"}}
  if {![dict get $mesh closed] || ![dict get $mesh volume_defined] || [dict get $mesh volume]<=0} {error {Mesh has no positive defined closed volume}}
  set scale [expr {[::GX::unitRegistryIntrinsicScale $target]/[::GX::unitRegistryIntrinsicScale mm]}]
  set resource [::GX::native3DGeometryExportResource $scene [dict get $mesh object_token] stl $scale]
  # Check the actual serialized STL through the same public mesh reader too.
  set reread [::GX::native3DGeometryCall $scene load_mesh [dict create resource $resource]]
  finiteDiagnostics $reread
  foreach k {boundary_edges nonmanifold_edges orientation_conflicts} {if {[dict get $reread $k]!=0} {error "Serialized STL failed topology: $k=[dict get $reread $k]"}}
  if {![dict get $reread closed] || ![dict get $reread volume_defined] || [dict get $reread volume]<=0 || [dict get $reread components]!=1} {error {Serialized STL is not one closed positive-volume component}}
  set intersections [::GX::native3DGeometryCall $scene self_intersections [dict create object_token [dict get $reread object_token] tolerance [dict get $s tolerance]]]
  if {[dict get $intersections intersecting_pairs]!=0} {error {Serialized STL has self-intersecting triangles}}
  set info [dict remove $reread object_token]
  dict set info self_intersections [dict get $intersections intersecting_pairs]
  dict set info preexport_volume [dict get $mesh volume]
  set provenance [dict create source_dataset_id $id source_descriptor $descriptor settings $s diagnostics $info working_unit $target stl_convention {STL has no embedded unit; coordinates use declared working_unit} source_conversion $manifest mesh_role {boundary surface, not a CFD volume mesh} version 1.1.2]
  set resources [dict create stl $resource]
  if {$nativeMode} {
   dict set provenance native_handoff $handoff
   dict set provenance native_sampling [dict get $profile native_policy]
   dict set provenance native_units [dict get $profile native_units]
   dict set resources native_source [dict get $handoff geometry_resource]
   dict set resources polygon_input [dict get $profile input_resource]
  }
  # Resource and provenance persist in the native owner; transient tokens do not.
  set result [dict create settings $s source_descriptor $descriptor resources $resources provenance $provenance session [::GX::interactiveDocumentSessionToken]]
  save
 } finally {
  if {$scene ne {}} {::GX::native3DGeometryClose $scene}
  if {$source ne {}} {::GX::curveSourceClose $source}
 }
 if {[catch {preview} why]} {error "Validated mesh and Workspace were saved; preview failed: $why"}
 return $result
}
proc ::GX::SectionExtrusion::stream {reference channel context} {
 set reader [::GX::interactiveDocumentResourceOpenReader $reference]
 try {while 1 {set c [::GX::interactiveDocumentResourceNext $reader];puts -nonewline $channel [dict get $c bytes];if {[dict get $c eof]} break}} finally {::GX::interactiveDocumentResourceCloseReader $reader}
}
proc ::GX::SectionExtrusion::preview {} {
 variable view;variable allocation;variable owner
 set r [guardResult];set resource [dict get $r resources stl]
 if {$view ne {}} {::GX::native3DViewportRelease $view;set view {}}
 if {$allocation ne {}} {::GX::resourceManagementRelease [dict get $allocation id];set allocation {}}
 set allocation [::GX::resourceManagementAllocate section_profile [dict create kind directory lifetime viewer retention_seconds 0]]
 set path [file join [dict get $allocation path] preview.stl];set f [::open $path wb]
 try {stream $resource $f {}} finally {close $f}
 set widget .section_extrusion.views.extrusion.viewport
 set view [::GX::native3DViewportCreate $widget {width 520 height 360}]
 pack $widget -fill both -expand 1
 .section_extrusion.views select .section_extrusion.views.extrusion
 ::GX::native3DViewportBind $view [dict create kind managed_artifact module viewer.native_3d provider native_3d allocation_id [dict get $allocation id] path $path sha256 [::GX::sha256File $path] format stl source_identity [dict create api_id NATIVE_3D_GEOMETRY_API_v1 reference $owner sha256 [dict get $resource sha256]]]
}
proc ::GX::SectionExtrusion::export {} {
 set r [guardResult];set path [tk_getSaveFile -title {Export closed boundary surface STL} -defaultextension .stl -filetypes {{{STL surface} .stl}}]
 if {$path eq {}} return
 return [exportTo $path]
}
proc ::GX::SectionExtrusion::exportTo {path} {
 set r [guardResult]
 set record [dict get $r provenance]
 ::GX::filePublicationPublishBundle [list [dict create id stl destination $path writer [list [namespace current]::stream [dict get $r resources stl]]] [dict create id provenance destination "$path.gxtxt.txt" writer [list [namespace current]::writeRecord $record]]] create_only
}
proc ::GX::SectionExtrusion::writeRecord {value channel context} {puts -nonewline $channel "Section Profiles 1.1.2 source/units/topology provenance (Tcl dictionary):\n$value\n"}
proc ::GX::SectionExtrusion::publish {} {
 variable ui;variable owner
 set r [guardResult];set f [file tempfile path];fconfigure $f -translation binary -encoding binary
 try {
  stream [dict get $r resources stl] $f {};close $f;set f {}
  set meta [dict create geometry.working_unit $ui(working_unit) geometry.document_id $owner geometry.closed 1 geometry.provenance [dict get $r provenance]]
  return [::GX::datasetFilePublicationPublish [::GX::sessionInspectionCurrentSession] viewer.section_profile [dict create dataset_id $ui(output_id) contract geometry.mesh format stl source_file $path media_type application/octet-stream storage_kind binary producer_version 1.1.2 source_dataset_ids [expr {$ui(source_kind) eq {native} ? {} : [list $ui(dataset_id)]}] structured_metadata $meta provenance {Explicit closed constant-section extrusion; boundary surface, not CFD volume mesh}]]
 } finally {if {$f ne {}} {close $f};file delete -force -- $path}
}
proc ::GX::SectionExtrusion::variables {} {
 variable ui
 set ids [::GX::SectionProfile::_variables $ui(dataset_id)]
 foreach k {x_variable_id y_variable_id} {.section_extrusion.form.$k configure -values $ids}
}
proc ::GX::SectionExtrusion::safe {action} {
    variable ui
    if {[catch {{*}$action} message]} {set ui(status) $message;return}
    if {[lindex $action 0] eq {::GX::SectionExtrusion::nativeCapture}} {
        set ui(status) $message
    } else {
        set ui(status) {Operation completed. Inspect the preview and saved provenance.}
    }
}
proc ::GX::SectionExtrusion::cleanupWindow {actual} {
 if {$actual ne {.section_extrusion}} return
 variable primitiveScene;variable primitiveFrame;variable view;variable allocation
 set primitiveFrame {}
 if {$primitiveScene ne {}} {catch {::GX::native2DGeometryClose $primitiveScene};set primitiveScene {}}
 if {$view ne {}} {::GX::native3DViewportRelease $view;set view {}}
 if {$allocation ne {}} {::GX::resourceManagementRelease [dict get $allocation id];set allocation {}}
}
proc ::GX::SectionExtrusion::closeWindow {} {
 cleanupWindow .section_extrusion
 if {[winfo exists .section_extrusion]} {destroy .section_extrusion}
}
proc ::GX::SectionExtrusion::open {{id {}}} {
 variable handoff;variable ui;variable owner;variable result;variable ownerReceipt;variable ownerSession
 if {[winfo exists .section_extrusion]} {raise .section_extrusion;return .section_extrusion}
 set handoff {};set owner $id;set ownerReceipt {};set ownerSession [::GX::interactiveDocumentSessionToken];set result {};set s [defaults]
 if {$id ne {}} {
  set saved [::GX::sessionWorkspaceGet $id];set ownerReceipt [dict create id $id generation [dict get $saved generation] revision [dict get $saved revision]];set p [dict get $saved payload];set s [dict merge [defaults] [dict get $p settings]]
  if {[dict exists $p provenance native_handoff]} {set handoff [dict get $p provenance native_handoff];if {[dict exists $p resources native_source]} {dict set handoff geometry_resource [dict get $p resources native_source]}}
  if {[dict exists $p resources stl]} {set result [dict create settings $s provenance [dict get $p provenance] resources [dict get $p resources] source_descriptor [::GX::datasetPublicationV2DictDefault [dict get $p provenance] source_descriptor {}] session [::GX::interactiveDocumentSessionToken]]}
 }
 array set ui $s;set ui(status) {Choose one ordered closed contour with declared physical units. Caps are mandatory; no reconstruction of varying 3-D geometry.}
 toplevel .section_extrusion;wm title .section_extrusion {Section Profiles — Extrude a closed profile};wm geometry .section_extrusion 960x820
 wm protocol .section_extrusion WM_DELETE_WINDOW [namespace code closeWindow]
 bind .section_extrusion <Destroy> [list [namespace current]::cleanupWindow %W]
 ttk::frame .section_extrusion.native
 ttk::combobox .section_extrusion.native.kind -textvariable ::GX::SectionExtrusion::ui(source_kind) -values {dataset native} -state readonly -width 12
 ttk::combobox .section_extrusion.native.choice -textvariable ::GX::SectionExtrusion::ui(native_choice) -state readonly -width 46
 ttk::button .section_extrusion.native.refresh -text {Native sources…} -command {::GX::SectionExtrusion::safe ::GX::SectionExtrusion::nativeList}
 ttk::button .section_extrusion.native.capture -text {Import / Inspect native} -command {::GX::SectionExtrusion::safe ::GX::SectionExtrusion::nativeCapture}
 pack .section_extrusion.native.kind .section_extrusion.native.choice .section_extrusion.native.refresh .section_extrusion.native.capture -side left -padx 3
 pack .section_extrusion.native -fill x -padx 8 -pady 4
 ttk::frame .section_extrusion.form;pack .section_extrusion.form -fill x -padx 8 -pady 8
 ttk::checkbutton .section_extrusion.advancedToggle -text {Advanced orientation, row range and mesh controls} -variable ::GX::SectionExtrusion::ui(advanced) -command {::GX::SectionExtrusion::toggleAdvanced}
 pack .section_extrusion.advancedToggle -anchor w
 ttk::frame .section_extrusion.advanced
 set ui(advanced) 0
 set row 0;set ar 0
 foreach {k label type values} {native_samples {Native polygon sampling count (not chord-error bound)} entry {} declared_input_unit {Declare missing native input length unit (explicit)} entry {} input_scale {Declared native input coordinate scale} entry {} dataset_id {Profile Dataset} combo {} x_variable_id {Profile U/X variable} combo {} y_variable_id {Profile V/Y variable} combo {} working_unit {Working length unit} combo {mm cm m um} distance {Signed extrusion length (working unit)} entry {} axis {Extrusion normal axis} combo {X Y Z} origin {Origin XYZ (working unit)} entry {} tolerance {Profile tolerance (working unit)} entry {} linear_deflection {Mesh deflection (working unit)} entry {} angular_deflection {Mesh angular deflection (radian)} entry {} weld_tolerance {Mesh weld tolerance (working unit)} entry {} first_row {First source row (zero based)} entry {} row_count {Source row count (-1 = all)} entry {} output_id {Fresh STL Dataset ID} entry {}} {
  set parent .section_extrusion.form;set index $row;set column 0
  if {$k in {native_samples declared_input_unit input_scale axis origin tolerance linear_deflection angular_deflection weld_tolerance first_row row_count}} {
      set parent .section_extrusion.advanced;set index [expr {$ar/2}];set column [expr {2*($ar%2)}];incr ar
  } else {incr row}
  ttk::label $parent.l$k -text $label
  if {$parent eq {.section_extrusion.advanced}} {$parent.l$k configure -wraplength 200}
  if {$type eq {combo}} {if {$k eq {dataset_id}} {set values [::GX::SectionProfile::_datasetIds]};ttk::combobox $parent.$k -textvariable ::GX::SectionExtrusion::ui($k) -values $values -state readonly} else {ttk::entry $parent.$k -textvariable ::GX::SectionExtrusion::ui($k) -width 14}
  grid $parent.l$k -row $index -column $column -sticky w -padx 4
  grid $parent.$k -row $index -column [expr {$column+1}] -sticky ew -padx 4
 }
 grid columnconfigure .section_extrusion.form 1 -weight 1
 grid columnconfigure .section_extrusion.advanced {1 3} -weight 1
 bind .section_extrusion.form.dataset_id <<ComboboxSelected>> {::GX::SectionExtrusion::safe ::GX::SectionExtrusion::variables}
 ttk::checkbutton .section_extrusion.closed -text {This is one closed ordered contour; build both end caps} -variable ::GX::SectionExtrusion::ui(closed);pack .section_extrusion.closed -anchor w
 ttk::frame .section_extrusion.actions;pack .section_extrusion.actions -fill x
 ttk::button .section_extrusion.actions.workspaces -text {Saved extrusions / Import / Export…} -command {::GX::sessionWorkspaceDialog .section_extrusion section_extrusion}
 pack .section_extrusion.actions.workspaces -side left -padx 4
 foreach {label cmd} {{Build / Preview} build {Save settings} save {Publish STL Dataset} publish {Export STL + provenance} export} {ttk::button .section_extrusion.actions.$cmd -text $label -command [list [namespace current]::safe [list [namespace current]::$cmd]];pack .section_extrusion.actions.$cmd -side left -padx 4}
 ttk::label .section_extrusion.status -textvariable ::GX::SectionExtrusion::ui(status) -wraplength 900;pack .section_extrusion.status -fill x
 ttk::notebook .section_extrusion.views
 ttk::frame .section_extrusion.views.native
 ttk::frame .section_extrusion.views.extrusion
 .section_extrusion.views add .section_extrusion.views.native -text {Native Profile}
 .section_extrusion.views add .section_extrusion.views.extrusion -text {Extrusion}
 pack .section_extrusion.views -fill both -expand 1 -padx 6 -pady 5
 if {$handoff ne {}} {
     if {[catch {adoptNativeInspection [stageNativeInspection $handoff]} message]} {
         set ui(status) "Saved profile preview unavailable: $message"
     } else {
         set ui(status) "Saved native profile: [dict get $handoff name]."
     }
 }
 if {$ui(dataset_id) ne {}} {variables}
 return .section_extrusion
}

proc ::GX::SectionExtrusion::toggleAdvanced {} {
 variable ui
 if {$ui(advanced)} {pack .section_extrusion.advanced -fill x -after .section_extrusion.advancedToggle} else {pack forget .section_extrusion.advanced}
}
