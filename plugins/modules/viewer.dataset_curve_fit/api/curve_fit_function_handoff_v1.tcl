# SPDX-License-Identifier: GPL-3.0-or-later
# Read a committed Curve Fitter result for the Mathematics Function publisher.
# The original Numeric model, Workspace, source, and Statistics owners retain
# their respective authorities. No expression evaluation or fitting occurs here.
proc ::GX::DatasetCurveFit::_functionStateNumber {node label} {
    if {[lindex $node 0] ni {real int}} {error "$label must be a JSON number"}
    return [_finite [lindex $node 1] $label]
}
proc ::GX::DatasetCurveFit::_functionStateVector {fields key count} {
    lassign [dict get $fields $key] kind values
    if {$kind ne {array} || [llength $values] != $count} {error "Invalid Numeric polynomial $key length"}
    set result {}
    foreach value $values {lappend result [_functionStateNumber $value $key]}
    return $result
}
proc ::GX::DatasetCurveFit::_requirePolynomialFunctionModel {model} {
    if {$model ni {linear polynomial}} {
        return -code error -errorcode {GX CURVE_FIT FUNCTION MODEL_UNSUPPORTED} \
            [format {The accepted fit uses the %s model. Function Dataset publication supports linear and polynomial fits.} $model]
    }
}
proc ::GX::DatasetCurveFit::functionProviderForModel {model} {
    switch -- $model {
        pchip {return function.accepted_pchip_v1}
        exponential {return function.accepted_exponential_v1}
        registered {return function.accepted_callback_descriptor_v1}
        linear - polynomial {return function.accepted_polynomial_v1}
        default {
            return -code error -errorcode {GX CURVE_FIT FUNCTION MODEL_UNSUPPORTED} \
                [format {The accepted fit uses the %s model. Function Dataset publication supports linear, polynomial, exponential and PCHIP fits, and read-only descriptors for unavailable registered callbacks.} $model]
        }
    }
}
proc ::GX::DatasetCurveFit::_functionOriginalJson {record p session} {
    set name [dict get $record model]
    if {[dict exists $p model_state_resource]} {
        set resource [dict get $p model_state_resource]
        set size [dict get $resource size_bytes]
        if {$size<1 || $size>2097152 || [dict get $resource metadata format] ne {gxtxt.numeric_curve_model_json_v1} ||
            [dict get $resource metadata encoding] ne {utf-8} || [dict get $resource metadata model] ne $name} {
            error {Unsupported retained model JSON resource}
        }
        set reader [::GX::interactiveDocumentResourceOpenReader $resource]
        set bytes {}
        try {
            while {1} {
                set page [::GX::interactiveDocumentResourceNext $reader 65536]
                append bytes [dict get $page bytes]
                if {[dict get $page eof]} break
            }
        } finally {::GX::interactiveDocumentResourceCloseReader $reader}
        set json [encoding convertfrom utf-8 $bytes]
        if {[encoding convertto utf-8 $json] ne $bytes} {error {Invalid UTF-8 in Numeric model state}}
    } else {set json [dict get $p model_state_json]}
    if {[string length [encoding convertto utf-8 $json]] != [dict get $p model_state_bytes]} {error {Incorrect Numeric model JSON byte count}}
    foreach owner [list $record $p] {
        if {[dict exists $owner model_state_json] && [dict get $owner model_state_json] ni [list {} $json]} {error {Conflicting accepted Numeric model states}}
    }
    set hash [::GX::datasetStorageSha256Text $session $json]
    if {[info exists resource] && $hash ne [dict get $resource sha256]} {error {Invalid retained Numeric model digest}}
    return [list $json $hash]
}
proc ::GX::DatasetCurveFit::_functionPchipState {record p session} {
    set training [dict get $p statistical_results training]
    if {[dict get $p model] ne {pchip} || [dict exists $p numeric_model_state] ||
        [dict get $p parameter_count] != 0 || [dict get $training model owner] ne {math.numeric} ||
        [dict get $training model id] ne {math.numeric.pchip} ||
        [dict get $p recipe_producers math.numeric] eq {} || [dict get $p recipe_producers viewer.dataset_curve_fit] eq {}} {
        error {The accepted PCHIP lacks its original Numeric model and recorded producer versions}
    }
    lassign [_functionOriginalJson $record $p $session] json hash
    return [::GX::nativeWorkspaceEncode {record {name text state_json text state_sha256 text delta_u real delta_v real}} \
        [dict create name pchip state_json $json state_sha256 $hash \
            delta_u [_finite [dict get $p translation u delta] {Predictor translation}] \
            delta_v [_finite [dict get $p translation v delta] {Response translation}]]]
}
proc ::GX::DatasetCurveFit::_functionExponentialState {p session} {
    set state [dict get $p numeric_model_state]
    set statistics [dict get $p statistical_results training]
    set ids {amplitude rate offset}
    if {[dict get $p model] ne {exponential} || [dict get $p parameter_count] != 3 ||
        [dict get $statistics model owner] ne {math.numeric} ||
        [dict get $statistics model id] ne {math.numeric.exponential} ||
        [dict get $p recipe_producers math.numeric] eq {} ||
        [dict get $p recipe_producers viewer.dataset_curve_fit] eq {} ||
        [_numericStateDigest $state] ne [dict get $p numeric_model_state_sha256] ||
        [dict get $state kind] ne {exponential} || [dict get $state parameter_ids] ne $ids ||
        [dict get $state predictor_ids] ne {x} ||
        [dict get $state expression] ne {amplitude*exp(rate*x)+offset}} {
        error {The accepted exponential lacks its original verified Numeric model and producer versions}
    }
    set retained [_queryNumbers [dict get $state parameters] 3 {Original exponential coefficients}]
    set reported [_queryNumbers [split [dict get $p parameters] ,] 3 {Reported exponential coefficients}]
    set estimates {}
    foreach row [dict get $statistics parameters] {
        dict set estimates [dict get $row id] [dict get $row value]
    }
    if {[llength $retained] != 3 || [llength $reported] != 3 || [dict size $estimates] != 3} {
        error {Accepted exponential coefficient counts disagree}
    }
    foreach id $ids value $retained report $reported {
        if {$value != $report || $value != [dict get $estimates $id]} {error "Original exponential coefficient differs for $id"}
    }
    # Preserve the original complete owned state as well as the argument
    # projection used by the existing Fitter retained query.
    set retainedState [dict create numeric_model_state $state numeric_model_types [dict get $p numeric_model_types]]
    set typed [dict get [lindex [nativeResultEncode $retainedState] 1] numeric_model_state]
    set json [::GX::nativeWorkspaceJsonEncode $typed]
    set query {}
    foreach key {kind expression parameter_ids predictor_ids source_sha256 binding_sha256 parameters} {
        dict set query $key [dict get $state $key]
    }
    set shape {record {kind text expression {array text} parameter_ids {array text} predictor_ids {array text}
        source_sha256 text binding_sha256 text parameters {array real}}}
    set queryJson [::GX::nativeWorkspaceJsonEncode [::GX::nativeWorkspaceEncode $shape $query]]
    return [::GX::nativeWorkspaceEncode {record {name text state_json text state_sha256 text original_state_sha256 text
        query_json text delta_u real delta_v real}} [dict create name exponential state_json $json \
        state_sha256 [::GX::datasetStorageSha256Text $session $json] original_state_sha256 [dict get $p numeric_model_state_sha256] \
        query_json $queryJson delta_u [_finite [dict get $p translation u delta] {Predictor translation}] \
        delta_v [_finite [dict get $p translation v delta] {Response translation}]]]
}
proc ::GX::DatasetCurveFit::_functionRegisteredState {p session} {
    _validateRegisteredModelState $p
    set pin {}
    set captured [dict get $p options registered_model]
    foreach key {reference callable_id source_sha256 declaration_sha256 revision language version entrypoint contract} {
        dict set pin $key [dict get $captured $key]
    }
    # A failed read whose cause is uncertain does not prove a missing provider.
    if {[catch {::GX::scriptRegistryCallableDescribe [dict get $pin reference] [dict get $pin callable_id] $session} current options]} {
        if {$current ne {Registered callable is unavailable in this script revision} &&
            ![string match {Registered script * not found*} $current]} {return -options $options $current}
        set reason $current
    } else {
        set reason {}
        foreach {key value} $pin {
            if {[dict get $current $key] ne $value} {set reason {The current registration differs from the exact pinned callback revision};break}
        }
        if {$reason eq {}} {
            return -code error -errorcode {GX CURVE_FIT FUNCTION CALLBACK_AVAILABLE} \
                {The pinned callback is available in Curve Fitter. Its canonical Function descriptor is offered only when that registration is unavailable.}
        }
    }
    set state [dict get $p registered_model_state]
    set typed [::GX::nativeWorkspaceEncode {named fitter_registered_state} $state]
    set json [::GX::nativeWorkspaceJsonEncode $typed]
    return [::GX::nativeWorkspaceEncode {record {name text state_json text state_sha256 text original_state_sha256 text
        dependency {record {reference text callable_id text source_sha256 text declaration_sha256 text revision int
        language text version text entrypoint text contract text}} unavailable_reason text delta_u real delta_v real}} \
        [dict create name registered state_json $json state_sha256 [::GX::datasetStorageSha256Text $session $json] \
        original_state_sha256 [dict get $p registered_model_state_sha256] dependency $pin unavailable_reason $reason \
        delta_u [_finite [dict get $p translation u delta] {Predictor translation}] \
        delta_v [_finite [dict get $p translation v delta] {Response translation}]]]
}
proc ::GX::DatasetCurveFit::_functionPolynomialState {record p basis session} {
    set name [dict get $record model]
    if {$name ne [dict get $p model] || [dict exists $p numeric_model_state]} {
        error {A retained linear or polynomial Numeric polynomial_export state is required}
    }
    set count [dict get $p parameter_count]
    if {![string is integer -strict $count] || $count<2 || $count>13 ||
        ($name eq {linear} && $count!=2) || ($name eq {polynomial} && $count!=[dict get $p degree]+1)} {
        error {Polynomial coefficients disagree with the accepted Fitter degree}
    }
    lassign [_functionOriginalJson $record $p $session] json hash
    lassign [::GX::nativeWorkspaceJsonDecode $json] kind fields
    if {$kind ne {object} || [lrange [dict get $fields kind] 0 1] ne {text polynomial_export}} {error {Unsupported original Numeric polynomial state}}
    set keys [lsort [dict keys $fields]]
    set coefficients [_functionStateVector $fields coefficients $count]
    set training [dict get $p statistical_results training]
    if {[dict get $training model owner] ne {math.numeric} || [dict get $training model id] ne "math.numeric.$name" ||
        [dict get $p recipe_producers math.numeric] eq {} || [dict get $p recipe_producers viewer.dataset_curve_fit] eq {}} {
        error {The accepted polynomial lacks its matching Numeric model and recorded producer versions}
    }
    # The linear solver reports intercept first in Statistics and slope first
    # in the Numeric state. Match by original parameter ID in the recorded basis.
    set parameterOrder [dict get $basis top_level_parameter_order]
    set reported [_queryNumbers [split [dict get $p parameters] ,] $count {Reported polynomial coefficients}]
    set estimates {}
    foreach parameter [dict get $training parameters] {
        dict set estimates [dict get $parameter id] [dict get $parameter value]
    }
    if {[llength $reported]!=$count || [llength $parameterOrder]!=$count || [dict size $estimates]!=$count} {
        error {The accepted polynomial parameter counts disagree}
    }
    foreach id $parameterOrder coefficient $coefficients value $reported {
        if {$coefficient!=$value || $coefficient!=[dict get $estimates $id]} {
            error "Original Numeric coefficient differs from the recorded estimate for $id"
        }
    }
    set model [dict create name $name kind polynomial_export degree [expr {$count-1}] coefficient_order descending \
        coefficients $coefficients state_json $json state_sha256 $hash \
        delta_u [_finite [dict get $p translation u delta] {Predictor translation}] delta_v [_finite [dict get $p translation v delta] {Response translation}]]
    if {$keys eq {coefficients kind}} {
        dict set model normalization_source unscaled_numeric_state
        foreach key {scaled_coefficients x_center x_scale} {dict set model $key [list null {}]}
    } elseif {$keys eq {coefficients kind scaled_coefficients x_center x_scale}} {
        set scaled [_functionStateVector $fields scaled_coefficients $count]
        set center [_functionStateNumber [dict get $fields x_center] x_center]
        set scale [_functionStateNumber [dict get $fields x_scale] x_scale]
        if {$scale<=0} {error {Numeric predictor normalization requires a positive scale}}
        dict set model normalization_source retained_numeric_state
        dict set model scaled_coefficients [::GX::nativeWorkspaceEncode {array real} $scaled]
        dict set model x_center [list real $center]
        dict set model x_scale [list real $scale]
    } else {error {Unrecognized fields in the original Numeric polynomial JSON}}
    return [::GX::nativeWorkspaceEncode {record {name text kind text degree int coefficient_order text coefficients {array real}
        state_json text state_sha256 text delta_u real delta_v real normalization_source text scaled_coefficients typed x_center typed x_scale typed}} $model]
}

