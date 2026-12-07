# Private supervised Numeric route for a currently admitted finite Function.
# This establishes a numerical runtime receipt. Dataset authority is upstream.
namespace eval ::GX::NumericAPIv1 {}

proc ::GX::NumericAPIv1::_finitePolynomialGuardBegin {provider expectedBackend timeoutMs {quantityUnits {}} {individualTerms 0}} {
    variable retainedGuard
    variable retainedGuardSerial
    if {$provider ni {function.finite_sum_v1 function.functional_series_v1 function.piecewise_real_v1 function.quantity_real_ast_v1 function.quantity_pointwise_sum_v1} ||
        ![regexp {^[0-9a-f]{64}$} $expectedBackend] ||
        $::tcl_platform(os) ne {Linux} ||
        ![string is integer -strict $timeoutMs] || $timeoutMs<1 || $timeoutMs>30000} {
        _error {Invalid bounded finite polynomial runtime request}
    }
    if {$individualTerms ni {0 1} ||
        ($individualTerms && $provider ni {function.finite_sum_v1 function.functional_series_v1})} {
        _error {Selected terms require a finite Function or geometric-prefix runtime}
    }
    _retainedSourceCheck
    if {[info exists retainedGuard] && $retainedGuard ne {}} {
        _error {An original scientific invocation already owns this Numeric context}
    }
    if {$provider in {function.quantity_real_ast_v1 function.quantity_pointwise_sum_v1}} {
        if {[lsort [dict keys $quantityUnits]] ne {output_unit registry_sha256 symbol_units} ||
            ![regexp {^[0-9a-f]{64}$} [dict get $quantityUnits registry_sha256]] ||
            [dict size [dict get $quantityUnits symbol_units]] < 1 ||
            [dict size [dict get $quantityUnits symbol_units]] > 64} {
            _error {The physical Function requires its admitted symbol and output unit contract}
        }
    } elseif {$quantityUnits ne {}} {
        _error {A physical unit contract requires a registered physical Function}
    }
    set started [clock clicks -milliseconds]
    ::GX::MathematicalWorker::_providerObservation $provider
    set captures [::GX::MathematicalWorker::_providerProfiles]
    set catalog [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [dict get $captures catalog_bytes]]]]
    set rows {}
    foreach {owner collection filename} {
        function.finite_sum_v1 finite_execution_profiles numeric-evaluation-backend.json
        function.finite_sum_v1 finite_dense_execution_profiles numeric-indexed-backend.json
        function.functional_series_v1 series_execution_profiles numeric-prefix-backend.json
        function.piecewise_real_v1 piecewise_execution_profiles numeric-piecewise-backend.json
        function.quantity_real_ast_v1 quantity_execution_profiles numeric-quantity-backend.json
        function.quantity_pointwise_sum_v1 pointwise_execution_profiles numeric-pointwise-backend.json
    } {
        if {$owner ne $provider || ![dict exists $catalog $collection]} continue
        foreach row [dict get $catalog $collection] {
            set ref [dict get $row backend_manifest]
            if {[dict get $row provider_id] eq $provider && [dict get $ref sha256] eq $expectedBackend &&
                [dict get $ref path] eq "plugins/models/${owner}/$filename"} {lappend rows $row}
        }
    }
    if {[llength $rows]!=1} {_error {No unique installed finite execution profile}}
    set reference [dict get [lindex $rows 0] backend_manifest]
    if {[dict get $reference sha256] ne $expectedBackend} {_error {The finite Numeric profile differs from its admitted owner}}
    set captured [_retainedProfileRead [dict get $reference path] 1048576]
    if {[dict get $captured sha256] ne $expectedBackend} {_error {The installed finite Numeric backend changed}}
    set backend [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [dict get $captured bytes]]]]
    foreach {key expected} [dict get $backend environment] {
        # An empty field is the original profile's JSON null / absent key.
        if {$expected eq {} ? [info exists ::env($key)] :
            (![info exists ::env($key)] || $::env($key) ne $expected)} {
            _error {The finite Numeric environment differs from its installed backend}
        }
    }
    set octave [_octaveCommand]
    set argv [auto_execok $octave]
    set portable [expr {[dict exists $backend runtime_policy] && [dict get $backend runtime_policy] eq {configured-external-runtime.v1}}]
    if {[llength $argv]!=1 || (!$portable && [file normalize [lindex $argv 0]] ne [dict get $backend numeric_selected_command])} {
        _error {The configured Numeric executable differs from the installed finite backend}
    }
    set functionFields {}
    dict for {name path} [dict get $backend resolved_functions] {
        if {![string match {external:octave:*} $path] && [file pathtype $path] eq {relative}} {
            if {{..} in [file split $path]} {_error {Original function source is outside its framework}}
            set path [file join $::GX::scriptDir $path]
        }
        dict set functionFields $name [list text $path]
    }
    set guardedFiles [dict create]
    set guardedPaths {
        core/tcl/finite_polynomial_numeric_guard_v1.tcl
        core/tcl/scientific_provider_transport_v1.tcl
        core/octave/gxtxt_scientific_provider_worker_v1.m
        core/python/parallel_process_exec_v1.py
        plugins/modules/math.numeric/runtime/finite_polynomial_worker.m
    }
    foreach row [dict get $backend framework_files] {
        set path [dict get $row path]
        if {$path ni $guardedPaths} continue
        if {[dict exists $guardedFiles $path]} {_error {Duplicate finite Numeric source pin}}
        set observed [_retainedProfileRead $path 67108864]
        dict set guardedFiles $path [list [dict get $observed size] [dict get $observed sha256]]
    }
    if {[dict size $guardedFiles]!=[llength $guardedPaths]} {_error {Incomplete finite Numeric source pins}}
    set channel [file tempfile control];close $channel
    if {[catch {set channel [file tempfile launcher];close $channel} message options]} {
        file delete -force -- $control "${control}.external-runtime"
        return -options $options $message
    }
    set token finite-numeric-[pid]-[incr retainedGuardSerial]
    set indexed [expr {[file tail [dict get $reference path]] eq {numeric-indexed-backend.json}}]
    set retainedGuard [dict create token $token finite_polynomial 1 finite_indexed $indexed finite_provider $provider finite_consumed 0 individual_terms $individualTerms \
        deadline_ms [expr {$started+$timeoutMs}] octave $octave guarded_files $guardedFiles \
        backend_relative [dict get $reference path] backend_path [file join $::GX::scriptDir [dict get $reference path]] \
        backend_sha256 $expectedBackend python_executable [expr {$portable ? [::GX::runtimeToolRequired python] : [dict get $backend observer_python]}] \
        control_path $control launcher_path $launcher \
        expected_functions [::GX::workspaceNative json_encode [list object $functionFields]] \
        timeout_ms $timeoutMs budget_expired 0 receipt {}]
    if {$quantityUnits ne {}} {dict set retainedGuard quantity_units $quantityUnits}
    return $token
}

