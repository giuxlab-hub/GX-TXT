# SPDX-License-Identifier: GPL-3.0-only
# The Python entry point supplies inert teaching data. CORE owns Session publication.
lassign $argv framework session instructions
set argv0 __gxtxt_electrochemical_lab__
source [file join $framework gxtxt_pipeline.tcl]
::GX::defaults
::GX::loadModuleCatalog
set ::GX::currentSession $session
::GX::loadDatasetRegistry $session
# Use the existing text and table acquisition owners for canonical inputs.
fconfigure stdin -encoding utf-8
set plan [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [read stdin]]]

foreach model [dict get $plan models] {
    set id [dict get $model id]
    ::GX::datasetFilePublicationPublish $session acq.text_document [dict create \
        dataset_id $id contract document.text format md storage_kind text media_type text/markdown \
        source_file [file join $session raw [dict get $model file]] producer_version 1.0.0 \
        source {Electrochemical Reaction Workflow Lab} provenance {Synthetic network definition for a virtual exercise}]
    ::GX::datasetNamespaceSet $session $id base
}
foreach table [dict get $plan tables] {
    set id [dict get $table id]
    set rows [dict get $table rows]
    set columns [dict get $table columns]
    set clock [lindex [lindex $columns 0] 0]
    set def [dict create dataset_id $id contract table.generic storage csv expected_rows [llength $rows] \
        producer_version 1.0.0 source {Electrochemical Reaction Workflow Lab} provenance [dict get $table method]]
    if {[dict get $table parent] ne {}} {dict set def source_dataset_ids [list [dict get $table parent]]}
    set writer [::GX::datasetPublicationV2OpenWriter [::GX::datasetPublicationV2Prepare $session acq.generic_csv $def]]
    try {
        ::GX::datasetPublicationV2DeclareDimension $writer row 0 [dict create extendible 1]
        set data {}
        for {set column 0} {$column<[llength $columns]} {incr column} {
            lassign [lindex $columns $column] name unit
            set spec [dict create name $name unit $unit dtype float64 value_kind number rank 1 dimension_ids row axis_kind explicit]
            if {$column==0} {
                dict set spec coordinate_role coordinate
                dict set spec semantic_role elapsed_time
                dict set spec semantic_source plugin
                dict set spec semantic_reason {Exact elapsed clock for the synthetic exercise}
                dict set spec time_reference elapsed
                dict set spec time_origin {}
            } else {
                dict set spec coordinate_role data
                dict set spec coordinate_variable_ids $clock
                dict set spec semantic_role data
            }
            ::GX::datasetPublicationV2DeclareVariable $writer $name $spec
            dict set data $name [lmap row $rows {lindex $row $column}]
        }
        ::GX::datasetPublicationV2Append $writer row $data
        ::GX::datasetPublicationV2Finalize $writer
    } on error {message options} {
        catch {::GX::datasetPublicationV2Abort $writer}
        return -options $options $message
    }
    ::GX::datasetNamespaceSet $session $id base
}
foreach {group label primary related} {
    echem.fe_ce {1. Balanced Fe/Ce redox} echem.fe_ce.model {echem.fe_ce.reference analytical_reference}
    echem.cu {2. Current-driven copper deposition} echem.cu.model {echem.cu.current time_input echem.cu.reference analytical_reference}
} {
    set members [list [dict create dataset_id $primary role network_model required 1]]
    foreach {id role} $related {lappend members [dict create dataset_id $id role $role required 1]}
    ::GX::datasetGroupCreate $session [dict create group_id $group display_name $label group_contract teaching.electrochemical_reaction \
        primary_dataset_id $primary members $members]
}
set stream [open $instructions r]
fconfigure $stream -encoding utf-8
try {set content [read $stream]} finally {close $stream}
::GX::experimentDocumentSave experiment_notes $content $session
puts {Created two network models, one time-input table, two analytical references, and the Experiment Notes walkthrough.}
