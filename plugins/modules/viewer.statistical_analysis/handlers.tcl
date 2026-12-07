# SPDX-License-Identifier: GPL-3.0-or-later
# Script Bridge operation policy: handlers.script_bridge_policy.json
# Exact exclusions below are source evidence, not a runtime capability registry.
source [file join [file dirname [info script]] api workspace.tcl]
# Script Bridge exclusion (open): Creates/raises live Tk widgets and acts on owning-thread Viewer state; a worker Bridge has no authorized Tk/window execution context.
proc ::GX::StatisticalAnalysisViewer::open {{context {}}} {
    if {![::GX::viewerProviderEnabled viewer.statistical_analysis statistical_analysis]} {error {Statistical Viewer graphical presentation is disabled}}
    set w .gxtxt_statistical_analysis
    if {[winfo exists $w]} {raise $w;return $w}
    # Seed the new form before the History owner captures or restores it.
    set form [design]
    set module {}
    foreach item [dict get $form components] {
        if {[dict get $item id] eq {method}} {set module [dict get $item properties default];break}
    }
    set components {}
    foreach item [dict get $form components] {
        set id [dict get $item id]
        set key [string range $id 6 end]
        if {[string match param_* $id] && [info exists ::GX::moduleCfg($module,$key)]} {
            dict set item properties default $::GX::moduleCfg($module,$key)
        }
        lappend components $item
    }
    dict set form components $components
    ::GX::viewerGuiDesignCompose $form $w viewer.statistical_analysis statistical_analysis runtime [handlers] $context
    return $w
}
proc ::GX::StatisticalAnalysisViewer::action {w action} {
    variable state
    if {![::GX::viewerGuiDesignGuard $w]} {error {Statistical Viewer belongs to a previous Session}}
    set values [::GX::viewerGuiDesignValues $w];set module [dict get $values method]
    switch -- $action {
        initialize - method_changed {
            set methods {};foreach provider [providers] {lappend methods [dict get $provider module_id]}
            ::GX::viewerGuiDesignChoicesSet $w method $methods
            if {$module ni $methods} {if {$methods eq {}} {error {No compatible statistical Analysis provider is installed}};set module [lindex $methods 0];::GX::viewerGuiDesignValueSet $w method $module;set values [::GX::viewerGuiDesignValues $w]}
            set keys [::GX::moduleConfigKeys $module]
            foreach component [dict get [design] components] {
                set id [dict get $component id]
                if {![string match param_* $id]} continue
                set key [string range $id 6 end]
                ::GX::viewerGuiDesignComponentVisible $w $id [expr {$key in $keys}]
                if {$key ni $keys} continue
                if {[::GX::moduleConfigField $module $key type {}] eq {choice}} {
                    set options [::GX::splitList [::GX::moduleConfigField $module $key values {}]]
                    set selected [dict get $values $id]
                    if {$action eq {method_changed} || $selected ni $options} {
                        set selected [::GX::moduleConfigField $module $key default {}]
                        if {[info exists ::GX::moduleCfg($module,$key)] && $::GX::moduleCfg($module,$key) in $options} {
                            set selected $::GX::moduleCfg($module,$key)
                        }
                    }
                    set presentation [dict create default [::GX::moduleConfigField $module $key default {}] \
                        label [::GX::moduleConfigField $module $key label [dict get $component properties label]]]
                    ::GX::viewerGuiDesignChoicesSet $w $id $options $presentation
                    ::GX::viewerGuiDesignValueSet $w $id $selected
                } elseif {$action eq {method_changed} && [info exists ::GX::moduleCfg($module,$key)]} {
                    ::GX::viewerGuiDesignValueSet $w $id $::GX::moduleCfg($module,$key)
                }
            }
            set reason [::GX::moduleField $module config_hint {}]
            ::GX::viewerGuiDesignTextSet $w report "[::GX::moduleField $module name]\n$reason\nSelect the scientific Dataset and stable Variable IDs. Analysis-page visibility does not control this authorized service call."
            if {[dict get $values dataset] ne {}} {action $w source_changed}
            set saved [::GX::viewerGuiDesignContextGet $w]
            if {[dict exists $saved run_id] && [dict exists $saved module_id] && [dict get $saved module_id] eq $module} {
                poll $w $module [dict get $saved run_id]
            }
        }
        source_changed {
            set ids {};foreach variable [::GX::datasetVariableSchemaV3 [dict get $values dataset]] {if {[dict get $variable enabled]} {lappend ids [dict get $variable variable_id]}}
            foreach key [::GX::moduleConfigKeys $module] {
                if {[::GX::moduleConfigField $module $key type {}] eq {variable}} {::GX::viewerGuiDesignChoicesSet $w param_$key [linsert $ids 0 {}]}
            }
            foreach axis {x_variable y_variable} {::GX::viewerGuiDesignChoicesSet $w $axis [linsert $ids 0 {}]}
        }
        run {
            set request [dict create session_token [::GX::interactiveDocumentSessionToken] sources [dict create primary [dict get $values dataset]] config {} tables {}]
            foreach key [::GX::moduleConfigKeys $module] {
                if {![dict exists $values param_$key]} continue
                set value [dict get $values param_$key];set type [::GX::moduleConfigField $module $key type string]
                if {$type eq {table}} {
                    set variables [::GX::splitList $value];if {$variables ne {}} {dict set request tables $key [table $variables]}
                } else {dict set request config $key $value}
            }
            set journal [dict exists $::GX::ScientificHistory::viewers $w]
            if {$journal && (![::GX::scientificHistoryViewerEditable $w] || ![::GX::scientificHistoryViewerPrepareEdit $w])} {
                error {Return to editable History before starting an analysis}
            }
            set receipt [submit $module $request]
            set state($w,receipt) $receipt
            ::GX::viewerGuiDesignContextSet $w [dict create module_id $module run_id [dict get $receipt run_id]]
            if {$journal} {::GX::scientificHistoryViewerRecordOperation $w {Admit statistical run}}
            ::GX::viewerGuiDesignTextSet $w report "Started exactly $module. Run-tab selections remain unchanged.\n$receipt"
            after 350 [list ::GX::StatisticalAnalysisViewer::poll $w $module [dict get $receipt run_id]]
        }
        cancel {
            set saved [::GX::viewerGuiDesignContextGet $w]
            if {[dict exists $saved run_id] && [dict exists $saved module_id]} {
                # The running Job retains its admitting provider when the editor changes method.
                cancel [dict get $saved module_id] [dict get $saved run_id]
            }
        }
        inspect {::GX::viewerGuiDesignTextSet $w report [::GX::sessionInspectionResults $::GX::currentSession]}
        plot {
            ::GX::viewerGuiDesignSourceSet $w scatter [dict create dataset_id [dict get $values dataset] x_variable_id [dict get $values x_variable] y_variable_id [dict get $values y_variable] display_budget 4096]
        }
        settings {::GX::configurationModuleDialog $module $w}
        preview {
            ::GX::modulePublicApiActivate math.numeric NUMERIC_API_v1
            set source [dict get $values dataset];set variable [dict get $values y_variable]
            set raw [::GX::NumericAPIv1::statisticsDataset $::GX::currentSession $source $variable {nonfinite omit}]
            set semantic [::GX::StatisticsV1::fromNumeric math.numeric.summary dataset_statistics $raw {mean_se_model none sampling_model unspecified} {} [dict create producer viewer.statistical_analysis source_dataset_id $source source_variable_id $variable]]
            set result [::GX::StatisticsV1::report $semantic {n mean minimum maximum median standard_deviation_population standard_deviation}]
            ::GX::viewerGuiDesignTextSet $w report "Nonpublishing descriptive preview; no sampling or uncertainty model is assumed.\n$result"
        }
    }
    return [dict create status completed]
}
proc ::GX::StatisticalAnalysisViewer::poll {w module run} {
    if {![winfo exists $w] || ![::GX::viewerGuiDesignGuard $w]} return
    set context [::GX::viewerGuiDesignContextGet $w]
    if {![dict exists $context run_id] || [dict get $context run_id] ne $run ||
        ![dict exists $context module_id] || [dict get $context module_id] ne $module ||
        [dict get [::GX::viewerGuiDesignValues $w] method] ne $module} return
    if {[catch {status $module $run} receipt]} {
        ::GX::viewerGuiDesignTextSet $w report "Run $run ($module) is unavailable in this Session.\n$receipt"
        return
    }
    ::GX::viewerGuiDesignTextSet $w report "[::GX::moduleField $module name]\n$receipt"
    if {[dict get $receipt state] eq {RUNNING}} {after 500 [list ::GX::StatisticalAnalysisViewer::poll $w $module $run]} else {::GX::refreshResults}
}
# Script Bridge exclusion (dispatch): Native Viewer backend lifecycle receives CORE-resolved scene/private-module context after viewerBackendEnsure; transported dictionaries cannot supply that host authority.
proc ::GX::StatisticalAnalysisViewer::dispatch {operation scene} {return [open [::GX::datasetPublicationV2DictDefault $scene open_context {}]]}
::GX::viewerBackendRegister gxtxt_statistical_analysis ::GX::StatisticalAnalysisViewer::dispatch

# Official Builder exports preserve these scientific callbacks.
namespace eval ::GX::Generated_viewer_statistical_analysis::Handlers {}
proc ::GX::Generated_viewer_statistical_analysis::Handlers::source_changed {window action} {tailcall ::GX::StatisticalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_statistical_analysis::Handlers::method_changed {window action} {tailcall ::GX::StatisticalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_statistical_analysis::Handlers::run {window action} {tailcall ::GX::StatisticalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_statistical_analysis::Handlers::cancel {window action} {tailcall ::GX::StatisticalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_statistical_analysis::Handlers::inspect {window action} {tailcall ::GX::StatisticalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_statistical_analysis::Handlers::preview {window action} {tailcall ::GX::StatisticalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_statistical_analysis::Handlers::plot {window action} {tailcall ::GX::StatisticalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_statistical_analysis::Handlers::settings {window action} {tailcall ::GX::StatisticalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_statistical_analysis::Handlers::initialize {window action} {tailcall ::GX::StatisticalAnalysisViewer::action $window initialize}