proc ::GX::NumericAPIv1::_finitePolynomialConsume {moduleId function family action operands options} {
    variable retainedGuard
    if {[dict get $retainedGuard finite_provider] eq {function.quantity_pointwise_sum_v1}} {
        # The addition actor accepts only equally sized samples with the same physical unit.
        if {[dict get $operands kind] ne {cell} || [llength [dict get $operands items]] != 3} {
            _error {A pointwise sum requires two ordered sample vectors}
        }
        lassign [dict get $operands items] expression symbols units
        if {[dict get $expression kind] ne {text} || [dict get $expression value] ne {v0+v1} ||
            [dict get $symbols kind] ne {struct} || [dict get $units kind] ne {struct} ||
            [lsort [dict keys [dict get $symbols fields]]] ne {v0 v1} ||
            [lsort [dict keys [dict get $units fields]]] ne {v0 v1} ||
            [dict get $symbols fields v0 shape] ne [dict get $symbols fields v1 shape] ||
            [dict get $units fields v0 value] ne [dict get $units fields v1 value] ||
            [dict get $units fields v0 value] ne [dict get $options fields output_unit value]} {
            _error {The registered pointwise operation requires aligned vectors with identical response units}
        }
        _quantityExpressionConsume $moduleId $function $family $action $operands $options
        return
    }
    if {[dict get $retainedGuard finite_provider] eq {function.quantity_real_ast_v1}} {
        _quantityExpressionConsume $moduleId $function $family $action $operands $options
        return
    }
    if {[dict get $retainedGuard finite_provider] eq {function.piecewise_real_v1}} {
        _piecewiseExpressionConsume $moduleId $function $family $action $operands $options
        return
    }
    set prefix [expr {[dict get $retainedGuard finite_provider] eq {function.functional_series_v1}}]
    set operation [expr {$prefix ? {geometric_prefix_evaluate} : {finite_polynomial_evaluate}}]
    if {[dict get $retainedGuard individual_terms]} {
        set operation [expr {$prefix ? {geometric_prefix_terms} : {finite_polynomial_terms}}]
    }
    if {$moduleId ne {math.numeric} || $function ne {gxtxt_numeric_catalog_call_v1} ||
        $family ne $operation || $action ne {invoke} ||
        [dict get $retainedGuard finite_consumed] || [dict get $operands kind] ne {cell} ||
        [llength [dict get $operands items]]!=4 || [dict get $options fields] ne {}} {
        _error {The held finite scope permits only one original typed finite polynomial evaluation}
    }
    lassign [dict get $operands items] queries columns visit program
    foreach node [list $queries $columns $visit] {
        if {[dict get $node kind] eq {empty}} continue
        if {[dict get $node kind] ne {array} || [llength [dict get $node real]]>4096} {
            _error {The finite coordinate or index array exceeds its transport bound}
        }
    }
    if {[dict get $program kind] ne {struct}} {_error {The finite program must be a typed record}}
    set fields [dict get $program fields]
    if {$prefix} {
        _geometricPrefixPlanCheck $fields
        _retainedSourceCheck
        dict set retainedGuard finite_consumed 1
        return
    }
    set allowed {schema node_ids instructions input_unit term_unit output_unit output_scale empty_policy max_terms max_coordinates max_primitive_work max_retained_bytes timeout_ms empty_identity}
    set schema [dict get $fields schema value]
    if {$schema eq {gxtxt.finite-polynomial.binary64-program.v2} && [dict get $retainedGuard finite_indexed]} {
        lappend allowed coefficient_origins coefficient_lengths coefficient_values
        foreach key {coefficient_origins coefficient_lengths coefficient_values} {
            if {![dict exists $fields $key]} {_error {Incomplete indexed coefficient tables}}
        }
    } elseif {$schema ne {gxtxt.finite-polynomial.binary64-program.v1}} {
        _error {The finite program version differs from its registered actor}
    }
    dict for {name node} $fields {
        if {$name ni $allowed} {_error {Unexpected finite program field}}
        switch -- $name {
            coefficient_origins - coefficient_lengths - coefficient_values {
                set maximum [expr {$name eq {coefficient_values} ? 1048576 : 8191}]
                if {[dict get $node kind] ne {array} || [llength [dict get $node real]] > $maximum} {
                    _error {Finite coefficient tables exceed their transport bounds}
                }
            }
            instructions {
                if {[dict get $node kind] ne {array} || [llength [dict get $node real]]>49146} {_error {The finite instructions exceed their transport bound}}
            }
            schema - node_ids - input_unit - term_unit - output_unit - empty_policy {
                set maximum [expr {$name eq {node_ids} ? 1056639 : 128}]
                if {[dict get $node kind] ne {text} || [string bytelength [dict get $node value]]>$maximum} {
                    _error {Finite program text exceeds its transport bound}
                }
            }
            empty_identity {
                if {[dict get $node kind] ne {struct} || [lsort [dict keys [dict get $node fields]]] ne {unit value}} {
                    _error {Invalid finite additive identity record}
                }
                set unit [dict get $node fields unit]
                set value [dict get $node fields value]
                if {[dict get $unit kind] ne {text} || [string bytelength [dict get $unit value]]>128 ||
                    [dict get $value kind] ne {array} || [llength [dict get $value real]]!=1} {
                    _error {Invalid bounded finite additive identity}
                }
            }
            default {
                if {[dict get $node kind] ne {array} || [llength [dict get $node real]]!=1} {
                    _error {Finite program options require bounded numeric scalars}
                }
            }
        }
    }
    _retainedSourceCheck
    dict set retainedGuard finite_consumed 1
}

