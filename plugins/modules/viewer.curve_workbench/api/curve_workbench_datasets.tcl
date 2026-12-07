# SPDX-License-Identifier: GPL-3.0-or-later
# UI orchestration of CORE canonical geometry, file publication and PDF services.
proc ::GX::CurveWorkbench::_installDatasetCommands {w} {
    _commandRegister $w object.spline_line {Convert Selected Spline Segment to Line} {} selection [list ::GX::CurveWorkbench::_splineLine $w]
    set menu $w.toolbar.workspace.menu
    $menu add separator
    foreach {label handler} {{Publish / Export as Sketch Dataset…} sketch {Commit changes to opened Sketch Dataset} commit {Export Current View as PDF…} current {Export Entire Workspace as PDF…} fit} {
        $menu add command -label $label -command [list ::GX::CurveWorkbench::_safe $w [list ::GX::CurveWorkbench::_datasetExportOpen $w $handler] 1]
    }
}
proc ::GX::CurveWorkbench::_splineLine {w} {
    variable st
    _semanticSync $w
    set refs $st($w,sketchSelection)
    if {[llength $refs]!=1||[dict get [lindex $refs 0] entity] ne "segment"} {error {Select exactly one local Spline span.}}
    set ref [lindex $refs 0];set id [dict get $ref logical];set record [_record $w $id]
    _coordinatePlaneAdmit $w [list $id]
    # Named fragment ranges cannot be reinterpreted after changing the primitive
    # layout. Refuse instead of silently moving their geometric meaning.
    dict for {fragment entry} $st($w,sketchFragments) {
        if {[dict get $entry definition parent] eq $id} {error "Fragment $fragment depends on this Path's parameter intervals. Remove that fragment before changing Spline topology."}
    }
    set before [_snapshotIds $w [list $id]];
    try {
        if {[catch {set definition [::GX::Native2D::core spline_span_to_line $st($w,scene) [dict get $record native] [dict get $ref index]]} cause]} {error "Cannot convert this span without violating its geometry or constraints: $cause. No geometry changed."}
        dict set record sketch_definition $definition
        dict set record samples [_sketchSamples $w [dict get $record native]]
        dict set record sketch_samples [::GX::Native2D::core count $st($w,scene) [dict get $record native]]
        dict set record breaks [::GX::Native2D::core breaks $st($w,scene) [dict get $record native]]
        dict lappend record operations [dict create operation spline_span_to_line reference [dict get $ref index]]
        dict set st($w,curves) $id $record
        _constraintCapture $w
        _semanticApply $w {};_selectionScene $w
        _history $w $before [list $id]
    } on error {message options} {_restoreSnapshot $w $before;return -options $options $message}
    set st($w,status) {Selected span converted to retained Line; adjacent exact curves and shared nodes preserved.}
}
proc ::GX::CurveWorkbench::_sketchContent {w {all 0}} {
    variable st
    _semanticSync $w
    set members [_semanticMembers $w]
    if {$all||![llength $members]} {
        set members {};dict for {id record} $st($w,curves) {lappend members [dict create kind object id [dict get $record native] index 0 valid 1]}
    }
    set reverse [_logicalNativeMap $w];set objects {};set full {};set partial {};set conversions {};set included {};set extracted {};set sources {};set selectionScope [expr {$all||![llength [_semanticMembers $w]]?"whole Workspace":"explicit selection"}]
    foreach member $members {
        set native [dict get $member id];set kind [dict get $member kind];set index [dict get $member index]
        if {![dict exists $reverse $native]} {error {Selection includes a non-geometric helper or fragment. Select its explicit geometry before export.}}
        set id [dict get $reverse $native];set record [_record $w $id];set defs {}
        foreach source [_sketchSourceLineage $record] {if {$source ni $sources} {lappend sources $source}}
        if {[dict get $record source] ne {}&&[dict get $record source] ni $sources} {lappend sources [dict get $record source]}
        if {[dict exists $record sketch_definition]} {
            set reference [expr {$kind eq "object"?3000000000:$index}]
            set defs [list [::GX::Native2D::core selection_definition $st($w,scene) $native $reference]]
        } else {
            if {[dict get $record source] ne {}} {_sourceSnapshotRequire $w $record}
            set defs [::GX::sketchDatasetPointGeometry $st($w,scene) $native $kind $index]
            lappend conversions "$id: exact XY vertices and gaps → [llength $defs] retained point/Polyline objects; source [dict get $record source]"
        }
        set part 0
        foreach definition $defs {
            set key [expr {$kind eq "object"&&[llength $defs]==1?$id:"${id}_${kind}_${index}_[incr part]"}]
            dict set objects $key [dict create name [dict get $record name] definition $definition units [_coordinateUnits $record] provenance [dict create source_dataset [dict get $record source] source_object $id selection $member operations [dict get $record operations]]]
            set imported [::GX::datasetPublicationV2DictDefault $record sketch_import {}]
            dict set objects $key metadata [dict merge [::GX::datasetPublicationV2DictDefault $imported metadata {}] [::GX::datasetPublicationV2DictDefault $record sketch_attributes {}]]
            # These fields project the current record, never inherited import
            # metadata. A later declaration may have retired the old snapshot.
            foreach field {gx.coordinate_relations gx.coordinate_conversions gx.coordinate_assumptions gx.coordinate_snapshot gx.coordinate_variables} {dict unset objects $key metadata $field}
            dict set objects $key metadata gx.coordinate_relations [_coordinateSourceRelations $record]
            foreach {field stored} {coordinate_conversions gx.coordinate_conversions source_assumed_units gx.coordinate_assumptions} {if {[dict exists $record $field]} {dict set objects $key metadata $stored [dict get $record $field]}}
            set snapshot [dict get [_coordinateContext $w $id] context]
            if {$snapshot ne {}} {dict set objects $key metadata gx.coordinate_snapshot $snapshot;dict set objects $key metadata gx.coordinate_variables [list [_coordinateSnapshotVariable $record x] [_coordinateSnapshotVariable $record y]]}
            if {[dict exists $imported provenance]} {
                dict set objects $key provenance origin [dict get $imported provenance]
            } elseif {[dict exists $record sketch_provenance]} {
                dict set objects $key provenance origin [dict get $record sketch_provenance]
            }
            if {[dict exists $record coordinate_frame_origins]} {dict set objects $key provenance coordinate_frame_origins [dict get $record coordinate_frame_origins]}
            lappend included $key
            if {[dict exists $record sketch_definition]} {lappend extracted [dict create source $id native $native kind $kind index $index key $key]}
        }
        if {$kind eq "object"} {lappend full $id} else {lappend partial $id}
    }
    set parameters [::GX::sketchDatasetParameters [_parameterBind $w]];set warnings {}
    foreach objectId [dict keys $st($w,curves)] {if {$objectId ni $full&&$objectId ni $partial} {lappend warnings "Object $objectId is outside the explicit selection."}}
    if {$partial ne {}} {lappend warnings "Only selected local entities from [join $partial {, }] are exported; unselected constituents remain in the Workspace."}
    set constraints [::GX::sketchDatasetSubsetRelations $st($w,scene) $extracted [_constraintCapture $w]]
    dict for {constraintId constraint} $st($w,constraints) {if {![dict exists $constraints $constraintId]} {lappend warnings "Constraint $constraintId is outside the exported geometry or is represented by shared topology."}}
    dict for {id record} $constraints {
        if {[dict exists $record expression]} {dict set constraints $id expression [::GX::sketchDatasetParameterExpression [dict get $record expression] [dict get $parameters substitutions]]}
    }
    set sketch [dict create schema gxtxt.geometry.sketch version 1.0 objects $objects constraints $constraints parameters [dict get $parameters definitions] provenance [dict create producer viewer.curve_workbench workspace $st($w,document) conversions $conversions]]
    ::GX::sketchDatasetValidate $sketch
    return [dict create sketch $sketch included $included conversions $conversions warnings $warnings source_dataset_ids $sources scope $selectionScope]
}
proc ::GX::CurveWorkbench::_datasetExportOpen {w mode} {
    variable st
    if {$mode eq "commit"} {return [_datasetCommit $w]}
    ::GX::uiFieldFormCreate $w.datasetExport [expr {$mode eq "sketch"?"Publish canonical Sketch Dataset":"Publish PDF Dataset — $mode"}] {dataset_id {type string required 1 label {New Dataset ID}}} [dict create dataset_id "[expr {$mode eq "sketch"?"sketch":"pdf"}]_[clock seconds]"] [list ::GX::CurveWorkbench::_datasetExportApply $w $mode] $w
}
proc ::GX::CurveWorkbench::_datasetExportApply {w mode values} {
    variable st
    set id [dict get $values dataset_id]
    if {$mode eq "sketch"} {
        set report [_sketchContent $w]
        set result [::GX::sketchDatasetPublish [_session] viewer.curve_workbench $id [dict get $report sketch] [dict create source_dataset_ids [dict get $report source_dataset_ids]]]
        _datasetReport $w $id $report
        set st($w,status) "Published Sketch $id: [join [dict get $report included] {, }]. [join [dict get $report conversions] {; }]"
    } else {
        set channel [file tempfile path];close $channel
        try {
            ::GX::native2DCanvasPreview $st($w,scene) $st($w,document) $mode [dict create output_format pdf output_file $path width 1400 annotations 1 dimensions $st($w,showDimensions) constraints $st($w,showConstraints) point_budget 65536]
            set result [::GX::datasetFilePublicationPublish [_session] viewer.curve_workbench [dict create dataset_id $id contract document.pdf format pdf storage_kind binary media_type application/pdf source_file $path provenance "Curve Workbench $mode graphical export; Workspace $st($w,document)"]]
        } finally {file delete -force $path}
        set st($w,status) "Published PDF Dataset $id ($mode). Open Dataset in the Dataset browser to read it."
    }
    catch {::GX::refreshDatasetChoices}
    return $result
}
proc ::GX::CurveWorkbench::_datasetCommit {w} {
    variable st
    if {![info exists st($w,sketchDataset)]} {error {Open a published Sketch Dataset before committing changes. Workspace Save remains independent.}}
    set binding $st($w,sketchDataset);set id [dict get $binding id]
    set report [_sketchContent $w 1]
    _save $w
    set receipt [::GX::sketchDatasetPublish [_session] viewer.curve_workbench $id [dict get $report sketch] [dict create replace_owned 1 expected_sha256 [dict get $binding sha256] source_dataset_ids [dict get $report source_dataset_ids]]]
    dict set st($w,sketchDataset) sha256 [dict get $receipt sha256]
    if {[catch {_save $w} reason]} {
        set st($w,status) "Canonical Sketch $id committed, but draft save failed: $reason. Retry Workspace Save or reopen the canonical Dataset."
        dict set receipt draft_saved 0
        dict set receipt recovery {Canonical revision is retained. Retry Workspace Save, or reopen Dataset into a new draft.}
        _datasetReport $w $id [dict merge $report [dict create warnings [list $st($w,status)]]]
        return $receipt
    }
    dict set receipt draft_saved 1
    set st($w,status) "Committed Sketch Dataset $id."
    return $receipt
}
proc ::GX::CurveWorkbench::_datasetImportAttributes {scene native metadata} {
    # Coordinate packets belong to the typed coordinate frame, not to Native2D
    # identity. Keep other legal Sketch metadata even when it is not a native
    # namespaced attribute. Only Native2D decides what it can project.
    set attributes {};set retained {}
    dict for {key value} [dict remove $metadata gx.coordinate_relations gx.coordinate_conversions gx.coordinate_assumptions gx.coordinate_snapshot gx.coordinate_variables] {
        if {$key eq {gx.name}} {
            # The Sketch object's name field owns the visible Native2D name.
            dict set retained $key $value
        } elseif {[catch {::GX::Native2D::core identity_attribute $scene $native $key $value} reason options]} {
            if {$reason ne {invalid input}} {return -options $options $reason}
            dict set retained $key $value
        } else {
            dict set attributes $key $value
        }
    }
    return [list $attributes $retained]
}

