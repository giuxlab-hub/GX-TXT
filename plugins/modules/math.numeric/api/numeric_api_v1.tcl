# GX-TXT math.numeric protected CORE numerical service API v1
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Public, versioned API hosted by the bundled CORE math.numeric package.
# Consumers discover this entrypoint through math.numeric/module.ini and must
# not depend on runtime implementation files.

namespace eval ::GX::NumericAPIv1 {
    variable apiVersion 1
    variable moduleId math.numeric
    variable lastResultTypes [dict create]
    variable lastResultCellShapes [dict create]
    variable lastResultArrayShapes [dict create]
    variable operationCatalogCache [dict create]
    variable foundationCatalogCache [dict create]
}
source [file normalize [file join [file dirname [info script]] .. .. .. .. core tcl scientific_provider_transport_v1.tcl]]

proc ::GX::NumericAPIv1::_error {message} {
    return -code error "math.numeric API v1: $message"
}

proc ::GX::NumericAPIv1::_requireFramework {} {
    foreach cmd {::GX::moduleField ::GX::parseIni ::GX::descriptorValue ::GX::splitList} {
        if {![llength [info commands $cmd]]} {_error "required GX-TXT public service is unavailable: $cmd"}
    }
    variable moduleId
    if {[::GX::moduleField $moduleId descriptor ""] eq ""} {_error "module $moduleId is not discovered"}
}