proc ::GX::NumericAPIv1::_finitePolynomialCheckSources {} {
    variable retainedGuard
    _retainedSourceCheck
    set backend [_retainedProfileRead [dict get $retainedGuard backend_relative] 1048576]
    if {[dict get $backend sha256] ne [dict get $retainedGuard backend_sha256]} {
        _error {The finite Numeric backend changed during invocation}
    }
    dict for {path pin} [dict get $retainedGuard guarded_files] {
        lassign $pin size digest
        set observed [_retainedProfileRead $path $size]
        if {[dict get $observed size]!=$size || [dict get $observed sha256] ne $digest} {
            _error {A fixed finite Numeric launcher or transport source changed}
        }
    }
}

proc ::GX::NumericAPIv1::_finitePolynomialRemaining {} {
    variable retainedGuard
    set remaining [expr {min([dict get $retainedGuard timeout_ms],
        [dict get $retainedGuard deadline_ms]-[clock clicks -milliseconds])}]
    if {$remaining<1} {
        dict set retainedGuard budget_expired 1
        return -code error -errorcode {GXTXT MathematicalProvider BudgetExceeded} {Installed finite Numeric evaluation exceeded its declared deadline}
    }
    return $remaining
}

proc ::GX::NumericAPIv1::_finitePolynomialDispatch {worker function moduleDir requestPath responsePath} {
    variable retainedGuard
    _finitePolynomialRemaining
    if {[file normalize $moduleDir] ne [file join $::GX::scriptDir plugins modules math.numeric] ||
        [file normalize $worker] ne [file join $::GX::scriptDir core octave gxtxt_scientific_provider_worker_v1.m]} {
        _error {The fixed typed finite Numeric worker is unavailable}
    }
    _finitePolynomialCheckSources
    set config {}
    set proof {}
    try {
        set channel [file tempfile config];close $channel
        set channel [file tempfile proof];close $channel
        file delete -force -- $proof
        set channel [open $config w]
        try {
            fconfigure $channel -encoding utf-8 -translation lf
            puts $channel {[retained_profile_guard]}
            puts $channel {finite_typed=1}
            foreach key {backend_path backend_sha256 python_executable control_path expected_functions} {
                puts $channel "$key=[_safeLine [dict get $retainedGuard $key] {original finite runtime control}]"
            }
        } finally {close $channel}
        set launcher [file join $moduleDir runtime finite_polynomial_worker.m]
        set command [list [dict get $retainedGuard octave] --quiet --no-gui --no-window-system \
            $launcher $worker $function $moduleDir $requestPath $responsePath $config $proof]
        _retainedGuardBudget [dict get $retainedGuard token] [_finitePolynomialRemaining]
        if {[catch {_retainedRunCommand $command} message options]} {
            if {[dict get $options -errorcode] eq {GXTXT MathematicalProvider FiniteChildFailed} &&
                [file isfile $responsePath] && [file size $responsePath]<=65536 &&
                [catch {::GX::ScientificTransportv1::readResult $responsePath} remote remoteOptions] &&
                [lrange [dict get $remoteOptions -errorcode] 0 1] eq {GXTXT SCIENTIFIC} &&
                [dict get $remoteOptions -errorcode] ne {GXTXT SCIENTIFIC TRANSPORT}} {
                return -options $remoteOptions $remote
            }
            return -options $options $message
        }
        _finitePolynomialCheckSources
        _finitePolynomialRemaining
        if {[_piecewiseExpressionGuardActive] &&
            (![file isfile $responsePath] || [file size $responsePath] > 262144)} {
            _error {The bounded expression transport response is unavailable or oversized}
        }
        _retainedGuardAdopt [dict get [::GX::ScientificTransportv1::readResult $proof] values]
    } finally {
        foreach path [list $config $proof] {
            if {$path ne {}} {file delete -force -- $path}
        }
    }
}

