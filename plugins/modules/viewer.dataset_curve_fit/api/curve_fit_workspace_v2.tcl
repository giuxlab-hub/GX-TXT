# Script Bridge source-specific Fitter facets: curve_fit_workspace_v2.script_bridge_policy.json
# SPDX-License-Identifier: GPL-3.0-or-later
# Additive workspace around the existing fitter, selection and numeric methods.
proc ::GX::DatasetCurveFit::_workspaceCapture {key} {
    variable state
    if {$state($key,activeSource) eq ""} return
    set saved {}
    foreach field {source selectionScene selectionObject accepted preview previewAccepted previewFitId rows dataset x y filters loadedBinding sourceSha sourceKind rects viewBounds model scope domain min max samples degree initial period smoothing noiseModel covarianceSettings confidence bootstrapSettings profileSettings influenceDiagnostics predictionBand predictionSigma predictionWeights measurementKind measurementVariable measurementIndependentVariable measurementMissing solverSettings smoothingSettings knotSettings componentRecipe regionRecipe formulaRecipe rationalRecipe rationalExtrapolation implicitRecipe implicitBranch complexRecipe complexData registeredModel orientation topology parameterization parameterVariable userPeriod closureTolerance translationUMode translationUDelta translationVMode translationVDelta polarFrame sourceToken sourceDescriptor sourceTransformManifest sourceIdentities sourceStatus sourceError savedSelection sourcePointCount templateBinding recipePointMask influenceLinkedPoint} {
        if {[info exists state($key,$field)]} {dict set saved $field $state($key,$field)}
    }
    # Dataset chooser edits prepare a new input; they never rewrite the source
    # identity belonging to an already loaded curve or its accepted fits.
    lassign $state($key,loadedBinding) dataset x y filters
    foreach field {dataset x y filters} {dict set saved $field [set $field]}
    if {$state($key,source) ne ""} {
        dict set saved sourceStyle [::GX::Native2D::core object_style $state($key,scene) $state($key,source)]
    } elseif {[dict exists $state($key,sources) $state($key,activeSource) state sourceStyle]} {
        dict set saved sourceStyle [dict get $state($key,sources) $state($key,activeSource) state sourceStyle]
    }
    if {[dict exists $saved sourceDescriptor source_id]} {dict set saved scientific_source_id [dict get $saved sourceDescriptor source_id]}
    dict set state($key,sources) $state($key,activeSource) state $saved
}
proc ::GX::DatasetCurveFit::workspaceSources {key} {
    variable state
    _workspaceCapture $key
    set result {}
    dict for {id entry} $state($key,sources) {
        set source [dict get $entry state]
        dict set result $id [dict create source_curve_id $id source_kind [dict get $source sourceKind] source_identity [dict get $source dataset] x_variable_id [dict get $source x] y_variable_id [dict get $source y] filters [dict get $source filters] visible [dict get $entry visible] active [expr {$id eq $state($key,activeSource)}] point_count [::GX::datasetPublicationV2DictDefault $source sourcePointCount [llength [dict get $source rows]]] status [::GX::datasetPublicationV2DictDefault $source sourceStatus ready] diagnostic [::GX::datasetPublicationV2DictDefault $source sourceError ""]]
    }
    return $result
}
proc ::GX::DatasetCurveFit::activateSource {key id} {
    variable state
    if {![dict exists $state($key,sources) $id]} {error "Unknown source curve '$id'"}
    if {$id eq $state($key,activeSource)} return
    _workspaceCapture $key
    unset -nocomplain state($key,templateBinding) state($key,recipePointMask) state($key,influenceLinkedPoint)
    set state($key,covarianceSettings) {};set state($key,noiseModel) unspecified;set state($key,confidence) 0.95;set state($key,bootstrapSettings) {};set state($key,profileSettings) {};set state($key,influenceDiagnostics) 0;set state($key,predictionBand) none;set state($key,predictionSigma) {};set state($key,predictionWeights) {};set state($key,measurementKind) none;set state($key,measurementVariable) {};set state($key,measurementIndependentVariable) {};set state($key,measurementMissing) error;set state($key,solverSettings) {};set state($key,smoothingSettings) {};set state($key,knotSettings) {};set state($key,componentRecipe) {};set state($key,regionRecipe) {};set state($key,formulaRecipe) {};set state($key,rationalRecipe) {};set state($key,rationalExtrapolation) error;set state($key,implicitRecipe) {};set state($key,implicitBranch) {};set state($key,complexRecipe) {};set state($key,complexData) {}
    dict for {field value} [dict get $state($key,sources) $id state] {set state($key,$field) $value}
    set state($key,activeSource) $id
    _diagnosticRefresh $key
    if {[llength [info commands winfo]] && [winfo exists $key.left.viewport.content.sources.body.sources]} {
        set available [expr {$state($key,source) ne ""&&$state($key,sourceStatus) eq "ready"}]
        if {$state($key,sourceKind) eq "dataset"&&$available} {
            set state($key,schema) [variables $state($key,dataset)];_uiVariableChoices $key
        } elseif {$state($key,sourceKind) in {sample builtin_sample}} {set state($key,sample) $state($key,dataset)}
        $key.left.viewport.content.filters.list delete 0 end
        foreach filter $state($key,filters) {$key.left.viewport.content.filters.list insert end "[dict get $filter variable] [dict get $filter operator] [join [dict get $filter value] ,]"}
        $key.actions.preview configure -state [expr {$available ? "normal" : "disabled"}]
        $key.actions.export configure -state normal
        $key.actions.accept configure -state [expr {$available&&$state($key,preview) ne {}&&!$state($key,previewAccepted) ? "normal" : "disabled"}]
        $key.actions.publish configure -state [expr {$available&&$state($key,preview) ne {} ? "normal" : "disabled"}]
        set state($key,status) [expr {$available ? "Active source: $id · $state($key,dataset). Accepted curves keep their original source ownership." : "Source $id is $state($key,sourceStatus): $state($key,sourceError). Use Reload active source after restoring or updating its Dataset."}]
        _workspaceRefresh $key;_orientationLabels $key;_uiModelFields $key;_uiDomainFields $key;redraw $key
    }
}
proc ::GX::DatasetCurveFit::setSourceVisible {key id visible} {
    variable state
    if {![dict exists $state($key,sources) $id]} {error "Unknown source curve '$id'"}
    set object [dict get $state($key,sources) $id state source]
    if {$object ne ""} {::GX::Native2D::core visible $state($key,scene) $object $visible}
    dict set state($key,sources) $id visible [expr {!!$visible}]
    _workspaceRefresh $key
}
proc ::GX::DatasetCurveFit::_workspaceRefresh {key} {
    variable state
    if {![llength [info commands winfo]] || ![winfo exists $key.left.viewport.content.sources.body.sources]} return
    set tree $key.left.viewport.content.sources.body.sources
    foreach item [$tree children {}] {if {![dict exists $state($key,sources) $item]} {$tree delete $item}}
    dict for {id entry} $state($key,sources) {
        set r [dict get $entry state]
        set availability [::GX::datasetPublicationV2DictDefault $r sourceStatus ready]
        set caption $id
        if {[dict exists $r sourceStyle line_style]} {
            set pattern [dict get $r sourceStyle line_style]
            set label [lindex {Solid Dashed Dotted} $pattern]
            if {$label eq {}} {set label "Pattern $pattern"}
            append caption " · $label"
        }
        set values [list $caption [dict get $r sourceKind] [dict get $r dataset] "[dict get $r x] / [dict get $r y]" [::GX::datasetPublicationV2DictDefault $r sourcePointCount [llength [dict get $r rows]]] "$availability · [expr {[dict get $entry visible] ? "shown" : "hidden"}]"]
        if {[$tree exists $id]} {$tree item $id -values $values} else {$tree insert {} end -id $id -values $values}
    }
    if {$state($key,activeSource) ne ""} {$tree focus $state($key,activeSource)}
    ::GX::uiFieldInspectionColumnsFit $tree
    if {![info exists state($key,loading)]||!$state($key,loading)} {
        set enabled [expr {$state($key,activeSource) ne ""&&$state($key,sourceKind) eq "dataset"&&$state($key,sourceStatus) eq "ready" ? "normal" : "disabled"}]
        foreach button {reverse span} {if {[winfo exists $key.left.viewport.content.sources.body.actions.$button]} {$key.left.viewport.content.sources.body.actions.$button configure -state $enabled}}
        if {[winfo exists $key.left.viewport.content.sources.body.actions.reload]} {$key.left.viewport.content.sources.body.actions.reload configure -state [expr {$state($key,activeSource) ne "" ? "normal" : "disabled"}]}
    }
}
proc ::GX::DatasetCurveFit::_workspaceSelect {w} {
    variable state
    if {[info exists state($w,loading)]&&$state($w,loading)} return
    set id [$w.left.viewport.content.sources.body.sources focus]
    if {$id ne "" && $id in [$w.left.viewport.content.sources.body.sources selection]} {activateSource $w $id}
}
proc ::GX::DatasetCurveFit::_workspaceCatalog {w receipt} {
    variable state
    if {![info exists state($w,sources)]} return
    set ids [::GX::datasetPublicationV2DictDefault $receipt dataset_ids {}]
    if {![info exists state($w,catalogPendingIds)]} {set state($w,catalogPendingIds) {}}
    set state($w,catalogPendingIds) [lsort -unique [concat $state($w,catalogPendingIds) $ids]]
    if {[info exists state($w,catalogAfter)]&&$state($w,catalogAfter) ne ""} return
    set state($w,catalogAfter) [after idle [list ::GX::DatasetCurveFit::_workspaceHealth $w]]
}
proc ::GX::DatasetCurveFit::_workspaceHealth {w} {
    variable state
    if {![info exists state($w,sources)]} return
    set state($w,catalogAfter) ""
    if {[info exists state($w,loading)]&&$state($w,loading)} {
        set state($w,catalogAfter) [after 100 [list ::GX::DatasetCurveFit::_workspaceHealth $w]];return
    }
    set ids $state($w,catalogPendingIds);set state($w,catalogPendingIds) {}
    if {[catch {::GX::interactiveDocumentSessionToken} currentToken]||$state($w,sessionToken) ne $currentToken} {
        set state($w,status) "Session changed; reopen Curve Fit to use the current Session."
        foreach button {preview accept publish} {$w.actions.$button configure -state disabled}
        return
    }
    _workspaceCapture $w
    dict for {id entry} $state($w,sources) {
        set saved [dict get $entry state]
        if {[dict get $saved sourceKind] ne "dataset"||[dict get $saved dataset] ni $ids||[dict get $saved sourceStatus] ne "ready"} continue
        if {[catch {::GX::curveSourceDescribe [dict get $saved sourceToken]} diagnostic]} {
            set status [expr {[dict get $saved dataset] in [::GX::datasetRegistryIds] ? "stale" : "missing"}]
            dict set state($w,sources) $id state sourceStatus $status
            dict set state($w,sources) $id state sourceError $diagnostic
            if {$id eq $state($w,activeSource)} {
                set state($w,sourceStatus) $status;set state($w,sourceError) $diagnostic
                set state($w,status) "Source $id is $status: $diagnostic. Use Reload active source. Accepted curves retain their original provenance."
                foreach button {preview accept publish} {$w.actions.$button configure -state disabled}
            }
        }
    }
    _workspaceRefresh $w
}
proc ::GX::DatasetCurveFit::_workspaceShow {w visible} {
    foreach id [$w.left.viewport.content.sources.body.sources selection] {setSourceVisible $w $id $visible}
    redraw $w;_saveState $w
}
proc ::GX::DatasetCurveFit::_unavailableSource {key entry diagnostic} {
    variable state
    _workspaceCapture $key
    unset -nocomplain state($key,templateBinding) state($key,recipePointMask) state($key,influenceLinkedPoint)
    if {$state($key,activeSource) eq ""} {::GX::Native2D::core destroy $state($key,selectionScene)}
    set saved [dict get $entry state];set id [dict get $entry id]
    foreach {field value} {bootstrapSettings {} profileSettings {} influenceDiagnostics 0 predictionBand none predictionSigma {} predictionWeights {} covarianceSettings {} measurementKind none measurementVariable {} measurementIndependentVariable {} measurementMissing error smoothingSettings {} knotSettings {} componentRecipe {} regionRecipe {} formulaRecipe {} rationalRecipe {} rationalExtrapolation error implicitRecipe {} implicitBranch {} complexRecipe {} complexData {}} {if {![dict exists $saved $field]} {dict set saved $field $value}}
    if {![dict exists $saved polarFrame]} {dict set saved polarFrame [_defaultPolarFitFrame $state($key,scene)]}
    dict set saved savedSelection [::GX::datasetPublicationV2DictDefault $saved selection_state {}]
    foreach field {source selectionObject accepted previewFitId sourceToken} {dict set saved $field ""}
    foreach field {rows preview sourceDescriptor rects} {dict set saved $field {}}
    dict set saved selectionScene [::GX::Native2D::core scene]
    dict set saved previewAccepted 0
    dict set saved loadedBinding [list [dict get $saved dataset] [dict get $saved x] [dict get $saved y] [dict get $saved filters]]
    dict set saved sourceStatus [expr {[dict get $saved sourceKind] eq "dataset"&&[dict get $saved dataset] ni [::GX::datasetRegistryIds] ? "missing" : "stale"}]
    dict set saved sourceError $diagnostic
    dict set saved sourcePointCount [::GX::datasetPublicationV2DictDefault $saved sourcePointCount 0]
    dict set entry state $saved;dict set state($key,sources) $id $entry
    dict for {field value} $saved {set state($key,$field) $value}
    set state($key,activeSource) $id
}
proc ::GX::DatasetCurveFit::reloadSource {key id} {
    variable state
    _assertSession $key
    _workspaceCapture $key
    if {![dict exists $state($key,sources) $id]} {error "Unknown source curve '$id'"}
    set previous [dict get $state($key,sources) $id];set saved [dict get $previous state]
    if {[::GX::Native2D::core drag_active $state($key,scene)]||[::GX::Native2D::core drag_active [dict get $saved selectionScene]]} {error "Finish or cancel the current gesture before reloading"}
    if {[dict get $saved sourceKind] in {sample builtin_sample}} {loadSample $key [dict get $saved dataset]} else {
        loadSource $key [dict get $saved dataset] [dict get $saved x] [dict get $saved y] [dict get $saved filters] [::GX::datasetPublicationV2DictDefault $saved sourceTransformManifest {}]
    }
    # Loading completes before retiring the old input. Accepted curves keep the
    # same stable owner ID and frozen model/provenance; no automatic refitting.
    set created $state($key,activeSource)
    removeSources $key [list $id]
    set replacement [dict get $state($key,sources) $created]
    dict unset state($key,sources) $created
    dict set replacement id $id;dict set replacement visible [dict get $previous visible]
    foreach field {model scope domain min max samples degree initial period smoothing noiseModel covarianceSettings confidence bootstrapSettings profileSettings influenceDiagnostics predictionBand predictionSigma predictionWeights measurementKind measurementVariable measurementIndependentVariable measurementMissing solverSettings smoothingSettings knotSettings componentRecipe regionRecipe formulaRecipe rationalRecipe rationalExtrapolation implicitRecipe implicitBranch complexRecipe complexData registeredModel orientation topology parameterization parameterVariable userPeriod closureTolerance translationUMode translationUDelta translationVMode translationVDelta polarFrame viewBounds sourceStyle} {
        if {[dict exists $saved $field]} {dict set replacement state $field [dict get $saved $field]}
    }
    if {[dict exists $saved sourceStyle]} {::GX::Native2D::core object_style $state($key,scene) $state($key,source) [dict get $saved sourceStyle]}
    dict set state($key,sources) $id $replacement
    set state($key,activeSource) "";activateSource $key $id
    setSourceVisible $key $id [dict get $previous visible]
    _workspaceCapture $key
    return $id
}
proc ::GX::DatasetCurveFit::_workspaceReload {w} {
    variable state
    if {$state($w,activeSource) eq ""} {error "Select a source curve to reload"}
    set controls [_operationBegin $w]
    try {set id [reloadSource $w $state($w,activeSource)]} finally {_operationEnd $w $controls}
    _diagnosticRefresh $w
    $w.actions.preview configure -state normal
    $w.actions.accept configure -state disabled;$w.actions.publish configure -state disabled
    _workspaceRefresh $w;_saveState $w;redraw $w
    set state($w,status) "Reloaded $id from its current source. Point selection and preview were reset; accepted curves retain their original provenance."
}
proc ::GX::DatasetCurveFit::removeSources {key ids} {
    variable state
    _assertSession $key
    if {$ids eq {}||[llength $ids]!=[llength [lsort -unique $ids]]} {error "Choose distinct sources to remove"}
    _workspaceCapture $key
    if {[::GX::Native2D::core drag_active $state($key,scene)]} {error "Finish or cancel the active gesture before removing sources"}
    foreach id $ids {
        if {![dict exists $state($key,sources) $id]} {error "Source '$id' no longer exists"}
        set saved [dict get $state($key,sources) $id state]
        if {[dict get $saved source] ne ""} {::GX::Native2D::core kind $state($key,scene) [dict get $saved source]}
        if {[::GX::Native2D::core drag_active [dict get $saved selectionScene]]} {error "Finish or cancel the active selection gesture before removing sources"}
    }
    set activeRemoved [expr {$state($key,activeSource) in $ids}]
    foreach id $ids {
        set saved [dict get $state($key,sources) $id state]
        _disposeReport $state($key,scene) [dict get $saved preview]
        if {[dict get $saved sourceToken] ne ""} {::GX::curveSourceClose [dict get $saved sourceToken]}
        if {[dict get $saved source] ne ""} {::GX::Native2D::core delete $state($key,scene) [dict get $saved source]}
        ::GX::Native2D::core destroy [dict get $saved selectionScene]
        dict unset state($key,sources) $id
    }
    if {$activeRemoved} {
        set state($key,activeSource) ""
        if {[dict size $state($key,sources)]} {
            activateSource $key [lindex [dict keys $state($key,sources)] 0]
        } else {
            # A changed chooser prepares another input independently of the
            # removed loaded source; retain that input and its visible filters.
            set clearFilters [expr {[list $state($key,dataset) $state($key,x) $state($key,y) $state($key,filters)] eq $state($key,loadedBinding)}]
            set state($key,selectionScene) [::GX::Native2D::core scene]
            foreach field {source selectionObject accepted previewFitId sourceToken sourceSha sourceKind} {set state($key,$field) ""}
            foreach field {preview rows loadedBinding sourceDescriptor sourceTransformManifest sourceIdentities rects viewBounds} {set state($key,$field) {}}
            if {$clearFilters} {
                set state($key,filters) {}
                if {[llength [info commands winfo]] && [winfo exists $key.left.viewport.content.filters.list]} {$key.left.viewport.content.filters.list delete 0 end}
            }
            set state($key,previewAccepted) 0
        }
    }
    _workspaceRefresh $key
    return $ids
}
proc ::GX::DatasetCurveFit::_workspaceRemove {w} {
    variable state
    set ids [$w.left.viewport.content.sources.body.sources selection]
    if {$ids eq {}&&$state($w,activeSource) ne ""} {set ids [list $state($w,activeSource)]}
    set removed [removeSources $w $ids]
    _diagnosticRefresh $w
    $w.actions.preview configure -state [expr {$state($w,source) ne "" ? "normal" : "disabled"}]
    $w.actions.accept configure -state disabled;$w.actions.publish configure -state disabled
    _saveState $w;redraw $w
    set state($w,status) "Removed [llength $removed] local source curves; accepted curves and their frozen provenance remain available."
}
proc ::GX::DatasetCurveFit::setSourceStyle {key ids changes} {
    variable state
    _assertSession $key
    if {$ids eq {}||[llength $ids]!=[llength [lsort -unique $ids]]} {error "Choose distinct source curve IDs"}
    foreach field [dict keys $changes] {if {$field ni {color line_width line_style marker}} {error "Unsupported source presentation field '$field'"}}
    foreach id $ids {
        if {![dict exists $state($key,sources) $id]} {error "Source '$id' no longer exists"}
        if {[dict get $state($key,sources) $id state source] eq ""} {error "Source '$id' is unavailable; reload it before changing its style"}
    }
    if {[::GX::Native2D::core drag_active $state($key,scene)]} {error "Finish or cancel the active gesture before changing source style"}
    foreach id $ids {
        set object [dict get $state($key,sources) $id state source]
        dict set state($key,sources) $id state sourceStyle [::GX::Native2D::core object_style $state($key,scene) $object $changes]
    }
    _workspaceCapture $key
    _workspaceRefresh $key
}
proc ::GX::DatasetCurveFit::_workspaceStyle {w} {
    variable state
    set ids [$w.left.viewport.content.sources.body.sources selection]
    if {$ids eq {}} {set ids [list $state($w,activeSource)]}
    if {[lindex $ids 0] eq ""} {error "Load a source curve first"}
    set style [::GX::Native2D::core object_style $state($w,scene) [dict get $state($w,sources) [lindex $ids 0] state source]]
    set fields [dict create color [dict create type color alpha 1 label {Source color and opacity} default #1F61D1] width [dict create type number label {Line width (pixels)} min 0.5 max 16 required 1] pattern [dict create type choice label {Line pattern} values {Solid Dashed Dotted}]]
    set values [dict create color [::GX::uiFieldColorFromRGBA [dict get $style color]] width [dict get $style line_width] pattern [lindex {Solid Dashed Dotted} [dict get $style line_style]]]
    # This is transient state for the one owned form, never scientific payload.
    set state($w,sourceStyleInitialValues) $values
    ::GX::uiFieldFormCreate $w.sourceStyle "Style selected sources" $fields $values [list ::GX::DatasetCurveFit::_workspaceStyleApply $w $ids] $w
}
proc ::GX::DatasetCurveFit::_workspaceStyleApply {w ids values} {
    variable state
    if {![info exists state($w,sourceStyleInitialValues)]} {error {The original source Style form is no longer current}}
    set initial $state($w,sourceStyleInitialValues)
    set changes {}
    if {[dict get $initial width] != [dict get $values width]} {dict set changes line_width [dict get $values width]}
    if {[dict get $initial pattern] ne [dict get $values pattern]} {dict set changes line_style [lsearch -exact {Solid Dashed Dotted} [dict get $values pattern]]}
    set original [::GX::uiFieldColorComponents [dict get $initial color]]
    set requested [::GX::uiFieldColorComponents [dict get $values color]]
    set rgbChanged [expr {![string equal -nocase [dict get $original rgb] [dict get $requested rgb]]}]
    set alphaChanged [expr {[dict get $original alpha] != [dict get $requested alpha]}]
    if {!$rgbChanged && !$alphaChanged && ![dict size $changes]} {
        set state($w,status) "Source presentation is unchanged."
        return
    }
    if {$rgbChanged || $alphaChanged} {
        # Reuse the public owner's complete selection/gesture validation
        # before changing any selected style. An empty patch changes no field.
        setSourceStyle $w $ids {}
        set groups {}
        set edited [::GX::uiFieldColorToRGBA $requested]
        foreach id $ids {
            set object [dict get $state($w,sources) $id state source]
            set rgba [dict get [::GX::Native2D::core object_style $state($w,scene) $object] color]
            # Preserve untouched native components exactly, including custom
            # non-8-bit RGB and each selected source's distinct opacity.
            if {$rgbChanged} {set rgba [lreplace $rgba 0 2 {*}[lrange $edited 0 2]]}
            if {$alphaChanged} {lset rgba 3 [dict get $requested alpha]}
            set patch [dict merge $changes [dict create color $rgba]]
            dict lappend groups $patch $id
        }
        dict for {patch targets} $groups {setSourceStyle $w $targets $patch}
    } else {
        setSourceStyle $w $ids $changes
    }
    _saveState $w;redraw $w
    # Apply keeps the original form open. The next edit compares with this
    # accepted form state, so reverting an already applied value works too.
    set state($w,sourceStyleInitialValues) $values
    set state($w,status) "Source presentation updated. Scientific data and fits are unchanged."
}
proc ::GX::DatasetCurveFit::previewSources {key ids model scope domain {degree 2} {initial {}} {options {}}} {
    variable state
    if {$ids eq {}||[llength $ids]!=[llength [lsort -unique $ids]]} {error "Batch targets must contain distinct source curve IDs"}
    _workspaceCapture $key
    set active $state($key,activeSource);set pending {};set before {}
    foreach id $ids {
        if {![dict exists $state($key,sources) $id]} {error "Unknown source curve '$id'"}
        dict set before $id [dict get $state($key,sources) $id state]
    }
    set state($key,deferDispose) 1
    try {
        foreach id $ids {
            activateSource $key $id
            dict set pending $id [preview $key $model $scope $domain $degree $initial $options]
            _workspaceCapture $key
        }
    } on error {message options} {
        foreach report [dict values $pending] {_disposeReport $state($key,scene) $report}
        dict for {id saved} $before {dict set state($key,sources) $id state $saved}
        # Prevent activateSource from recapturing a failed partial preview.
        set state($key,activeSource) ""
        return -options $options $message
    } finally {
        set state($key,deferDispose) 0
        if {$active ne ""} {activateSource $key $active}
    }
    foreach saved [dict values $before] {_disposeReport $state($key,scene) [dict get $saved preview]}
    return $pending
}
proc ::GX::DatasetCurveFit::acceptSources {key ids {names {}}} {
    variable state
    if {$ids eq {}||[llength $ids]!=[llength [lsort -unique $ids]]} {error "Batch targets must contain distinct source curve IDs"}
    _workspaceCapture $key
    foreach id $ids {
        if {![dict exists $state($key,sources) $id] || [dict get $state($key,sources) $id state preview] eq {} || [dict get $state($key,sources) $id state previewAccepted]} {error "Source '$id' needs an unaccepted preview"}
    }
    if {$names ne {}} {
        if {[lsort [dict keys $names]] ne [lsort $ids]} {error {Batch names must map every selected source exactly once}}
        dict for {id name} $names {dict set names $id [_acceptedName $name]}
    }
    set active $state($key,activeSource);set accepted {};set saved $state($key,sources)
    set records $state($key,records)
    try {
        foreach id $ids {activateSource $key $id;lappend accepted [accept $key [::GX::datasetPublicationV2DictDefault $names $id {}]];_workspaceCapture $key}
    } on error {message options} {
        foreach id $accepted {::GX::Native2D::core delete $state($key,scene) $id}
        set state($key,sources) $saved;set state($key,records) $records;set state($key,activeSource) ""
        return -options $options $message
    } finally {if {$active ne ""} {activateSource $key $active}}
    return $accepted
}
proc ::GX::DatasetCurveFit::_workspaceBatch {w accept} {
    variable state
    set ids [$w.left.viewport.content.sources.body.sources selection]
    if {$ids eq {}} {error "Select one or more source curves in the workspace"}
    if {$accept} {return [_acceptDialog $w 1]} else {
        set domain source
        if {$state($w,domain) eq "range"} {set domain [list $state($w,min) $state($w,max) $state($w,samples)]}
        if {$state($w,domain) eq "parameter"} {set domain [list parameter $state($w,min) $state($w,max) $state($w,samples)]}
        set initial {};foreach value [split $state($w,initial) ,] {if {[string trim $value] ne ""} {lappend initial [string trim $value]}}
        set controls [_operationBegin $w]
        try {set result [previewSources $w $ids $state($w,model) $state($w,scope) $domain $state($w,degree) $initial [_uiFitOptions $w]]} finally {_operationEnd $w $controls}
        set state($w,status) "Previewed [dict size $result] independent source curves with the same model settings."
    }
    _workspaceCapture $w;_saveState $w;redraw $w
}
proc ::GX::DatasetCurveFit::_workspaceGui {w} {
    ttk::frame $w.left.viewport.content.sources.body -padding 5;pack $w.left.viewport.content.sources.body -fill x
    ttk::treeview $w.left.viewport.content.sources.body.sources -columns {id kind identity variables rows visible} -show headings -height 3 -selectmode extended
    foreach {column label width} {id {Curve / pattern} 130 kind Kind 120 identity {Source ID} 220 variables {X / Y} 240 rows {Display points} 110 visible Status 100} {$w.left.viewport.content.sources.body.sources heading $column -text $label;$w.left.viewport.content.sources.body.sources column $column -width $width}
    ttk::scrollbar $w.left.viewport.content.sources.body.scroll -orient horizontal -command [list $w.left.viewport.content.sources.body.sources xview]
    $w.left.viewport.content.sources.body.sources configure -xscrollcommand [list $w.left.viewport.content.sources.body.scroll set]
    pack $w.left.viewport.content.sources.body.sources -fill x;pack $w.left.viewport.content.sources.body.scroll -fill x
    ttk::frame $w.left.viewport.content.sources.body.actions;pack $w.left.viewport.content.sources.body.actions -fill x
    foreach {id label command} [list show Show [list _workspaceShow $w 1] hide Hide [list _workspaceShow $w 0] style "Style sources…" [list _workspaceStyle $w] remove "Remove sources" [list _workspaceRemove $w] reload "Reload active source" [list _workspaceReload $w] preview "Fit selected curves" [list _workspaceBatch $w 0] accept "Accept all selected previews" [list _workspaceBatch $w 1] reverse "Reverse whole to new source" [list _uiReverseSource $w 0] span "Reverse span to new source" [list _uiReverseSource $w 1]] {
        ttk::button $w.left.viewport.content.sources.body.actions.$id -text $label -command [list ::GX::DatasetCurveFit::_uiSafe $w [list ::GX::DatasetCurveFit::[lindex $command 0] {*}[lrange $command 1 end]]]
        if {$id in {reverse span}} {$w.left.viewport.content.sources.body.actions.$id configure -state disabled}
        pack $w.left.viewport.content.sources.body.actions.$id -side left -padx 5
    }
    bind $w.left.viewport.content.sources.body.sources <<TreeviewSelect>> [list ::GX::DatasetCurveFit::_uiSafe $w [list ::GX::DatasetCurveFit::_workspaceSelect $w]]
}

proc ::GX::DatasetCurveFit::_ensureDocumentOwner {key} {
    variable state
    if {$state($key,documentId) eq {}} {
        # Reuse the original Numeric Preview allocation: a GUI journal alone
        # cannot own immutable managed scientific resources. This allocates no
        # accepted result and does not commit an unsaved GUI draft.
        set name [expr {[info exists state($key,workspaceName)] && [string trim $state($key,workspaceName)] ne {} ? $state($key,workspaceName) : {Dataset Curve Fit}}]
        set owner [::GX::sessionWorkspaceCreate dataset_curve_fit [::GX::sessionWorkspaceAvailableName $name] [dict create version 2 workspace_sources {} active_source "" next_source 0 next_fit 0 records {} view_bounds {} presentation [::GX::Native2D::core presentation $state($key,scene)]]]
        set state($key,documentId) [dict get $owner workspace_id]
        set state($key,documentGeneration) [dict get $owner generation];set state($key,documentRevision) [dict get $owner revision]
        set state($key,savedPayload) [dict get $owner payload]
    }
    return $state($key,documentId)
}
proc ::GX::DatasetCurveFit::_saveState {key} {
    variable state
    if {[info exists state($key,restoringWorkspace)] && $state($key,restoringWorkspace)} return
    if {$state($key,sessionToken) eq ""} return
    if {$state($key,activeSource) eq ""&&$state($key,records) eq {}&&$state($key,documentId) eq "" && (![info exists state($key,openingWorkspace)] || $state($key,openingWorkspace) ne "new")} return
    if {$state($key,sessionToken) ne [::GX::interactiveDocumentSessionToken]} {error "Session changed; reopen Curve Fit"}
    if {[dict exists $::GX::ScientificHistory::viewers $key]} {
        if {![::GX::scientificHistoryViewerEditable $key]} return
        # Numeric Preview can materialize a Document for managed scientific
        # resources before explicit Save. Keep its History owner in sync using
        # CORE's existing journal-transfer/bind operation after loading ends.
        if {$state($key,documentId) ne {} &&
            [dict get $::GX::ScientificHistory::viewers $key document_id] ne $state($key,documentId)} {
            ::GX::scientificHistoryViewerBindDocument $key $state($key,documentId)
        }
        return [_historyRecordOperation $key [expr {[info exists state($key,historyDescription)] ? $state($key,historyDescription) : {Update Viewer state}}]]
    }
    _writePayload $key [_payload $key]
}
proc ::GX::DatasetCurveFit::_payload {key} {
    variable state
    _workspaceCapture $key
    set sources {}
    dict for {id entry} $state($key,sources) {
        set source [dict get $entry state]
        if {[dict get $source selectionObject] ne ""} {
            dict set source selected [::GX::Native2D::core selected [dict get $source selectionScene] [dict get $source selectionObject]]
            dict set source selection_state [::GX::Native2D::core selection_state [dict get $source selectionScene] [dict get $source selectionObject] 0 [llength [dict get $source rows]]]
        } else {dict set source selection_state [::GX::datasetPublicationV2DictDefault $source savedSelection {}];dict set source selected {}}
        dict set entry state [dict remove $source source selectionScene selectionObject accepted preview previewAccepted previewFitId rows rects sourceToken sourceDescriptor]
        if {[dict get $source preview] ne {}} {
            set preview [dict get $source preview]
            _validateStatisticsMetadata $preview
            foreach field {fitted_native residual_native} name {preview_geometry_resource preview_residual_plot_resource} {
                if {[dict exists $preview $field] && ![dict exists $preview $name]} {
                    if {$state($key,documentId) eq {}} {error {Numeric Preview resources need their Session Document owner}}
                    dict set preview $name [::GX::interactiveDocumentNative2DStore $state($key,documentId) $state($key,scene) [dict get $preview $field] [dict create role $name source_curve_id $id]]
                }
            }
            dict set state($key,sources) $id state preview $preview
            if {$id eq $state($key,activeSource)} {set state($key,preview) $preview}
            dict set entry state preview_receipt [dict remove $preview fitted_native residual_native prediction_lower_native prediction_upper_native source_id]
            dict set entry state previewAccepted [dict get $source previewAccepted]
        }
        lappend sources $entry
    }
    set records {};set cached {}
    foreach record $state($key,records) {
        _validateAcceptedStatistics $record
        if {[dict exists $record point_count]&&[dict get $record point_count]>[llength [dict get $record points]]} {
            if {$state($key,documentId) eq ""} {error "Large accepted curves need a Session-owned Interactive Document"}
            if {![dict exists $record geometry_resource]} {dict set record geometry_resource [::GX::interactiveDocumentNative2DStore $state($key,documentId) $state($key,scene) [dict get $record id] [dict create source_curve_id [dict get $record source_curve_id] fit_curve_id [dict get $record fit_curve_id]]]}
        }
        lappend cached $record
        lappend records [dict remove $record id prediction_lower_native prediction_upper_native]
    }
    set state($key,records) $cached
    set payload [dict create version 2 workspace_sources $sources active_source $state($key,activeSource) next_source $state($key,nextSource) next_fit $state($key,nextFit) records $records presentation [::GX::Native2D::core presentation $state($key,scene)] view_bounds $state($key,viewBounds)]
    dict set payload panel [dict create visible $state($key,showResiduals) fraction $state($key,residualFraction) residual_axis $state($key,residualAxis)]
    dict set payload gui_presentation [_historyPresentationCapture $key]
    return $payload
}
# Wait for this accepted revision while the native writer owns the transaction.
# Returning to the editor leaves the receipt available for the next Save.
proc ::GX::DatasetCurveFit::_awaitWorkspaceProjection {key} {
    variable state
    if {[info exists state($key,waitingForSave)]} {error {A Workspace Save is already in progress}}
    set submission $state($key,pendingWorkspace)
    set workspace [dict get $submission workspace]
    set id [dict get $workspace workspace_id]
    set window {}
    set previousGrab {}
    set state($key,waitingForSave) 1
    try {
        while {1} {
            if {![info exists state($key,sessionToken)] || [dict get $submission session] ne [::GX::interactiveDocumentSessionToken]} {
                error {The Session changed while saving the Curve Fitter Workspace}
            }
            set status [::GX::nativeWorkspaceStatus $id]
            foreach field {generation revision} {
                if {[dict get $status $field] ne [dict get $workspace $field]} {error {Workspace changed while saving; reopen to review the other revision}}
            }
            if {[dict get $status failed]} {error [dict get $status error]}
            if {[dict get $status durable_revision]==[dict get $workspace revision]} break
            if {![llength [info commands winfo]] || ![winfo exists $key]} {after 100;continue}
            if {$window eq {}} {
                set window $key.workspaceSaveProgress
                toplevel $window
                wm title $window {Saving Curve Fitter Workspace}
                wm transient $window $key
                ttk::label $window.message -text {Writing the accepted Workspace revision to disk…} -padding 12
                ttk::button $window.back -text {Return to editing} -command [list set ::GX::DatasetCurveFit::state($key,saveWaitWake) editing]
                pack $window.message
                pack $window.back -pady {0 8}
                wm protocol $window WM_DELETE_WINDOW [$window.back cget -command]
                set previousGrab [grab current $key]
                if {$previousGrab ne {}} {set previousGrabMode [grab status $previousGrab]}
                grab $window
            }
            set timer [after 100 [list set ::GX::DatasetCurveFit::state($key,saveWaitWake) poll]]
            try {vwait ::GX::DatasetCurveFit::state($key,saveWaitWake)} finally {after cancel $timer}
            if {![winfo exists $window] || $state($key,saveWaitWake) eq {editing}} {
                return -code error -errorcode {GX WORKSPACE PENDING} {The Workspace write is still pending. Save again to confirm completion before closing.}
            }
        }
        set metadata [::GX::nativeWorkspaceMetadata $id]
        foreach field {generation revision sha256} {
            if {[dict get $metadata $field] ne [dict get $workspace $field]} {error {Workspace identity changed before Save could be confirmed}}
        }
        set state($key,documentId) $id
        set state($key,documentGeneration) [dict get $workspace generation]
        set state($key,documentRevision) [dict get $workspace revision]
        set state($key,savedPayload) [dict get $workspace payload]
        if {[dict exists $submission fingerprint]} {set state($key,hostBaseline) [dict get $submission fingerprint]}
        unset state($key,pendingWorkspace)
        # Displayed rows must capture this confirmed owner/revision afresh.
        # Previously issued menu targets keep their original stale guards.
        if {[llength [info commands winfo]] && [winfo exists $key.right.plot.canvas]} {
            if {[catch {_acceptedLegendDraw $key} legendError]} {
                # The native revision is already confirmed. A paint failure
                # cannot undo that Save or leave partially published targets.
                catch {_acceptedLegendRetire $key}
                unset -nocomplain state($key,legendRows) state($key,legendTargets)
                set host $key.right.plot.canvas
                if {[info exists ::GX::ViewportHost::hosts] &&
                    [dict exists $::GX::ViewportHost::hosts $host panels fit_legend widget]} {
                    set panel [dict get $::GX::ViewportHost::hosts $host panels fit_legend widget]
                    catch {place forget $panel}
                }
                set state($key,status) "Workspace revision [dict get $workspace revision] is saved. Fit legend unavailable: $legendError. Reopen this Workspace to restore the legend."
            }
        }
    } finally {
        if {$window ne {} && [winfo exists $window]} {destroy $window}
        if {$previousGrab ne {} && [winfo exists $previousGrab] && [grab current $previousGrab] eq {}} {
            if {$previousGrabMode eq {global}} {grab -global $previousGrab} else {grab $previousGrab}
        }
        unset -nocomplain state($key,waitingForSave) state($key,saveWaitWake)
    }
}
proc ::GX::DatasetCurveFit::_retryPendingWorkspaceWrite {key} {
    variable state
    if {[info exists state($key,waitingForSave)]} {error {A Workspace Save is already in progress}}
    if {[info exists state($key,pendingWorkspace)]} {
        set pending $state($key,pendingWorkspace)
        if {[dict get $pending session] ne [::GX::interactiveDocumentSessionToken]} {error {The Session changed while saving the Curve Fitter Workspace}}
        set accepted [dict get $pending workspace]
        set status [::GX::nativeWorkspaceStatus [dict get $accepted workspace_id]]
        foreach field {generation revision} {
            if {[dict get $status $field] ne [dict get $accepted $field]} {error {Workspace changed while saving; reopen to review the other revision}}
        }
        if {[dict get $status failed] && [dict exists $status retryable] && [dict get $status retryable]} {
            if {[dict exists $::GX::ScientificHistory::viewers $key]} {
                set history [::GX::_scientificHistoryGuard $key]
                if {[dict exists $history hook_pending]} {error {Finish or cancel the pending History hook before Save or Close}}
                if {[dict get $history browsing]} {error {Return to latest before projecting or saving History}}
            }
            ::GX::_nativeWorkspaceWriteAllowed
            # Only the original explicit Save callback calls this helper.
            # The native owner verifies its pre-transaction failure and durable
            # predecessor; acknowledged or ambiguous writes cannot be replayed.
            ::GX::workspaceNative retry [::GX::_nativeWorkspaceRequire] [dict get $accepted workspace_id] [dict get $accepted generation] [dict get $accepted revision]
        }
    }
}
proc ::GX::DatasetCurveFit::_writePayload {key payload} {
    variable state
    if {[info exists state($key,pendingWorkspace)]} {
        set prior [dict get $state($key,pendingWorkspace) submitted]
        _awaitWorkspaceProjection $key
        if {$payload eq $prior} {return}
    }
    set submission [dict create session [::GX::interactiveDocumentSessionToken] submitted $payload]
    if {[llength [info commands winfo]] && [winfo exists $key]} {dict set submission fingerprint [_workspaceFingerprint $key]}
    if {$state($key,documentId) eq {}} {
        set name [expr {[info exists state($key,workspaceName)] && $state($key,workspaceName) ne {} ? $state($key,workspaceName) : "Dataset Curve Fit [clock clicks]"}]
        set workspace [::GX::sessionWorkspaceCreate dataset_curve_fit $name $payload 1]
    } else {
        set current [::GX::interactiveDocumentMetadata $state($key,documentId)]
        if {[dict get $current module_id] ne "viewer.dataset_curve_fit"} {error {Document belongs to another Viewer}}
        if {[info exists state($key,documentGeneration)] && [dict get $current generation] ne $state($key,documentGeneration)} {error {Workspace owner was replaced}}
        if {[info exists state($key,documentRevision)] && [dict get $current revision] ne $state($key,documentRevision)} {
            set saved [::GX::interactiveDocumentRead $state($key,documentId)]
            if {[dict remove [dict get $saved payload] workspace_metadata] ne $state($key,savedPayload)} {error {Workspace changed in another editor; reopen before saving}}
        }
        if {[dict get $current format_version] ne {2.0}} {error {Obsolete Fitter Workspaces cannot be restored or converted}}
        set workspace [::GX::sessionWorkspaceUpdate $state($key,documentId) $payload $current 1]
    }
    dict set submission workspace $workspace
    set state($key,pendingWorkspace) $submission
    _awaitWorkspaceProjection $key
    if {[llength [info commands winfo]] && [winfo exists $key]} {::GX::sessionWorkspaceViewerTitlesRefresh}
}
proc ::GX::DatasetCurveFit::_restoreState {w requested} {
    variable state
    set state($w,restoringWorkspace) 1
    try {
        set document {}
        if {[info exists state($w,openingWorkspace)] && $state($w,openingWorkspace) eq "new"} return
        set exact [expr {[info exists state($w,openingWorkspace)] ? $state($w,openingWorkspace) : {}}]
        set documents [::GX::interactiveDocumentList viewer.dataset_curve_fit dataset_curve_fit]
        if {$exact ne {}} {
            if {![::GX::_nativeWorkspaceExists $exact]} {error {The requested Fitter Workspace is incompatible or unavailable; no conversion is performed}}
            set documents [list [::GX::interactiveDocumentMetadata $exact]];set requested {}
        }
        foreach item $documents {
            if {![::GX::datasetPublicationV2DictDefault $item native_workspace 0]} continue
            set candidate [::GX::interactiveDocumentRead [dict get $item id]];set payload [dict get $candidate payload]
            if {![dict exists $payload version] || [dict get $payload version]!=2} continue
            set matches [expr {$requested eq ""}]
            foreach entry [dict get $payload workspace_sources] {
                if {[dict get $entry state sourceKind] eq "dataset" && [dict get $entry state dataset] eq $requested} {set matches 1}
            }
            foreach record [dict get $payload records] {
                if {[::GX::datasetPublicationV2DictDefault [dict get $record provenance] source_dataset_id ""] eq $requested} {set matches 1}
            }
            if {$matches} {set document $candidate;break}
        }
        if {$document eq {}} {
            return
        }
        set document [_registeredRecoverDocument $document]
        set state($w,documentId) [dict get $document id]
        set state($w,documentRevision) [dict get $document revision];set state($w,documentGeneration) [dict get $document generation]
        set state($w,savedPayload) [dict remove [dict get $document payload] workspace_metadata]
        _applyPayload $w [dict get $document payload] $requested
    } finally {unset -nocomplain state($w,restoringWorkspace)}
}

proc ::GX::DatasetCurveFit::_currentWorkspace {w} {variable state;return $state($w,documentId)}

proc ::GX::DatasetCurveFit::_applyPayload {w payload {requested {}}} {
    variable state
    # Temporary load IDs must not collide with retained IDs already restored.
    # Deleted/rolled-back sources leave legitimate gaps in the canonical sequence.
    set retainedNext [dict get $payload next_source]
    foreach entry [dict get $payload workspace_sources] {
        if {[regexp {^source([1-9][0-9]*)$} [dict get $entry id] -> ordinal]} {set retainedNext [expr {max($retainedNext,$ordinal)}]}
    }
    set state($w,nextSource) $retainedNext
    set restored {}
    foreach entry [dict get $payload workspace_sources] {
            set saved [dict get $entry state];set id [dict get $entry id]
            set state($w,covarianceSettings) {};set state($w,noiseModel) unspecified;set state($w,confidence) 0.95;set state($w,bootstrapSettings) {};set state($w,profileSettings) {};set state($w,influenceDiagnostics) 0;set state($w,predictionBand) none;set state($w,predictionSigma) {};set state($w,predictionWeights) {}
    set state($w,measurementKind) none;set state($w,measurementVariable) {};set state($w,measurementIndependentVariable) {};set state($w,measurementMissing) error
            if {[catch {
                if {[dict get $saved sourceKind] in {sample builtin_sample}} {loadSample $w [dict get $saved dataset]} else {
                    if {[dict get $saved sourceSha] ne [_datasetSha [dict get $saved dataset]]} {error "Source content changed since this workspace was saved"}
                    loadSource $w [dict get $saved dataset] [dict get $saved x] [dict get $saved y] [dict get $saved filters] [::GX::datasetPublicationV2DictDefault $saved sourceTransformManifest {}] [::GX::datasetPublicationV2DictDefault $saved sourceIdentities {}]
                }
            } diagnostic]} {
                _unavailableSource $w $entry $diagnostic
                lappend restored $id
                continue
            }
            set created $state($w,activeSource);set local [dict get $state($w,sources) $created]
            dict unset state($w,sources) $created
            dict set local id $id;dict set state($w,sources) $id $local;set state($w,activeSource) $id
            set state($w,solverSettings) {};set state($w,smoothingSettings) {};set state($w,knotSettings) {};set state($w,componentRecipe) {};set state($w,regionRecipe) {};set state($w,formulaRecipe) {};set state($w,rationalRecipe) {};set state($w,rationalExtrapolation) error;set state($w,implicitRecipe) {};set state($w,implicitBranch) {};set state($w,complexRecipe) {};set state($w,complexData) {}
            foreach field {model scope domain min max samples degree initial period smoothing noiseModel covarianceSettings confidence bootstrapSettings profileSettings influenceDiagnostics predictionBand predictionSigma predictionWeights measurementKind measurementVariable measurementIndependentVariable measurementMissing solverSettings smoothingSettings knotSettings componentRecipe regionRecipe formulaRecipe rationalRecipe rationalExtrapolation implicitRecipe implicitBranch complexRecipe complexData registeredModel orientation topology parameterization parameterVariable userPeriod closureTolerance translationUMode translationUDelta translationVMode translationVDelta polarFrame viewBounds templateBinding recipePointMask influenceLinkedPoint} {if {[dict exists $saved $field]} {set state($w,$field) [dict get $saved $field]}}
            foreach axis {U V} {if {![dict exists $saved translation${axis}Mode]} {set state($w,translation${axis}Mode) off;set state($w,translation${axis}Delta) 0}}
            if {[dict exists $saved sourceStyle]} {::GX::Native2D::core object_style $state($w,scene) $state($w,source) [dict get $saved sourceStyle]}
            if {[dict exists $saved selection_state]} {
                _restoreSelectionDescriptor $w [dict get $saved selection_state]
            } else {foreach index [dict get $saved selected] {selectPoint $w $index add}}
            if {[dict exists $saved preview_receipt]} {
                set preview [dict get $saved preview_receipt]
                _validateStatisticsMetadata $preview
                foreach name {preview_geometry_resource preview_residual_plot_resource} field {fitted_native residual_native} {
                    if {[dict exists $preview $name]} {
                        set native [::GX::interactiveDocumentNative2DRestore [dict get $preview $name] $state($w,scene)]
                        ::GX::Native2D::core object_style $state($w,scene) $native {visible 0 selectable 0}
                        dict set preview $field $native
                    }
                }
                set preview [dict merge $preview [_predictionRestore $state($w,scene) $preview {0.09 0.64 0.29} 0]]
                dict set preview source_id $state($w,source)
                set state($w,preview) $preview;set state($w,previewAccepted) [dict get $saved previewAccepted]
            }
            _workspaceCapture $w;setSourceVisible $w $id [dict get $entry visible]
            lappend restored $id
        }
        foreach record [dict get $payload records] {
            _validateAcceptedStatistics $record
            if {[dict exists $record geometry_resource]} {set id [::GX::interactiveDocumentNative2DRestore [dict get $record geometry_resource] $state($w,scene)]} else {set id [::GX::Native2D::core add $state($w,scene) [dict get $record points]]}
            ::GX::Native2D::core style $state($w,scene) $id [dict get $record color] 2.5
            ::GX::Native2D::core visible $state($w,scene) $id [dict get $record visible]
            ::GX::Native2D::core object_style $state($w,scene) $id {locked 1 selectable 0}
            set record [dict merge $record [_predictionRestore $state($w,scene) [::GX::datasetPublicationV2DictDefault $record provenance {}] [dict get $record color] [dict get $record visible]]]
            dict set record id $id;lappend state($w,records) $record
            set owner [dict get $record source_curve_id]
            if {[dict exists $state($w,sources) $owner]} {dict set state($w,sources) $owner state accepted $id}
        }
        set active [dict get $payload active_source]
        if {$requested ne ""&&(![dict exists $state($w,sources) $active]||[dict get $state($w,sources) $active state dataset] ne $requested)} {
            foreach id $restored {if {[dict get $state($w,sources) $id state dataset] eq $requested} {set active $id;break}}
        }
        set state($w,activeSource) ""
        if {$active ne ""&&[dict exists $state($w,sources) $active]} {activateSource $w $active}
        set state($w,nextSource) $retainedNext
        set state($w,nextFit) [::GX::datasetPublicationV2DictDefault $payload next_fit [llength $state($w,records)]]
        set state($w,viewBounds) [dict get $payload view_bounds]
        ::GX::Native2D::core presentation $state($w,scene) [dict get $payload presentation]
        if {[dict exists $payload panel]} {set state($w,showResiduals) [dict get $payload panel visible];set state($w,residualFraction) [dict get $payload panel fraction];set state($w,residualAxis) [::GX::uiFieldNormalize {type choice values {source predicted}} [::GX::datasetPublicationV2DictDefault [dict get $payload panel] residual_axis source]]}
        if {[dict exists $payload gui_presentation]} {
            _historyPresentationRestore $w [dict get $payload gui_presentation]
        } else {
            if {[_diagnosticHasPreview $w]} {_diagnosticTarget $w preview} else {_diagnosticTarget $w none}
            _diagnosticRefresh $w
        }
        if {[llength [info commands winfo]]&&[winfo exists $w.right.plot.canvas]} {
            if {[dict exists $payload panel]} {_residualPanelLayout $w}
            _workspaceRefresh $w;_refreshFits $w;redraw $w
        }
        set unavailable 0
        foreach entry [dict values $state($w,sources)] {if {[dict get $entry state sourceStatus] ne "ready"} {incr unavailable}}
        set state($w,status) "Restored [llength $restored] source entries and [llength $state($w,records)] accepted local fits. $unavailable unavailable sources require explicit reload."

}

# Host lifecycle inspection reads editor fields only. It must not call _payload:
# that scientific persistence path may create managed Preview resources.
proc ::GX::DatasetCurveFit::_workspaceFingerprint {w} {
    variable state
    set values {}
    foreach field {activeSource sources records nextSource nextFit diagnosticTarget diagnosticLabels viewBounds showResiduals residualFraction residualAxis model degree initial period smoothing topology parameterization parameterVariable userPeriod closureTolerance orientation scope domain min max samples noiseModel covarianceSettings confidence bootstrapSettings profileSettings influenceDiagnostics predictionBand predictionSigma predictionWeights measurementKind measurementVariable measurementIndependentVariable measurementMissing solverSettings smoothingSettings knotSettings componentRecipe regionRecipe formulaRecipe rationalRecipe rationalExtrapolation implicitRecipe implicitBranch complexRecipe complexData registeredModel translationUMode translationUDelta translationVMode translationVDelta polarFrame} {
        if {[info exists state($w,$field)]} {dict set values $field $state($w,$field)}
    }
    return $values
}
proc ::GX::DatasetCurveFit::_workspaceDirty {w} {
    variable state
    _assertSession $w
    if {$state($w,documentId) eq {}} {return 1}
    return [expr {![info exists state($w,hostBaseline)] || $state($w,hostBaseline) ne [_workspaceFingerprint $w]}]
}
proc ::GX::DatasetCurveFit::_workspacePrepare {w action} {
    variable state
    if {[info exists state($w,waitingForSave)]} {error {Finish the current Workspace Save or return to editing first}}
    _assertSession $w
    if {![_historyGuard $w]} {error {Finish or cancel the active Fitter operation first.}}
}
proc ::GX::DatasetCurveFit::_workspaceCallbacks {w} {
    return [dict create current [list ::GX::DatasetCurveFit::_currentWorkspace $w] before_save [list ::GX::DatasetCurveFit::_retryPendingWorkspaceWrite $w] save [list ::GX::DatasetCurveFit::_workspaceSave $w] close [list ::GX::DatasetCurveFit::_closeWindow $w] open ::GX::DatasetCurveFit::open dirty [list ::GX::DatasetCurveFit::_workspaceDirty $w] prepare [list ::GX::DatasetCurveFit::_workspacePrepare $w] discard [list ::GX::DatasetCurveFit::_closeWindow $w 0] review [list ::GX::DatasetCurveFit::_workspaceReview $w]]
}

proc ::GX::DatasetCurveFit::_workspaceFocusedField {w} {
    foreach field {degree initial period smoothing min max samples} {
        if {[focus] eq "$w.left.viewport.content.settings.parameters.$field"} {return $field}
    }
    return {}
}
proc ::GX::DatasetCurveFit::_workspaceReview {w reviewing} {
    variable state
    set state($w,hostReview) $reviewing
    if {$reviewing} {set state($w,hostReviewField) [_workspaceFocusedField $w]} else {unset -nocomplain state($w,hostReviewField)}
}
proc ::GX::DatasetCurveFit::_workspaceSave {w} {
    variable state
    set field [expr {[info exists state($w,hostReviewField)] ? $state($w,hostReviewField) : [_workspaceFocusedField $w]}]
    # A History/current-state read can also reach _writePayload. It may observe
    # the pending refusal, but it cannot authorize a stopped write to resume.
    _retryPendingWorkspaceWrite $w
    if {$field ne {}} {
        set was [expr {[info exists state($w,hostReview)] ? $state($w,hostReview) : 0}]
        set state($w,hostReview) 0
        # The existing field owner validates, invalidates the old Preview and
        # saves its one scientific History step. Do not invoke Save a second time.
        try {_uiBoundSetting $w $field} finally {if {[winfo exists $w]} {set state($w,hostReview) $was}}
    } else {_saveState $w}
    if {[dict exists $::GX::ScientificHistory::viewers $w]} {::GX::scientificHistoryViewerFlush $w}
}
