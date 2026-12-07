# SPDX-License-Identifier: GPL-3.0-or-later
# Script Bridge operation policy: service.script_bridge_policy.json
# Exact exclusions below are source evidence, not a runtime capability registry.
# Existing public owner; shared by headless activation and the optional GUI.
namespace eval ::GX::StatisticalAnalysisViewer {variable root [file dirname [file dirname [info script]]];variable state}
proc ::GX::StatisticalAnalysisViewer::apiInfo {} {return [dict create api_id STATISTICAL_ANALYSIS_VIEWER_API_v1 api_version 1 scope {headless_service optional_gui} execution_owner MODULE_TARGETED_ANALYSIS_API_v1]}
proc ::GX::StatisticalAnalysisViewer::providers {} {
    set result {}
    foreach id $::GX::moduleOrder {if {[string match analysis.statistics.* $id] && [::GX::moduleField $id kind {}] eq {analysis}} {lappend result [dict merge [::GX::moduleAnalysisCapabilities $id] [dict create name [::GX::moduleField $id name] analysis_visible [::GX::moduleIsEnabled $id] fields [::GX::configurationModuleFields $id]]]}}
    return $result
}
# Script Bridge exclusion (submit): Standard Analysis execution is owned by the admitting Tcl process queue (analysisPipe, targetedAnalysisActive, after/fileevent); an isolated Bridge cannot drive that queue or its native receipt paths.
proc ::GX::StatisticalAnalysisViewer::submit {module request} {return [::GX::moduleAnalysisSubmit viewer.statistical_analysis $module $request]}
# Script Bridge exclusion (status): moduleAnalysisStatus consults the admitting process targetedAnalysisActive and would classify another live host queue as INTERRUPTED; native receipt/output paths are host-side records.
proc ::GX::StatisticalAnalysisViewer::status {module run} {return [::GX::moduleAnalysisStatus viewer.statistical_analysis $module $run]}
# Script Bridge exclusion (cancel): moduleAnalysisCancel must stop the exact admitting process Standard Analysis queue; a Bridge process cannot own or cancel that host invocation.
proc ::GX::StatisticalAnalysisViewer::cancel {module run} {return [::GX::moduleAnalysisCancel viewer.statistical_analysis $module $run]}
proc ::GX::StatisticalAnalysisViewer::design {} {variable root;return [::GX::viewerGuiDesignRead [file join $root gui design.tcldict]]}
proc ::GX::StatisticalAnalysisViewer::handlers {} {set result {};foreach id {initialize source_changed method_changed run cancel inspect preview plot settings} {dict set result $id [dict create command ::GX::StatisticalAnalysisViewer::action]};return $result}

proc ::GX::StatisticalAnalysisViewer::table {variables} {
    set rows {};set n 0
    foreach variable $variables {lappend rows [dict create id row[incr n] values [dict create variable $variable]]}
    return [dict create api_id REPEATABLE_CONFIG_API_v1 rows $rows]
}
