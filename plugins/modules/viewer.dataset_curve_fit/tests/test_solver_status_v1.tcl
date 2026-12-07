# Public solver-status regression; private synthetic Session and runtime only.
if {[llength $argv]!=2} {error {Usage: test_solver_status_v1.tcl FRAMEWORK NEW_OUTPUT}}
lassign $argv framework output
set framework [file normalize $framework];set output [file normalize $output]
if {[file exists $output]} {error {Output must not exist}}
file mkdir $output
file attributes $output -permissions 0700
set argv0 __gxtxt_solver_status_regression__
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
if {[catch {
    ::GX::modulePublicApiActivate math.numeric NUMERIC_API_v1
    proc arr {values} {::GX::ScientificTransportv1::array [list [llength $values] 1] $values}
    proc options {pairs} {set fields {};foreach {key value} $pairs {dict set fields $key [arr [list $value]]};return [::GX::ScientificTransportv1::struct $fields]}
    set x {};set y {}
    for {set i 0} {$i<13} {incr i} {set q [expr {$i*.25}];lappend x $q;lappend y [expr {2*exp(-.7*$q)+.25}]}
    foreach kind {linear polynomial} op {linear_regression polynomial_fit} {
        if {$kind eq "linear"} {set raw [::GX::NumericAPIv1::linearRegression $x $y]} else {set raw [::GX::NumericAPIv1::polynomialFit $x $y 2]}
        set direct [::GX::StatisticsV1::fromNumeric math.numeric.$kind $op $raw [dict create x_unit s y_unit V]]
        ::GX::StatisticsV1::validate $direct
        if {[dict get $direct solver convergence_status] ne "not_applicable"||[dict exists $direct solver converged]||[dict get $direct solver status] ne "unavailable"} {error {Direct applicability or legacy availability contract is wrong}}
        ::GX::nativeWorkspaceEncode {named statistical_result} $direct
        save direct_${kind}.tcldict $direct
        set legacyRequest [dict remove [dict get $direct request] solver_semantics_version solver_receipt]
        set legacy [::GX::StatisticsV1::interpret $legacyRequest]
        ::GX::StatisticsV1::validate $legacy
        if {[dict exists $legacy solver convergence_status]} {error {Legacy result was reinterpreted as new method evidence}}
        set unknownRequest [dict replace $legacyRequest solver_semantics_version 1]
        dict set unknownRequest numerical converged 1
        set unknown [::GX::StatisticsV1::interpret $unknownRequest]
        if {[dict get $unknown solver convergence_status] ne "not_reported"||[dict exists $unknown solver converged]} {error {Bare completion flag manufactured convergence}}
        set tampered $direct;dict set tampered solver convergence_status converged
        if {![catch {::GX::StatisticsV1::validate $tampered}]} {error {Tampered scientific solver status was accepted}}
    }
    set model [::GX::ScientificTransportv1::struct [dict create kind [::GX::ScientificTransportv1::text exponential]]]
    foreach limit {400 1} expected {converged not_converged} {
        set opts [options [list max_iterations $limit max_seconds 10 threads 1 function_tolerance 1e-14 gradient_tolerance 1e-14 parameter_tolerance 1e-14]]
        dict set opts fields solver [::GX::ScientificTransportv1::text ceres]
        set raw [::GX::NumericAPIv1::callModelOperation nonlinear_fit $model [list [arr $x] [arr $y] [arr {1 -.2 0}]] $opts]
        save iterative_${limit}_raw.tcldict $raw
        set interpreted [::GX::StatisticsV1::fromNumeric math.numeric.exponential nonlinear_fit $raw [dict create orientation y_of_x x_unit s y_unit V noise_model independent_gaussian_estimated_variance]]
        save iterative_${limit}_statistics.tcldict $interpreted
        if {[dict get $interpreted solver convergence_status] ne $expected} {error "Genuine iterative outcome differs: $limit"}
        ::GX::StatisticsV1::validate $interpreted
        save iterative_${limit}_report.txt [::GX::StatisticsV1::solverReport $interpreted 1]
        if {$limit==400} {
            set bare [dict remove $raw solver_receipt]
            set unknown [::GX::StatisticsV1::fromNumeric math.numeric.exponential nonlinear_fit $bare [dict create orientation y_of_x x_unit s y_unit V noise_model independent_gaussian_estimated_variance]]
            save unknown_iterative.tcldict $unknown
            if {[dict get $unknown quantities covariance status] eq "value"} {error {Unreceipted nonlinear convergence admitted local covariance inference}}
            if {[dict get $unknown solver convergence_status] ne "not_reported"||[dict exists $unknown solver converged]} {error {Bare provider flag was upgraded}}
        }
    }
    set raw [::GX::NumericAPIv1::linearRegression {1 1 1 1} {1 2 3 4} {} [dict create rank_policy minimum_norm]]
    set rank [::GX::StatisticsV1::fromNumeric math.numeric.linear linear_regression $raw [dict create orientation y_of_x x_unit s y_unit V]]
    save minimum_norm.tcldict $rank
    if {[dict get $rank solver convergence_status] ne "not_applicable"||[dict get $rank solver diagnostics outcome] ne "rank_deficient_minimum_norm"||[dict get $rank quantities covariance status] eq "value"} {error {Rank deficiency was misrepresented}}
    set failed [catch {::GX::NumericAPIv1::linearRegression {1 1 1 1} {1 2 3 4}} message]
    if {!$failed} {error {Default rank-deficiency guard was bypassed}}
    save rank_error.txt $message
    set C {};for {set col 0} {$col<13} {incr col} {for {set row 0} {$row<13} {incr row} {lappend C [expr {$col==$row?.04:0}]}}
    set opts [::GX::ScientificTransportv1::struct [dict create covariance_semantics [::GX::ScientificTransportv1::text absolute] singular_policy [::GX::ScientificTransportv1::text reject]]]
    set raw [::GX::NumericAPIv1::callOperation polynomial_gls [list [arr $x] [arr $y] [arr {2}] [::GX::ScientificTransportv1::array {13 13} $C]] $opts]
    save gls_raw.tcldict $raw
    set gls [::GX::StatisticsV1::fromNumeric math.numeric.polynomial polynomial_gls $raw [dict create x_unit s y_unit V covariance_unit V^2 noise_model unspecified coefficient_space original_physical sample_role training]]
    if {[dict get $gls solver convergence_status] ne "not_applicable"||[dict exists $gls solver converged]} {error {Direct GLS method was misrepresented}}
    ::GX::StatisticsV1::validate $gls
    save gls_statistics.tcldict $gls
    save gls_report.txt [::GX::StatisticsV1::solverReport $gls 1]
    save RESULT.txt {PUBLIC DIRECT/ITERATIVE/UNKNOWN/LEGACY/RANK/GLS SOLVER STATUS REGRESSION PASS}
} message options]} {
    save ERROR.txt "$message\n[dict get $options -errorinfo]";puts stderr "$message\n[dict get $options -errorinfo]";exit 1
}
exit 0