proc ::GX::NumericAPIv1::_descriptorPath {} {
    variable moduleId
    _requireFramework
    set p [::GX::moduleField $moduleId descriptor ""]
    if {$p eq "" || ![file isfile $p]} {_error "module descriptor is unavailable"}
    return $p
}
proc ::GX::NumericAPIv1::_descriptor {} {return [::GX::parseIni [_descriptorPath]]}
# Script Bridge source boundary: Actual owner returns only descriptor capability names; exact list is safe discovery. Use original owner, not generic describe alias.
proc ::GX::NumericAPIv1::capabilities {} {
    set d [_descriptor]
    return [::GX::splitList [::GX::descriptorValue $d public_api.NUMERIC_API_v1 capabilities ""]]
}
proc ::GX::NumericAPIv1::supports {capability} {expr {[lsearch -exact [capabilities] $capability] >= 0}}
# Script Bridge source boundary: Actual owner applies supports to a supplied capability string and returns1 or its canonical error; safe explicit precondition with no callback/path authority.
proc ::GX::NumericAPIv1::requireCapability {capability} {if {![supports $capability]} {_error "capability '$capability' is not supported"}; return 1}
proc ::GX::NumericAPIv1::apiInfo {} {
    variable apiVersion; variable moduleId; _requireFramework
    return [dict create api_name NUMERIC_API_v1 api_version $apiVersion module_id $moduleId \
        module_version [::GX::moduleField $moduleId version ""] octave_available [octaveAvailable] \
        capabilities [capabilities] \
        dataset_expression_methods {expressionDataset expressionDatasetCaptured} \
        dataset_pointwise_methods {interpolateDatasetCaptured complexDatasetCaptured} \
        captured_array_owner MANAGED_RESOURCE_API_v1 \
        octave_callback_operations {nonlinear_fit dataset_nonlinear_fit root_find minimize_1d minimize}]
}
proc ::GX::NumericAPIv1::_operationCatalog {} {
    variable operationCatalogCache
    if {[dict size $operationCatalogCache]} {return $operationCatalogCache}
    set path [file join [file dirname [_descriptorPath]] api operations_v1.tsv]
    if {![file isfile $path]} {_error "operation catalog is unavailable"}
    set fd [open $path r]; fconfigure $fd -encoding utf-8
    set catalog [dict create]; set lineNumber 0
    try {
        while {[gets $fd line] >= 0} {
            incr lineNumber
            if {[string trim $line] eq "" || [string index $line 0] eq "#"} continue
            set fields [split $line |]
            if {[llength $fields] != 17} {_error "invalid operation catalog record at line $lineNumber"}
            lassign $fields ids expression category bindings arity arguments kinds shape broadcast options resultKind resultShape nonfinite unit summary capability flags
            if {![regexp {^([0-9]+)(?:\.\.([0-9]+))?$} $arity unused minArity maxArity]} {_error "invalid operation arity at line $lineNumber"}
            if {$maxArity eq ""} {set maxArity $minArity}
            set optionSpecs [dict create]
            if {$options ne "none"} {
                foreach spec [split $options {;}] {
                    if {![regexp {^([^=]+)=(.*)$} $spec unused key values]} {_error "invalid option metadata at line $lineNumber"}
                    dict set optionSpecs $key [split $values ,]
                }
            }
            foreach id [split $ids ,] {
                if {[dict exists $catalog $id]} {_error "duplicate operation ID '$id'"}
                set name $expression
                if {$name eq "auto"} {set name [lindex [split $id .] end]}
                if {$name eq "none"} {set name ""}
                set flagList [split $flags ,]; set resultField values; set optionArgument ""
                foreach flag $flagList {
                    if {[string match {result=*} $flag]} {set resultField [string range $flag 7 end]}
                    if {[string match {option_arg=*} $flag]} {set optionArgument [string range $flag 11 end]}
                }
                dict set catalog $id [dict create \
                    id $id expression_name $name category $category \
                    bindings [split $bindings ,] arity_min $minArity arity_max $maxArity \
                    arguments [split $arguments ,] accepted_kinds [split $kinds ,] \
                    shape_semantics $shape broadcast_semantics $broadcast \
                    options $optionSpecs result_kind $resultKind result_shape $resultShape \
                    nonfinite_policies [split $nonfinite ,] unit_behavior $unit \
                    summary $summary capability $capability flags $flagList \
                    expression_result_field $resultField expression_option_argument $optionArgument \
                    api_id NUMERIC_API_v1 api_version 1]
            }
        }
    } finally {close $fd}
    set operationCatalogCache $catalog
    return $catalog
}
proc ::GX::NumericAPIv1::listOperations {} {return [lsort [dict keys [_operationCatalog]]]}
proc ::GX::NumericAPIv1::operationMetadata {id} {
    set catalog [_operationCatalog]
    if {![dict exists $catalog $id]} {_error "unknown numerical operation '$id'"}
    return [dict get $catalog $id]
}
proc ::GX::NumericAPIv1::operationByExpressionName {name} {
    set found {}
    dict for {id meta} [_operationCatalog] {
        if {[dict get $meta expression_name] eq $name && [lsearch -exact [dict get $meta flags] expression] >= 0} {lappend found $id}
    }
    if {[llength $found] != 1} {_error "unknown or ambiguous expression operation '$name'"}
    return [operationMetadata [lindex $found 0]]
}
# The public foundation dispatcher groups many distinct mathematical actions.
# This provider-owned catalog makes those actions individually discoverable by
# guided clients while retaining the stable foundation call contract.
proc ::GX::NumericAPIv1::_foundationCatalog {} {
    variable foundationCatalogCache
    if {[dict size $foundationCatalogCache]} {return $foundationCatalogCache}
    set path [file join [file dirname [_descriptorPath]] api foundation_operations_v1.tsv]
    if {![file isfile $path]} {_error "foundation operation catalog is unavailable"}
    set fd [open $path r]
    fconfigure $fd -encoding utf-8
    set catalog [dict create]
    set lineNumber 0
    try {
        while {[gets $fd line] >= 0} {
            incr lineNumber
            if {[string trim $line] eq "" || [string index $line 0] eq "#"} continue
            set fields [split $line |]
            if {[llength $fields] != 7} {_error "invalid foundation catalog record at line $lineNumber"}
            lassign $fields family action arguments inputShapes resultShape summary flags
            set id "$family.$action"
            if {[dict exists $catalog $id]} {_error "duplicate foundation action '$id'"}
            set names [split $arguments ,]
            set flagList [split $flags ,]
            set bindings {tcl octave bridge}
            if {[lsearch -exact $flagList callback] >= 0} {set bindings {octave bridge}}
            dict set catalog $id [dict create \
                id $id family $family action $action api_id NUMERIC_API_v1 api_version 1 \
                parent_operation foundation worksheet_name "numeric.foundation.$id" \
                arguments $names input_shapes $inputShapes result_shape $resultShape \
                result_kind structured unit_behavior caller_owned summary $summary \
                flags $flagList bindings $bindings \
                signature "numeric.foundation.${id}([join $names {, }], options)" \
                worksheet_example "Apply numeric.foundation.$id using Worksheet ranges A1:A20 and B1:B20; set action-specific operands in the guided dialog."]
        }
    } finally {close $fd}
    set foundationCatalogCache $catalog
    return $catalog
}
proc ::GX::NumericAPIv1::listFoundationOperations {} {return [lsort [dict keys [_foundationCatalog]]]}
proc ::GX::NumericAPIv1::foundationOperationMetadata {id} {
    set catalog [_foundationCatalog]
    if {![dict exists $catalog $id]} {_error "unknown foundation action '$id'"}
    return [dict get $catalog $id]
}
# Invoke a catalogued, data-only operation through the provider's public
# Octave binding. Operands and options use ScientificTransportv1 typed nodes;
# no caller-supplied command, expression, or callback is evaluated here.
proc ::GX::NumericAPIv1::_operationOptions {id operands options} {
    set meta [operationMetadata $id]
    if {[lsearch -exact [dict get $meta flags] callback] >= 0} {
        return -code error -errorcode {GXTXT NUMERIC CallbackRequired} "operation '$id' requires an execution-scoped callback"
    }
    if {[lsearch -exact [dict get $meta bindings] octave] < 0} {
        _error "operation '$id' has no Octave data binding"
    }
    set count [llength $operands]
    if {$count < [dict get $meta arity_min] || $count > [dict get $meta arity_max]} {
        _error "operation '$id' expects [dict get $meta arity_min]..[dict get $meta arity_max] data operands; received $count"
    }
    foreach item $operands {
        if {![dict exists $item kind]} {_error "operation '$id' operands must be typed nodes"}
    }
    if {![dict exists $options kind] || [dict get $options kind] ne "struct"} {
        _error "operation '$id' options must be a typed struct node"
    }
    if {"dataset" in [dict get $meta flags]} {set options [_typedDatasetOptions $operands $options]}
    return $options
}
proc ::GX::NumericAPIv1::callOperation {id operands {options {kind struct fields {}}}} {
    set options [_operationOptions $id $operands $options]
    set empty [::GX::ScientificTransportv1::empty]
    set result [::GX::ScientificTransportv1::call math.numeric gxtxt_numeric_catalog_call_v1 \
        $id invoke [dict create kind cell items $operands] $empty $empty $options]
    variable lastResultTypes
    set lastResultTypes [dict get $result types]
    variable lastResultCellShapes;set lastResultCellShapes [dict get [dict merge [dict create cell_shapes {}] $result] cell_shapes]
    variable lastResultArrayShapes;set lastResultArrayShapes [dict get [dict merge [dict create array_shapes {}] $result] array_shapes]
    return [dict get $result values]
}
# Canonical identity facade: the public caller supplies Dataset/Variable IDs;
# trusted transport resolves the current Session privately for its CORE reader.
proc ::GX::NumericAPIv1::_datasetExpressionTyped {expression bindings parameters options} {
    set nodes {}
    dict for {symbol binding} $bindings {
        if {[lsort [dict keys $binding]] ne {dataset_id variable_id}} {_error {Expression bindings require exactly Dataset and Variable identities}}
        set fields {};dict for {key value} $binding {dict set fields $key [::GX::ScientificTransportv1::text $value]}
        dict set nodes $symbol [::GX::ScientificTransportv1::struct $fields]
    }
    set parameterNodes {}
    dict for {symbol parameter} $parameters {
        if {[lsort [dict keys $parameter]] ne {unit value}} {_error {Expression parameters require scalar value and explicit unit}}
        set value [dict get $parameter value]
        if {[string is entier -strict $value]&&abs($value)>9007199254740992} {_error {Expression integer input is outside exact binary64 range}}
        dict set parameterNodes $symbol [::GX::ScientificTransportv1::struct [dict create \
            value [::GX::ScientificTransportv1::array {1 1} [list $value]] unit [::GX::ScientificTransportv1::text [dict get $parameter unit]]]]
    }
    set optionNodes {}
    dict for {key value} $options {
        if {$key eq {output_unit}} {dict set optionNodes $key [::GX::ScientificTransportv1::text $value]} \
        elseif {$key in {start count}} {dict set optionNodes $key [::GX::ScientificTransportv1::array {1 1} [list $value]]} \
        else {_error "Unknown Dataset expression option '$key'"}
    }
    return [list [list [::GX::ScientificTransportv1::text [::GX::sessionInspectionCurrentSession]] \
        [::GX::ScientificTransportv1::text $expression] [::GX::ScientificTransportv1::struct $nodes] \
        [::GX::ScientificTransportv1::struct $parameterNodes]] [::GX::ScientificTransportv1::struct $optionNodes]]
}
proc ::GX::NumericAPIv1::expressionDataset {expression bindings parameters options} {
    lassign [_datasetExpressionTyped $expression $bindings $parameters $options] operands typedOptions
    return [callOperation dataset_expression $operands $typedOptions]
}
proc ::GX::NumericAPIv1::_expressionCaptureGuard {document owner sources} {
    set current [::GX::interactiveDocumentRead $document]
    foreach key {generation revision sha256} {if {[dict get $current $key] ne [dict get $owner $key]} {_error {Numeric result Document changed during computation}}}
    dict for {dataset revision} $sources {if {[::GX::datasetRevisionToken $dataset] ne $revision} {_error {Numeric expression source Dataset changed during computation}}}
}
proc ::GX::NumericAPIv1::expressionDatasetCaptured {document expression bindings parameters options} {
    set owner [::GX::interactiveDocumentRead $document];set sources {}
    dict for {symbol binding} $bindings {set dataset [dict get $binding dataset_id];dict set sources $dataset [::GX::datasetRevisionToken $dataset]}
    lassign [_datasetExpressionTyped $expression $bindings $parameters $options] operands typedOptions
    set typedOptions [_operationOptions dataset_expression $operands $typedOptions]
    set empty [::GX::ScientificTransportv1::empty]
    return [::GX::ScientificTransportv1::withCapturedColumns math.numeric gxtxt_numeric_catalog_call_v1 dataset_expression invoke \
        [dict create kind cell items $operands] $empty $empty $typedOptions {values} \
        [list ::GX::NumericAPIv1::_expressionCaptured $document $owner $sources [dict get $options count]]]
}
proc ::GX::NumericAPIv1::_expressionCaptured {document owner sources expectedRows transported path} {
    _expressionCaptureGuard $document $owner $sources
    set envelope [dict get $transported values];set result [dict get $envelope sample];set capture [dict get $envelope capture]
    set rows [dict get $capture row_count];set fields [dict get $capture fields]
    if {$expectedRows==1} {
        if {$rows!=0 || $fields ne {} || [llength [dict get $result values]]!=1} {_error {Single-row expression result has an invalid capture shape}}
        set rows 1
    } elseif {$rows!=$expectedRows || $fields ne {values} || [dict get $capture shapes] ne [list [list $rows 1]]} {_error {Numeric expression captured shape differs from its requested rows}}
    set metadata [dict create format gxtxt.numeric_matrix_le_v1 dtype float64 endian little order C columns {value} row_count $rows unit [dict get $result unit] numeric_api NUMERIC_API_v1 operation dataset_expression expression_receipt [dict remove $result values] source_revisions $sources]
    if {$rows==1} {
        set value [dict get $result values]
        set reference [::GX::managedResourceWrite $document $metadata [binary format q* $value]]
    } else {
        set generation [::GX::managedResourceNumericOwner $document]
        set reference [::GX::managedResourceImportNumeric $document $generation $path $metadata]
    }
    _expressionCaptureGuard $document $owner $sources
    dict unset result values
    dict set result row_count $rows;dict set result resource $reference
    dict set result array [::GX::ScientificTransportv1::resourceArray $reference [list $rows 1] float64]
    dict set result transport [dict get $transported transport]
    return $result
}
# Script Bridge captured calls retain catalog context guards: Dataset Session
# nodes match the CORE-bound Session. file_resource selectors and mesh_section
# filename operands retain their host path owner; typed data and eligible
# canonical Document captures use the original public owners.
proc ::GX::NumericAPIv1::callOperationCaptured {document id operands context {options {kind struct fields {}}} {provenance {}}} {
    ::GX::interactiveDocumentRead $document
    set options [_operationOptions $id $operands $options]
    set fields [dict keys [::GX::StatisticsV1::numericFieldMap $id]]
    set empty [::GX::ScientificTransportv1::empty]
    return [::GX::ScientificTransportv1::withCapturedColumns math.numeric gxtxt_numeric_catalog_call_v1 $id invoke \
        [dict create kind cell items $operands] $empty $empty $options $fields \
        [list ::GX::StatisticsV1::fromProviderColumns $document $id $context $provenance]]
}
# Pointwise vectors are not statistical result profiles. Preserve their actual
# fields through the existing captured transport and immutable Resource owner.
proc ::GX::NumericAPIv1::_pointwiseCaptured {document owner sources operation field fields unit rows transported path} {
    _expressionCaptureGuard $document $owner $sources
    set envelope [dict get $transported values];set result [dict get $envelope sample];set capture [dict get $envelope capture]
    if {$rows==1} {
        if {[dict get $capture row_count]!=0 || [dict get $capture fields] ne {} || [llength [dict get $result $field]]!=1} {_error {Single-row pointwise capture shape differs}}
        set bytes [binary format q* [dict get $result $field]]
    } else {
        if {[dict get $capture row_count]!=$rows || [dict get $capture fields] ne $fields} {_error {Pointwise capture fields or row count differ}}
        foreach shape [dict get $capture shapes] {if {$shape ne [list $rows 1]} {_error {Pointwise captured field is not an aligned column}}}
        # The existing worker writes contiguous float64 little-endian columns.
        # Slice exact bytes only; no numerical conversion or arithmetic occurs.
        if {[file size $path]!=$rows*8*[llength $fields]} {_error {Pointwise capture byte count differs}}
        set fd [open $path rb]
        try {seek $fd [expr {[lsearch -exact $fields $field]*$rows*8}];set bytes [read $fd [expr {$rows*8}]]} finally {close $fd}
    }
    foreach name $fields {dict unset result $name}
    set metadata [dict create format gxtxt.numeric_matrix_le_v1 dtype float64 endian little order C columns {value} row_count $rows unit $unit numeric_api NUMERIC_API_v1 operation $operation pointwise_receipt $result source_revisions $sources]
    set reference [::GX::managedResourceWrite $document $metadata $bytes]
    _expressionCaptureGuard $document $owner $sources
    return [dict merge $result [dict create row_count $rows unit $unit resource $reference array [::GX::ScientificTransportv1::resourceArray $reference [list $rows 1] float64] transport [dict get $transported transport]]]
}
proc ::GX::NumericAPIv1::_datasetColumnCapture {document dataset variable start count unit} {
    return [expressionDatasetCaptured $document column [dict create column [dict create dataset_id $dataset variable_id $variable]] {} [dict create start $start count $count output_unit $unit]]
}
proc ::GX::NumericAPIv1::_boundedDatasetRows {spec keys} {
    if {[lsort [dict keys $spec]] ne [lsort $keys]} {_error {Dataset pointwise input fields differ from the declared contract}}
    foreach key {start count} {if {![string is entier -strict [dict get $spec $key]]} {_error {Dataset row ranges must be explicit integers}}}
    if {[dict get $spec start]<0 || [dict get $spec count]<1 || [dict get $spec count]>65536} {_error {Dataset pointwise rows require nonnegative start and count1..65536}}
}
proc ::GX::NumericAPIv1::interpolateDatasetCaptured {document source query {options {method linear extrapolation error}}} {
    requireCapability interpolation
    _boundedDatasetRows $source {dataset_id x_variable_id y_variable_id start count}
    _boundedDatasetRows $query {dataset_id variable_id start count}
    if {[lsort [dict keys $options]] ne {extrapolation method} || [dict get $options method] ni {linear pchip} || [dict get $options extrapolation] ne {error}} {_error {Captured Dataset interpolation supports explicit linear/pchip and extrapolation=error}}
    set owner [::GX::interactiveDocumentRead $document];set sources {}
    foreach spec [list $source $query] {set id [dict get $spec dataset_id];dict set sources $id [::GX::datasetRevisionToken $id]}
    set dataset [dict get $source dataset_id];set queryDataset [dict get $query dataset_id]
    set xmeta [::GX::datasetVariableV3ById $dataset [dict get $source x_variable_id]]
    set ymeta [::GX::datasetVariableV3ById $dataset [dict get $source y_variable_id]]
    set qmeta [::GX::datasetVariableV3ById $queryDataset [dict get $query variable_id]]
    set x [_datasetColumnCapture $document $dataset [dict get $source x_variable_id] [dict get $source start] [dict get $source count] [dict get $xmeta unit]]
    set y [_datasetColumnCapture $document $dataset [dict get $source y_variable_id] [dict get $source start] [dict get $source count] [dict get $ymeta unit]]
    # Public Dataset expression performs actual physical unit conversion, not
    # merely dimension matching. Different scales therefore remain coherent.
    set q [_datasetColumnCapture $document $queryDataset [dict get $query variable_id] [dict get $query start] [dict get $query count] [dict get $xmeta unit]]
    _expressionCaptureGuard $document $owner $sources
    set operands [list [dict get $x array] [dict get $y array] [dict get $q array]]
    set fields {};dict for {key value} $options {dict set fields $key [::GX::ScientificTransportv1::text $value]}
    set typedOptions [_operationOptions interpolate $operands [::GX::ScientificTransportv1::struct $fields]]
    set empty [::GX::ScientificTransportv1::empty]
    set result [::GX::ScientificTransportv1::withCapturedColumns math.numeric gxtxt_numeric_catalog_call_v1 interpolate invoke [dict create kind cell items $operands] $empty $empty $typedOptions {xq yq} [list ::GX::NumericAPIv1::_pointwiseCaptured $document $owner $sources interpolate yq {xq yq} [dict get $ymeta unit] [dict get $query count]]]
    dict set result source $source;dict set result query $query;dict set result options $options
    dict set result source_x_unit [dict get $xmeta unit];dict set result query_x_unit [dict get $qmeta unit]
    return $result
}
proc ::GX::NumericAPIv1::complexDatasetCaptured {document dataset realVariable imaginaryVariable projection options} {
    requireCapability complex_unary
    _boundedDatasetRows [dict merge $options [dict create dataset_id $dataset]] {dataset_id start count}
    if {$projection ni {magnitude phase_rad phase_deg}} {_error {Captured split-complex projection must be magnitude, phase_rad or phase_deg}}
    set owner [::GX::interactiveDocumentRead $document]
    set sources [dict create $dataset [::GX::datasetRevisionToken $dataset]]
    set realmeta [::GX::datasetVariableV3ById $dataset $realVariable]
    set real [_datasetColumnCapture $document $dataset $realVariable [dict get $options start] [dict get $options count] [dict get $realmeta unit]]
    set imaginary [_datasetColumnCapture $document $dataset $imaginaryVariable [dict get $options start] [dict get $options count] [dict get $realmeta unit]]
    _expressionCaptureGuard $document $owner $sources
    set operation complex_unary.$projection
    set unit [dict get $realmeta unit];if {$projection eq {phase_rad}} {set unit rad};if {$projection eq {phase_deg}} {set unit deg}
    set operands [list [dict get $real array] [dict get $imaginary array]]
    set empty [::GX::ScientificTransportv1::empty];set typedOptions [_operationOptions $operation $operands [::GX::ScientificTransportv1::struct {}]]
    set result [::GX::ScientificTransportv1::withCapturedColumns math.numeric gxtxt_numeric_catalog_call_v1 $operation invoke [dict create kind cell items $operands] $empty $empty $typedOptions {values} [list ::GX::NumericAPIv1::_pointwiseCaptured $document $owner $sources $operation values {values} $unit [dict get $options count]]]
    dict set result dataset_id $dataset;dict set result real_variable_id $realVariable;dict set result imaginary_variable_id $imaginaryVariable
    dict set result projection $projection;dict set result options $options
    return $result
}
# Shared Selection resolution for typed catalog and declared-model callers.
proc ::GX::NumericAPIv1::_typedDatasetOptions {operands options} {
    if {[dict exists $options fields selection_id]} {
        if {[dict exists $options fields selection]} {_error {Choose either a Selection ID or an explicit Selection structure, not both}}
        set sessionNode [lindex $operands 0];set datasetNode [lindex $operands 1]
        set selectionNode [dict get $options fields selection_id]
        foreach node [list $sessionNode $datasetNode $selectionNode] {if {[dict get $node kind] ne "text"} {_error {Dataset Session, Dataset ID and Selection ID must be text operands}}}
        set selection [_selectionForDataset [dict get $sessionNode value] [dict get $datasetNode value] [dict get $selectionNode value]]
        set fields {}
        dict for {key value} $selection {
            if {$key eq "x_binding_count"&&$value eq {}} {set value 0}
            if {$key in {enabled x_min x_max y_min y_max x_binding_count}} {dict set fields $key [::GX::ScientificTransportv1::array {1 1} [list $value]]} else {dict set fields $key [::GX::ScientificTransportv1::text $value]}
        }
        dict unset options fields selection_id
        dict set options fields selection [::GX::ScientificTransportv1::struct $fields]
    }
    return $options
}
proc ::GX::NumericAPIv1::modelKinds {id} {
    switch -- $id {
        nonlinear_fit - dataset_nonlinear_fit {return {linear polynomial_fit gaussian exponential expression power_law}}
        root_find - minimize_1d {return {polynomial}}
        minimize - foundation.constrained.solve {return {quadratic_norm}}
        foundation.calculus.gradient - foundation.calculus.hessian - foundation.calculus.directional {return {polynomial quadratic_norm}}
        foundation.calculus.jacobian {return {polynomial quadratic_norm linear_system}}
        foundation.equations.solve - foundation.equations.multiple_start - foundation.equations.continuation {return {linear_system}}
        foundation.ode.solve {return {linear_ode}}
        foundation.variational.action - foundation.variational.functional -
        foundation.variational.legendre - foundation.variational.euler_lagrange_residual {return {quadratic_lagrangian}}
        foundation.variational.first_variation - foundation.variational.constrained {return {quadratic_norm}}
        default {_error "operation '$id' has no declarative model callback contract"}
    }
}
# Script Bridge raw contract: Source only constructs fixed modelKinds; _typedDatasetOptions consumes Session/selection context for Dataset branch. Safe fixed declarations remain supported. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::callModelOperation {id model operands {options {kind struct fields {}}}} {
    set allowed [modelKinds $id]
    if {![dict exists $model kind] || [dict get $model kind] ne "struct" || ![dict exists $model fields kind value]} {
        _error "model must be a typed struct containing a text kind"
    }
    set kind [dict get $model fields kind value]
    if {$kind ni $allowed} {_error "model '$kind' is not allowed for '$id'; choose [join $allowed {, }]"}
    if {![dict exists $options kind] || [dict get $options kind] ne "struct"} {_error "options must be a typed struct"}
    set expected [expr {[string match {foundation.*} $id] ? 2 : [dict get [dict create nonlinear_fit 3 dataset_nonlinear_fit 5 root_find 1 minimize_1d 1 minimize 1] $id]}]
    if {[llength $operands] != $expected} {_error "operation '$id' requires $expected data operands with its declarative model"}
    foreach item $operands {if {![dict exists $item kind]} {_error "model operation operands must be typed nodes"}}
    if {$id eq "dataset_nonlinear_fit"} {set options [_typedDatasetOptions $operands $options]}
    set empty [::GX::ScientificTransportv1::empty]
    set result [::GX::ScientificTransportv1::call math.numeric gxtxt_numeric_model_call_v1 \
        $id model [dict create kind cell items $operands] $model $empty $options]
    variable lastResultTypes
    set lastResultTypes [dict get $result types]
    variable lastResultCellShapes;set lastResultCellShapes [dict get [dict merge [dict create cell_shapes {}] $result] cell_shapes]
    variable lastResultArrayShapes;set lastResultArrayShapes [dict get [dict merge [dict create array_shapes {}] $result] array_shapes]
    return [dict get $result values]
}
# Script Bridge metadata: this zero-argument getter returns the fixed module-owned
# Octave API directory, as existing public dependency entrypoint discovery does.
# Descriptor resolution and errors remain owned here; a location string grants
# no caller-controlled file access or process authority.
proc ::GX::NumericAPIv1::octaveApiDir {} {
    set descriptor [_descriptorPath]; set d [::GX::parseIni $descriptor]
    set rel [::GX::descriptorValue $d public_api.NUMERIC_API_v1 octave_entrypoint ""]
    if {$rel eq ""} {_error "public Octave binding entrypoint is not declared"}
    set p [file normalize [file join [file dirname $descriptor] $rel]]
    if {![file isfile $p]} {_error "public Octave binding entrypoint is missing"}
    return [file dirname $p]
}
# Script Bridge source boundary: Actual owner returns fixed descriptor octave_function text, not caller code or a path. Preserve exact function-name discovery without launch/evaluation.
proc ::GX::NumericAPIv1::octaveFunction {} {
    set d [_descriptor]; set f [::GX::descriptorValue $d public_api.NUMERIC_API_v1 octave_function ""]
    if {$f eq ""} {_error "public Octave binding function is not declared"}; return $f
}
proc ::GX::NumericAPIv1::_octaveCommand {} {
    if {[info exists ::GX::cfg(octave_cmd)] && [string trim $::GX::cfg(octave_cmd)] ne ""} {
        set q $::GX::cfg(octave_cmd); if {[auto_execok $q] ne "" || [file executable $q]} {return $q}
    }
    foreach q {octave-cli octave} {set p [auto_execok $q]; if {$p ne ""} {return $p}}
    return ""
}
# Script Bridge source boundary: Actual owner returns executable availability boolean. No command path/process handle leaves owner. Expose exact bool and retain configuration lookup in original helper.
proc ::GX::NumericAPIv1::octaveAvailable {} {expr {[_octaveCommand] ne ""}}
proc ::GX::NumericAPIv1::_workerPath {} {
    set descriptor [_descriptorPath]; set p [file normalize [file join [file dirname $descriptor] runtime numeric_worker.m]]
    if {![file isfile $p]} {_error "numerical worker is missing"}; return $p
}
proc ::GX::NumericAPIv1::_safeLine {value what} {if {[regexp {[\r\n]} $value]} {_error "$what must be a single-line value"}; return $value}
proc ::GX::NumericAPIv1::_encodeNumber {value what} {
    if {![string is double -strict $value]} {_error "$what contains a non-numeric value '$value'"}
    set q [string tolower [string trim $value]]
    if {[string match {*nan*} $q]} {return NaN}; if {$q in {inf +inf infinity +infinity}} {return Inf}; if {$q in {-inf -infinity}} {return -Inf}
    return [format %.17g [expr {double($value)}]]
}
proc ::GX::NumericAPIv1::_encodeVector {values what} {
    set out {}; set i 0; foreach v $values {lappend out [_encodeNumber $v "$what element $i"]; incr i}; return [join $out {;}]
}
proc ::GX::NumericAPIv1::_matrixShapeAndValues {matrix what} {
    set rows [llength $matrix]; if {$rows < 1} {_error "$what must contain at least one row"}
    set cols [llength [lindex $matrix 0]]; if {$cols < 1} {_error "$what must contain at least one column"}
    set flat {}; set r 0
    foreach row $matrix {if {[llength $row] != $cols} {_error "$what row $r has a different column count"}; set c 0; foreach v $row {lappend flat [_encodeNumber $v "$what row $r column $c"]; incr c}; incr r}
    return [list $rows $cols [join $flat {;}]]
}
proc ::GX::NumericAPIv1::_validateOptions {options} {
    if {$options eq ""} {return [dict create]}; if {[catch {dict size $options}]} {_error "options must be a Tcl dict"}
    dict for {k v} $options {if {![regexp {^[A-Za-z][A-Za-z0-9_]*$} $k]} {_error "invalid option name '$k'"}; _safeLine $v "option '$k'"}; return $options
}