# Check the typed transport envelope before launching the held Numeric child.
proc ::GX::NumericAPIv1::_geometricPrefixPlanCheck {fields} {
    set names {coordinate_symbol index_symbol output_symbol input_unit output_unit column_indices visit_indices term_node policy_id binder_id convergence_claim_id empty_policy limits}
    if {[dict exists $fields empty_identity]} {lappend names empty_identity}
    if {[lsort [dict keys $fields]] ne [lsort $names]} {_error {Invalid geometric prefix plan fields}}
    foreach key {coordinate_symbol index_symbol output_symbol input_unit output_unit term_node policy_id binder_id convergence_claim_id empty_policy} {
        set node [dict get $fields $key]
        if {[dict get $node kind] ne {text} || [string length [dict get $node value]] > 256} {
            _error {Invalid geometric prefix source identity}
        }
    }
    foreach key {column_indices visit_indices} {
        set node [dict get $fields $key]
        if {[dict get $node kind] eq {empty}} continue
        if {[dict get $node kind] ne {array} || [llength [dict get $node real]] > 4096} {
            _error {Invalid geometric prefix index vector}
        }
    }
    set limits [dict get $fields limits]
    if {[dict get $limits kind] ne {struct} ||
        [lsort [dict keys [dict get $limits fields]]] ne [lsort {max_coordinates max_primitive_work max_retained_bytes max_terms timeout_ms}]} {
        _error {Invalid geometric prefix numerical limits}
    }
    dict for {key node} [dict get $limits fields] {
        if {[dict get $node kind] ne {array} || [llength [dict get $node real]] != 1} {_error {Invalid geometric prefix limit}}
    }
    if {[dict exists $fields empty_identity]} {
        set node [dict get $fields empty_identity]
        if {[dict get $node kind] ne {struct} || [lsort [dict keys [dict get $node fields]]] ne {unit value}
            || [dict get $node fields unit kind] ne {text} || [dict get $node fields unit value] ne {1}
            || [dict get $node fields value kind] ne {array} || [llength [dict get $node fields value real]] != 1
            || [lindex [dict get $node fields value real] 0] != 0.0} {_error {Invalid geometric prefix additive identity}}
    }
}