# Project an authenticated managed Reference into inert evidence. Its digest
# and original ownership describe the source bytes; the Function does not gain
# a Workspace Resource or the capability to read it by transporting this JSON.
proc ::GX::DatasetCurveFit::_functionEvidenceNode {node} {
    lassign $node kind value
    switch -- $kind {
        resource {
            ::GX::interactiveDocumentResourceInfo [::GX::nativeWorkspaceScientificDecode $node]
            dict set value evidence_kind [list text verified_workspace_resource_receipt]
            return [list object $value]
        }
        object {
            set result {};dict for {key child} $value {dict set result $key [_functionEvidenceNode $child]}
            return [list object $result]
        }
        array {
            set result {};foreach child $value {lappend result [_functionEvidenceNode $child]}
            return [list array $result]
        }
        default {return $node}
    }
}
proc ::GX::DatasetCurveFit::_functionSourceAndAxes {p session} {
    if {[dict get $p source_kind] ne {dataset} || [llength [dict get $p source_scientific_fingerprints]]!=1} {
        error {A single accepted canonical source Dataset is required}
    }
    foreach key {source_transform_manifest baseline_correction baseline_lineage smoothing_lineage logarithm_lineage} {
        if {[dict exists $p $key] && [dict get $p $key] ne {}} {error {Transformed source coordinates require a separate Function representation}}
    }
    set dataset [dict get $p source_dataset_id]
    set identity [lindex [dict get $p source_scientific_fingerprints] 0]
    set snapshot [dict get $p preprocessing source]
    if {[dict get $identity dataset_id] ne $dataset || [dict get $identity sha256] ne [dict get $p source_sha256] ||
        [dict get $snapshot source_kind] ne {dataset} || [dict get $snapshot source_id] ne [dict get $p source_curve_source_id] ||
        [dict get $snapshot request dataset_id] ne $dataset || [dict get $snapshot source_identities] ne [list $identity]} {
        error {Accepted Curve Source and Fitter Dataset identities differ}
    }
    # The existing Fitter validator also authenticates any separate covariance
    # Dataset belonging to the retained statistical model.
    _recipeValidateSource $p
    if {[dict exists $snapshot batch_context] && ![dict get [::GX::curveSourceValidateSnapshot $session $snapshot] valid]} {
        error {Accepted Curve Source batch context changed}
    }
    set orientation [dict get $p orientation]
    if {$orientation ni {y_of_x x_of_y} || [dict get $p parametric]} {error {Cartesian Y=f(X) or X=f(Y) is required}}
    lassign [expr {$orientation eq {y_of_x} ? {x y} : {y x}}] independent response
    set axes {};set variables [dict get $snapshot variables]
    if {[llength $variables]!=2} {error {Accepted Curve Source must identify two Variables}}
    foreach axis {x y} original $variables {
        set descriptor [dict get $p source_axes $axis]
        set id [dict get $p source_${axis}_variable_id]
        set mapping [expr {$axis eq $independent ? {u} : {v}}]
        set unit [dict get $descriptor unit]
        if {$id ne [dict get $descriptor variable_id] || $id ne [dict get $snapshot request ${axis}_variable_id] ||
            $id ne [dict get $original variable_id] || $unit ne [dict get $original unit] ||
            $axis ne [dict get $p translation $mapping physical_axis] || $id ne [dict get $p translation $mapping variable_id] ||
            $unit ne [dict get $p translation $mapping unit] || [dict get $descriptor rank]!=1 || ![dict get $descriptor enabled] || [dict get $descriptor dtype] eq {string}} {
            error "Accepted $axis Variable, physical unit or translation differs from its Curve Source"
        }
        dict set axes $axis [dict create variable_id $id name [dict get $descriptor canonical] unit $unit descriptor $descriptor]
        dict set identity ${axis}_variable_id $id
    }
    dict set axes independent_axis $independent
    dict set axes response_axis $response
    set revision [::GX::datasetRevisionToken $dataset $session]
    dict set identity revision_sha256 [::GX::datasetStorageSha256Text $session $revision]
    dict set identity portable_revision [::GX::datasetRevisionPortableToken $dataset $session]
    dict set identity revision_scope verified_at_handoff
    set axisShape {record {variable_id text name text unit text descriptor {map text}}}
    return [dict create source [::GX::nativeWorkspaceEncode {map text} $identity] \
        axes [::GX::nativeWorkspaceEncode [list record [dict create x $axisShape y $axisShape independent_axis text response_axis text]] $axes]]
}
proc ::GX::DatasetCurveFit::resultPolynomialFunctionHandoff {reference} {
    return [_resultFunctionHandoff $reference polynomial]
}
proc ::GX::DatasetCurveFit::resultPchipFunctionHandoff {reference} {
    return [_resultFunctionHandoff $reference pchip]
}
proc ::GX::DatasetCurveFit::resultExponentialFunctionHandoff {reference} {
    return [_resultFunctionHandoff $reference exponential]
}
proc ::GX::DatasetCurveFit::resultCallbackFunctionHandoff {reference} {
    return [_resultFunctionHandoff $reference registered]
}
proc ::GX::DatasetCurveFit::_resultFunctionHandoff {reference profile} {
    if {[lsort [dict keys $reference]] ne {document_id fit_curve_id generation provenance_sha256 schema}} {error {The exact committed fit reference is required}}
    set session [::GX::sessionInspectionCurrentSession]
    if {![::GX::datasetAuthorityActive $session]} {
        return [::GX::datasetAuthorityTransaction $session ::GX::DatasetCurveFit::_resultFunctionHandoff $reference $profile]
    }
    set token [::GX::interactiveDocumentSessionToken]
    set canonical {}
    foreach key {schema document_id generation fit_curve_id provenance_sha256} {dict set canonical $key [dict get $reference $key]}
    set reference $canonical
    set rec [_recipeResultRecord $reference];set p [dict get $rec provenance]
    if {$profile eq {polynomial}} {
        _requirePolynomialFunctionModel [dict get $rec model]
    } elseif {$profile ni {pchip exponential registered} || [dict get $rec model] ne $profile} {
        error {The selected committed fit differs from the requested Function provider}
    }
    _requireConvergedNativeFit $p
    if {[dict get $p training_domain_basis] ne {exact_eligible_observations} ||
        [dict get $p translation source_dataset_id] ne [dict get $p source_dataset_id] || [_outputDomainInfo $p] eq {}} {
        error {Accepted translation and training-domain evidence is required}
    }
    set basis [_coefficientBasisInfo $p]
    if {$profile eq {polynomial}} {
        if {$basis eq {} || [dict get $basis status] ne {value}} {error {Accepted coefficient basis is required}}
        set model [_functionPolynomialState $rec $p $basis $session]
    } elseif {$profile eq {pchip}} {
        set model [_functionPchipState $rec $p $session]
    } elseif {$profile eq {exponential}} {
        set model [_functionExponentialState $p $session]
    } else {
        set model [_functionRegisteredState $p $session]
    }
    set result [_functionSourceAndAxes $p $session]
    set training [_queryNumbers [split [dict get $p training_domain] ,] 2 {Training domain}]
    if {[llength $training]!=2 || [lindex $training 0]>=[lindex $training 1]} {error {Invalid retained training envelope}}
    set evaluation [_queryNumbers [split [dict get $p export_domain] ,] 2 {Original model export domain}]
    if {[llength $evaluation]!=2 || [lindex $evaluation 0]>=[lindex $evaluation 1]} {error {Invalid retained model export domain}}
    set evidence {}
    foreach field {coefficient_basis preprocessing options model_input_policy translation observation_binding model_selection selection_descriptor
        prediction_plan prediction_display_note statistical_aliases recipe_producers producer_framework_version physical_formula output_domain
        export_domain training_domain_basis parameters model_state_storage parameter_count scope residual_convention r2_convention
        measurement_binding measurement_selection covariance_binding template_binding region_selection} {
        if {[dict exists $p $field]} {dict set evidence $field [dict get $p $field]}
    }
    if {$profile eq {polynomial}} {dict set evidence coefficient_basis $basis}
    foreach field [dict keys $p *_resource] {
        if {[string match preview_* $field]} continue
        if {![::GX::_documentResourceDisposable [dict get $p $field metadata]]} {dict set resources $field [dict get $p $field]}
    }
    set encoded [lindex [_functionEvidenceNode [nativeResultEncode $evidence]] 1]
    if {[info exists resources]} {dict set encoded resources [_functionEvidenceNode [nativeResultEncode $resources]]}
    set producer [dict create module_id viewer.dataset_curve_fit version [dict get $p recipe_producers viewer.dataset_curve_fit] \
        workspace_id [dict get $reference document_id] generation [dict get $reference generation] fit_curve_id [dict get $reference fit_curve_id] \
        provenance_sha256 [dict get $reference provenance_sha256] accepted_name [dict get $rec label]]
    dict set result schema [list text gxtxt.curve_fit.${profile}_function_handoff.v1]
    dict set result reference [::GX::nativeWorkspaceEncode {named fitter_result_reference} $reference]
    dict set result producer [::GX::nativeWorkspaceEncode {map text} $producer]
    dict set result orientation [list text [dict get $p orientation]]
    dict set result model $model
    dict set result training_domain [::GX::nativeWorkspaceEncode {array real} $training]
    dict set result evaluation_domain [::GX::nativeWorkspaceEncode {array real} $evaluation]
    if {[dict exists $p covariance_binding]} {
        set covarianceId [dict get $p covariance_binding dataset_id]
        dict set encoded covariance_dataset_portable_revision [list text [::GX::datasetRevisionPortableToken $covarianceId $session]]
    }
    dict set encoded evaluation_domain_basis [list text accepted_model_export_domain]
    if {$profile eq {registered}} {
        dict set encoded extrapolation [list text {The missing registered callback has no evaluation capability.}]
    } elseif {$profile eq {pchip}} {
        dict set encoded extrapolation [list text {The original Numeric PCHIP model refuses extrapolation.}]
    } else {
        dict set encoded extrapolation [list text {Evaluation inside the original export domain and outside the closed training envelope is extrapolation.}]
    }
    dict set result statistics [_functionEvidenceNode [::GX::nativeWorkspaceEncode {map {named statistical_result}} [dict get $p statistical_results]]]
    dict set result evidence [list object $encoded]
    if {[::GX::interactiveDocumentSessionToken] ne $token ||
        [resultReference [dict get $reference document_id] [dict get $reference fit_curve_id]] ne $reference} {
        error {The accepted fit or Session changed during Function handoff}
    }
    return [::GX::nativeWorkspaceJsonEncode [list object $result]]
}