# Large Worksheet-compatible real vectors use the existing managed Float64
# resource descriptor v2 and the same provider dispatcher. The INI remains
# a small typed control envelope, never a second scientific data owner.
proc ::GX::NumericAPIv1::_bulkArrayEligible {octave operation selection data} {
    if {![_arraySessionOperationEligible $octave $operation $selection]} {return 0}
    set large 0
    dict for {key item} $data {
        switch -- [dict get $item kind] {
            vector {
                set n [llength [dict get $item value]]
                if {$n>20000} {return 0}
                if {$n>=4096} {set large 1}
            }
            scalar - string {}
            default {return 0}
        }
    }
    return $large
}
proc ::GX::NumericAPIv1::_bulkWriteVector {workspace serial values what} {
    set n [llength $values]
    if {$n<4096||$n>20000} {_error {Invalid bounded bulk vector size}}
    set i 0
    foreach v $values {
        if {![string is double -strict $v]} {_error "$what element $i contains a non-numeric value '$v'"}
        incr i
    }
    set id [format %032x.bin $serial]
    set path [file join $workspace $id]
    set f [open $path {WRONLY CREAT EXCL} 0600]
    try {
        fconfigure $f -translation binary -encoding binary
        puts -nonewline $f [binary format q* $values]
    } finally {close $f}
    ::GX::datasetBinaryResourceValidate [dict create version 2 dtype float64 endian little order F shape "$n;1" count $n byte_count [expr {$n*8}] resource_id $id resource_root $workspace] $n
    return $id
}
proc ::GX::NumericAPIv1::_bulkResultVector {workspace descriptor} {
    if {[lsort [dict keys $descriptor]] ne {byte_count count dtype endian order resource_id shape version}} {_error {Invalid binary result descriptor}}
    if {[dict get $descriptor dtype] ne {float64}} {_error {Unexpected bulk result dtype}}
    set n [dict get $descriptor count];set shape [dict get $descriptor shape]
    if {![string is integer -strict $n]||$n<4096||$n>20000||[llength $shape]!=2||1 ni $shape} {_error {Invalid bounded bulk result shape}}
    dict set descriptor shape [join $shape {;}]
    dict set descriptor resource_root $workspace
    set descriptor [::GX::datasetBinaryResourceValidate $descriptor $n]
    set f [open [file join $workspace [dict get $descriptor resource_id]] rb]
    try {
        fconfigure $f -translation binary -encoding binary
        set bytes [read $f [expr {$n*8+1}]]
        if {[string length $bytes]!=$n*8} {_error {Bulk result byte length changed}}
    } finally {close $f}
    binary scan $bytes q* values
    # Retain exactly the original public decimal/NaN/Inf presentation,
    # including signed zero; conversion happens once at the Tcl boundary.
    set values [lmap v $values {
        if {[string match -nocase *nan* $v]} {set x NaN} elseif {$v==Inf} {set x Inf} elseif {$v==-Inf} {set x -Inf} else {
            set x [format %.17g $v];if {$x eq {-0}} {set x -0.0}
        }
        set x
    }]
    return [list $values $shape]
}

