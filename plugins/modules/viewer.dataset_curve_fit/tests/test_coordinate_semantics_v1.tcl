# Public GXCF-007/008 coordinate/applicability regression; private synthetic Session.
# SPDX-License-Identifier: GPL-3.0-or-later
set ::env(P011_GXCF_DURABLE) 1
if {[llength $argv]!=2} {error {Usage: baseline.tcl FRAMEWORK NEW_OUTPUT}}
lassign $argv framework output
set framework [file normalize $framework];set output [file normalize $output]
if {[file exists $output]} {error {Output must not exist}}
file mkdir $output
file attributes $output -permissions 0700
set argv0 __p011_scientific_validator__
foreach {name relative} {USERPROFILE profile XDG_CONFIG_HOME configuration XDG_DATA_HOME data XDG_CACHE_HOME cache XDG_STATE_HOME state TMPDIR temporary GXTXT_JOB_ROOT jobs GXTXT_RESOURCE_ROOT resources GXTXT_RESOURCE_STORAGE resource_storage GXTXT_INSTALLATION_ROOT installation} {
    set ::env($name) [file join $output operation $relative];file mkdir $::env($name);file attributes $::env($name) -permissions 0700
}
source [file join $framework gxtxt_pipeline.tcl]
set fields {}
foreach {field relative} {storage.cache_dir cache storage.temp_dir temporary storage.session_root sessions storage.export_dir exports scripts.user_root scripts diagnostics.stderr_log_directory diagnostics} {
    set path [file join $output operation $relative];file mkdir $path
    ::GX::configurationRegister $field [dict create group Validation label $field type path default $path scope user]
    ::GX::configurationSet $field $path;lappend fields $field
}
::GX::configurationSave $fields 0;::GX::defaults;::GX::configurationSave $fields 1;::GX::loadModuleCatalog
set ::GX::cfg(output_root) [file join $output sessions]
::GX::createNewSession p011_scientific_synthetic
set session [::GX::sessionInspectionCurrentSession]
proc save {name value} {
    global output
    set fd [open [file join $output $name] w];puts $fd $value;close $fd
}
save SESSION_PATH.txt $session
file mkdir [file join $session datasets]
set xId x;set yId y;set ids {x y sigma xerr group z color};set units {V mA mA V 1 mm K}
set fd [open [file join $session datasets source.csv] w]
puts $fd {x,y,sigma,xerr,group,z,color}
set noise {0.01 -0.02 0.015 0.005 -0.01 0.02 -0.015 0.01 -0.005 0.015 -0.02 0.005 -0.01}
set rows {}
for {set i 0} {$i<13} {incr i} {
    set x [expr {0.0+1.0*$i}]
    set y [expr {0.014*$x*$x+0.06*$x+0.4+[lindex $noise $i]}]
    set row [list $x $y [expr {0.1+0.01*$i}] 0.02 [expr {$i<4?"A":"B"}] [expr {-3.0+0.5*$i}] [expr {10.0+$i}]]
    lappend rows $row;puts $fd [join $row ,]
}
close $fd
set source [file join $session datasets source.csv]
if {[info exists ::env(P011_GXCF_ORIGINAL)]} {
    set original [file normalize $::env(P011_GXCF_ORIGINAL)]
    set fd [open $original r];set lines [split [string trim [read $fd]] \n];close $fd
    if {[lindex $lines 0] ne "time_s,voltage_v"||[llength $lines]!=14} {error {Expected exact original13node C08 fixture}}
    file copy -force $original $source
    set xId time_s;set yId voltage_v;set ids {time_s voltage_v};set units {s V};set rows {}
    foreach line [lrange $lines 1 end] {lappend rows [split $line ,]}
    save ORIGINAL_FIXTURE_SHA.txt [::GX::sha256File $original]
}
save source_before.sha256 [::GX::sha256File $source]
set metadata [list kind table.generic contract table.generic format csv storage_provider csv path datasets/source.csv canonical_delimiter comma var_count 7 row_count 13 variable_schema_api_version 3]
set metadata [dict replace $metadata var_count [llength $ids]]
set index 0
foreach id $ids unit $units {
    incr index
    set text [expr {$id eq "group"}]
    lappend metadata var${index}_variable_id $id var${index}_enabled 1 var${index}_canonical $id var${index}_unit $unit var${index}_value_kind [expr {$text?"text":"number"}] var${index}_dtype [expr {$text?"string":"float64"}] var${index}_rank 1 var${index}_shape 13 var${index}_dimension_ids row var${index}_axis_kind explicit var${index}_coordinate_role [expr {$id eq $xId?"coordinate":"data"}]
}
lappend metadata canonical_sha256 [::GX::sha256File $source]
::GX::datasetRegister source $metadata
::GX::saveDatasetRegistry $session
save fixture_rows.tcllist $rows

