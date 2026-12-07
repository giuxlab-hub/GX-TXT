# SPDX-License-Identifier: GPL-3.0-or-later
# Capture a saved declaration independently of its sampled plot and viewport.
namespace eval ::GX::MathematicsExplorer {}

proc ::GX::MathematicsExplorer::_declaredFunction {state functionId} {
    foreach fn [dict get $state functions] {
        if {[dict get $fn id] eq $functionId} {return $fn}
    }
    error {Choose a Function belonging to the saved Mathematics Workspace.}
}

proc ::GX::MathematicsExplorer::_functionReference {document functionId} {
    return [dict create schema gxtxt.mathematics.function-reference.v1 document_id [dict get $document id] \
        generation [dict get $document generation] revision [dict get $document revision] \
        workspace_sha256 [dict get $document sha256] function_id $functionId]
}

proc ::GX::MathematicsExplorer::functionSourceReference {documentId functionId} {
    set state [readDocument $documentId [sessionToken] document]
    _declaredFunction $state $functionId
    return [_functionReference $document $functionId]
}

proc ::GX::MathematicsExplorer::_declaredProgram {expression context outputUnit} {
    set symbolUnits {}
    foreach name [_m2References $expression] {
        if {![dict exists $context units $name]} {error "Missing declared unit for mathematical symbol '$name'."}
        dict set symbolUnits $name [::GX::ScientificTransportv1::text [dict get $context units $name]]
    }
    set receipt [::GX::NumericAPIv1::callOperation expression_program [list \
        [::GX::ScientificTransportv1::text $expression] [::GX::ScientificTransportv1::struct $symbolUnits] \
        [::GX::ScientificTransportv1::text $outputUnit]]]
    if {[dict get $receipt schema] ne {gxtxt.numeric.expression-program.v1} ||
        [dict get $receipt dimensions expression] ne $expression || [dict get $receipt dimensions output_unit] ne $outputUnit} {
        error {Numeric returned a different expression declaration.}
    }
    return $receipt
}

proc ::GX::MathematicsExplorer::_declaredDefinitions {expression context seenName active} {
    upvar 1 $seenName seen
    foreach name [_m2References $expression] {
        if {[dict exists $context values $name] || ![dict exists $context definitions $name]} continue
        if {$name in $active} {error "Cyclic mathematical definition '$name'."}
        if {[dict exists $seen $name]} continue
        set record [dict get $context definitions $name]
        set child [dict get $record expression]
        _declaredDefinitions $child $context seen [linsert $active end $name]
        dict set seen $name [_declaredProgram $child $context [dict get $record unit]]
    }
}

proc ::GX::MathematicsExplorer::_functionProgramNode {program} {
    set dims [dict get $program dimensions]
    set result {}
    foreach key {expression output_unit dimension_label normalization} {dict set result $key [list text [dict get $dims $key]]}
    foreach key {dimensions symbol_scales} {dict set result $key [::GX::nativeWorkspaceEncode {map real} [dict get $dims $key]]}
    dict set result output_scale [list real [dict get $dims output_scale]]
    dict set result symbol_units [::GX::nativeWorkspaceEncode {map text} [dict get $dims symbol_units]]
    dict set result constant_values [::GX::nativeWorkspaceEncode {map real} [dict get $program constant_values]]
    dict set result postfix [::GX::nativeWorkspaceEncode {array {record {kind text text text arity int}}} [dict get $program postfix]]
    return [list object $result]
}

proc ::GX::MathematicsExplorer::functionSourceHandoff {reference} {
    if {[lsort [dict keys $reference]] ne {document_id function_id generation revision schema workspace_sha256}} {
        error {A complete saved Mathematics Function reference is required.}
    }
    set documentId [dict get $reference document_id]
    set functionId [dict get $reference function_id]
    set token [sessionToken]
    set state [readDocument $documentId $token document]
    set actual [_functionReference $document $functionId]
    dict for {key value} $actual {
        if {[dict get $reference $key] ne $value} {error {The saved Mathematics Function reference is stale.}}
    }
    set fn [_declaredFunction $state $functionId]
    activateNumerics
    if {[dict get $state schema] == 1} {
        set context [dict create values [dict get $state parameters] units [dict get $state symbol_units] definitions {}]
        set branch [dict create id $functionId label [dict get $fn label] expression [dict get $fn expression] \
            lower {} upper {} lower_closed 1 upper_closed 1 exclusions {} output_unit [dict get $state output_unit]]
        set branches [list $branch]
        set domainState [dict merge $state [dict create x_unit [dict get $state symbol_units x]]]
    } else {
        set context [_m2Context $state $fn]
        set branches [dict get $fn branches]
        set domainState $state
    }
    set declared {}
    set definitions {}
    set previousUpper -Inf
    set previousClosed 0
    foreach branch $branches {
        lassign [_m2BranchBounds $domainState $branch $context $previousUpper $previousClosed] lower upper lo hi
        set previousUpper $upper
        set previousClosed [dict get $branch upper_closed]
        set regions {}
        foreach interval [_m2BranchComponents $domainState $branch $context $lower $upper $lo $hi] {
            lassign $interval a b ac bc
            if {$a == $b && !($ac && $bc)} continue
            lappend regions [dict create lower $a upper $b lower_closed $ac upper_closed $bc]
        }
        set output [::GX::datasetPublicationV2DictDefault $branch output_unit {}]
        if {$output eq {}} {set output [dict get $fn output_unit]}
        set expression [dict get $branch expression]
        _declaredDefinitions $expression $context definitions {}
        set record [dict create id [list text [dict get $branch id]] label [list text [dict get $branch label]] \
            program [_functionProgramNode [_declaredProgram $expression $context $output]] \
            regions [::GX::nativeWorkspaceEncode {array {record {lower real upper real lower_closed bool upper_closed bool}}} $regions]]
        lappend declared [list object $record]
    }
    set nodes {}
    dict for {name program} $definitions {dict set nodes $name [_functionProgramNode $program]}
    set result [dict create schema [list text gxtxt.mathematics.function-handoff.v1] \
        reference [::GX::nativeWorkspaceEncode {record {schema text document_id text function_id text generation text revision int workspace_sha256 text}} $actual] \
        declaration [workspaceEncode $state] branches [list array $declared] definitions [list object $nodes] \
        units [::GX::nativeWorkspaceEncode {map text} [dict get $context units]] \
        values [::GX::nativeWorkspaceEncode {map real} [dict get $context values]]]
    if {$token ne [sessionToken] || [functionSourceReference $documentId $functionId] ne $actual} {
        error {The Workspace or Session changed during mathematical declaration capture.}
    }
    return [::GX::nativeWorkspaceJsonEncode [list object $result]]
}