proc ::GX::NumericAPIv1::_piecewiseExpressionGuardActive {} {
    variable retainedGuard
    return [expr {[info exists retainedGuard] && [dict exists $retainedGuard finite_provider] &&
        [dict get $retainedGuard finite_provider] in {function.piecewise_real_v1 function.quantity_real_ast_v1 function.quantity_pointwise_sum_v1}}]
}

# Compare the typed request with the unit mapping held by the admitted Function actor.
proc ::GX::NumericAPIv1::_quantityExpressionCheckUnits {contract fields outputUnit} {
    set expected [dict get $contract symbol_units]
    if {$outputUnit ne [dict get $contract output_unit] || [lsort [dict keys $fields]] ne [lsort [dict keys $expected]]} {
        _error {Physical expression symbol names and output unit must match the admitted Function plan}
    }
    dict for {name node} $fields {
        if {[lsort [dict keys $node]] ne {kind value} || [dict get $node kind] ne {text} ||
            [dict get $node value] ne [dict get $expected $name]} {
            _error {A physical operand unit differs from the admitted Function plan}
        }
    }
    set registry [::GX::unitRegistryContextCapture]
    if {[dict get $registry fingerprint_sha256] ne [dict get $contract registry_sha256]} {
        _error {The unit registry changed after the physical Function plan was admitted}
    }
    foreach unit [lsort -unique [linsert [dict values $expected] end $outputUnit]] {
        if {![dict exists $registry context $unit] && $unit ni {1 s V V/s}} {
            _error {The physical Function requires a declared unit in the held registry}
        }
        set plan [::GX::unitRegistryRationalPowerPlan $unit 1 1]
        if {[dict get $plan coordinate_semantics] ne {homogeneous_quantity} ||
            [dict get $plan argument_offset] != 0 || [dict get $plan argument_to_base_scale] <= 0} {
            _error {A retained physical expression requires a positive homogeneous unit}
        }
    }
}