proc ::GX::CurveWorkbench::_datasetImportApply {w id} {
    variable st
    set sketch [::GX::sketchDatasetRead [_session] $id]
    if {![_coordinateWorkspaceEmpty $w]} {error {Sketch import requires a genuinely empty Workspace}}
    set firstUnits {}
    set frames {}
    dict for {key object} [dict get $sketch objects] {
        set units [dict get $object units]
        set metadata [::GX::datasetPublicationV2DictDefault $object metadata {}]
        set frame [::GX::_native2DCoordinateFrame $units [::GX::datasetPublicationV2DictDefault $metadata gx.coordinate_relations {}]]
        _coordinateAxesAdmit $w $units [dict get $frame coordinate_relations]
        dict set frame x x;dict set frame y y
        if {[dict exists $metadata gx.coordinate_conversions]} {dict set frame coordinate_conversions [dict get $metadata gx.coordinate_conversions]}
        if {[dict exists $metadata gx.coordinate_snapshot]} {
            set snapshot [dict get $metadata gx.coordinate_snapshot];set mapping [dict get $metadata gx.coordinate_variables]
            if {[llength $mapping]!=2} {error {Sketch coordinate snapshot requires two source Variable mappings}}
            set variables {};set assumptions {}
            foreach axis {x y} original $mapping {
                dict set frame coordinate_snapshot_variables $axis $original
                dict set variables $original [dict get $snapshot variables $original]
                if {[dict exists $metadata gx.coordinate_assumptions $original]} {dict set assumptions $original [dict get $metadata gx.coordinate_assumptions $original]}
            }
            dict set snapshot variables $variables
            dict set frame coordinate_snapshot $snapshot
            if {$assumptions ne {}} {dict set frame source_assumed_units $assumptions}
        }
        _coordinateSnapshotValidate $frame
        dict set frames $key $frame
        if {$firstUnits eq {}} {set firstUnits $units}
    }
    dict for {key constraint} [dict get $sketch constraints] {
        set expected {}
        foreach field {a b axis} {
            if {![dict exists $constraint definition $field]||[dict get $constraint definition $field] eq {}} continue
            set target [dict get $constraint definition $field];set actual [_coordinateFrameKey [dict get $frames $target]]
            if {$expected ne {}&&$actual ne $expected} {error {Sketch relationship references different complete coordinate frames}}
            set expected $actual
        }
    }
    if {$firstUnits ne {}} {
        dict set st($w,coordinateConfiguration) x_unit [lindex $firstUnits 0]
        dict set st($w,coordinateConfiguration) y_unit [lindex $firstUnits 1]
        set st($w,sketchUnit) [lindex $firstUnits 0]
    }
    set mapping {}
    foreach key [dict keys [dict get $sketch objects]] {
        if {[regexp {^curve([0-9]+)$} $key -> ordinal] && $ordinal>$st($w,next)} {set st($w,next) $ordinal}
    }
    set sourceIds [::GX::datasetFilePublicationSourceIds [::GX::datasetField $id source_dataset_ids {}]]
    dict for {key object} [dict get $sketch objects] {
        set native [::GX::Native2D::core sketch_create $st($w,scene) [dict get $object definition] 257]
        set record [_newRecord $w [dict get $object name] [_sketchSamples $w $native] {} x y {} {} {} {} {} [list [dict create operation import_sketch dataset $id object $key]]]
        dict set record id $key
        dict set record sketch_units [dict get $object units]
        set record [dict merge $record [dict get $frames $key]]
        if {[llength [lsort -unique [dict get $object units]]]==1&&[lindex [dict get $object units] 0] ne {}} {dict set record working_unit [lindex [dict get $object units] 0]}
        set logical [dict get $record id];dict set mapping $key $logical
        _addRecord $w $record $native
        set metadata [::GX::datasetPublicationV2DictDefault $object metadata {}]
        lassign [_datasetImportAttributes $st($w,scene) $native $metadata] attributes retained
        if {$attributes ne {}} {dict set st($w,curves) $logical sketch_attributes $attributes}
        set imported {}
        if {$retained ne {}} {dict set imported metadata $retained}
        if {[dict exists $object provenance]} {dict set imported provenance [dict get $object provenance]}
        if {$sourceIds ne {}} {dict set imported source_dataset_ids $sourceIds}
        if {$imported ne {}} {dict set st($w,curves) $logical sketch_import $imported}
    }
    _identitySync $w
    set st($w,active) [lindex [dict values $mapping] 0]
    dict for {key record} [dict get $sketch constraints] {
        set spec [dict get $record definition]
        foreach field {a b axis} {if {[dict exists $spec $field]} {if {[dict get $spec $field] eq {}} {dict unset spec $field} else {dict set spec $field [dict get $mapping [dict get $spec $field]]}}}
        dict set record definition $spec
        set receipt [::GX::Native2D::core constraint_create $st($w,scene) [_constraintNativeSpec $w $spec]]
        dict set record native [dict get $receipt id]
        dict set st($w,constraints) $key $record
        if {[regexp {^constraint([0-9]+)$} $key -> ordinal] && $ordinal>$st($w,nextConstraint)} {set st($w,nextConstraint) $ordinal}
    }
    set st($w,sketchDataset) [dict create id $id sha256 [::GX::datasetField $id sha256 [::GX::datasetField $id canonical_sha256 {}]]]
    _selectionScene $w;_fit $w
    # Publish the complete reconstructed geometry once, then restore parameters
    # through CORE while autosaving is suspended. The outer transaction rolls
    # back the newly created document if any late operation fails.
    _writeWorkspace $w
    ::GX::_parameterWrite [_parameterBind $w] [dict get $sketch parameters]

    set st($w,status) "Opened Sketch Dataset $id as an editable draft. Use Commit changes to update the Dataset; Workspace Save saves the draft."
}