proc ::GX::NumericAPIv1::_writeRequest {path operation data options selection {bulkWorkspace {}}} {
    set f [open $path w]; fconfigure $f -encoding utf-8 -translation lf
    try {
    puts $f {[request]}; puts $f "operation=[_safeLine $operation operation]"; puts $f "api_version=1"
    if {$bulkWorkspace ne {}} {puts $f "binary_arrays=2"}
    puts $f "";set serial 0
    dict for {key item} $data {
        set kind [dict get $item kind]; set value [dict get $item value]; puts $f "\[data.$key\]"; puts $f "kind=$kind"
        switch -- $kind {
            string {puts $f "value=[_safeLine $value "data '$key'"]"}
            scalar {puts $f "value=[_encodeNumber $value "data '$key'"]"}
            vector {
                if {$bulkWorkspace ne {}&&[llength $value]>=4096} {
                    puts $f "binary_resource_id=[_bulkWriteVector $bulkWorkspace [incr serial] $value "data '$key'"]"
                    puts $f "binary_count=[llength $value]"
                } else {puts $f "value=[_encodeVector $value "data '$key'"]"}
            }
            matrix {lassign [_matrixShapeAndValues $value "data '$key'"] rows cols flat; puts $f "rows=$rows"; puts $f "cols=$cols"; puts $f "value=$flat"}
            default {_error "unsupported internal data kind '$kind'"}
        }
        puts $f ""
    }
    puts $f {[options]}; dict for {k v} $options {puts $f "$k=[_safeLine $v "option '$k'"]"}; puts $f ""
    puts $f {[selection]}; if {$selection eq ""} {puts $f "enabled=0"} else {dict for {k v} $selection {puts $f "$k=[_safeLine $v "selection '$k'"]"}}
    if {[info exists ::GX::NumericAPIv1::retainedGuard] && $::GX::NumericAPIv1::retainedGuard ne {}} {
        if {[dict exists $::GX::NumericAPIv1::retainedGuard finite_polynomial]} {_error {Finite runtime scope requires its original typed operation}}
        if {$operation ne {polynomial_evaluate}} {_error {Retained runtime guard permits only its original polynomial operation}}
        puts $f "\n\[retained_profile_guard\]"
        foreach key {backend_path backend_sha256 python_executable control_path expected_functions} {
            puts $f "$key=[_safeLine [dict get $::GX::NumericAPIv1::retainedGuard $key] {retained runtime control}]"
        }
    }
    } finally {close $f}
}
proc ::GX::NumericAPIv1::_parseResult {path {bulkWorkspace {}}} {
    if {![file isfile $path]} {_error "numerical worker produced no response"}; set d [::GX::parseIni $path]; set ok [::GX::descriptorValue $d result ok 0]
    if {$ok ne "1"} {
        set identifier [::GX::descriptorValue $d error identifier GXTXT:Numeric:WorkerError]
        set message [::GX::descriptorValue $d error message "numerical worker failed"]
        return -code error -errorcode [list GXTXT NUMERIC $identifier] "math.numeric API v1: $message"
    }
    set parsed [::GX::ScientificTransportv1::readResult $path]
    if {$bulkWorkspace ne {}} {
        dict for {field value} [dict get $parsed values] {
            if {[dict get $parsed types $field] ne {struct}||[dict keys $value] ne {gxtxt_numeric_binary_v2}} continue
            lassign [_bulkResultVector $bulkWorkspace [dict get $value gxtxt_numeric_binary_v2]] values shape
            dict set parsed values $field $values
            foreach category {types cell_shapes array_shapes} {
                if {![dict exists $parsed $category]} continue
                foreach key [dict keys [dict get $parsed $category]] {
                    if {$key eq $field||[string first "$field." $key]==0} {dict unset parsed $category $key}
                }
            }
            dict set parsed types $field vector
            dict set parsed array_shapes $field $shape
        }
    }
    variable lastResultTypes;set lastResultTypes [dict get $parsed types]
    variable lastResultCellShapes;set lastResultCellShapes [dict get [dict merge [dict create cell_shapes {}] $parsed] cell_shapes]
    variable lastResultArrayShapes;set lastResultArrayShapes [dict get [dict merge [dict create array_shapes {}] $parsed] array_shapes]
    return [dict get $parsed values]
}
proc ::GX::NumericAPIv1::_resultArrayShapes {} {
    variable lastResultArrayShapes
    return $lastResultArrayShapes
}
proc ::GX::NumericAPIv1::_resultCellShapes {} {
    variable lastResultCellShapes
    return $lastResultCellShapes
}
proc ::GX::NumericAPIv1::resultTypes {} {
    variable lastResultTypes
    return $lastResultTypes
}
proc ::GX::NumericAPIv1::_validateOperationOptions {operation options} {
    if {$operation in {smooth dataset_smooth}} {
        dict for {key value} $options {
            if {$key ni {method window degree robust_iterations nonfinite chunk_rows}} {_error "Unknown smoothing option '$key'"}
        }
    }
    return [_validateOptions $options]
}
# Reuse the original Octave dispatcher only for small, deterministic array
# operations in the current synchronous host event. No new public command,
# executable expression or caller-selected request path is introduced.
proc ::GX::NumericAPIv1::_arraySessionOperationEligible {octave operation selection} {
    if {$::tcl_platform(os) ne {Linux} || ($octave ne [auto_execok octave-cli] && $octave ne [auto_execok octave])} {return 0}
    if {[info exists ::GX::NumericAPIv1::retainedGuard] && $::GX::NumericAPIv1::retainedGuard ne {}} {return 0}
    return [expr {$selection eq {} && $operation in {array_unary array_binary array_compare array_mask array_select array_where array_reduce}}]
}
proc ::GX::NumericAPIv1::_arraySessionEligible {octave operation selection request} {
    return [expr {[_arraySessionOperationEligible $octave $operation $selection] && [file size $request]<=1048576}]
}
proc ::GX::NumericAPIv1::_arraySessionDrain {pipe milliseconds} {
    set end [expr {[clock milliseconds]+$milliseconds}]
    while {![eof $pipe] && [clock milliseconds]<$end} {
        if {[gets $pipe line]<0} {after 2}
    }
    return [eof $pipe]
}
proc ::GX::NumericAPIv1::_arraySessionClose {} {
    variable arraySessionPipe;variable arraySessionIdle;variable arraySessionKey;variable arraySessionCount
    if {[info exists arraySessionIdle]} {after cancel $arraySessionIdle;unset arraySessionIdle}
    if {![info exists arraySessionPipe]} return
    set pipe $arraySessionPipe;unset arraySessionPipe
    unset -nocomplain arraySessionKey arraySessionCount
    set pids [pid $pipe]
    catch {chan close $pipe write}
    if {[catch {_arraySessionDrain $pipe 1000} eof] || !$eof} {
        # Only the directly owned Octave child of this private pipe.
        if {[llength $pids]} {catch {exec kill -TERM -- {*}$pids}}
        if {[catch {_arraySessionDrain $pipe 1000} eof] || !$eof} {
            if {[llength $pids]} {catch {exec kill -KILL -- {*}$pids}}
        }
    }
    catch {fconfigure $pipe -blocking 1}
    catch {close $pipe}
}
proc ::GX::NumericAPIv1::_arraySessionRead {pipe expected} {
    set end [expr {[clock milliseconds]+30000}]
    while {[clock milliseconds]<$end} {
        if {[gets $pipe line]>=0} {
            if {$line eq $expected} {return 0}
            if {[string match {GXTXT_ARRAY_SESSION_V1 * 0} $expected] && $line eq "[string range $expected 0 end-1]1"} {return 1}
        } elseif {[eof $pipe]} {
            return -code error -errorcode {GXTXT NUMERIC ArrayWorkerClosed} {The Octave array worker closed before its response}
        } else {after 2}
    }
    return -code error -errorcode {GXTXT NUMERIC ArrayWorkerTimeout} {The Octave array worker exceeded its 30-second request deadline}
}
proc ::GX::NumericAPIv1::_arraySessionRequest {octave request response} {
    variable arraySessionPipe;variable arraySessionKey;variable arraySessionCount;variable arraySessionIdle
    set worker [_workerPath]
    set key [list $octave $worker [pwd]]
    if {[info exists arraySessionPipe] && ($arraySessionKey ne $key || $arraySessionCount>=128)} {_arraySessionClose}
    try {
        if {![info exists arraySessionPipe]} {
            set arraySessionPipe [open [list | $octave --quiet --no-gui $worker --array-session 2>@1] r+]
            fconfigure $arraySessionPipe -buffering line -blocking 0 -encoding utf-8 -translation lf
            set arraySessionKey $key;set arraySessionCount 0
            _arraySessionRead $arraySessionPipe {GXTXT_ARRAY_SESSION_V1 READY}
        }
        set serial [incr arraySessionCount]
        # File names are created by the original _run; no command is evaluated.
        set frame "$serial\n[_safeLine $request {array request path}]\n[_safeLine $response {array response path}]"
        set bytes [string length [encoding convertto utf-8 $frame]]
        if {$bytes>16384} {_error {The Octave array request frame exceeds its bound}}
        puts -nonewline $arraySessionPipe "[format %08x $bytes]$frame"
        flush $arraySessionPipe
        set status [_arraySessionRead $arraySessionPipe "GXTXT_ARRAY_SESSION_V1 $serial 0"]
        if {![file isfile $response]} {_error {The Octave array worker omitted its result}}
        if {[info exists arraySessionIdle]} {after cancel $arraySessionIdle}
        set arraySessionIdle [after idle ::GX::NumericAPIv1::_arraySessionClose]
        return $status
    } on error {message opts} {
        _arraySessionClose
        return -options $opts $message
    }
}

proc ::GX::NumericAPIv1::_run {operation data {options {}} {selection {}}} {
    set options [_validateOperationOptions $operation $options]; set octave [_octaveCommand]; if {$octave eq ""} {_error "GNU Octave executable is unavailable"}
    variable lastResultTypes; set lastResultTypes [dict create]
    variable lastResultCellShapes; set lastResultCellShapes [dict create]
    variable lastResultArrayShapes; set lastResultArrayShapes [dict create]
    set allocation {};set bulkWorkspace {}
    if {[_bulkArrayEligible $octave $operation $selection $data]} {
        set allocation [::GX::resourceManagementAllocate scientific_transport [dict create kind directory session $::GX::currentSession lifetime computation]]
        set bulkWorkspace [dict get $allocation path]
        set reqPath [file join $bulkWorkspace request.ini];set rspPath [file join $bulkWorkspace response.ini]
    } else {
        set reqChan [file tempfile reqPath]; close $reqChan; set rspChan [file tempfile rspPath]; close $rspChan; file delete -force $rspPath
    }
    try {
        _writeRequest $reqPath $operation $data $options $selection $bulkWorkspace; set cmd [list $octave --quiet --no-gui [_workerPath] --request $reqPath --response $rspPath]
        if {[info exists ::GX::NumericAPIv1::retainedGuard] && $::GX::NumericAPIv1::retainedGuard ne {}} {
            _arraySessionClose
            set cmd [linsert $cmd 3 --no-window-system]
            set failed [catch {_retainedRunCommand $cmd} output opts]
            if {$failed && [dict exists $opts -errorcode] && [dict get $opts -errorcode] eq {GXTXT MathematicalProvider BudgetExceeded}} {return -options $opts $output}
        } elseif {[_arraySessionEligible $octave $operation $selection $reqPath]} {
            set failed [_arraySessionRequest $octave $reqPath $rspPath]
            set output {GNU Octave array operation failed}
        } else {
            _arraySessionClose
            set failed [catch {exec {*}$cmd 2>@1} output opts]
        }
        set parseFailed [catch {set result [_parseResult $rspPath $bulkWorkspace]} parseErr parseOpts]
    } finally {
        if {$allocation eq {}} {file delete -force $reqPath $rspPath} else {
            ::GX::resourceManagementRelease [dict get $allocation id]
            ::GX::resourceManagementCleanup [list [dict get $allocation id]]
        }
    }
    if {$parseFailed} {return -options $parseOpts $parseErr}
    if {$failed} {set msg [string trim $output]; if {$msg eq ""} {set msg "GNU Octave process failed"}; _error $msg}
    if {[info exists ::GX::NumericAPIv1::retainedGuard] && $::GX::NumericAPIv1::retainedGuard ne {}} {
        _retainedGuardAdopt $result
        dict unset result gxtxt_retained_runtime
        foreach sidecar {lastResultTypes lastResultCellShapes lastResultArrayShapes} {
            upvar 0 ::GX::NumericAPIv1::$sidecar fields
            foreach name [dict keys $fields] {
                if {$name eq {gxtxt_retained_runtime} || [string match {gxtxt_retained_runtime.*} $name]} {dict unset fields $name}
            }
        }
    }
    return $result
}
proc ::GX::NumericAPIv1::_vectorData {args} {set out [dict create]; foreach {name values} $args {dict set out $name [dict create kind vector value $values]}; return $out}
proc ::GX::NumericAPIv1::_scalarData {name value} {dict create $name [dict create kind vector value [list $value]]}
proc ::GX::NumericAPIv1::_mergeData {a b} {dict for {k v} $b {dict set a $k $v}; return $a}

proc ::GX::NumericAPIv1::_arrayOperand {operand} {
    if {![dict exists $operand kind] || ![dict exists $operand value]} {_error "array operand requires kind and value"}
    set kind [dict get $operand kind]
    if {$kind ni {scalar vector matrix}} {_error "array operand kind must be scalar, vector or matrix"}
    return [dict create kind $kind value [dict get $operand value]]
}
proc ::GX::NumericAPIv1::arrayUnary {name operand {options {}}} {
    requireCapability elementwise_unary
    return [_run array_unary [dict create name [dict create kind string value $name] a [_arrayOperand $operand]] $options]
}
proc ::GX::NumericAPIv1::arrayBinary {name left right {options {}}} {
    requireCapability elementwise_binary
    return [_run array_binary [dict create name [dict create kind string value $name] a [_arrayOperand $left] b [_arrayOperand $right]] $options]
}
proc ::GX::NumericAPIv1::arrayCompare {name left right {options {}}} {
    requireCapability elementwise_comparison
    return [_run array_compare [dict create name [dict create kind string value $name] a [_arrayOperand $left] b [_arrayOperand $right]] $options]
}
proc ::GX::NumericAPIv1::arrayMask {name first {second {}}} {
    requireCapability logical_masks
    set data [dict create name [dict create kind string value $name] a [_arrayOperand $first]]
    if {$second ne {}} {dict set data b [_arrayOperand $second]}
    return [_run array_mask $data]
}
proc ::GX::NumericAPIv1::arraySelect {values mask} {
    requireCapability array_selection
    return [_run array_select [dict create a [_arrayOperand $values] mask [_arrayOperand $mask]]]
}
proc ::GX::NumericAPIv1::arrayWhere {mask trueValues falseValues} {
    requireCapability array_selection
    return [_run array_where [dict create mask [_arrayOperand $mask] a [_arrayOperand $trueValues] b [_arrayOperand $falseValues]]]
}
proc ::GX::NumericAPIv1::arrayReduce {name operand {options {}}} {
    requireCapability array_reduction
    return [_run array_reduce [dict create name [dict create kind string value $name] a [_arrayOperand $operand]] $options]
}
proc ::GX::NumericAPIv1::complexUnary {name realPart imaginaryPart {options {}}} {
    requireCapability complex_unary
    return [_run complex_unary [dict create name [dict create kind string value $name] real_part [_arrayOperand $realPart] imaginary_part [_arrayOperand $imaginaryPart]] $options]
}
proc ::GX::NumericAPIv1::complexBinary {name realA imaginaryA realB imaginaryB {options {}}} {
    requireCapability complex_binary
    return [_run complex_binary [dict create name [dict create kind string value $name] real_a [_arrayOperand $realA] imaginary_a [_arrayOperand $imaginaryA] real_b [_arrayOperand $realB] imaginary_b [_arrayOperand $imaginaryB]] $options]
}
proc ::GX::NumericAPIv1::unwrap {phase {options {}}} {
    requireCapability phase_unwrap
    return [_run unwrap [dict create phase [_arrayOperand $phase]] $options]
}