# The registered physical actor supplies the unit contract for this exact expression.
proc ::GX::NumericAPIv1::_quantityExpressionConsume {moduleId function family action operands options} {
    variable retainedGuard
    if {$moduleId ne {math.numeric} || $function ne {gxtxt_numeric_catalog_call_v1} ||
        $family ne {expression_evaluate} || $action ne {invoke} || [dict get $retainedGuard finite_consumed] ||
        [dict get $operands kind] ne {cell} || [llength [dict get $operands items]] != 3 ||
        [dict get $options kind] ne {struct} || [dict keys [dict get $options fields]] ne {output_unit} ||
        [dict get $options fields output_unit kind] ne {text}} {
        _error {The held physical Function requires one registered expression evaluation with its declared output unit}
    }
    lassign [dict get $operands items] expression symbols units
    if {[dict get $expression kind] ne {text} || [dict get $symbols kind] ne {struct} ||
        [dict get $units kind] ne {struct}} {_error {Invalid physical expression operands}}
    set text [dict get $expression value]
    if {[string bytelength $text] > 8192} {_error {Physical expression exceeds its byte limit}}
    set tokenPattern {v(?:0|[1-9][0-9]*)|[()+*/-]}
    if {[dict get $retainedGuard finite_provider] eq {function.quantity_real_ast_v1}} {
        # Only this registered AST projection emits the unary exponential.
        set tokenPattern [format {exp(?=\()|%s} $tokenPattern]
    }
    set tokens [regexp -all -inline $tokenPattern $text]
    if {[join $tokens {}] ne $text || [llength $tokens] > 1024} {_error {Unsupported physical expression syntax}}
    set ids [lsort -unique [lsearch -all -inline -glob $tokens {v*}]]
    if {![llength $ids] || [llength $ids] > 64 || $ids ne [lsort [dict keys [dict get $symbols fields]]] ||
        $ids ne [lsort [dict keys [dict get $units fields]]]} {
        _error {Physical expression symbols must match all declared unit and value fields}
    }
    _quantityExpressionCheckUnits [dict get $retainedGuard quantity_units] [dict get $units fields] [dict get $options fields output_unit value]
    set vectorLength 1
    foreach id $ids {
        set node [dict get $symbols fields $id]
        if {[lsort [dict keys $node]] ne {kind real shape} || [dict get $node kind] ne {array}} {
            _error {Invalid real operand in the physical expression}
        }
        set values [dict get $node real]
        set n [llength $values]
        if {$n < 1 || $n > 4096 || [dict get $node shape] ne [list $n 1] ||
            ($n > 1 && $vectorLength > 1 && $n != $vectorLength)} {
            _error {Physical expression operands require scalar or matching column vectors of up to 4096 values}
        }
        if {$n > 1} {set vectorLength $n}
        foreach value $values {
            if {![string is double -strict $value] ||
                [catch {expr {abs(double($value)) <= 1.7976931348623157e308}} finite] || !$finite} {
                _error {Physical expression operands must be finite}
            }
        }
    }
    _retainedSourceCheck
    dict set retainedGuard finite_consumed 1
}

proc ::GX::NumericAPIv1::_piecewiseExpressionConsume {moduleId function family action operands options} {
    variable retainedGuard
    if {$moduleId ne {math.numeric} || $function ne {gxtxt_numeric_catalog_call_v1} ||
        $family ne {expression_evaluate} || $action ne {invoke} ||
        [dict get $retainedGuard finite_consumed] || [dict get $operands kind] ne {cell} ||
        [llength [dict get $operands items]] != 3 || [dict get $options kind] ne {struct} ||
        [dict keys [dict get $options fields]] ne {output_unit} ||
        [dict get $options fields output_unit kind] ne {text} ||
        [dict get $options fields output_unit value] ne {1}} {
        _error {The held piecewise scope permits only one original dimensionless expression evaluation}
    }
    lassign [dict get $operands items] expression symbols units
    if {[dict get $expression kind] ne {text} || [dict get $symbols kind] ne {struct} ||
        [dict get $units kind] ne {struct}} {
        _error {Invalid piecewise expression operands}
    }
    set text [dict get $expression value]
    if {[string bytelength $text] > 8192 || ![regexp {^[xs0-9()+*/^-]+$} $text]} {
        _error {The selected piecewise expression contains unsupported syntax}
    }
    set identifiers [lsort -unique [regexp -all -inline {[a-z][a-z0-9]*} $text]]
    if {[lsearch -exact $identifiers x] < 0} {lappend identifiers x}
    set fields [lsort [dict keys [dict get $symbols fields]]]
    if {$fields ne [lsort $identifiers] || [llength $fields] > 64 ||
        [lsort [dict keys [dict get $units fields]]] ne $fields} {
        _error {The selected piecewise expression has unexpected symbol or Unit fields}
    }
    foreach name $fields {
        if {$name ne {x} && ![regexp {^s(0|[1-9][0-9]?)$} $name]} {
            _error {The selected piecewise expression has an invalid scalar slot}
        }
        set node [dict get $symbols fields $name]
        set unit [dict get $units fields $name]
        if {[lsort [dict keys $node]] ne {kind real shape} || [dict get $node kind] ne {array} ||
            [dict get $unit kind] ne {text} || [dict get $unit value] ne {1}} {
            _error {The piecewise expression requires real arrays in Unit 1}
        }
        set values [dict get $node real]
        set n [llength $values]
        if {$n < 1 || $n > 4096 || ($name ne {x} && $n != 1) ||
            [dict get $node shape] ne [list $n 1]} {
            _error {The selected piecewise operands exceed the pilot envelope}
        }
        foreach value $values {
            if {![string is double -strict $value] ||
                [catch {expr {abs(double($value)) <= 1.7976931348623157e308}} finite] || !$finite} {
                _error {The selected piecewise operands must be finite}
            }
        }
    }
    _retainedSourceCheck
    dict set retainedGuard finite_consumed 1
}