proc ::GX::CurveWorkbench::_datasetImport {w id} {
    variable st
    if {![_coordinateWorkspaceEmpty $w]} {error {Sketch import requires a genuinely empty Workspace.}}
    ::GX::sketchDatasetRead [_session] $id
    set before [_recipeState $w];set prior $st($w,document);set original {};set accepted 0
    if {$prior ne {}} {set original [dict get [::GX::interactiveDocumentRead $prior] payload]}
    set st($w,importTransaction) 1
    try {
        _datasetImportApply $w $id
        unset st($w,importTransaction)
        set ids [dict keys $st($w,curves)]
        foreach created $ids {if {![dict exists $before $created]} {dict set before $created {}}}
        set recorded [_history $w $before $ids]
        set accepted [expr {$recorded ne {} && [dict get $recorded accepted]}]
        ::GX::scientificHistoryViewerBindDocument $w $st($w,document)
        set st($w,historyDocument) $st($w,document)
        _flushWorkspace $w
    } on error {message options} {
        if {$accepted} {
            set st($w,recoveryNotice) "Sketch imported in RAM; Workspace projection failed: $message. Retry Save; accepted History remains available."
            set st($w,status) $st($w,recoveryNotice)
            return [dict create status accepted accepted 1 projected 0 history [::GX::scientificHistoryViewerStatus $w] warning $message]
        }
        set st($w,importTransaction) 1
        if {[info exists st($w,parameterContext)]} {catch {::GX::parameterUnsubscribe $st($w,parameterContext)};unset st($w,parameterContext)}
        if {$st($w,document) ne {}&&$st($w,document) ne $prior} {
            set created $st($w,document);set st($w,document) {}
            if {[info exists st($w,lifecycleSubscription)]} {::GX::interactiveDocumentLifecycleUnsubscribe $st($w,lifecycleSubscription);unset st($w,lifecycleSubscription)}
            ::GX::interactiveDocumentDelete $created
        } elseif {$prior ne {}} {
            set expected [dict create id $prior generation $st($w,ownerGeneration) revision $st($w,ownerRevision)]
            set restored [::GX::sessionWorkspaceUpdate $prior $original $expected]
            set st($w,ownerRevision) [dict get $restored revision]
        }
        foreach key [dict keys $st($w,curves)] {dict set before $key {}}
        _restoreSnapshot $w $before
        set st($w,document) $prior
        unset -nocomplain st($w,ownerGeneration) st($w,sketchDataset) st($w,importTransaction)
        return -options $options "Sketch import rolled back: $message"
    } finally {unset -nocomplain st($w,importTransaction)}
}
proc ::GX::CurveWorkbench::_datasetReport {w id report} {
    set d $w.exportReport;catch {destroy $d};toplevel $d;wm title $d "Sketch publication report — $id"
    wm geometry $d 760x440
    text $d.text -wrap word;ttk::scrollbar $d.scroll -command [list $d.text yview]
    $d.text configure -yscrollcommand [list $d.scroll set]
    ttk::button $d.close -text Close -command [list destroy $d];pack $d.close -side bottom -pady 6
    pack $d.scroll -side right -fill y;pack $d.text -fill both -expand 1
    $d.text insert end "Destination Dataset: $id\nScope: [dict get $report scope]\n\n"
    foreach {key title} {included {Objects / local entities} conversions {Scientific-to-geometric conversions} source_dataset_ids {Source Dataset identities} warnings {Warnings / omissions / dependencies}} {
        $d.text insert end "$title\n[join [dict get $report $key] \n]\n\n"
    }
    $d.text configure -state disabled
}

proc ::GX::CurveWorkbench::_sketchSourceLineage {record {depth 0}} {
    if {$depth>16||[catch {dict size $record}]} {return {}}
    set result {}
    dict for {key value} $record {
        if {$key in {source source_dataset source_dataset_id source_dataset_ids}&&$value ne {}} {
            foreach id [::GX::datasetFilePublicationSourceIds $value] {if {![catch {::GX::datasetPublicationV2ValidateId dataset $id}]&&$id ni $result} {lappend result $id}}
        } elseif {$key in {provenance sketch_provenance sketch_import origin source_descriptor}} {
            foreach id [_sketchSourceLineage $value [expr {$depth+1}]] {if {$id ni $result} {lappend result $id}}
        } elseif {$key eq "source_identities"} {
            foreach identity $value {if {[dict exists $identity dataset_id]} {set id [dict get $identity dataset_id];if {$id ni $result} {lappend result $id}}}
        }
    }
    return $result
}