# Low-level vector/matrix operations.
proc ::GX::NumericAPIv1::comparisonCurves {mode x1 y1 x2 y2 {options {}}} {
    requireCapability resampling
    requireCapability elementwise_binary
    foreach key [dict keys $options] {if {$key ni {normalization offset denominator_floor}} {_error {Unknown comparison option}}}
    set data [_vectorData x1 $x1 y1 $y1 x2 $x2 y2 $y2]
    dict set data mode [dict create kind string value $mode]
    return [_run comparison_curves $data $options]
}
proc ::GX::NumericAPIv1::interpolate {x y xq {options {}}} {requireCapability interpolation; return [_run interpolate [_vectorData x $x y $y xq $xq] $options]}
proc ::GX::NumericAPIv1::resample {x y targetX {options {}}} {requireCapability resampling; return [_run resample [_vectorData x $x y $y xq $targetX] $options]}
proc ::GX::NumericAPIv1::resampleUniform {x y step {options {}}} {requireCapability resampling; set d [_vectorData x $x y $y]; dict set d step [dict create kind vector value [list $step]]; return [_run resample_uniform $d $options]}
proc ::GX::NumericAPIv1::splineCreate {x y {options {}}} {requireCapability splines; return [_run spline_create [_vectorData x $x y $y] $options]}
proc ::GX::NumericAPIv1::_splineModelData {model} {
    foreach k {breaks coefficients pieces order dimension} {if {![dict exists $model $k]} {_error "spline model is missing '$k'"}}
    set d [dict create model_breaks [dict create kind vector value [dict get $model breaks]] model_coefficients [dict create kind matrix value [dict get $model coefficients]] model_pieces [dict create kind vector value [list [dict get $model pieces]]] model_order [dict create kind vector value [list [dict get $model order]]] model_dimension [dict create kind vector value [list [dict get $model dimension]]]]
    set method ""
    if {[dict exists $model method]} {set method [dict get $model method]}
    dict set d model_method [dict create kind string value $method]
    return $d
}
proc ::GX::NumericAPIv1::splineEvaluate {model xq {options {}}} {requireCapability splines; set d [_splineModelData $model]; dict set d xq [dict create kind vector value $xq]; return [_run spline_evaluate $d $options]}
proc ::GX::NumericAPIv1::splineIntegral {model a b {options {}}} {requireCapability splines; set d [_splineModelData $model]; dict set d a [dict create kind vector value [list $a]]; dict set d b [dict create kind vector value [list $b]]; return [_run spline_integral $d $options]}
proc ::GX::NumericAPIv1::integrate {x y {options {}}} {requireCapability integration; return [_run integrate [_vectorData x $x y $y] $options]}
proc ::GX::NumericAPIv1::cumulativeIntegrate {x y {options {}}} {requireCapability cumulative_integration; return [_run cumulative_integrate [_vectorData x $x y $y] $options]}
proc ::GX::NumericAPIv1::differentiate {x y {options {}}} {requireCapability differentiation; return [_run differentiate [_vectorData x $x y $y] $options]}
proc ::GX::NumericAPIv1::gridInfo {x {options {}}} {requireCapability grid_analysis; return [_run grid_info [_vectorData x $x] $options]}
proc ::GX::NumericAPIv1::validateMonotonic {x {options {}}} {requireCapability grid_analysis; return [_run validate_monotonic [_vectorData x $x] $options]}
proc ::GX::NumericAPIv1::uniformGrid {start stop spacing {options {}}} {requireCapability uniform_grid; set d [_vectorData start [list $start] stop [list $stop] spacing [list $spacing]]; return [_run uniform_grid $d $options]}
proc ::GX::NumericAPIv1::commonRange {x1 x2 {options {}}} {requireCapability common_range; return [_run common_range [_vectorData x1 $x1 x2 $x2] $options]}
proc ::GX::NumericAPIv1::statistics {values {options {}}} {requireCapability descriptive_statistics; return [_run statistics [_vectorData values $values] $options]}
proc ::GX::NumericAPIv1::statisticsSummary {values {options {kind struct fields {}}}} {
    requireCapability bounded_summaries
    return [callOperation statistics_summary [list $values] $options]
}
proc ::GX::NumericAPIv1::histogramSummary {values {options {kind struct fields {}}}} {
    requireCapability bounded_summaries
    return [callOperation histogram_summary [list $values] $options]
}
proc ::GX::NumericAPIv1::_responsiveCommand {command item context} {return $command}
proc ::GX::NumericAPIv1::_responsiveStatisticsResult {response stdout item context} {
    set values [_parseResult $response]
    return [dict create values $values types [resultTypes] cell_shapes [_resultCellShapes] array_shapes [_resultArrayShapes]]
}
# Script Bridge raw contract: progress is passed directly as parallelExecutionExecute progress_command in the owning Tcl interpreter; remote code/CallbackRef must not become a Tcl command prefix. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::statisticsResponsive {values {options {}} {progress {}}} {
    # Host-only event-loop adapter; the exact existing Numeric worker remains
    # the sole computation. CORE owns process lifetime, argv and cancellation.
    requireCapability descriptive_statistics
    if {[llength $values]>65536} {_error {Responsive summary accepts at most 65536 values; use the Dataset/managed resource API for bulk data}}
    set options [_validateOptions $options];set octave [_octaveCommand]
    if {$octave eq {}} {_error {GNU Octave executable is unavailable}}
    set requestChannel [file tempfile request];close $requestChannel
    set responseChannel [file tempfile response];close $responseChannel;file delete -- $response
    set runId "numeric-summary-[pid]-[clock clicks]"
    try {
        _writeRequest $request statistics [_vectorData values $values] $options {}
        set command [list $octave --quiet --no-gui [_workerPath] --request $request --response $response]
        set operation [dict create kind process command_builder [list ::GX::NumericAPIv1::_responsiveCommand $command] result_parser [list ::GX::NumericAPIv1::_responsiveStatisticsResult $response]]
        set run [::GX::parallelExecutionExecute [list [dict create id statistics]] $operation [dict create workers 1 fail_fast 1 progress_command $progress run_id $runId]]
        set item [lindex [dict get $run results] 0]
        if {[dict get $item state] ne "success"} {
            if {[dict get $run state] eq "cancelled"} {return -code error -errorcode {GXTXT NUMERIC CANCELLED} {Numeric summary cancelled}}
            # A failed numerical worker writes its canonical error response
            # before exiting. Preserve that identifier and explanation.
            if {[file isfile $response]} {_parseResult $response}
            _error [::GX::datasetPublicationV2DictDefault $item error {Numeric summary failed}]
        }
        set result [dict get $item value]
        variable lastResultTypes;set lastResultTypes [dict get $result types]
        variable lastResultCellShapes;set lastResultCellShapes [dict get [dict merge [dict create cell_shapes {}] $result] cell_shapes]
        variable lastResultArrayShapes;set lastResultArrayShapes [dict get [dict merge [dict create array_shapes {}] $result] array_shapes]
        return [dict get $result values]
    } finally {
        catch {::GX::parallelExecutionRelease $runId}
        file delete -force -- $request $response
    }
}
proc ::GX::NumericAPIv1::rank {values {options {}}} {requireCapability ranking; return [_run rank [_vectorData values $values] $options]}
proc ::GX::NumericAPIv1::covariance {x y {options {}}} {requireCapability covariance; return [_run covariance [_vectorData x $x y $y] $options]}
proc ::GX::NumericAPIv1::correlation {x y {options {}}} {requireCapability correlation; return [_run correlation [_vectorData x $x y $y] $options]}
proc ::GX::NumericAPIv1::mad {values {options {}}} {requireCapability robust_mad; return [_run mad [_vectorData values $values] $options]}
proc ::GX::NumericAPIv1::histogram {values {edges {}} {options {}}} {
    requireCapability histogram
    set data [_vectorData values $values]
    if {[llength $edges]} {dict set data edges [dict create kind vector value $edges]}
    return [_run histogram $data $options]
}
proc ::GX::NumericAPIv1::ecdf {values {options {}}} {requireCapability ecdf; return [_run ecdf [_vectorData values $values] $options]}
proc ::GX::NumericAPIv1::normalCdf {x mu sigma {options {}}} {
    requireCapability probability_distributions
    return [_run normal_cdf [dict create x [_arrayOperand $x] mu [_arrayOperand $mu] sigma [_arrayOperand $sigma]] $options]
}
proc ::GX::NumericAPIv1::studentTCdf {t degreesOfFreedom {options {}}} {
    requireCapability probability_distributions
    return [_run student_t_cdf [dict create t [_arrayOperand $t] df [_arrayOperand $degreesOfFreedom]] $options]
}
proc ::GX::NumericAPIv1::fCdf {f df1 df2 {options {}}} {
    requireCapability probability_distributions
    return [_run f_cdf [dict create f [_arrayOperand $f] df1 [_arrayOperand $df1] df2 [_arrayOperand $df2]] $options]
}
proc ::GX::NumericAPIv1::matrixSvd {matrix {options {}}} {
    requireCapability matrix_svd
    return [_run matrix_svd [dict create matrix [dict create kind matrix value $matrix]] $options]
}
proc ::GX::NumericAPIv1::_complexMatrixData {name operand} {
    if {[catch {dict size $operand}] || ![dict exists $operand real]} {_error "$name requires a real matrix field"}
    set real [dict get $operand real]
    if {[dict exists $operand imaginary]} {set imaginary [dict get $operand imaginary]} else {
        set imaginary {}; foreach row $real {lappend imaginary [lrepeat [llength $row] 0]}
    }
    lassign [_matrixShapeAndValues $real "$name real"] nr nc unused
    lassign [_matrixShapeAndValues $imaginary "$name imaginary"] ni nj unused
    if {$nr != $ni || $nc != $nj} {_error "$name real and imaginary shapes differ"}
    return [dict create "${name}_real" [dict create kind matrix value $real] "${name}_imaginary" [dict create kind matrix value $imaginary]]
}
proc ::GX::NumericAPIv1::linearMatrix {action matrix {other {}} {options {}}} {
    requireCapability complex_linear_algebra
    set data [_complexMatrixData a $matrix]
    dict set data action [dict create kind string value $action]
    if {$other ne {}} {set data [_mergeData $data [_complexMatrixData b $other]]}
    return [_run linear_matrix $data $options]
}
# Shared Bridge foundation preserves numeric mesh_section arrays. Its text-path
# facet enters advanced_v1 vtk_geometry_file_action, which reads host paths and
# launches the VTK process. geometry.mesh_smooth and geometry.mesh_remesh also
# write output_path; geometry.mesh_boolean reads second_path and writes output;
# geometry.volume_slice reads a host volume. These exact file_resource/path
# facets require host-owned resources/process authority and are refused by the
# shared adapter before dispatch. All other data facets retain original owners.
# equations.solve, equations.multiple_start, equations.continuation and each
# variational action retain their existing admitted modelKinds declarations.
# Live client callbacks cannot become Octave function_handle values over the
# existing data-only process transport; that callback facet remains separate.
proc ::GX::NumericAPIv1::foundation {family action a b c {options {kind struct fields {}}}} {
    requireCapability mathematical_foundation
    if {$family in {ode constrained equations variational} || ($family eq "calculus" && $action in {gradient jacobian hessian directional})} {
        return -code error -errorcode {GXTXT NUMERIC CallbackRequired} "callback-based foundation operations require direct Octave binding"
    }
    set result [::GX::ScientificTransportv1::call math.numeric gxtxt_numeric_foundation_public_v1 $family $action $a $b $c $options]
    variable lastResultTypes
    set lastResultTypes [dict get $result types]
    variable lastResultCellShapes;set lastResultCellShapes [dict get [dict merge [dict create cell_shapes {}] $result] cell_shapes]
    variable lastResultArrayShapes;set lastResultArrayShapes [dict get [dict merge [dict create array_shapes {}] $result] array_shapes]
    return [dict get $result values]
}
# Script Bridge captures retain file_resource and mesh_section text-path
# boundaries. Valid typed data and eligible canonical Document captures retain
# the original owners. Family, action and Document IDs require text carriers
# before Tcl conversion, so container coercion cannot bypass their guards.
proc ::GX::NumericAPIv1::foundationCaptured {document family action a b c context {options {kind struct fields {}}} {provenance {}}} {
    requireCapability mathematical_foundation
    ::GX::interactiveDocumentRead $document
    foundationOperationMetadata $family.$action
    set operation foundation.$family.$action
    set fields [dict keys [::GX::StatisticsV1::numericFieldMap $operation]]
    return [::GX::ScientificTransportv1::withCapturedColumns math.numeric gxtxt_numeric_foundation_public_v1 $family $action \
        $a $b $c $options $fields [list ::GX::StatisticsV1::fromProviderColumns $document $operation $context $provenance]]
}
proc ::GX::NumericAPIv1::resampleIndices {populationSize drawCount replicates seed {options {}}} {
    requireCapability random_resampling
    set data [_vectorData population_size [list $populationSize] draw_count [list $drawCount] replicates [list $replicates] seed [list $seed]]
    return [_run resample_indices $data $options]
}
proc ::GX::NumericAPIv1::residualMetrics {observed predicted {options {}}} {requireCapability residual_metrics; return [_run residual_metrics [_vectorData observed $observed predicted $predicted] $options]}
proc ::GX::NumericAPIv1::quantiles {values probabilities {options {}}} {requireCapability quantiles; return [_run quantiles [_vectorData values $values probabilities $probabilities] $options]}
proc ::GX::NumericAPIv1::weightedQuantiles {values weights probabilities {options {}}} {requireCapability weighted_quantiles; return [_run weighted_quantiles [_vectorData values $values weights $weights probabilities $probabilities] $options]}
proc ::GX::NumericAPIv1::cumulativeSum {values {options {}}} {requireCapability cumulative_sum; return [_run cumulative_sum [_vectorData values $values] $options]}
proc ::GX::NumericAPIv1::normalizeVector {values {options {}}} {requireCapability vector_normalization; return [_run vector_normalize [_vectorData values $values] $options]}
proc ::GX::NumericAPIv1::vectorSimilarity {a b {options {}}} {requireCapability vector_similarity; return [_run vector_similarity [_vectorData a $a b $b] $options]}
proc ::GX::NumericAPIv1::weightedStatistics {values weights {options {}}} {requireCapability weighted_statistics; return [_run weighted_statistics [_vectorData values $values weights $weights] $options]}
proc ::GX::NumericAPIv1::leastSquares {design response {weights {}} {options {}}} {requireCapability linear_least_squares; set d [dict create design [dict create kind matrix value $design] response [dict create kind vector value $response]]; if {[llength $weights]} {requireCapability weighted_linear_least_squares; dict set d weights [dict create kind vector value $weights]}; return [_run least_squares $d $options]}
proc ::GX::NumericAPIv1::fitInformationCriteria {plan} {
    requireCapability fit_model_selection
    set fields {}
    dict for {key value} $plan {
        if {$key in {api_version n free_parameter_count weighted_sse log_weight_sum}&&$value ne {}} {
            set node [::GX::ScientificTransportv1::array {1 1} [list $value]]
        } else {set node [::GX::ScientificTransportv1::text $value]}
        dict set fields $key $node
    }
    return [callOperation fit_information_criteria [list [::GX::ScientificTransportv1::struct $fields]]]
}
proc ::GX::NumericAPIv1::nestedFTest {plan} {
    requireCapability fit_model_selection
    set fields {}
    dict for {key value} $plan {
        if {$key in {api_version n reduced_p full_p reduced_sse full_sse numerator_df denominator_df}&&$value ne {}} {
            set node [::GX::ScientificTransportv1::array {1 1} [list $value]]
        } else {set node [::GX::ScientificTransportv1::text $value]}
        dict set fields $key $node
    }
    return [callOperation nested_f_test [list [::GX::ScientificTransportv1::struct $fields]]]
}
proc ::GX::NumericAPIv1::parameterUncertainty {plan} {
    requireCapability uncertainty_propagation
    return [callOperation parameter_uncertainty [list [_parameterInferencePlanNode $plan]]]
}
proc ::GX::NumericAPIv1::derivedProperties {plan} {
    requireCapability uncertainty_propagation
    set fields {}
    dict for {key value} $plan {
        switch -- $key {
            api_version {set node [::GX::ScientificTransportv1::array {1 1} [list $value]]}
            parameter_values - free_indices {set node [expr {[llength $value]?[::GX::ScientificTransportv1::array [list [llength $value] 1] $value]:[::GX::ScientificTransportv1::empty]}]}
            source_covariance {set node [dict get [_parameterInferencePlanNode [dict create source_covariance $value]] fields source_covariance]}
            parameter_ids - parameter_aliases - parameter_units - parameter_roles {set node [dict create kind cell items [lmap item $value {::GX::ScientificTransportv1::text $item}]]}
            definitions {
                set items {}
                foreach definition $value {
                    set df {}
                    foreach field {id label expression unit} {dict set df $field [::GX::ScientificTransportv1::text [dict get $definition $field]]}
                    set constants {}
                    foreach constant [dict get $definition constants] {
                        lappend constants [::GX::ScientificTransportv1::struct [dict create id [::GX::ScientificTransportv1::text [dict get $constant id]] unit [::GX::ScientificTransportv1::text [dict get $constant unit]] value [::GX::ScientificTransportv1::array {1 1} [list [dict get $constant value]]]]]
                    }
                    dict set df constants [dict create kind cell items $constants]
                    lappend items [::GX::ScientificTransportv1::struct $df]
                }
                set node [dict create kind cell items $items]
            }
            default {set node [::GX::ScientificTransportv1::text $value]}
        }
        dict set fields $key $node
    }
    return [callOperation derived_properties [list [::GX::ScientificTransportv1::struct $fields]]]
}
proc ::GX::NumericAPIv1::fitBootstrap {model predictors response plan {options {kind struct fields {}}}} {
    requireCapability bootstrap_refits
    set fields {}
    dict for {key value} $plan {
        switch -- $key {
            api_version - n - p - rank - dof - free_parameter_count - replicates - seed - confidence - max_seconds - residual_scale - workspace_bytes_max - resample_values_max - work_units_max {
                set node [expr {$value eq {}?[::GX::ScientificTransportv1::text {}]:[::GX::ScientificTransportv1::array {1 1} [list $value]]}]
            }
            source_parameters {set node [::GX::ScientificTransportv1::array [list [llength $value] 1] $value]}
            parameter_ids - parameter_units - parameter_roles - assumptions {set node [dict create kind cell items [lmap item $value {::GX::ScientificTransportv1::text $item}]]}
            propagation_basis {set node [_parameterInferencePlanNode $value]}
            solver_policy - observation_signature {
                set nested {}
                dict for {name item} $value {
                    if {$name in {lower_bounds upper_bounds}} {set child [::GX::ScientificTransportv1::array [list [llength $item] 1] $item {} allow_infinity]} elseif {$name in {fixed_mask parameter_scales}} {set child [::GX::ScientificTransportv1::array [list [llength $item] 1] $item]} elseif {$name in {n log_weight_sum response_offset predictor_count loss_scale function_tolerance gradient_tolerance parameter_tolerance max_iterations max_function_evaluations}} {set child [::GX::ScientificTransportv1::array {1 1} [list $item]]} else {set child [::GX::ScientificTransportv1::text $item]}
                    dict set nested $name $child
                }
                set node [::GX::ScientificTransportv1::struct $nested]
            }
            default {set node [::GX::ScientificTransportv1::text $value]}
        }
        dict set fields $key $node
    }
    return [callOperation fit_bootstrap [list $model $predictors $response [::GX::ScientificTransportv1::struct $fields]] $options]
}
proc ::GX::NumericAPIv1::fitProfile {model predictors response plan {options {kind struct fields {}}}} {
    requireCapability profile_likelihood
    set fields {}
    dict for {key value} $plan {
        switch -- $key {
            api_version - n - p - free_parameter_count - confidence - max_seconds - workspace_bytes_max - work_units_max - search_lower - search_upper - initial_step - parameter_tolerance - max_refits - baseline_sse - parameter_index - original_fit_count {
                set node [expr {$value eq {}?[::GX::ScientificTransportv1::text {}]:[::GX::ScientificTransportv1::array {1 1} [list $value]]}]
            }
            source_parameters {set node [::GX::ScientificTransportv1::array [list [llength $value] 1] $value]}
            parameter_ids - parameter_units - parameter_roles - assumptions {set node [dict create kind cell items [lmap item $value {::GX::ScientificTransportv1::text $item}]]}
            solver_policy - observation_signature {
                set nested {}
                dict for {name item} $value {
                    if {$name in {lower_bounds upper_bounds}} {set child [::GX::ScientificTransportv1::array [list [llength $item] 1] $item {} allow_infinity]} elseif {$name in {fixed_mask parameter_scales}} {set child [::GX::ScientificTransportv1::array [list [llength $item] 1] $item]} elseif {$name in {n log_weight_sum response_offset predictor_count loss_scale function_tolerance gradient_tolerance parameter_tolerance max_iterations max_function_evaluations}} {set child [::GX::ScientificTransportv1::array {1 1} [list $item]]} else {set child [::GX::ScientificTransportv1::text $item]}
                    dict set nested $name $child
                }
                set node [::GX::ScientificTransportv1::struct $nested]
            }
            default {set node [::GX::ScientificTransportv1::text $value]}
        }
        dict set fields $key $node
    }
    return [callOperation fit_profile [list $model $predictors $response [::GX::ScientificTransportv1::struct $fields]] $options]
}
proc ::GX::NumericAPIv1::_parameterInferencePlanNode {plan} {
    set fields {}
    dict for {key value} $plan {
        switch -- $key {
            api_version - confidence - query_center - query_scale {set node [::GX::ScientificTransportv1::array {1 1} [list $value]]}
            degrees_of_freedom {set node [expr {$value eq {} ? [::GX::ScientificTransportv1::text {}] : [::GX::ScientificTransportv1::array {1 1} [list $value]]}]}
            source_parameters {set node [expr {[llength $value] ? [::GX::ScientificTransportv1::array [list [llength $value] 1] $value] : [::GX::ScientificTransportv1::empty]}]}
            source_covariance {
                set count [llength $value];set flat {}
                for {set column 0} {$column<$count} {incr column} {foreach row $value {if {[llength $row]!=$count} {_error "Parameter covariance must be square"};lappend flat [lindex $row $column]}}
                set node [expr {$count ? [::GX::ScientificTransportv1::array [list $count $count] $flat] : [::GX::ScientificTransportv1::empty]}]
            }
            parameter_ids - parameter_units {
                set items {};foreach item $value {lappend items [::GX::ScientificTransportv1::text $item]}
                set node [dict create kind cell items $items]
            }
            default {set node [::GX::ScientificTransportv1::text $value]}
        }
        dict set fields $key $node
    }
    return [dict create kind struct fields $fields]
}
proc ::GX::NumericAPIv1::predictionUncertainty {model predictors plan {options {kind struct fields {}}}} {
    requireCapability uncertainty_propagation
    set fields {}
    dict for {key value} $plan {
        switch -- $key {
            parameter_plan - propagation_basis {set node [_parameterInferencePlanNode $value]}
            api_version {set node [::GX::ScientificTransportv1::array {1 1} [list $value]]}
            critical_value - observation_scale {set node [expr {$value eq {}?[::GX::ScientificTransportv1::text {}]:[::GX::ScientificTransportv1::array {1 1} [list $value]]}]}
            all_parameter_values - free_parameter_indices {set node [expr {[llength $value]?[::GX::ScientificTransportv1::array [list [llength $value] 1] $value]:[::GX::ScientificTransportv1::empty]}]}
            all_parameter_ids {set node [dict create kind cell items [lmap id $value {::GX::ScientificTransportv1::text $id}]]}
            default {set node [::GX::ScientificTransportv1::text $value]}
        }
        dict set fields $key $node
    }
    # Model and predictors use the existing public typed operand convention.
    return [callOperation prediction_uncertainty [list $model $predictors [::GX::ScientificTransportv1::struct $fields]] $options]
}
proc ::GX::NumericAPIv1::linearRegression {x y {weights {}} {options {}}} {requireCapability linear_regression; set d [_vectorData x $x y $y]; if {[llength $weights]} {dict set d weights [dict create kind vector value $weights]}; return [_run linear_regression $d $options]}
proc ::GX::NumericAPIv1::polynomialFit {x y degree {weights {}} {options {}}} {requireCapability polynomial_fit; set d [_vectorData x $x y $y degree [list $degree]]; if {[llength $weights]} {requireCapability weighted_polynomial_fit; dict set d weights [dict create kind vector value $weights]}; return [_run polynomial_fit $d $options]}
proc ::GX::NumericAPIv1::_polynomialModelData {model} {
    if {![dict exists $model coefficients]} {_error "polynomial model is missing coefficients"}; set d [dict create model_coefficients [dict create kind vector value [dict get $model coefficients]]]
    if {[dict exists $model scaled_coefficients]} {foreach k {x_center x_scale} {if {![dict exists $model $k]} {_error "polynomial model is missing '$k'"}}; dict set d model_scaled_coefficients [dict create kind vector value [dict get $model scaled_coefficients]]; dict set d model_x_center [dict create kind vector value [list [dict get $model x_center]]]; dict set d model_x_scale [dict create kind vector value [list [dict get $model x_scale]]]}; return $d
}
proc ::GX::NumericAPIv1::polynomialEvaluate {model xq {options {}}} {requireCapability polynomial_fit; set d [_polynomialModelData $model]; dict set d xq [dict create kind vector value $xq]; return [_run polynomial_evaluate $d $options]}
proc ::GX::NumericAPIv1::smooth {x y {options {}}} {requireCapability smoothing; return [_run smooth [_vectorData x $x y $y] $options]}
proc ::GX::NumericAPIv1::digitalFilter {y b a {options {}}} {requireCapability digital_filter; return [_run digital_filter [_vectorData y $y b $b a $a] $options]}
proc ::GX::NumericAPIv1::findPeaks {x y {options {}}} {requireCapability peak_detection; return [_run find_peaks [_vectorData x $x y $y] $options]}
proc ::GX::NumericAPIv1::baseline {x y {options {}}} {requireCapability baseline_estimation; return [_run baseline [_vectorData x $x y $y] $options]}
proc ::GX::NumericAPIv1::baselineAnchored {x y anchorX anchorY {options {}}} {requireCapability baseline_estimation; set d [_vectorData x $x y $y anchor_x $anchorX anchor_y $anchorY]; dict set options method anchors; return [_run baseline $d $options]}
proc ::GX::NumericAPIv1::propagateIndependentUncertainty {jacobian standardUncertainty {options {}}} {requireCapability uncertainty_propagation; set d [dict create jacobian [dict create kind matrix value $jacobian] uncertainty [dict create kind vector value $standardUncertainty]]; dict set options input_kind standard_uncertainty; return [_run propagate_uncertainty $d $options]}
proc ::GX::NumericAPIv1::propagateCovariance {jacobian covariance {options {}}} {requireCapability uncertainty_propagation; set d [dict create jacobian [dict create kind matrix value $jacobian] uncertainty [dict create kind matrix value $covariance]]; dict set options input_kind covariance; return [_run propagate_uncertainty $d $options]}

