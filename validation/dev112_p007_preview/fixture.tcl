# SPDX-License-Identifier: GPL-3.0-or-later
lassign $argv framework out
if {[llength $argv]!=2 || [file exists $out]} {error {A fresh fixture output directory is required}}
file mkdir $out
foreach key {XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME GXTXT_INSTALLATION_ROOT GXTXT_RESOURCE_ROOT GXTXT_RESOURCE_STORAGE GXTXT_JOB_ROOT} {set ::env($key) [file join $out $key]}
set argv0 __p007_preview_fixture__
source [file join $framework gxtxt_pipeline.tcl]
::GX::defaults;::GX::loadModuleCatalog
::GX::configurationSet storage.cache_dir [file join $out cache]
::GX::configurationSet storage.temp_dir [file join $out tmp]
set ::GX::cfg(output_root) [file join $out Sessions]
set session [::GX::createNewSession SYNTHETIC_P007_PREVIEW]
::GX::datasetPreviewCacheInit;::GX::configurationSet preview.cache_enabled 0
set png [file join $out source.png]
exec [::GX::runtimeToolRequired python] -c {from PIL import Image,ImageDraw;import sys;im=Image.new('RGB',(1000,600),'white');d=ImageDraw.Draw(im);d.line([(0,200),(999,300)],fill='black',width=2);im.save(sys.argv[1])} $png
::GX::acquisitionHandlerImportSourceToSession acq.image_binary $session $png SOURCE_IMAGE image.raster {}
set sourceSha [dict get [::GX::sessionInspectionDatasetPayload SOURCE_IMAGE] sha256]
foreach id {SINGLE_50000 MULTI_50000} curves {1 5} {
    set md [dict create fixture.synthetic 1 fixture.purpose {P007 disposable performance fixture; not measurements} curve_digitizer.plugin_id viewer.curve_digitizer curve_digitizer.curve_schema_version 1 curve_digitizer.curve_mode independent curve_digitizer.curve_grouping curve_key_and_calibration_key curve_digitizer.curve_row_dimension rows]
    foreach {role vid} {x x y y curve_key curve_id curve_name curve_name point_order point_order raster_x raster_x raster_y raster_y calibration_key calibration_id calibration_name calibration_name} {dict set md curve_digitizer.curve_column.$role $vid}
    dict set md curve_digitizer.source_dataset_id SOURCE_IMAGE
    dict set md curve_digitizer.source_sha256 $sourceSha
    dict set md curve_digitizer.image_width 1000
    dict set md curve_digitizer.image_height 600
    dict set md curve_digitizer.calibration_type projective
    dict set md curve_digitizer.measurement_count 1
    foreach {field value} {label {Linear calibration} state complete calibration_type projective measurement_id calibration0 transform.x_minimum 0 transform.x_maximum 9.99 transform.x_unit s transform.y_minimum 2 transform.y_maximum 13.98 transform.y_unit V} {dict set md curve_digitizer.measurement.0.$field $value}
    dict set md curve_digitizer.quality_schema_version 2
    set quality [file join $out quality_$curves.json]
    if {![file exists $quality]} {exec [::GX::runtimeToolRequired python] -B [file join [file dirname [info script]] quality_fixture.py] $framework $png $quality $curves}
    set q [open $quality r];dict set md curve_digitizer.quality_report_json [read $q];close $q
    dict set md curve_digitizer.quality_status synthetic
    dict set md curve_digitizer.quality_source_point_count 50000
    dict set md curve_digitizer.quality_published_row_count 50000
    dict set md curve_digitizer.quality_curve_count $curves
    dict set md curve_digitizer.quality_calibration_realizations 1
    set p [::GX::datasetPublicationV2Prepare $session math.numeric [dict create dataset_id $id contract table.generic storage csv structured_metadata $md]]
    set writer [::GX::datasetPublicationV2OpenWriter $p]
    ::GX::datasetPublicationV2DeclareDimension $writer rows 0 {extendible 1}
    foreach {vid dtype unit role} {x float64 s x y float64 V y curve_id string {} member_identity curve_name string {} label point_order int64 {} point_order raster_x float64 {} raster_x raster_y float64 {} raster_y calibration_id string {} calibration_identity calibration_name string {} label} {
        ::GX::datasetPublicationV2DeclareVariable $writer $vid [dict create dtype $dtype dimension_ids rows unit $unit semantic_role $role]
    }
    for {set start 0} {$start<50000} {incr start 1000} {
        set columns {}
        for {set i $start} {$i<$start+1000} {incr i} {
            set curve [expr {$i%$curves}];set order [expr {$i/$curves}]
            set px [expr {$order%1000}];set py [expr {200+100*sin($order*.01)+$curve*10}]
            dict lappend columns x [expr {$px*.01}]
            dict lappend columns y [expr {2.0+$py*.02}]
            dict lappend columns curve_id curve$curve
            dict lappend columns curve_name "Curve $curve"
            dict lappend columns point_order $order
            dict lappend columns raster_x $px
            dict lappend columns raster_y $py
            dict lappend columns calibration_id calibration0
            dict lappend columns calibration_name {Linear calibration}
        }
        ::GX::datasetPublicationV2Append $writer rows $columns
    }
    ::GX::datasetPublicationV2Finalize $writer
}
::GX::datasetGroupCreate $session [dict create group_id SYNTHETIC_CURVE_GROUP display_name {P007 synthetic curve comparison} group_contract curve_digitizer.curves primary_dataset_id SINGLE_50000 members [list [dict create dataset_id SINGLE_50000 role single_curve required 1] [dict create dataset_id MULTI_50000 role multiple_curves required 1]]]
::GX::writeManifest [file join $session metadata manifest.ini]
set f [open [file join $out fixture.tcldict] w];puts $f [dict create session $session datasets {SINGLE_50000 MULTI_50000} points_per_dataset 50000 calibration {x=0.01*raster_x y=2+0.02*raster_y}];close $f
puts [list FIXTURE_READY $session]
