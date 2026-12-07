# SPDX-License-Identifier: GPL-3.0-or-later
# Select the retained receipt used by all result views without changing the
# active scientific source, solving a model, or retargeting a receipt.
proc ::GX::DatasetCurveFit::_diagnosticFitRecord {w fitId} {
    variable state
    foreach record $state($w,records) {
        if {[dict get $record fit_curve_id] eq $fitId} {return $record}
    }
    return {}
}
proc ::GX::DatasetCurveFit::_diagnosticHasPreview {w} {
    variable state
    if {![info exists state($w,preview)] || $state($w,preview) eq {} || $state($w,previewAccepted) ||
        $state($w,activeSource) eq {} || [dict get $state($w,preview) source_id] ne $state($w,source)} {return 0}
    return [expr {$state($w,sourceKind) ne {dataset} ||
        [list $state($w,dataset) $state($w,x) $state($w,y) $state($w,filters)] eq $state($w,loadedBinding)}]
}
proc ::GX::DatasetCurveFit::_diagnosticFitIdentity {record} {
    return [::GX::datasetPublicationV2DictDefault $record diagnostic_identity legacy]
}
proc ::GX::DatasetCurveFit::_diagnosticTarget {w kind {fitId {}}} {
    variable state
    switch -- $kind {
        none {set target {kind none}}
        preview {
            if {![_diagnosticHasPreview $w]} {error {No unaccepted Preview is available for the active source.}}
            set target [dict create kind preview source_curve_id $state($w,activeSource) \
                identity [::GX::datasetPublicationV2DictDefault $state($w,preview) diagnostic_identity legacy]]
        }
        accepted {
            set record [_diagnosticFitRecord $w $fitId]
            if {$record eq {}} {error "Accepted fit '$fitId' is unavailable."}
            set target [dict create kind accepted fit_id $fitId identity [_diagnosticFitIdentity $record]]
        }
        default {error {Choose an accepted fit, the unaccepted Preview, or no diagnostic fit.}}
    }
    if {![info exists state($w,diagnosticTarget)] || $state($w,diagnosticTarget) ne $target} {
        set state($w,residualViewBounds) {}
    }
    set state($w,diagnosticTarget) $target
}
proc ::GX::DatasetCurveFit::_diagnosticRead {w} {
    variable state
    set result [dict create kind none fit_id {} title {No active diagnostic fit} source {} source_curve_id {} report {} \
        statistics_available 0 parameters_available 0 residuals_available 0]
    if {![info exists state($w,diagnosticTarget)]} {return $result}
    set target $state($w,diagnosticTarget)
    set kind [::GX::datasetPublicationV2DictDefault $target kind none]
    set fitId {}
    if {$kind eq {accepted}} {
        set fitId [::GX::datasetPublicationV2DictDefault $target fit_id {}]
        set record [_diagnosticFitRecord $w $fitId]
        if {$record eq {} || [_diagnosticFitIdentity $record] ne [::GX::datasetPublicationV2DictDefault $target identity {}]} {return $result}
        set report [::GX::datasetPublicationV2DictDefault $record provenance {}]
        # Older accepted records still identify their model and coefficients
        # even when the solver and statistical qualifications were not saved.
        set report [dict merge [dict filter $record key model parameters model_state_json scope domain] $report]
        set title [dict get $record label]
        set sourceCurve [dict get $record source_curve_id]
    } elseif {$kind eq {preview}} {
        if {![_diagnosticHasPreview $w] || $state($w,activeSource) ne [::GX::datasetPublicationV2DictDefault $target source_curve_id {}]} {return $result}
        set report $state($w,preview)
        if {[::GX::datasetPublicationV2DictDefault $report diagnostic_identity legacy] ne [::GX::datasetPublicationV2DictDefault $target identity {}]} {return $result}
        set title {Unaccepted Preview}
        set sourceCurve $state($w,activeSource)
    } else {
        return $result
    }
    set source [::GX::datasetPublicationV2DictDefault $report source_dataset_id \
        [::GX::datasetPublicationV2DictDefault $report source_sample_id {}]]
    set statistics [dict exists $report statistical_results training]
    set residuals [expr {[dict exists $report residual_resource] && [dict exists $report source_rows_resource] ||
        [dict exists $report residual] && [dict exists $report residual_rows] &&
        [llength [dict get $report residual]] > 0 &&
        [llength [dict get $report residual]] == [llength [dict get $report residual_rows]]}]
    return [dict create kind $kind fit_id $fitId title $title source $source source_curve_id $sourceCurve \
        report $report statistics_available $statistics \
        parameters_available [expr {$statistics || [llength [_diagnosticLegacyParameterRows $report]]>0}] residuals_available $residuals]
}
proc ::GX::DatasetCurveFit::_diagnosticLegacyParameterRows {report} {
    set values [split [::GX::datasetPublicationV2DictDefault $report parameters {}] ,]
    if {[llength $values]>512} {return {}}
    set rows {};set index 0
    foreach value $values {
        if {![string is double -strict $value]} {return {}}
        lappend rows [dict create id "Coefficient [incr index]" value $value value_status value unit {Not recorded} \
            role {Stored coefficient} se_status unavailable se_reason {Standard error was not recorded.} \
            ci_status unavailable ci_reason {Confidence interval was not recorded.}]
    }
    return $rows
}
proc ::GX::DatasetCurveFit::_diagnosticReport {w} {
    return [dict get [_diagnosticRead $w] report]
}
proc ::GX::DatasetCurveFit::_diagnosticFreezePreview {w report} {
    variable state
    set report [dict merge $report [_sourceProvenance $w]]
    dict set report diagnostic_identity "preview-[pid]-[clock clicks]"
    if {![dict exists $report residual_resource] && [dict exists $report residual] &&
        ![dict exists $report residual_rows] && [llength [dict get $report residual]] == [llength $state($w,rows)]} {
        dict set report residual_rows $state($w,rows)
    }
    return $report
}
proc ::GX::DatasetCurveFit::_diagnosticRefresh {w} {
    variable state
    if {![llength [info commands winfo]] || ![winfo exists $w.right.residuals.rows.table]} return
    unset -nocomplain state($w,residualReview) state($w,residualReviewKey) state($w,residualDevices) state($w,residualPlotCacheKey)
    set state($w,residualStart) 0
    $w.right.plot.canvas delete residual_source_link
    foreach dialog {solverDetails parameterCorrelation predictionDetails profileDetails bootstrapDetails influenceDetails
        measurementDetails covarianceDetails logDetails smoothingDetails sequenceDetails} {
        if {[winfo exists $w.$dialog]} {destroy $w.$dialog}
    }
    _resultPresentation $w
    if {[catch {_residualPageUi $w 0} message]} {set state($w,residualStatus) $message}
    _residualRedraw $w
    if {[llength [info commands ::GX::DatasetCurveFit::_acceptedHeadingRefresh]]} {_acceptedHeadingRefresh $w}
}
proc ::GX::DatasetCurveFit::_diagnosticSelect {w kind {fitId {}}} {
    variable state
    set before [expr {[info exists state($w,diagnosticTarget)] ? $state($w,diagnosticTarget) : {}}]
    _diagnosticTarget $w $kind $fitId
    if {$before ne $state($w,diagnosticTarget)} {
        _diagnosticRefresh $w
        _savePresentation $w
    }
    return [_diagnosticRead $w]
}
proc ::GX::DatasetCurveFit::_diagnosticLabelGet {w fitId} {
    variable state
    set record [_diagnosticFitRecord $w $fitId]
    if {$record eq {} || ![info exists state($w,diagnosticLabels)] ||
        ![dict exists $state($w,diagnosticLabels) $fitId identity] ||
        [dict get $state($w,diagnosticLabels) $fitId identity] ne [_diagnosticFitIdentity $record]} {return 0}
    return [dict get $state($w,diagnosticLabels) $fitId visible]
}
proc ::GX::DatasetCurveFit::_diagnosticLabelSet {w fitId visible} {
    variable state
    set record [_diagnosticFitRecord $w $fitId]
    if {$record eq {}} {error "Accepted fit '$fitId' is unavailable."}
    if {![string is boolean -strict $visible]} {error {Fit label visibility must be a boolean.}}
    dict set state($w,diagnosticLabels) $fitId [dict create identity [_diagnosticFitIdentity $record] visible [expr {!!$visible}]]
    _savePresentation $w
}
proc ::GX::DatasetCurveFit::_diagnosticSourceMatchesActive {w} {
    variable state
    set diagnosis [_diagnosticRead $w]
    if {[dict get $diagnosis kind] eq {none} || [dict get $diagnosis source_curve_id] ne $state($w,activeSource) ||
        $state($w,source) eq {}} {return 0}
    if {[dict get $diagnosis kind] eq {preview}} {return 1}
    set report [dict get $diagnosis report]
    lassign $state($w,loadedBinding) dataset x y filters
    if {$state($w,sourceKind) in {sample builtin_sample}} {
        return [expr {[dict exists $report source_sample_id] && [dict get $report source_sample_id] eq $dataset}]
    }
    if {![dict exists $report source_sha256]} {return 0}
    set expected [list $state($w,sourceSha) $dataset $x $y $filters $state($w,sourceTransformManifest)]
    set recorded [lmap field {source_sha256 source_dataset_id source_x_variable_id source_y_variable_id source_filters source_transform_manifest} {
        ::GX::datasetPublicationV2DictDefault $report $field {}
    }]
    return [expr {$recorded eq $expected}]
}