# Reusable transform/spectral primitives. The Tcl transport accepts real FFT
# input and represents complex transform values as separate real/imaginary vectors.
proc ::GX::NumericAPIv1::fft {values {options {}}} {requireCapability fft; return [_run fft [_vectorData values $values] $options]}
proc ::GX::NumericAPIv1::ifft {realValues imaginaryValues {options {}}} {requireCapability ifft; return [_run ifft [_vectorData real_values $realValues imaginary_values $imaginaryValues] $options]}
proc ::GX::NumericAPIv1::analyticSignal {values {options {}}} {requireCapability analytic_signal; return [_run analytic_signal [_vectorData values $values] $options]}
proc ::GX::NumericAPIv1::frequencyGrid {sampleRate nfft {options {}}} {requireCapability frequency_grid; return [_run frequency_grid [_vectorData sample_rate [list $sampleRate] nfft [list $nfft]] $options]}
proc ::GX::NumericAPIv1::oneSided {realValues imaginaryValues {options {}}} {requireCapability one_sided_transform; return [_run one_sided [_vectorData real_values $realValues imaginary_values $imaginaryValues] $options]}
proc ::GX::NumericAPIv1::detrend {values {options {}}} {requireCapability detrending; return [_run detrend [_vectorData values $values] $options]}
proc ::GX::NumericAPIv1::window {name length {options {}}} {requireCapability window_generation; set d [dict create name [dict create kind string value $name] length [dict create kind vector value [list $length]]]; return [_run window $d $options]}