proc bgerror {message} {global errorInfo;save BGERROR.txt "$message\n$errorInfo";puts stderr "$message\n$errorInfo"}

if {[catch {
    ::GX::launchGui;update
    ::GX::modulePublicApiActivate viewer.dataset_curve_fit DATASET_CURVE_FIT_API_v1
    set w [::GX::DatasetCurveFit::open];update
    ::GX::DatasetCurveFit::loadSource $w source $xId $yId {}
    foreach model {pchip polynomial polynomial polynomial} domain {source source {0 12 51} {-2 14 81}} label {pchip_source polynomial_source polynomial_range polynomial_wide} {
        set options [dict create translation_u [dict create mode auto delta 0] translation_v [dict create mode off delta 0]]
        set result [::GX::DatasetCurveFit::preview $w $model all $domain 2 {} $options]
        save ${label}_result.tcldict $result
        save ${label}_formula.txt [::GX::DatasetCurveFit::formula $result]
        save ${label}_parameter_report.txt [::GX::DatasetCurveFit::parameterReport $result]
        save ${label}_r2.tcldict [dict create raw_alias [dict get $result train_r2] canonical [dict get $result statistical_results training quantities r_squared] alias [dict get $result statistical_aliases train_r2] translation [dict get $result translation]]
        if {[info exists ::env(P011_GXCF_DURABLE)]} {
            ::GX::DatasetCurveFit::_validateStatisticsMetadata $result
            if {$model eq "pchip"&&([dict get $result train_r2_status] ne "not_applicable"||[dict get $result train_r2_reason] eq {})} {error {PCHIP lacks explicit public R2 applicability}}
            if {$model eq "polynomial"} {
                set basis [dict get $result coefficient_basis]
                if {[dict get $basis status] ne "value"} {error {Known fit-coordinate basis unavailable}}
                set changed [dict replace $result train_r2_status undefined]
                if {![catch {::GX::DatasetCurveFit::_validateStatisticsMetadata $changed}]} {error {Tampered alias status accepted}}
                set changed $result;dict set changed coefficient_basis independent_scale 2
                if {![catch {::GX::DatasetCurveFit::_validateStatisticsMetadata $changed}]} {error {Tampered coefficient basis accepted}}
                set forged $result;dict set forged coefficient_basis physical_definition {Forged standalone coefficient rule}
                if {![catch {::GX::DatasetCurveFit::parameterReport $forged}]} {error {Public parameter report accepted forged basis text}}
                foreach space {original_physical normalized_basis} {
                    set unknown [dict remove $result coefficient_basis];dict set unknown statistical_results training context coefficient_space $space
                    if {[dict get [::GX::DatasetCurveFit::_coefficientBasisCapture $unknown] status] ne "not_reported"} {error {Unknown coefficient coordinates acquired invented basis}}
                }
                set mismatch [dict remove $result coefficient_basis];dict set mismatch translation u delta 123
                if {[dict get [::GX::DatasetCurveFit::_coefficientBasisCapture $mismatch] status] ne "not_reported"} {error {Mismatched translation acquired value status}}
            }
            set fit [::GX::DatasetCurveFit::accept $w $label];save ${label}_accepted.tcldict $fit
            set publication [::GX::DatasetCurveFit::publishFitDataset $w $label];save ${label}_published.tcldict $publication
            set count [::GX::DatasetCurveFit::exportCsv $w [file join $output ${label}.csv]]
            if {$count!=[dict get $result output_n]} {error {CSV count differs}}
            ::GX::DatasetCurveFit::_workspaceSave $w;update
            set doc $::GX::DatasetCurveFit::state($w,documentId)
            set record [lindex $::GX::DatasetCurveFit::state($w,records) end]
            set reference [::GX::DatasetCurveFit::resultReference $doc [dict get $record fit_curve_id]]
            save ${label}_reference.tcldict $reference
            save ${label}_info.tcldict [::GX::DatasetCurveFit::resultInfo $reference]
            save ${label}_report.txt [::GX::DatasetCurveFit::resultReport $reference]
            save ${label}_metadata.tcldict [::GX::datasetMetadataRead $session $label]
            save workspace_id.txt $doc
        }
    }
    if {[info exists ::env(P011_GXCF_DURABLE)]} {
        ::GX::DatasetCurveFit::_closeWindow $w 1
        if {[winfo exists $w]} {error {Original saved close failed}}
    }
    save source_after.sha256 [::GX::sha256File $source]
    save RESULT.txt {PUBLIC METRIC/COORDINATE DURABLE REGRESSION PASS; cold and independent acceptance are separate}
} message options]} {
    save ERROR.txt "$message\n[dict get $options -errorinfo]";puts stderr "$message\n[dict get $options -errorinfo]";exit 1
}
exit 0
