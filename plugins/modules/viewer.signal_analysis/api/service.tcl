# SPDX-License-Identifier: GPL-3.0-or-later
# Script Bridge operation policy: service.script_bridge_policy.json
# Exact exclusions below are source evidence, not a runtime capability registry.
# Existing public owner; shared by headless activation and the optional GUI.
namespace eval ::GX::SignalAnalysisViewer {variable root [file dirname [file dirname [info script]]];variable state}
proc ::GX::SignalAnalysisViewer::apiInfo {} {return [dict create api_id SIGNAL_ANALYSIS_VIEWER_API_v1 api_version 1 scope {headless_service optional_gui} execution_owner SCIENTIFIC_EXECUTION_API_v1]}
proc ::GX::SignalAnalysisViewer::methods {} {::GX::modulePublicApiActivate math.signal SIGNAL_API_v1;return [::GX::SignalAPIv1::datasetMethods]}
proc ::GX::SignalAnalysisViewer::submit {parameters} {::GX::modulePublicApiActivate math.signal SIGNAL_API_v1;return [::GX::SignalAPIv1::datasetSubmit $parameters]}
proc ::GX::SignalAnalysisViewer::status {job} {return [::GX::scientificExecutionStatus $job]}
proc ::GX::SignalAnalysisViewer::cancel {job} {return [::GX::scientificExecutionCancel $job]}
proc ::GX::SignalAnalysisViewer::design {} {variable root;return [::GX::viewerGuiDesignRead [file join $root gui design.tcldict]]}
proc ::GX::SignalAnalysisViewer::handlers {} {set result {};foreach action {initialize load analyze publish cancel fit zoom_in zoom_out source_changed method_changed} {dict set result $action [dict create command ::GX::SignalAnalysisViewer::action]};return $result}
