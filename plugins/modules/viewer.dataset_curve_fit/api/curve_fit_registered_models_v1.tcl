# Script Bridge source-specific Fitter facets: curve_fit_registered_models_v1.script_bridge_policy.json
# Scientific declarations reuse the CORE Script Registry and supervised Jobs.
# SPDX-License-Identifier: GPL-3.0-or-later
proc ::GX::DatasetCurveFit::_registeredDefinition {definition} {
    set fields {format parameter_ids parameter_units initial lower_bounds upper_bounds predictor_unit response_unit predictor_shape response_shape parameter_shape predictor_domain description}
    # Keep historical declarations byte-identical: an absent optional mask is
    # not materialized into their signed/hashed canonical representation.
    if {[dict exists $definition fixed_mask]} {lappend fields fixed_mask}
    foreach key [dict keys $definition] {if {$key ni $fields} {error "Unknown registered fit-model declaration field: $key"}}
    set definition [dict merge [dict create format gxtxt.fit_model.v1 lower_bounds {} upper_bounds {} predictor_shape {N 1} response_shape {N 1} parameter_shape {P 1} predictor_domain finite_real description {}] $definition]
    foreach key {parameter_ids parameter_units initial predictor_unit response_unit} {if {![dict exists $definition $key]} {error "Registered fit model requires $key"}}
    if {[dict get $definition format] ne "gxtxt.fit_model.v1"||[dict get $definition predictor_shape] ne {N 1}||[dict get $definition response_shape] ne {N 1}||[dict get $definition parameter_shape] ne {P 1}} {error {Registered functional models declare predictors N-by-1, response N-by-1 and parameters P-by-1}}
    if {[dict get $definition predictor_domain] ni {finite_real positive_real}} {error {Choose finite_real or positive_real predictor domain}}
    set ids [dict get $definition parameter_ids];set count [llength $ids]
    if {$count<1||$count>128||[llength [lsort -unique $ids]]!=$count} {error {A registered model requires one to 128 distinct parameter identities}}
    foreach id $ids {if {![regexp {^[A-Za-z][A-Za-z0-9_]{0,63}$} $id]} {error {Parameter identities must be public single identifiers}}}
    if {[llength [dict get $definition parameter_units]]!=$count||[llength [dict get $definition initial]]!=$count} {error {Initial estimates and declared units must match canonical parameter order}}
    foreach value [dict get $definition initial] {_finite $value {Declared initial parameter}}
    foreach unit [concat [dict get $definition parameter_units] [list [dict get $definition predictor_unit] [dict get $definition response_unit]]] {
        if {[string trim $unit] eq {}||[string length $unit]>256||[regexp {[\r\n\x00]} $unit]} {error {Declare each physical unit explicitly; use 1 for dimensionless values}}
    }
    if {[string length [dict get $definition description]]>2048||[regexp {[\r\n\x00]} [dict get $definition description]]} {error {Model description must be a bounded single line}}
    foreach key {lower_bounds upper_bounds} default {-Inf Inf} {
        set values [dict get $definition $key]
        if {$values eq {}} {set values [lrepeat $count $default]}
        if {[llength $values]!=$count} {error {Model parameter bounds must match canonical parameter order}}
        foreach value $values {if {$value ne $default} {_finite $value {Declared parameter bound}}}
        dict set definition $key $values
    }
    foreach lo [dict get $definition lower_bounds] hi [dict get $definition upper_bounds] initial [dict get $definition initial] {
        if {$lo > $hi||$initial<$lo||$initial>$hi} {error {Registered callback bounds must be ordered and contain their initial estimates; equal bounds fix that parameter}}
    }
    if {[dict exists $definition fixed_mask]} {
        set mask [dict get $definition fixed_mask]
        if {[llength $mask]!=$count} {error {Fixed mask must match canonical parameter order}}
        set normalized {}
        foreach value $mask {
            set value [_finite $value {Declared fixed mask}]
            if {$value!=0&&$value!=1} {error {Fixed mask values must be 0 or 1}}
            lappend normalized [expr {int($value)}]
        }
        dict set definition fixed_mask $normalized
    }
    # Deterministic field order makes declaration hashes independent of GUI
    # form insertion order. Parameter order remains the scientist's order.
    set result {};foreach key $fields {dict set result $key [dict get $definition $key]}
    return $result
}
proc ::GX::DatasetCurveFit::registeredModelDeclare {reference callableId entrypoint definition} {
    set definition [_registeredDefinition $definition]
    set m [::GX::scriptRegistryDescribe $reference]
    set declaration [dict create entrypoint $entrypoint contract gxtxt.fit_model.v1 declaration [::GX::scientificRecipeEncode $definition]]
    set callables [dict get $m callables];dict set callables $callableId $declaration
    ::GX::scriptRegistryCallablesValidate $callables
    set channel [::open [dict get $m source_path] rb]
    try {set bytes [read $channel]} finally {::close $channel}
    set code [encoding convertfrom utf-8 $bytes]
    if {[encoding convertto utf-8 $code] ne $bytes} {error {Script source is not exact UTF-8; preserve it and repair its encoding explicitly before declaring a model}}
    ::GX::scriptRegistryUpdate [dict get $m scope] [dict get $m id] [dict get $m sha256] [dict create callables $callables] $code
    return [registeredModelDescribe $reference $callableId]
}
proc ::GX::DatasetCurveFit::registeredModelDescribe {reference callableId} {
    set registered [::GX::scriptRegistryCallableDescribe $reference $callableId]
    if {[dict get $registered contract] ne "gxtxt.fit_model.v1"} {error {Registered callable has another scientific contract}}
    set definition [_registeredDefinition [::GX::scientificRecipeDataDecode [dict get $registered declaration] gxtxt.fit_model.v1]]
    return [dict merge $registered [dict create definition $definition]]
}
proc ::GX::DatasetCurveFit::registeredModels {} {
    set result {}
    foreach registered [::GX::scriptRegistryCallableList] {
        if {[dict get $registered contract] ne "gxtxt.fit_model.v1"} continue
        # Keep a scientifically invalid declaration visible with its reason.
        # Source integrity failures are reported by the CORE Script Library.
        if {[catch {set descriptor [registeredModelDescribe [dict get $registered reference] [dict get $registered callable_id]]} reason]} {
            dict set registered status invalid;dict set registered reason $reason;lappend result $registered
        } else {lappend result [dict merge $registered $descriptor [dict create status available]]}
    }
    return $result
}
proc ::GX::DatasetCurveFit::_registeredModelValidate {captured} {
    set actual [registeredModelDescribe [dict get $captured reference] [dict get $captured callable_id]]
    foreach key {source_sha256 declaration_sha256 revision language version entrypoint contract declaration} {
        if {![dict exists $captured $key]||[dict get $captured $key] ne [dict get $actual $key]} {error "Registered model $key changed. Review and select its current declaration before fitting."}
    }
    return $actual
}
proc ::GX::DatasetCurveFit::_registeredFitValidate {source fit} {
    set options [dict get $fit options]
    _influenceOption registered $options
    _bootstrapOptions registered $options
    set registered [_registeredModelValidate [dict get $options registered_model]]
    set definition [dict get $registered definition]
    set orientation [_fitOrientation registered $options]
    if {$orientation ni {y_of_x x_of_y}} {error {Registered functional models currently require Y(X) or X(Y) orientation}}
    set axes [dict get $source source_axes];set order {x y}
    if {$orientation eq "x_of_y"} {set order {y x}}
    foreach axis $order role {predictor response} {
        set unit [dict get $axes $axis unit];if {$unit eq {}} {set unit 1}
        if {$unit ne [dict get $definition ${role}_unit]} {error "Registered model $role unit differs from the source. Apply an explicit Unit Registry conversion or select a matching declaration."}
    }
    if {[dict get [_measurementOptions $options] kind] eq "sigma_xy"} {error {Registered callbacks do not yet supply an orthogonal XY fitting contract}}
    _registeredSolverOptions $definition $options
    set initial [dict get $fit initial]
    if {[llength $initial]!=[llength [dict get $definition parameter_ids]]} {error {Initial parameters differ from the registered canonical order}}
    foreach value $initial lo [dict get $definition lower_bounds] hi [dict get $definition upper_bounds] {
        _finite $value {Registered initial parameter}
        if {$value<$lo||$value>$hi} {error {Initial parameters lie outside their declared bounds}}
    }
    return $registered
}
proc ::GX::DatasetCurveFit::registeredRecipe {key reference callableId scope domain {options {}}} {
    variable state
    _assertLoaded $key
    set registered [registeredModelDescribe $reference $callableId]
    set source [_sourceProvenance $key]
    set options [dict merge {orientation y_of_x noise_model unspecified confidence .95 prediction_band none translation_u {mode off delta 0} translation_v {mode off delta 0}} $options]
    dict set options registered_model $registered
    set fit [dict create model registered scope $scope domain $domain degree 1 initial [dict get $registered definition initial] options $options selection_descriptor [_selectionDescriptor $key]]
    set recipe [dict create format gxtxt.fit_recipe.v1 owner viewer.dataset_curve_fit producers [_recipeProducers] source $source fit $fit model_cards {} captured_fit_id {}]
    set encoded [::GX::scientificRecipeEncode $recipe]
    recipeValidate $encoded
    return $encoded
}
proc ::GX::DatasetCurveFit::registeredSubmit {encoded {name {Registered model preview}}} {
    recipeValidate $encoded;set recipe [_recipeDecode $encoded]
    if {[dict get $recipe fit model] ne "registered"} {error {A registered Job requires a registered-model recipe}}
    set name [string trim $name]
    if {$name eq {}||[string length $name]>160||[regexp {[\r\n\x00]} $name]} {error {Preview Workspace name must be a nonempty single line of at most 160 characters}}
    set registered [dict get $recipe fit options registered_model]
    # The GUI keeps its existing native writer. Materialize an independent
    # result owner here; the genuine worker reads it and stages only its result.
    # A foreign-writer caller fails before creating a partial Workspace.
    ::GX::_nativeWorkspaceWriteAllowed
    ::GX::_nativeWorkspaceRequire
    set key [new]
    set prepareCode [catch {
        recipeLoadSettings $key $encoded 1
        variable state
        set state($key,workspaceName) [::GX::sessionWorkspaceAvailableName $name]
        _saveState $key
        set document [::GX::interactiveDocumentRead $state($key,documentId)]
        set scope [::GX::scientificExecutionTrackedOwnerScope [dict get $document id] dataset_curve_fit]
        set owner [dict create document_id [dict get $document id] generation [dict get $document generation] revision [dict get $document revision] source_curve_id $state($key,activeSource) owner_scope $scope]
    } prepareMessage prepareOptions]
    set cleanupCode [catch {close $key} cleanupMessage cleanupOptions]
    if {$prepareCode} {
        if {$cleanupCode} {append prepareMessage "\nResult owner preparation cleanup also failed: $cleanupMessage"}
        return -options $prepareOptions $prepareMessage
    }
    if {$cleanupCode} {return -options $cleanupOptions $cleanupMessage}
    set payload [::GX::scientificRecipeEncode [dict create format gxtxt.registered_fit_job.v1 recipe $encoded name $name result_owner $owner]]
    # The inert envelope is canonical base64, which needs no JSON escaping.
    set invocation [dict create callable_id [dict get $registered callable_id] source_sha256 [dict get $registered source_sha256] revision [dict get $registered revision] declaration_sha256 [dict get $registered declaration_sha256] consumer_api DATASET_CURVE_FIT_API_v1 consumer_operation registered_run payload_json \"$payload\"]
    set recovery [::GX::scientificExecutionRecoverTracked $scope ::GX::_scriptJobTrackedMetadataNoop]
    set ready [::GX::_scriptJobTrackedAwaitMetadata [dict get $recovery recovery_id]]
    if {![dict get $ready ok]} {error "Registered result owner recovery is required: [dict get $ready error]"}
    set pending [::GX::_scriptJobSubmitCallableTracked [dict get $registered reference] $invocation [dict create _admission_owner_scope $scope] ::GX::_scriptJobTrackedMetadataNoop]
    set outcome [::GX::_scriptJobTrackedAwaitMetadata [dict get $pending submission_id]]
    if {![dict get $outcome ok] || ![dict exists $outcome result job_id]} {
        set reason [::GX::datasetPublicationV2DictDefault $outcome error {Original admission has no verified Job descriptor}]
        error "Registered admission requires recovery for [dict get $pending submission_id]: $reason"
    }
    return [::GX::scriptJobDescribe [dict get $outcome result job_id]]
}
proc ::GX::DatasetCurveFit::_registeredRetainFile {document path expected metadata} {
    set channel [::open $path rb];set writer {}
    try {
        set writer [::GX::interactiveDocumentResourceOpenWriter $document $metadata]
        while {![eof $channel]} {::GX::interactiveDocumentResourceAppend $writer [read $channel 1048576]}
        set resource [::GX::interactiveDocumentResourceFinalize $writer];set writer {}
    } finally {::close $channel;if {$writer ne {}} {::GX::interactiveDocumentResourceAbort $writer}}
    if {[dict get $resource sha256] ne $expected} {error {Registered executable changed during retained-source capture}}
    return $resource
}
proc ::GX::DatasetCurveFit::_registeredProjectCapture {document record} {
    set actual [::GX::scriptProjectVerify [file dirname [dict get $record project_manifest]]]
    if {[dict get $actual project_sha256] ne [dict get $record sha256]} {error {Registered Project revision changed before capture}}
    set manifest [dict get $record project_manifest]
    set manifestResource [_registeredRetainFile $document $manifest [::GX::sha256File $manifest] [dict create format gxtxt.registered_project_manifest_v1]]
    set resources {}
    dict for {path item} [dict get $actual project_files] {
        dict set resources $path [_registeredRetainFile $document [file join [dict get $actual project_root] $path] [dict get $item sha256]             [dict create format gxtxt.registered_model_source_utf8_v1 language [dict get $record language] source_sha256 [dict get $item sha256]]]
    }
    set snapshot [dict create schema gxtxt.registered_model_project_snapshot.v1 project_sha256 [dict get $record sha256]         language [dict get $record language] entrypoint [dict get $record entrypoint] manifest_resource $manifestResource files $resources]
    _registeredProjectValidate $snapshot
    return $snapshot
}
proc ::GX::DatasetCurveFit::_registeredProjectValidate {snapshot} {
    if {[lsort [dict keys $snapshot]] ne [lsort {schema project_sha256 language entrypoint manifest_resource files}]||[dict get $snapshot schema] ne "gxtxt.registered_model_project_snapshot.v1"} {error {Unsupported retained registered Project snapshot}}
    set resources [dict get $snapshot files]
    if {[dict size $resources]<1||[dict size $resources]>256||![dict exists $resources [dict get $snapshot entrypoint]]} {error {Retained Project requires its entrypoint and bounded complete source files}}
    set manifest [dict get $snapshot manifest_resource]
    set info [::GX::interactiveDocumentResourceInfo $manifest]
    if {[dict get $info size_bytes]>262144||[dict get $info metadata format] ne "gxtxt.registered_project_manifest_v1"} {error {Invalid retained Project manifest resource}}
    set bytes [::GX::interactiveDocumentResourceReadChunk $manifest 0 [dict get $info size_bytes]]
    set files {};set total 0
    dict for {path resource} $resources {
        set info [::GX::interactiveDocumentResourceInfo $resource];set size [dict get $info size_bytes];incr total $size
        if {$size>4194304||$total>16777216||[dict get $info metadata format] ne "gxtxt.registered_model_source_utf8_v1"} {error {Retained Project source bounds or format differ}}
        set raw [::GX::interactiveDocumentResourceReadChunk $resource 0 $size]
        set text [encoding convertfrom utf-8 $raw]
        if {[encoding convertto utf-8 $text] ne $raw} {error {Retained Project source is not exact UTF-8}}
        dict set files $path $text
    }
    # CORE owns relative paths, syntax policy and the composite manifest digest.
    # Reconstruct only in an owned temporary allocation, then verify the exact
    # retained manifest against those exact files using the same CORE owner.
    set allocation [::GX::resourceManagementAllocate registered_project_validation [dict create kind directory session $::GX::currentSession lifetime computation expected_bytes [expr {$total+262144}]]]
    set code [catch {
        set generated [::GX::scriptProjectWrite [dict get $allocation path] [dict get $snapshot language] [dict get $snapshot entrypoint] $files]
        if {[dict get $generated project_sha256] ne [dict get $snapshot project_sha256]} {error {Retained Project source closure differs from its composite identity}}
        set channel [::open [dict get $generated project_manifest] wb]
        try {puts -nonewline $channel $bytes} finally {::close $channel}
        set verified [::GX::scriptProjectVerify [file dirname [dict get $generated project_manifest]]]
        if {[dict get $verified project_sha256] ne [dict get $snapshot project_sha256]} {error {Retained Project manifest differs from its executable identity}}
    } result options]
    set cleanup [catch {
        ::GX::resourceManagementRelease [dict get $allocation id]
        set cleaned [::GX::resourceManagementCleanup [list [dict get $allocation id]]]
        if {[llength $cleaned]!=1||[dict get [lindex $cleaned 0] id] ne [dict get $allocation id]||
            [dict get [lindex $cleaned 0] result] ni {removed already_removed}||[file exists [dict get $allocation path]]} {
            error {Retained Project validation allocation cleanup was not confirmed}
        }
    } cleanupResult cleanupOptions]
    if {$code} {
        if {$cleanup&&[dict exists $options -errorinfo]} {dict append options -errorinfo "\nProject validation cleanup also failed: $cleanupResult"}
        return -options $options $result
    }
    if {$cleanup} {return -options $cleanupOptions $cleanupResult}
    return $snapshot
}
proc ::GX::DatasetCurveFit::_registeredPrepare {encoded identity {tracked {}}} {
    variable state
    set payload [::GX::scientificRecipeDataDecode $encoded gxtxt.registered_fit_job.v1]
    set recipe [_recipeDecode [dict get $payload recipe]]
    if {[dict get $identity consumer_api] ne "DATASET_CURVE_FIT_API_v1"||[dict get $identity consumer_operation] ne "registered_run"} {error {This Job was not submitted to the Fitter consumer}}
    set registered [_registeredFitValidate [dict get $recipe source] [dict get $recipe fit]]
    foreach field {reference callable_id source_sha256 declaration_sha256 revision entrypoint language} {
        if {[dict get $registered $field] ne [dict get $identity $field]} {error "Supervised model identity differs from the fit recipe: $field"}
    }
    if {[dict exists $payload result_owner]} {
        set owner [dict get $payload result_owner]
        if {$tracked eq {} || [dict get $tracked format] ne "gxtxt.tracked_callable_owner.v1" || [dict get $tracked job_id] ne [dict get $identity run_id] || [dict get $tracked invocation payload_json] ne "\"$encoded\"" || [dict get $tracked owner_scope] ne [dict get $owner owner_scope]} {error {Registered result owner differs from the actual admitted invocation}}
        set doc [::GX::interactiveDocumentRead [dict get $owner document_id]]
        foreach field {generation revision} {if {[dict get $doc $field] ne [dict get $owner $field]} {error "Registered result owner $field changed before execution"}}
        if {[dict get $doc module_id] ne "viewer.dataset_curve_fit"} {error {Registered result owner belongs to another module}}
    } elseif {$tracked ne {}} {error {Tracked callable requires its captured result owner}}
    set key [new]
    try {
        recipeLoadSettings $key [dict get $payload recipe] 1
        if {$state($key,sourceToken) eq {}} {error {Registered model Jobs require an exact Dataset source}}
        # Every invocation retains an independent Workspace, including repeated
        # and concurrent runs of the same model. Names are display metadata;
        # scientific identity remains the pinned source/declaration and Job ID.
        set suffix " · [dict get $identity run_id]"
        set state($key,workspaceName) "[string range [dict get $payload name] 0 [expr {159-[string length $suffix]}]]$suffix"
        if {[dict exists $payload result_owner]} {
            if {$state($key,activeSource) ne [dict get $owner source_curve_id]} {error {Registered result source identity differs from its prepared Workspace}}
            set state($key,documentId) [dict get $owner document_id]
            set state($key,registeredTrackedOwner) $tracked
            set state($key,registeredResultOwner) $owner
        } else {_saveState $key}
        set state($key,registeredRecipe) $recipe
        set execution {}
        foreach field {run_id reference callable_id source_sha256 declaration_sha256 revision language entrypoint consumer_api consumer_operation} {dict set execution $field [dict get $identity $field]}
        set state($key,registeredExecution) $execution
        set record [::GX::scriptRegistryDescribe [dict get $registered reference]]
        if {[dict get $record kind] eq "project"} {
            set snapshot [_registeredProjectCapture $state($key,documentId) $record]
            set state($key,registeredProjectSnapshot) $snapshot
            set resource [dict get $snapshot files [dict get $snapshot entrypoint]]
        } else {
            set resource [_registeredRetainFile $state($key,documentId) [dict get $record source_path] [dict get $registered source_sha256]                 [dict create format gxtxt.registered_model_source_utf8_v1 language [dict get $registered language] source_sha256 [dict get $registered source_sha256]]]
        }
        set state($key,registeredSourceResource) $resource
        return [dict create key $key document_id $state($key,documentId) fit [dict get $recipe fit] registered $registered]
    } on error {message options} {
        if {[catch {close $key} cleanup]} {append message "\nRegistered preparation cleanup also failed: $cleanup"}
        return -options $options $message
    }
}
proc ::GX::DatasetCurveFit::_registeredWithInput {key consumer} {
    variable state
    set fit [dict get $state($key,registeredRecipe) fit];set options [dict get $fit options]
    set companions [_measurementCompanions $key registered $options]
    set mask [expr {[dict get $fit scope] eq "selected"?[_selectionDescriptor $key]:{}}]
    return [::GX::curveSourceWithNumericInput $state($key,sourceToken) [list ::GX::DatasetCurveFit::_registeredInput $key $consumer] $mask {} {} $companions]
}
proc ::GX::DatasetCurveFit::_registeredInput {key consumer input} {
    variable state
    set fit [dict get $state($key,registeredRecipe) fit]
    set training [expr {[dict get $fit scope] eq "selected"?[dict get $input training]:$input}]
    set binding [_measurementBinding $key registered [dict get $fit options] $training]
    return [{*}$consumer $input $binding]
}
proc ::GX::DatasetCurveFit::_registeredInterpret {key report} {
    variable state
    set fit [dict get $state($key,registeredRecipe) fit]
    set report [dict merge $report $fit]
    dict set report orientation [_fitOrientation registered [dict get $fit options]]
    dict set report translation [_translationMetadata $key $report]
    dict set report source_id $state($key,source)
    dict set report selected_indices [selectedIndices $key]
    dict set report registered_source_resource $state($key,registeredSourceResource)
    if {[info exists state($key,registeredProjectSnapshot)]} {dict set report registered_project_snapshot $state($key,registeredProjectSnapshot)}
    dict set report registered_execution $state($key,registeredExecution)
    dict set report registered_model_state_sha256 [_numericStateDigest [dict get $report registered_model_state]]
    dict set report recipe_producers [_recipeProducers]
    set report [_interpretStatistics $key $report]
    dict set report physical_formula [string map [list \n {; }] [formula $report]]
    return $report
}
proc ::GX::DatasetCurveFit::_registeredFinish {key report} {
    variable state
    _validateStatisticsMetadata $report
    set scene $state($key,scene)
    foreach field {fitted_native residual_native} resource {preview_geometry_resource preview_residual_plot_resource} {
        set native [::GX::interactiveDocumentNative2DRestore [dict get $report $resource] $scene]
        dict set report $field $native
        ::GX::Native2D::core object_style $scene $native {visible 0 selectable 0}
        set sampled [::GX::Native2D::core object_sample $scene $native 4096]
        if {$field eq "fitted_native"} {dict set report fitted [dict get $sampled points];dict set report fitted_indices [dict get $sampled point_indices];dict set report fitted_breaks [dict get $sampled breaks]} else {dict set report residual_display [dict get $sampled points]}
    }
    set report [dict merge $report [_predictionRestore $scene $report {0.09 0.64 0.29} 0]]
    set page [_numericResidualPage $report 0 200]
    dict set report residual [dict get $page rows];dict set report residual_rows [dict get $page source_rows]
    set state($key,preview) $report;set state($key,previewAccepted) 0;set state($key,previewFitId) {}
    if {[info exists state($key,registeredTrackedOwner)]} {return [_registeredStage $key $report]}
    _saveState $key
    ::GX::sessionWorkspaceRename $state($key,documentId) $state($key,workspaceName)
    return [registeredPreviewReference $state($key,documentId) $state($key,activeSource)]
}
proc ::GX::DatasetCurveFit::_registeredStage {key report} {
    variable state
    set result [dict remove $report fitted_native residual_native prediction_lower_native prediction_upper_native source_id]
    set typed [nativeResultEncode $result]
    set bytes [::GX::nativeWorkspaceValueEncode $typed]
    if {[string length $bytes]>67108864} {error {Registered result exceeds the bounded typed artifact transport}}
    set tracked $state($key,registeredTrackedOwner)
    set document $state($key,documentId)
    set metadata [dict create format gxtxt.registered_fit_result_typed.v1 source_job_id [dict get $tracked job_id] \
        inputs [dict create submission_id [dict get $tracked submission_id] preview_sha256 [_numericStateDigest $result]] \
        dependencies [::GX::interactiveDocumentResourceReferences $result $document]]
    set writer [::GX::interactiveDocumentResourceOpenWriter $document $metadata]
    set code [catch {
        for {set offset 0} {$offset<[string length $bytes]} {incr offset 1048576} {::GX::interactiveDocumentResourceAppend $writer [string range $bytes $offset [expr {$offset+1048575}]]}
        set resource [::GX::interactiveDocumentResourceFinalize $writer]
    } message options]
    if {$code} {
        if {[catch {::GX::interactiveDocumentResourceAbort $writer} cleanup]} {append message "\nResult artifact cleanup also failed: $cleanup"}
        return -options $options $message
    }
    # Public control receipt contains no Supervisor path/command/owner capsule.
    # Its physical roots are recovered only from the native owner's locators.
    set stage [dict create format gxtxt.registered_fit_stage.v1 resource $resource expected_revision [dict get $state($key,registeredResultOwner) revision] \
        job_id [dict get $tracked job_id] submission_id [dict get $tracked submission_id]]
    return [dict create schema gxtxt.fit_preview_ref.v1 document_id $document generation [dict get $state($key,registeredResultOwner) generation] \
        source_curve_id $state($key,activeSource) source_sha256 [dict get $result registered_model_state source_sha256] \
        preview_sha256 [_numericStateDigest $result] accepted 0 stage [::GX::scientificRecipeEncode $stage]]
}
proc ::GX::DatasetCurveFit::registeredPreviewReference {documentId sourceId} {
    set doc [::GX::interactiveDocumentRead $documentId]
    if {[dict get $doc module_id] ne "viewer.dataset_curve_fit"} {error {Preview document belongs to another module}}
    foreach entry [dict get $doc payload workspace_sources] {
        if {[dict get $entry id] ne $sourceId} continue
        set saved [dict get $entry state];set result [dict get $saved preview_receipt]
        if {[dict get $result model] ne "registered"} {error {This source has no registered-model preview}}
        _validateStatisticsMetadata $result
        return [dict create schema gxtxt.fit_preview_ref.v1 document_id $documentId generation [dict get $doc generation] source_curve_id $sourceId source_sha256 [dict get $result registered_model_state source_sha256] preview_sha256 [_numericStateDigest $result] accepted [dict get $saved previewAccepted]]
    }
    error {Registered preview source is unavailable}
}
proc ::GX::DatasetCurveFit::registeredPreviewInfo {reference} {
    if {[dict get $reference schema] ne "gxtxt.fit_preview_ref.v1"} {error {Unsupported registered preview reference}}
    set doc [::GX::interactiveDocumentRead [dict get $reference document_id]]
    if {[dict get $doc generation] ne [dict get $reference generation]||[dict get $doc module_id] ne "viewer.dataset_curve_fit"} {error {Registered preview owner changed}}
    if {[dict exists $reference stage]} {
        # A finalized original preview remains consultable after its temporary
        # control artifact is no longer needed. This path never writes or ACKs.
        if {![catch {set canonical [registeredPreviewInfo [dict remove $reference stage]]}]} {return $canonical}
        return [_registeredStageInfo $reference $doc]
    }
    foreach entry [dict get $doc payload workspace_sources] {
        if {[dict get $entry id] ne [dict get $reference source_curve_id]} continue
        set saved [dict get $entry state];set result [dict get $saved preview_receipt]
        if {[_numericStateDigest $result] ne [dict get $reference preview_sha256]||[dict get $result registered_model_state source_sha256] ne [dict get $reference source_sha256]} {error {Registered preview content changed}}
        _validateStatisticsMetadata $result
        return [dict create reference $reference accepted [dict get $saved previewAccepted] preview $result]
    }
    error {Retained registered preview is unavailable}
}
proc ::GX::DatasetCurveFit::_registeredStageInfo {reference doc {with_provenance 0}} {
    set stage [::GX::scientificRecipeDataDecode [dict get $reference stage] gxtxt.registered_fit_stage.v1]
    if {[lsort [dict keys $stage]] ne [lsort {format resource expected_revision job_id submission_id}]} {error {Unsupported registered staged receipt}}
    set scope [::GX::scientificExecutionTrackedOwnerScope [dict get $doc id] dataset_curve_fit]
    set original [::GX::_scriptJobTrackedRegisteredResult $scope [dict get $stage submission_id] [dict get $stage job_id]]
    set actual [dict get $original result]
    if {[lsort [dict keys $actual]] ne [lsort [dict keys $reference]]} {error {Registered result receipt differs from its completed Job}}
    dict for {field value} $reference {if {[dict get $actual $field] ne $value} {error "Registered completed result changed $field"}}
    set resource [::GX::interactiveDocumentResourceInfo [dict get $stage resource]]
    if {[dict get $resource document_id] ne [dict get $doc id] || [dict get $resource owner_generation] ne [dict get $doc generation] || [dict get $resource metadata format] ne "gxtxt.registered_fit_result_typed.v1" || [dict get $resource size_bytes]>67108864} {error {Registered staged Resource owner/format/size differs}}
    if {[dict get $resource metadata source_job_id] ne [dict get $stage job_id] || [dict get $resource metadata inputs submission_id] ne [dict get $stage submission_id] || [dict get $resource metadata inputs preview_sha256] ne [dict get $reference preview_sha256]} {error {Registered staged Resource provenance differs}}
    set bytes [binary format a* {}]
    for {set offset 0} {$offset<[dict get $resource size_bytes]} {incr offset 1048576} {
        append bytes [::GX::interactiveDocumentResourceReadChunk $resource $offset [expr {min(1048576,[dict get $resource size_bytes]-$offset)}]]
    }
    set result [::GX::nativeWorkspaceShapeDecode {named fitter_result} [::GX::nativeWorkspaceValueDecode $bytes]]
    if {[_numericStateDigest $result] ne [dict get $reference preview_sha256] || [dict get $result registered_model_state source_sha256] ne [dict get $reference source_sha256] || [dict get $result registered_execution run_id] ne [dict get $stage job_id]} {error {Registered staged scientific result changed}}
    _validateStatisticsMetadata $result
    foreach dependency [::GX::interactiveDocumentResourceReferences $result [dict get $doc id]] {::GX::interactiveDocumentResourceInfo $dependency}
    set info [dict create reference $reference accepted 0 preview $result import_pending 1]
    set properties [lindex [::GX::nativeWorkspaceProperties [dict get $doc id]] 1]
    if {[dict exists $properties registered_fit_dispositions]} {
        set dispositions [lindex [dict get $properties registered_fit_dispositions] 1]
        if {[dict exists $dispositions [dict get $stage job_id]]} {
            set job [dict get $stage job_id]
            set disposition [::GX::nativeWorkspaceShapeDecode {record {status text reason text}} [dict get $dispositions $job]]
            if {[lsort [dict keys $disposition]] ne {reason status} || [dict get $disposition status] ne "retained_without_preview" || ![dict exists $properties registered_fit_artifacts]} {error {Registered result disposition is not a verified retained-artifact outcome}}
            set artifacts [lindex [dict get $properties registered_fit_artifacts] 1]
            if {![dict exists $artifacts $job] || ![_registeredResourceSame [::GX::nativeWorkspaceDecode [dict get $artifacts $job]] $resource]} {error {Registered result disposition lacks its matching authenticated owned artifact}}
            dict set info import_pending 0
            dict set info import_status [dict get $disposition status]
            dict set info import_reason [dict get $disposition reason]
            dict set info acknowledgment_pending [expr {![dict get $original handled]}]
        }
    }
    if {$with_provenance} {
        set json [dict get $original invocation payload_json]
        if {![regexp {^"([A-Za-z0-9+/]*={0,2})"$} $json -> encoded]} {error {Original registered recipe envelope is not canonical inert data}}
        set envelope [::GX::scientificRecipeDataDecode $encoded gxtxt.registered_fit_job.v1]
        dict set info captured_recipe [dict get $envelope recipe]
        dict set info original_handled [dict get $original handled]
    }
    return $info
}
proc ::GX::DatasetCurveFit::_registeredFinalize {reference} {
    if {![dict exists $reference stage]} {return $reference}
    ::GX::_nativeWorkspaceWriteAllowed
    ::GX::_nativeWorkspaceRequire
    set stage [::GX::scientificRecipeDataDecode [dict get $reference stage] gxtxt.registered_fit_stage.v1]
    set doc [::GX::interactiveDocumentRead [dict get $reference document_id]]
    if {[dict get $doc generation] ne [dict get $reference generation] || [dict get $doc module_id] ne "viewer.dataset_curve_fit"} {error {Registered finalization owner changed}}
    set scope [::GX::scientificExecutionTrackedOwnerScope [dict get $doc id] dataset_curve_fit]
    # Verify the actual COMPLETED original Job even on an idempotent retry.
    set info [_registeredStageInfo $reference $doc 1]
    if {![dict get $info original_handled] && ![dict exists $::GX::scriptJobRequests [dict get $stage submission_id] trusted_owner]} {
        set recovery [::GX::_scriptJobTrackedRecover $scope ::GX::_scriptJobTrackedMetadataNoop 0 1]
        set response [::GX::_scriptJobTrackedAwaitMetadata [dict get $recovery recovery_id]]
        if {![dict exists $::GX::scriptJobRequests [dict get $stage submission_id] trusted_owner]} {error "Original registered result owner recovery is unresolved: [::GX::datasetPublicationV2DictDefault $response error {No verified original owner receipt}]"}
    }
    set resource [dict get $stage resource]
    set properties [::GX::nativeWorkspaceProperties [dict get $doc id]]
    set values [lindex $properties 1]
    set job [dict get $stage job_id]
    set canonical [dict remove $reference stage]
    set same 0
    if {![catch {registeredPreviewInfo $canonical}] && [dict exists $values registered_fit_artifacts]} {
        set artifacts [lindex [dict get $values registered_fit_artifacts] 1]
        if {[dict exists $artifacts $job]} {
            set saved [::GX::nativeWorkspaceDecode [dict get $artifacts $job]]
            # CORE validates both references. The same owned content address
            # plus the actual Job/run/preview digest proves artifact identity;
            # native ordered History equality is deliberately not repurposed.
            set same [_registeredResourceSame $saved $resource]
        }
    }
    if {!$same} {
        if {[dict get $info original_handled]} {error {This registered output was already handled; its current Workspace has no matching Preview. No previous computation is silently reimported.}}
        set check [catch {
            if {[dict get $doc revision] ne [dict get $stage expected_revision]} {error {Registered result Workspace changed; its current draft will not be overwritten}}
            # Workspace CAS does not fence external canonical data. Reuse the
            # original source/covariance/companion and digitizer identity gates.
            # The original admitted Job already validated this captured recipe.
            # Revalidate its live scientific source, not a subsequently edited
            # Registry Script/declaration which is not the retained executable.
            set recipe [::GX::scientificRecipeDataDecode [dict get $info captured_recipe] gxtxt.fit_recipe.v1]
            _recipeValidateSource [dict get $recipe source]
            _registeredValidateDigitization [dict get $info preview]
            set payload [dict remove [dict get $doc payload] workspace_metadata];set sources [dict get $payload workspace_sources];set found 0
            for {set i 0} {$i<[llength $sources]} {incr i} {
                set entry [lindex $sources $i]
                if {[dict get $entry id] ne [dict get $reference source_curve_id]} continue
                dict set entry state preview_receipt [dict get $info preview]
                dict set entry state previewAccepted 0
                lset sources $i $entry;set found 1;break
            }
            if {!$found} {error {Registered result source is unavailable; staged output preserved}}
            dict set payload workspace_sources $sources
            set artifacts {}
            if {[dict exists $values registered_fit_artifacts]} {set artifacts [lindex [dict get $values registered_fit_artifacts] 1]}
            dict set artifacts $job [::GX::nativeWorkspaceEncode {resource {named resource_metadata}} $resource]
            dict set values registered_fit_artifacts [list object $artifacts]
            # Original CORE supports atomic state+properties CAS: the computed
            # preview and its typed Resource closure become durable together.
            ::GX::sessionWorkspaceUpdate [dict get $doc id] $payload $doc 0 [list object $values]
        } reason options]
        if {$check} {
            # Keep the genuine computed artifact and its dependencies without
            # replacing the current payload or claiming a successful Preview.
            if {[catch {_registeredRetainArtifact $doc $stage $resource $reason} secondary]} {
                append reason "\nComputed output remains protected by its original unhandled admission; artifact retention also failed: $secondary"
            } else {
                append reason "\nComputed output was retained as an owned artifact; no Preview was imported."
                if {[catch {::GX::_scriptJobTrackedAcknowledgeSync $scope [dict get $stage submission_id] $job} secondary]} {append reason "\nOriginal handling acknowledgment requires recovery: $secondary"}
            }
            return -options $options $reason
        }
    }
    set scope [::GX::scientificExecutionTrackedOwnerScope [dict get $doc id] dataset_curve_fit]
    if {![dict get $info original_handled]} {::GX::_scriptJobTrackedAcknowledgeSync $scope [dict get $stage submission_id] $job}
    return $canonical
}
proc ::GX::DatasetCurveFit::_registeredRetainArtifact {doc stage resource reason} {
    set id [dict get $doc id];set job [dict get $stage job_id]
    set values [lindex [::GX::nativeWorkspaceProperties $id] 1]
    set artifacts {};set dispositions {}
    if {[dict exists $values registered_fit_artifacts]} {set artifacts [lindex [dict get $values registered_fit_artifacts] 1]}
    if {[dict exists $values registered_fit_dispositions]} {set dispositions [lindex [dict get $values registered_fit_dispositions] 1]}
    if {[dict exists $artifacts $job] && [dict exists $dispositions $job]} {
        set saved [::GX::nativeWorkspaceDecode [dict get $dispositions $job]]
        if {[dict get $saved status] eq "retained_without_preview" && [dict get $saved reason] eq $reason && [_registeredResourceSame [::GX::nativeWorkspaceDecode [dict get $artifacts $job]] $resource]} {return}
    }
    dict set artifacts $job [::GX::nativeWorkspaceEncode {resource {named resource_metadata}} $resource]
    dict set dispositions $job [::GX::nativeWorkspaceEncode {record {status text reason text}} [dict create status retained_without_preview reason $reason]]
    dict set values registered_fit_artifacts [list object $artifacts]
    dict set values registered_fit_dispositions [list object $dispositions]
    ::GX::nativeWorkspaceSetProperties $doc [list object $values]
}
proc ::GX::DatasetCurveFit::_registeredResourceSame {first second} {
    # Resource validation stays with CORE; compare its stable content identity,
    # not Tcl dictionary spelling or the order-sensitive History value codec.
    foreach reference [list $first $second] {::GX::interactiveDocumentResourceInfo $reference}
    foreach field {document_id sha256 size_bytes} {
        if {[dict get $first $field] ne [dict get $second $field]} {return 0}
    }
    # CORE's optional-generation legacy Resource contract remains authoritative.
    # New stage references carry it explicitly; old valid digitizer references
    # are not rejected merely for omitting a field their owner made optional.
    if {[dict exists $first owner_generation] && [dict exists $second owner_generation] && [dict get $first owner_generation] ne [dict get $second owner_generation]} {return 0}
    return 1
}
proc ::GX::DatasetCurveFit::_registeredDigitizationPublicationSame {first second} {
    foreach field {schema dataset_id payload_sha256 point_count x_variable_id y_variable_id sigma_x_variable_id sigma_y_variable_id point_id_variable_id} {
        if {[dict get $first $field] ne [dict get $second $field]} {return 0}
    }
    foreach field {configuration points state values interpretation} {
        if {![_registeredResourceSame [dict get $first resources $field] [dict get $second resources $field]]} {return 0}
    }
    return 1
}
proc ::GX::DatasetCurveFit::_registeredValidateDigitization {result} {
    # Scientific metadata-only recalibration is not covered by a payload SHA.
    # The original digitizer owner validates its live scientific interpretation.
    if {[dict exists $result measurement_binding digitization]} {
        ::GX::modulePublicApiActivate viewer.curve_digitizer CURVE_DIGITIZER_COMPANION_API_v1
        set captured [dict get $result measurement_binding digitization]
        set current [::GX::CurveDigitizerCompanion::publicationUncertainty [dict get $result measurement_binding source_dataset_id]]
        if {$current eq {} || ![_registeredDigitizationPublicationSame [dict get $captured binding] [dict get $current binding]]} {error {Digitizer scientific uncertainty publication changed after registered computation; staged output preserved}}
    }
    if {[dict exists $result covariance_binding digitization]} {
        ::GX::modulePublicApiActivate viewer.curve_digitizer CURVE_DIGITIZER_COMPANION_API_v1
        set captured [dict get $result covariance_binding digitization]
        set current [::GX::CurveDigitizerCompanion::covariancePublication [dict get $result covariance_binding dataset_id]]
        if {$current eq {} || ![_registeredDigitizationPublicationSame [dict get $captured source] [dict get $current source]] || ![_registeredResourceSame [dict get $captured resource] [dict get $current resource]]} {error {Digitizer scientific covariance publication changed after registered computation; staged output preserved}}
        foreach field {schema axis variable_id} {if {[dict get $captured $field] ne [dict get $current $field]} {error "Digitizer covariance publication changed $field; staged output preserved"}}
    }
}
proc ::GX::DatasetCurveFit::_registeredRecoverDocument {doc} {
    set id [dict get $doc id]
    set scope [::GX::scientificExecutionTrackedOwnerScope $id dataset_curve_fit]
    if {[dict get [::GX::_nativeWorkspaceAdmissionOwnersGet $scope] revision]==0} {return $doc}
    set pending [::GX::_scriptJobTrackedRecover $scope ::GX::_scriptJobTrackedMetadataNoop 0 1]
    set response [::GX::_scriptJobTrackedAwaitMetadata [dict get $pending recovery_id]]
    if {[dict get $response ok]} {set result [dict get $response result]} elseif {[dict exists $response recovery_state] && [dict get $response recovery_state] eq "RECOVERY_REQUIRED"} {set result $response} else {error "Registered Workspace $id owner recovery is unresolved: $response"}
    if {[dict get $result has_more]} {error "Registered Workspace $id has additional original admissions requiring explicit recovery"}
    foreach row [dict get $result admissions] {
        if {[dict get $row admission_state] ne "ACCEPTED"} continue
        set status [dict get $row job_state]
        if {$status ni {COMPLETED FAILED CANCELLED INTERRUPTED}} {error "Registered Workspace $id has producer [dict get $row job_id] in state '$status'; editable open is unavailable until its original outcome is known"}
        if {[dict get $row handled]} continue
        if {$status eq "COMPLETED"} {
            set original [::GX::_scriptJobTrackedRegisteredResult $scope [dict get $row submission_id] [dict get $row job_id]]
            _registeredFinalize [dict get $original result]
        } else {
            # A durable terminal outcome is output provenance, not a Preview.
            # Preserve original Job logs/source and acknowledge only afterward.
            set metadata [::GX::nativeWorkspaceMetadata $id]
            set properties [lindex [::GX::nativeWorkspaceProperties $id] 1]
            dict set properties registered_fit_terminal_outcome [::GX::nativeWorkspaceEncode {record {job_id text submission_id text state text}} \
                [dict create job_id [dict get $row job_id] submission_id [dict get $row submission_id] state $status]]
            ::GX::nativeWorkspaceSetProperties $metadata [list object $properties]
            ::GX::_scriptJobTrackedAcknowledgeSync $scope [dict get $row submission_id] [dict get $row job_id]
        }
    }
    return [::GX::interactiveDocumentRead $id]
}
proc ::GX::DatasetCurveFit::registeredAccept {reference {name {}}} {
    variable state
    set reference [_registeredFinalize $reference]
    set info [registeredPreviewInfo $reference]
    if {[dict get $info accepted]} {error {Registered preview was already accepted}}
    set doc [::GX::interactiveDocumentRead [dict get $reference document_id]]
    set key [new]
    try {
        set state($key,documentId) [dict get $doc id]
        _applyPayload $key [dict get $doc payload]
        activateSource $key [dict get $reference source_curve_id]
        set state($key,recipePointMask) [dict get $info preview selection_descriptor]
        accept $key $name;_saveState $key
        set record [lindex $state($key,records) end]
        return [resultReference [dict get $doc id] [dict get $record fit_curve_id]]
    } finally {close $key}
}
proc ::GX::DatasetCurveFit::_validateRegisteredModelState {result} {
    if {[dict get $result model] ne "registered"} return
    set model [dict get $result registered_model_state]
    if {[dict exists $model callback]||[dict get $model kind] ne "registered_callback"||[_numericStateDigest $model] ne [dict get $result registered_model_state_sha256]} {error {Retained registered model state changed}}
    set registered [dict get $result options registered_model]
    if {[dict exists $result registered_execution]} {
        foreach field {reference callable_id source_sha256 declaration_sha256 revision language entrypoint} {
            if {[dict get $result registered_execution $field] ne [dict get $registered $field]} {error "Retained registered invocation changed $field"}
        }
    }
    if {[dict get $model source_sha256] ne [dict get $registered source_sha256]||[dict get $model binding_sha256] ne [dict get $registered declaration_sha256]} {error {Registered executable or declaration identity changed}}
    set resource [::GX::interactiveDocumentResourceInfo [dict get $result registered_source_resource]]
    if {[dict exists $result registered_project_snapshot]} {
        set snapshot [_registeredProjectValidate [dict get $result registered_project_snapshot]]
        if {[dict get $snapshot project_sha256] ne [dict get $model source_sha256]||[dict get $snapshot language] ne [dict get $registered language]} {error {Retained registered Project identity changed}}
        set entry [::GX::interactiveDocumentResourceInfo [dict get $snapshot files [dict get $snapshot entrypoint]]]
        foreach field {sha256 document_id owner_generation} {
            if {[dict get $entry $field] ne [dict get $resource $field]} {error {Retained registered Project entrypoint resource changed}}
        }
    } elseif {[dict get $resource sha256] ne [dict get $model source_sha256]||[dict get $resource metadata format] ne "gxtxt.registered_model_source_utf8_v1"} {error {Retained registered executable bytes changed}}
    set definition [_registeredDefinition [dict get $registered definition]]
    set parameters [dict get $result statistical_results training parameters]
    if {[dict exists $result statistical_results training solver diagnostics]} {
        set receipt [dict get $result statistical_results training solver diagnostics]
        if {[dict get $receipt schema] ne "gxtxt.callback_solver_receipt.v1"} {error {Registered model requires its callback solver receipt}}
        set expectedSolver [expr {[dict get $receipt method] eq "least_squares"?"scipy.optimize.least_squares":"fixed_evaluation"}]
        if {[dict get $model solver] ne $expectedSolver||[dict get $model converged]!=[dict get $receipt converged]||[dict get $model iterations]!=[dict get $receipt iterations]||[dict get $model function_evaluations]!=[dict get $receipt function_evaluations]} {error {Registered retained solver state differs from the CORE receipt}}
        foreach field {initial_parameters lower_bounds upper_bounds fixed_mask} {
            if {[llength [dict get $model $field]]!=[llength $parameters]} {error {Registered retained solver parameter length changed}}
            foreach actual [dict get $model $field] expected [dict get $receipt $field] {if {$actual!=$expected} {error "Registered retained $field differs from its CORE receipt"}}
        }
        set policy [_registeredSolverOptions $definition [dict get $result options]]
        foreach {field target} {solver requested_solver method strategy max_function_evaluations max_function_evaluations function_tolerance function_tolerance gradient_tolerance gradient_tolerance parameter_tolerance parameter_tolerance} {
            set actual [dict get $policy $field];set expected [dict get $receipt $target]
            if {$field in {solver method}} {if {$actual ne $expected} {error "Registered requested $field differs from its CORE receipt"}} elseif {$actual!=$expected} {error "Registered requested $field differs from its CORE receipt"}
        }
        set scales [dict get $policy parameter_scales];if {$scales eq {}} {set scales [lrepeat [llength $parameters] 1]}
        foreach actual $scales expected [dict get $receipt parameter_scales] {if {$actual!=$expected} {error {Registered physical parameter scales differ from their CORE receipt}}}
    }
    if {[llength $parameters]!=[llength [dict get $definition parameter_ids]]} {error {Registered parameter count changed}}
    set count [llength $parameters]
    set declaredMask [::GX::datasetPublicationV2DictDefault $definition fixed_mask [lrepeat $count 0]]
    set retainedMask [::GX::datasetPublicationV2DictDefault $model fixed_mask [lrepeat $count 0]]
    if {[llength $retainedMask]!=$count} {error {Retained fixed mask differs from canonical parameter order}}
    foreach declared $declaredMask retained $retainedMask lo [dict get $definition lower_bounds] hi [dict get $definition upper_bounds] parameter $parameters initial [dict get $model initial_parameters] {
        set expected [expr {$declared||$lo==$hi}]
        if {$retained ni {0 1 0.0 1.0}||$retained!=$expected||([dict get $parameter role] eq "fixed")!=$expected} {error {Retained parameter fixed role differs from its registered declaration}}
        if {$expected&&[dict get $parameter value]!=$initial} {error {Retained fixed parameter differs from its selected initial value}}
    }
    foreach parameter $parameters id [dict get $definition parameter_ids] unit [dict get $definition parameter_units] value [dict get $model parameters] {
        if {[dict get $parameter id] ne $id||[dict get $parameter unit] ne $unit||[dict get $parameter value]!=$value} {error {Registered canonical parameter order, unit or value changed}}
    }
}