# Executable callbacks stay in their language runtime. Data-only fitting models
# use callModelOperation; nonlinear_evaluate uses the typed operation catalog.

proc ::GX::NumericAPIv1::_recordGet {record key default} {
    if {[dict exists $record $key]} {return [dict get $record $key]}
    return $default
}

proc ::GX::NumericAPIv1::_selectionForDataset {session datasetId selectionId} {
    if {$selectionId eq ""} {return {}}
    set session [file normalize $session]
    set record [::GX::sessionInspectionSelection $selectionId $session]
    set source [dict get $record source_dataset_id]
    if {$source ne $datasetId} {
        _error "Dataset Selection '$selectionId' belongs to dataset '$source', not '$datasetId'"
    }
    set type [string tolower [dict get $record type]]
    if {$type ni {x_range rectangle}} {_error "unsupported Dataset Selection type '$type'"}
    set xid [_recordGet $record x_variable_id ""]
    if {$xid eq ""} {
        set xname [_recordGet $record x_variable ""]
        if {$xname eq ""} {_error "Dataset Selection '$selectionId' has no stable X variable identity"}
        set xid [_selectionVariableId $session $datasetId $xname]
    }
    set yid [_recordGet $record y_variable_id ""]
    if {$type eq "rectangle" && $yid eq ""} {
        set yname [_recordGet $record y_variable ""]
        if {$yname eq ""} {_error "Dataset Selection '$selectionId' has no stable Y variable identity"}
        set yid [_selectionVariableId $session $datasetId $yname]
    }
    set selection [dict create \
        enabled 1 id $selectionId type $type source_dataset_id $source \
        x_variable_id $xid x_min [_recordGet $record x_min ""] \
        x_max [_recordGet $record x_max ""] \
        x_unit [_recordGet $record x_unit ""] \
        x_coordinate_space [_recordGet $record x_coordinate_space source] \
        x_binding_count [_recordGet $record x_binding_count 0]]
    if {$type eq "rectangle"} {
        dict set selection y_variable_id $yid
        dict set selection y_min [_recordGet $record y_min ""]
        dict set selection y_max [_recordGet $record y_max ""]
        dict set selection y_unit [_recordGet $record y_unit ""]
    }
    return $selection
}

proc ::GX::NumericAPIv1::_selectionVariableId {session datasetId name} {
    set handle [::GX::datasetAccessOpen $session $datasetId]
    try {
        foreach variable [dict get [::GX::datasetAccessMetadata $handle] variables] {
            if {[dict get $variable variable_id] eq $name ||
                [_recordGet $variable canonical ""] eq $name} {
                return [dict get $variable variable_id]
            }
        }
    } finally {::GX::datasetAccessClose $handle}
    _error "Dataset '$datasetId' has no variable '$name'"
}

proc ::GX::NumericAPIv1::_datasetData {session datasetId pairs} {
    set session [file normalize $session]
    if {![file isdirectory $session]} {_error "Dataset session directory does not exist: $session"}
    set out [dict create \
        session [dict create kind string value $session] \
        dataset_id [dict create kind string value $datasetId]]
    foreach {name value} $pairs {
        if {[string trim $value] eq ""} {_error "$name is required"}
        dict set out $name [dict create kind string value $value]
    }
    return $out
}

proc ::GX::NumericAPIv1::_splitDatasetOptions {session datasetId options} {
    set options [_validateOptions $options]
    set selectionId ""
    if {[dict exists $options selection_id]} {
        set selectionId [dict get $options selection_id]
        dict unset options selection_id
    }
    set selection [_selectionForDataset $session $datasetId $selectionId]
    return [list $options $selection]
}


# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::integrateDataset {session datasetId xVariableId yVariableId {options {}}} {requireCapability dataset_calculus; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_integrate [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::cumulativeIntegrateDataset {session datasetId xVariableId yVariableId {options {}}} {requireCapability dataset_calculus; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_cumulative_integrate [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::differentiateDataset {session datasetId xVariableId yVariableId {options {}}} {requireCapability dataset_calculus; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_differentiate [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::interpolateDataset {session datasetId xVariableId yVariableId targetX {options {}}} {requireCapability dataset_interpolation; lassign [_splitDatasetOptions $session $datasetId $options] options selection; set d [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]]; dict set d xq [dict create kind vector value $targetX]; return [_run dataset_interpolate $d $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::resampleUniformDataset {session datasetId xVariableId yVariableId step {options {}}} {requireCapability dataset_resampling; lassign [_splitDatasetOptions $session $datasetId $options] options selection; set d [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]]; dict set d step [dict create kind vector value [list $step]]; return [_run dataset_resample_uniform $d $options $selection]}
# Backward-compatible name from math.numeric 1.0.0.
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::resampleDataset {session datasetId xVariableId yVariableId targetOrStep {options {}}} {
    # Explicit target-grid resampling is selected with options grid=explicit; the
    # legacy/default form interprets the fifth argument as a uniform step.
    set grid [expr {[dict exists $options grid] ? [string tolower [dict get $options grid]] : "uniform"}]
    if {[dict exists $options grid]} {dict unset options grid}
    if {$grid eq "explicit"} {return [resampleExplicitDataset $session $datasetId $xVariableId $yVariableId $targetOrStep $options]}
    return [resampleUniformDataset $session $datasetId $xVariableId $yVariableId $targetOrStep $options]
}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::resampleExplicitDataset {session datasetId xVariableId yVariableId targetX {options {}}} {requireCapability dataset_resampling; lassign [_splitDatasetOptions $session $datasetId $options] options selection; set d [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]]; dict set d xq [dict create kind vector value $targetX]; return [_run dataset_resample $d $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::statisticsDataset {session datasetId variableId {options {}}} {requireCapability dataset_statistics; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_statistics [_datasetData $session $datasetId [list variable_id $variableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::reduceSummaryDataset {session datasetId variableId {options {}}} {requireCapability dataset_linear_reductions; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_reduce_summary [_datasetData $session $datasetId [list variable_id $variableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::weightedStatisticsDataset {session datasetId variableId weightVariableId {options {}}} {requireCapability dataset_statistics; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_weighted_statistics [_datasetData $session $datasetId [list variable_id $variableId weight_variable_id $weightVariableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::gridInfoDataset {session datasetId xVariableId {options {}}} {requireCapability dataset_variables; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_grid_info [_datasetData $session $datasetId [list x_variable_id $xVariableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::polynomialFitDataset {session datasetId xVariableId yVariableId degree {options {}}} {requireCapability dataset_fitting; lassign [_splitDatasetOptions $session $datasetId $options] options selection; set d [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]]; dict set d degree [dict create kind vector value [list $degree]]; return [_run dataset_polynomial_fit $d $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::smoothDataset {session datasetId xVariableId yVariableId {options {}}} {requireCapability dataset_smoothing; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_smooth [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::findPeaksDataset {session datasetId xVariableId yVariableId {options {}}} {requireCapability dataset_peaks; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_find_peaks [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::baselineDataset {session datasetId xVariableId yVariableId {options {}}} {requireCapability dataset_baseline; lassign [_splitDatasetOptions $session $datasetId $options] options selection; return [_run dataset_baseline [_datasetData $session $datasetId [list x_variable_id $xVariableId y_variable_id $yVariableId]] $options $selection]}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::arrayUnaryDataset {session datasetId variableId name {options {}}} {
    requireCapability dataset_elementwise
    lassign [_splitDatasetOptions $session $datasetId $options] options selection
    set data [_datasetData $session $datasetId [list variable_id $variableId]]
    dict set data name [dict create kind string value $name]
    return [_run dataset_array_unary $data $options $selection]
}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::arrayBinaryDataset {session datasetId leftVariableId rightVariableId name {options {}}} {
    requireCapability dataset_elementwise
    lassign [_splitDatasetOptions $session $datasetId $options] options selection
    set data [_datasetData $session $datasetId [list left_variable_id $leftVariableId right_variable_id $rightVariableId]]
    dict set data name [dict create kind string value $name]
    return [_run dataset_array_binary $data $options $selection]
}
# Script Bridge raw contract: _datasetData normalizes caller session and _selectionForDataset resolves metadata from that path; bridge must bind to CORE current Session, not add foreign filesystem authority. Safe current-Session/data facets use the same owner.
proc ::GX::NumericAPIv1::arrayScalarDataset {session datasetId variableId scalar name {options {}}} {
    requireCapability dataset_elementwise
    lassign [_splitDatasetOptions $session $datasetId $options] options selection
    set data [_datasetData $session $datasetId [list variable_id $variableId]]
    dict set data scalar [dict create kind vector value [list $scalar]]
    dict set data name [dict create kind string value $name]
    return [_run dataset_array_scalar $data $options $selection]
}
# Script Bridge source policy: numeric_api_v1.script_bridge_policy.json

# Fixed private scientific freshness check. It issues no client capability and
# does not alter the historical Numeric operation contracts or algorithms.
proc ::GX::NumericAPIv1::_retainedSourceCheck {} {
    variable retainedSourceStamp
    if {![info exists retainedSourceStamp]} {_error {Retained scientific execution requires original Module activation}}
    return [::GX::modulePublicApiCallbacksCurrent $retainedSourceStamp]
}
proc ::GX::NumericAPIv1::_retainedProfileRead {relative maximum} {
    if {[file pathtype $relative] ne {relative} || {..} in [file split $relative]} {_error {Installed scientific source is outside its original framework}}
    return [::GX::MathematicalWorker::_providerCapture [file join $::GX::scriptDir $relative] $maximum]
}
proc ::GX::NumericAPIv1::_retainedGuardBegin {provider expectedBackend timeoutMs} {
    variable retainedGuard; variable retainedGuardSerial
    _retainedSourceCheck
    if {[info exists retainedGuard] && $retainedGuard ne {}} {_error {A retained scientific invocation already owns this Numeric context}}
    if {$::tcl_platform(os) ne {Linux} || ![string is integer -strict $timeoutMs] || $timeoutMs<1 || $timeoutMs>30000} {_error {Retained evaluation requires its bounded original Linux managed deadline}}
    if {![regexp {^[a-f0-9]{64}$} $expectedBackend]} {_error {Invalid original backend identity}}
    ::GX::MathematicalWorker::_providerObservation $provider
    set profiles [::GX::MathematicalWorker::_providerProfiles]
    set catalog [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [dict get $profiles catalog_bytes]]]]
    set rows {}
    foreach row [dict get $catalog retained_profiles] {
        if {[dict get $row provider_id] eq $provider} {lappend rows $row}
    }
    if {[llength $rows]!=1} {_error {No unique original retained profile}}
    set row [lindex $rows 0]
    set captured [_retainedProfileRead [dict get $row path] 65536]
    if {[dict get $captured sha256] ne [dict get $row sha256]} {_error {Installed retained profile changed}}
    set profile [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [dict get $captured bytes]]]]
    set reference [dict get $profile backend_manifest]
    if {[dict get $reference sha256] ne $expectedBackend} {_error {Original expected backend differs from the selected profile}}
    set captured [_retainedProfileRead [dict get $reference path] 1048576]
    if {[dict get $captured sha256] ne $expectedBackend} {_error {Installed backend profile changed}}
    set typed [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [dict get $captured bytes]]]
    set backend [::GX::nativeWorkspaceDecode $typed]
    set functionFields {}
    dict for {name path} [dict get $backend resolved_functions] {
        if {![string match {external:octave:*} $path] && [file pathtype $path] eq {relative}} {
            if {{..} in [file split $path]} {_error {Original function source is outside the framework}}
            set path [file join $::GX::scriptDir $path]
        }
        dict set functionFields $name [list text $path]
    }
    set expectedFunctions [::GX::workspaceNative json_encode [list object $functionFields]]
    set portable [expr {[dict exists $backend runtime_policy] && [dict get $backend runtime_policy] eq {configured-external-runtime.v1}}]
    set python [expr {$portable ? [::GX::runtimeToolRequired python] : [dict get $backend observer_python]}]
    if {[file pathtype $python] ne {absolute}} {_error {Original observer requires an exact installed interpreter}}
    set channel [file tempfile control];close $channel
    if {[catch {set channel [file tempfile launcher];close $channel} message details]} {
        file delete -force -- $control "${control}.external-runtime"
        return -options $details $message
    }
    set token retained-numeric-[pid]-[incr retainedGuardSerial]
    set retainedGuard [dict create token $token backend_path [file join $::GX::scriptDir [dict get $reference path]] \
        backend_sha256 $expectedBackend python_executable $python control_path $control \
        expected_functions $expectedFunctions launcher_path $launcher timeout_ms $timeoutMs budget_expired 0 receipt {}]
    return $token
}
proc ::GX::NumericAPIv1::_retainedGuardBudget {token {remaining {}}} {
    variable retainedGuard
    _retainedSourceCheck
    if {![info exists retainedGuard] || ![dict exists $retainedGuard token] || [dict get $retainedGuard token] ne $token} {_error {Retained deadline owner changed}}
    if {$remaining ne {}} {
        if {![string is integer -strict $remaining] || $remaining<1 || $remaining>[dict get $retainedGuard timeout_ms]} {_error {Retained deadline cannot be enlarged}}
        dict set retainedGuard timeout_ms $remaining
    }
    return [dict get $retainedGuard budget_expired]
}
proc ::GX::NumericAPIv1::_retainedCommandDone {token response} {
    variable retainedGuard;variable retainedCommandReply
    if {![info exists retainedGuard] || ![dict exists $retainedGuard token] || [dict get $retainedGuard token] ne $token} {
        set retainedCommandReply [dict create ok 0 error {Retained command owner changed} error_type owner_changed]
    } else {set retainedCommandReply $response}
}
proc ::GX::NumericAPIv1::_retainedRunCommand {command} {
    variable retainedGuard;variable retainedCommandReply
    _retainedSourceCheck
    # Original CORE argv encoding and launcher establish this child's own
    # group, then exec the SAME original Octave command without another runner.
    set text [::GX::_parallelExecutionProcessRequestText $command {} 1]
    if {[string bytelength $text]>16384} {_error {Original Numeric launcher exceeds16KiB}}
    set channel [open [dict get $retainedGuard launcher_path] w]
    try {fconfigure $channel -encoding ascii -translation lf;puts -nonewline $channel $text} finally {close $channel}
    set helper [file join $::GX::scriptDir core python parallel_process_exec_v1.py]
    set launch [list [dict get $retainedGuard python_executable] -I -B $helper [dict get $retainedGuard launcher_path]]
    set retainedCommandReply {}
    set request {}
    try {
        set request [::GX::scriptJobAsync $launch {} [list ::GX::NumericAPIv1::_retainedCommandDone [dict get $retainedGuard token]] \
            [dict create timeout_ms [dict get $retainedGuard timeout_ms] max_bytes 1048576 process_group 1 ui_lifetime 0 label {Original retained Numeric evaluation}]]
        while {$retainedCommandReply eq {}} {vwait ::GX::NumericAPIv1::retainedCommandReply}
        set response $retainedCommandReply
        if {[dict exists $response error_type] && [dict get $response error_type] eq {timeout}} {
            dict set retainedGuard budget_expired 1
            return -code error -errorcode {GXTXT MathematicalProvider BudgetExceeded} {Installed Numeric evaluation exceeded its declared deadline}
        }
        if {[dict exists $retainedGuard finite_polynomial] && [dict exists $response error_type] && [dict get $response error_type] in {cancelled closed}} {
            return -code error -errorcode {GXTXT MathematicalProvider Cancelled} {Installed finite Numeric evaluation was cancelled}
        }
        if {[dict exists $response error_type] || ![dict exists $response managed_close_code] || [dict get $response managed_close_code]!=0 ||
            ![dict exists $response managed_process_status confirmed] || ![dict get $response managed_process_status confirmed]} {_error {Original managed Numeric command did not confirm successful termination}}
        dict for {child status} [dict get $response managed_process_status wait_statuses] {
            if {$status!=0 && [dict exists $retainedGuard finite_polynomial]} {
                return -code error -errorcode {GXTXT MathematicalProvider FiniteChildFailed} {Original managed finite Numeric command failed}
            }
            if {$status!=0} {_error {Original managed Numeric command failed}}
        }
        # This one-shot numerical owner writes its typed result to rspPath.
        # Ordinary stdout is diagnostic text, not a managed Tcl-result envelope.
        return {}
    } finally {
        if {$request ne {} && [dict exists $::GX::scriptJobRequests $request]} {
            ::GX::scriptJobRequestCancel $request cancelled
            while {[dict exists $::GX::scriptJobRequests $request]} {vwait ::GX::NumericAPIv1::retainedCommandReply}
        }
        unset -nocomplain retainedCommandReply
    }
}
proc ::GX::NumericAPIv1::_retainedGuardAdopt {result} {
    variable retainedGuard
    _retainedSourceCheck
    if {![dict exists $result gxtxt_retained_runtime]} {_error {Original Numeric child omitted its runtime proof}}
    set receipt [dict get $result gxtxt_retained_runtime]
    foreach key {schema backend_sha256 child_pid before_sha256 after_sha256 executed_source_count loaded_library_count actual_child_runtime_checked} {
        if {![dict exists $receipt $key]} {_error {Original Numeric runtime proof is incomplete}}
    }
    if {[dict get $receipt schema] ne {gxtxt.numeric.retained-runtime-receipt.v1} ||
        [dict get $receipt backend_sha256] ne [dict get $retainedGuard backend_sha256] ||
        [dict get $receipt actual_child_runtime_checked] ne {1}} {_error {Original Numeric runtime proof differs from the held invocation}}
    foreach key {backend_sha256 before_sha256 after_sha256} {
        if {![regexp {^[a-f0-9]{64}$} [dict get $receipt $key]]} {_error {Invalid original runtime identity}}
    }
    foreach {key lower upper} {child_pid 1 2147483647 executed_source_count 1 4096 loaded_library_count 1 4096} {
        set value [dict get $receipt $key]
        if {![string is double -strict $value] || $value!=int($value) || $value<$lower || $value>$upper} {_error {Original runtime proof exceeds its bounded contract}}
    }
    dict set retainedGuard receipt $receipt
}
proc ::GX::NumericAPIv1::_retainedGuardReceipt {token} {
    variable retainedGuard
    _retainedSourceCheck
    if {![info exists retainedGuard] || ![dict exists $retainedGuard token] || [dict get $retainedGuard token] ne $token || [dict get $retainedGuard receipt] eq {}} {_error {No completed runtime proof for the held original invocation}}
    return [dict get $retainedGuard receipt]
}
proc ::GX::NumericAPIv1::_retainedGuardEnd {token} {
    variable retainedGuard
    if {![info exists retainedGuard] || ![dict exists $retainedGuard token] || [dict get $retainedGuard token] ne $token} {_error {Retained invocation owner changed}}
    set control [dict get $retainedGuard control_path]
    set launcher [dict get $retainedGuard launcher_path]
    set retainedGuard {}
    file delete -force -- $control "${control}.external-runtime" $launcher
    return 1
}
# Only original public activation supplies the genuine issuing module context.
# Historical direct sourcing remains usable, but cannot mint this private stamp.
if {[info exists ::GX::modulePublicApiActivated(math.numeric,NUMERIC_API_v1)] &&
    $::GX::modulePublicApiActivated(math.numeric,NUMERIC_API_v1) eq {loading}} {
    set ::GX::NumericAPIv1::retainedSourceStamp [::GX::modulePublicApiCallbacksCapture \
        math.numeric NUMERIC_API_v1 [lsort [info procs ::GX::NumericAPIv1::*]] \
        {api/script_bridge_binding.py api/script_bridge_metadata.py api/script_bridge_operative.py \
         api/script_bridge_raw.py runtime/numeric_worker.m runtime/gxtxt_numeric_worker_main.m \
         api/octave/gxtxt_numeric_v1.m runtime/gxtxt_numeric_retained_guard_v1.m}]
}
