# SPDX-License-Identifier: GPL-3.0-or-later
# Script Bridge operation policy: handlers.script_bridge_policy.json
# Exact exclusions below are source evidence, not a runtime capability registry.
source [file join [file dirname [info script]] api workspace.tcl]
# Script Bridge exclusion (open): Creates/raises live Tk widgets and acts on owning-thread Viewer state; a worker Bridge has no authorized Tk/window execution context.
proc ::GX::SignalAnalysisViewer::open {{context {}}} {
    if {![::GX::viewerProviderEnabled viewer.signal_analysis signal_analysis]} {error {Signal Viewer graphical presentation is disabled}}
    set w .gxtxt_signal_analysis
    if {[winfo exists $w]} {raise $w;return $w}
    ::GX::viewerGuiDesignCompose [design] $w viewer.signal_analysis signal_analysis runtime [handlers] $context
    variable state;set state($w,session) [::GX::interactiveDocumentSessionToken]
    action $w method_changed
    return $w
}
proc ::GX::SignalAnalysisViewer::action {w action} {
    variable state
    if {![::GX::viewerGuiDesignGuard $w]} {error {This Signal Viewer belongs to a previous Session}}
    set values [::GX::viewerGuiDesignValues $w]
    switch -- $action {
        source_changed {
            set ids {};foreach v [::GX::datasetVariableSchemaV3 [dict get $values dataset]] {if {[dict get $v rank]==1 && [dict get $v dtype] ne {string} && [dict get $v enabled]} {lappend ids [dict get $v variable_id]}}
            foreach id {primary secondary time} {::GX::viewerGuiDesignChoicesSet $w $id [linsert $ids 0 {}]}
        }
        initialize - method_changed {
            if {$action eq {initialize}} {array unset state "$w,*"}
            set saved [::GX::viewerGuiDesignContextGet $w]
            unset -nocomplain state($w,job)
            set jobNote {}
            if {[dict exists $saved job_id]} {
                set id [dict get $saved job_id]
                if {[catch {ownedJobStatus $id} receipt]} {
                    set jobNote "\nSaved Signal Job $id is unavailable: $receipt"
                } else {
                    set state($w,job) $id
                    set jobNote "\nSignal Job $id: [dict get $receipt state]"
                }
            }
            set operation [dict get $values operation];::GX::modulePublicApiActivate math.signal SIGNAL_API_v1
            set metadata [::GX::SignalAPIv1::operationSchema $operation]
            foreach id {window overlap} {::GX::viewerGuiDesignComponentVisible $w $id [expr {[string match spectral.* $operation] && $operation ne {spectral.periodogram}}]}
            foreach id {cutoff order} {::GX::viewerGuiDesignComponentVisible $w $id [string match filter.* $operation]}
            ::GX::viewerGuiDesignComponentVisible $w decimation [expr {$operation eq {multirate.decimate}}]
            ::GX::viewerGuiDesignComponentVisible $w normalization [string match correlation.* $operation]
            ::GX::viewerGuiDesignTextSet $w report "Provider-owned fields: [dict keys [dict get $metadata fields]]\nChoose data, then the scientific question. Time coordinates or an explicit sample rate are required for frequency/rate methods.$jobNote"
        }
        load {
            set dataset [dict get $values dataset];set x [dict get $values time];set y [dict get $values primary]
            if {$x eq {} || $y eq {}} {error {Choose explicit time and primary signal Variables for the interactive display}}
            ::GX::viewerGuiDesignSourceSet $w signal [dict create dataset_id $dataset x_variable_id $x y_variable_id $y display_budget 4096]
        }
        analyze {
            set parameters {};foreach {key component} {dataset_id dataset primary primary secondary secondary time time operation operation sample_rate sample_rate window window overlap overlap normalization normalization cutoff cutoff order order decimation decimation} {dict set parameters $key [dict get $values $component]}
            set journal [dict exists $::GX::ScientificHistory::viewers $w]
            if {$journal && (![::GX::scientificHistoryViewerEditable $w] || ![::GX::scientificHistoryViewerPrepareEdit $w])} {
                error {Return to editable History before starting an analysis}
            }
            set receipt [submit $parameters];set state($w,job) [dict get $receipt job_id]
            ::GX::viewerGuiDesignContextSet $w [dict create job_id $state($w,job)]
            if {$journal} {::GX::scientificHistoryViewerRecordOperation $w {Admit signal analysis Job}}
            ::GX::viewerGuiDesignTextSet $w report "Submitted [dict get $receipt job_id]. Full-resolution scientific computation uses the managed CORE Job, independent of display LOD."
            after 350 [list ::GX::SignalAnalysisViewer::poll $w [winfo id $w] $state($w,job)]
        }
        cancel {if {[info exists state($w,publication)] && [dict exists $::GX::ScientificTableImport::tasks $state($w,publication)]} {::GX::scientificExecutionImportTableCancel $state($w,publication)} elseif {[dict exists [::GX::viewerGuiDesignContextGet $w] job_id]} {set id [dict get [::GX::viewerGuiDesignContextGet $w] job_id];set job [ownedJobStatus $id];if {[dict get $job state] in {QUEUED PREPARING RUNNING FINALIZING}} {cancel $id}}}
        publish {
            set saved [::GX::viewerGuiDesignContextGet $w]
            if {![dict exists $saved job_id]} {error {Analyze a source first}}
            set state($w,job) [dict get $saved job_id]
            ownedJobStatus $state($w,job)
            set output {}
            foreach item [dict get [::GX::scientificExecutionOutputs $state($w,job)] outputs] {if {[dict get $item role] eq {signal_result}} {set output $item}}
            if {$output eq {}} {error {This operation has no vector table. Its scalar report remains available in Job outputs.}}
            set job [::GX::_scientificExecutionJob $state($w,job)]
            set source [dict get $job scientific_request parameters dataset_id]
            set definition [dict create dataset_id [dict get $values output_id] contract table.generic storage hdf5 source_dataset_ids [list $source] provenance "Signal [dict get $job scientific_request parameters operation]; managed Job $state($w,job); unchanged public provider columns" notes {Complex components retain explicit real/imaginary identities. Blank units are unavailable.}]
            set callback [list ::GX::SignalAnalysisViewer::published $w [winfo id $w] $state($w,job)]
            set state($w,publication) [::GX::scientificExecutionImportTable $state($w,job) [dict get $output token] viewer.signal_analysis $definition $callback]
        }
        fit - zoom_in - zoom_out {return [::GX::viewerGuiDesignAction $w $action]}
    }
    return [dict create status completed]
}
proc ::GX::SignalAnalysisViewer::ownedJobStatus {id} {
    set job [::GX::scientificExecutionStatus $id]
    if {[dict get $job provider_id] ne {math.signal.dataset}} {error {The saved Job belongs to a different scientific provider}}
    return $job
}
proc ::GX::SignalAnalysisViewer::currentJob {w incarnation id} {
    if {![winfo exists $w] || [winfo id $w] ne $incarnation || ![::GX::viewerGuiDesignGuard $w]} {return 0}
    return [expr {[::GX::datasetPublicationV2DictDefault [::GX::viewerGuiDesignContextGet $w] job_id {}] eq $id}]
}
proc ::GX::SignalAnalysisViewer::poll {w incarnation id} {
    if {![currentJob $w $incarnation $id]} return
    ::GX::scriptJobAsync [::GX::scriptJobCommand describe $id] {} [list ::GX::SignalAnalysisViewer::polled $w $incarnation $id]
}
proc ::GX::SignalAnalysisViewer::polled {w incarnation id response} {
    if {![currentJob $w $incarnation $id]} return
    if {![dict get $response ok]} {::GX::viewerGuiDesignTextSet $w report [dict get $response error];return}
    set job [dict get $response result];set status [dict get $job state]
    ::GX::viewerGuiDesignTextSet $w report "Job $id: $status\n[::GX::datasetPublicationV2DictDefault $job error {}]"
    if {$status in {QUEUED PREPARING RUNNING FINALIZING}} {after 500 [list ::GX::SignalAnalysisViewer::poll $w $incarnation $id]} else {
        if {$status eq {COMPLETED}} {foreach item [dict get [::GX::scientificExecutionOutputs $id] outputs] {if {[dict get $item role] eq {summary}} {set page [::GX::scientificExecutionReadOutput $id [dict get $item token] 0 65536];::GX::viewerGuiDesignTextSet $w report [encoding convertfrom utf-8 [binary decode base64 [dict get $page bytes_base64]]]}}}
    }
}
proc ::GX::SignalAnalysisViewer::published {w incarnation id response} {
    if {![currentJob $w $incarnation $id]} return
    if {[dict get $response ok]} {
        if {[catch {
            set dataset [dict get $response result dataset_id]
            set domain [::GX::viewerGuiDesignContextGet $w]
            dict set domain signal_published_dataset $dataset
            ::GX::viewerGuiDesignContextSet $w $domain
            set schema [::GX::datasetVariableSchemaV3 $dataset]
            if {[llength $schema]>=2} {
                ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
                set x [dict get [lindex $schema 0] variable_id];set y [dict get [lindex $schema 1] variable_id]
                set spec [::GX::PlotDatasetAPIv4::newSpec -title "Signal result: $dataset"]
                set panel [lindex [dict get $spec panels] 0]
                dict set panel series [list [dict create id signal_result dataset_id $dataset x_variable_id $x y_variable_id $y axis left kind line label $y]]
                dict set spec panels [list $panel]
                set ref [::GX::PlotDatasetAPIv4::upsertPlotFromSpec viewer.signal_analysis "viewer.signal_analysis:$dataset" $spec]
                ::GX::PlotDatasetAPIv4::render $ref
                if {![currentJob $w $incarnation $id]} {error {Signal Viewer changed during Graph rendering}}
                # A Workspace reference is durable only after the Session has saved the Graph Variant.
                ::GX::writeManifest [file join $::GX::currentSession metadata manifest.ini]
                dict set response plot $ref
                set domain [::GX::viewerGuiDesignContextGet $w]
                dict set domain signal_published_graph [dict create module_id plot.dataset graph_id [dict get $ref graph_id] variant_id [dict get $ref variant_id]]
                ::GX::viewerGuiDesignContextSet $w $domain
                ::GX::viewerGuiDesignSourceSet $w signal [dict create dataset_id $dataset x_variable_id $x y_variable_id $y display_budget 4096]
            }
        } reason]} {dict set response plot_diagnostic $reason}
    }
    if {![currentJob $w $incarnation $id]} return
    ::GX::viewerGuiDesignTextSet $w report $response;::GX::refreshResults
}
# Script Bridge exclusion (dispatch): Native Viewer backend lifecycle receives CORE-resolved scene/private-module context after viewerBackendEnsure; transported dictionaries cannot supply that host authority.
proc ::GX::SignalAnalysisViewer::dispatch {operation scene} {return [open [::GX::datasetPublicationV2DictDefault $scene open_context {}]]}
::GX::viewerBackendRegister gxtxt_signal_analysis ::GX::SignalAnalysisViewer::dispatch

# Official Builder exports preserve these scientific callbacks.
namespace eval ::GX::Generated_viewer_signal_analysis::Handlers {}
proc ::GX::Generated_viewer_signal_analysis::Handlers::load {window action} {tailcall ::GX::SignalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_signal_analysis::Handlers::analyze {window action} {tailcall ::GX::SignalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_signal_analysis::Handlers::publish {window action} {tailcall ::GX::SignalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_signal_analysis::Handlers::cancel {window action} {tailcall ::GX::SignalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_signal_analysis::Handlers::fit {window action} {tailcall ::GX::SignalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_signal_analysis::Handlers::zoom_in {window action} {tailcall ::GX::SignalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_signal_analysis::Handlers::zoom_out {window action} {tailcall ::GX::SignalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_signal_analysis::Handlers::source_changed {window action} {tailcall ::GX::SignalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_signal_analysis::Handlers::method_changed {window action} {tailcall ::GX::SignalAnalysisViewer::action $window $action}
proc ::GX::Generated_viewer_signal_analysis::Handlers::initialize {window action} {tailcall ::GX::SignalAnalysisViewer::action $window initialize}
