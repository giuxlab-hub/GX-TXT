# SPDX-License-Identifier: GPL-3.0-or-later
# Edit a copy of an admitted C02 expression using the original schema-2 owner.
namespace eval ::GX::MathematicsExplorer {}

proc ::GX::MathematicsExplorer::_projectionRefuse {reason message} {
    return -code error -errorcode [list GXTXT MathematicsExplorer FunctionProjection $reason] $message
}

proc ::GX::MathematicsExplorer::_projectionScalar {value} {
    switch -- [dict get $value kind] {
        binary64 {
            set bits [dict get $value bits]
            binary scan [binary decode hex $bits] Q value64
            if {$bits eq {8000000000000000}} {return -0.0}
        }
        integer {
            set exact [dict get $value decimal]
            if {abs($exact)>9007199254740992} {_projectionRefuse Precision {An integer exceeds the exact schema-2 numeric range}}
            set value64 [expr {double($exact)}]
        }
        rational {
            set numerator [dict get $value numerator]
            set denominator [dict get $value denominator]
            if {abs($numerator)>9007199254740992 || $denominator<1 || $denominator>4503599627370496 ||
                ($denominator & ($denominator-1)) != 0} {
                _projectionRefuse Precision {The rational value has no supported exact schema-2 numeric representation}
            }
            set value64 [expr {double($numerator)/$denominator}]
        }
        default {_projectionRefuse Precision {The declared scalar representation cannot be copied to schema 2}}
    }
    return [format %.17g [finiteNumber $value64 {Declared scalar}]]
}

proc ::GX::MathematicsExplorer::_projectionUnit {unit fingerprint} {
    if {[dict get $unit quantity_semantics] ne {linear} || [dict get $unit registry_context_sha256] ne $fingerprint} {
        _projectionRefuse Units {The source requires a different Unit Registry context or quantity semantics}
    }
    set name [dict get $unit unit_id]
    if {[catch {_m2Unit $name}]} {_projectionRefuse Units {The original declared Unit is unavailable for schema-2 arithmetic}}
    return $name
}

proc ::GX::MathematicsExplorer::_projectionRegions {domain input inputUnit fingerprint} {
    if {[dict get $domain status] ne {available} || [dict get $domain orientation] ne {direct} ||
        [dict get $domain coordinate_order] ne [list $input] || [llength [dict get $domain coordinates]]!=1} {
        _projectionRefuse Domain {Schema 2 requires one direct independent coordinate and explicit intervals}
    }
    set coordinate [lindex [dict get $domain coordinates] 0]
    if {[dict get $coordinate symbol_id] ne $input || [dict get $coordinate role] ne {independent} ||
        [_projectionUnit [dict get $coordinate unit] $fingerprint] ne $inputUnit} {
        _projectionRefuse Domain {Domain coordinate and declared input Unit differ}
    }
    set representation [dict get $domain representation]
    set regions [dict get $representation regions]
    if {[dict get $representation kind] ne {cartesian_regions} || ![llength $regions] || [llength $regions]>32} {
        _projectionRefuse Domain {Schema 2 requires one to 32 explicit interval regions}
    }
    set result {}
    foreach region $regions {
        set intervals [dict get $region intervals]
        if {[llength $intervals]!=1 || [llength [dict get $region exclusions]]} {
            _projectionRefuse Domain {Only explicit single-coordinate interval components can be copied}
        }
        set interval [lindex $intervals 0]
        set lower [dict get $interval lower]
        set upper [dict get $interval upper]
        if {[dict get $interval symbol_id] ne $input || [dict get $lower kind] ne {finite} || [dict get $upper kind] ne {finite}} {
            _projectionRefuse Domain {Unbounded or unrelated domain coordinates cannot be copied}
        }
        set lo [_projectionScalar [dict get $lower value]]
        set hi [_projectionScalar [dict get $upper value]]
        set lc [expr {[dict get $interval lower_closed] ? 1 : 0}]
        set uc [expr {[dict get $interval upper_closed] ? 1 : 0}]
        if {$lo>$hi || ($lo==$hi && (!$lc || !$uc))} {_projectionRefuse Domain {A declared domain component is empty}}
        lappend result [list $lo $hi $lc $uc]
    }
    set result [lsort -real -index 0 [lsort -real -index 1 $result]]
    set previous -Inf
    set closed 0
    foreach region $result {
        lassign $region lo hi lc uc
        if {$lo<$previous || ($lo==$previous && $lc && $closed)} {
            _projectionRefuse Domain {Overlapping intervals cannot be copied as ordered schema-2 branches}
        }
        set previous $hi
        set closed $uc
    }
    return $result
}

proc ::GX::MathematicsExplorer::_projectionExpr {id nodes references cacheName {depth 0}} {
    upvar 1 $cacheName cache
    if {$depth>64} {_projectionRefuse Expression {The expression nesting exceeds the editable projection budget}}
    if {[dict exists $cache $id]} {return [dict get $cache $id]}
    set node [dict get $nodes $id]
    set op [dict get $node operator_id]
    set attrs [dict get $node attributes]
    set children [dict get $node children]
    switch -regexp -- $op {
        {^gxtxt\.math\.(symbol|parameter|constant)\.reference\.v1$} {
            set key [list $op [dict get $attrs symbol_id]]
            if {![dict exists $references $key]} {_projectionRefuse Expression {The expression refers to a symbol without an editable declaration}}
            set text [dict get $references $key]
        }
        {^gxtxt\.math\.literal\.scalar\.v1$} {
            set text "([_projectionScalar [dict get $attrs value]])"
        }
        {^gxtxt\.math\.arithmetic\.(add|subtract|multiply|divide|power)\.v1$} {
            regexp {\.([a-z]+)\.v1$} $op -> name
            lassign $children first second
            set left [_projectionExpr $first $nodes $references cache [expr {$depth+1}]]
            set right [_projectionExpr $second $nodes $references cache [expr {$depth+1}]]
            set operator [dict get {add + subtract - multiply * divide / power ^} $name]
            set text "($left $operator $right)"
        }
        {^gxtxt\.math\.arithmetic\.(positive|negative)\.v1$} {
            set sign [expr {$op eq {gxtxt.math.arithmetic.negative.v1}?{-}:{+}}]
            set term [_projectionExpr [lindex $children 0] $nodes $references cache [expr {$depth+1}]]
            set text "(${sign}($term))"
        }
        {^gxtxt\.math\.function\.(sin|cos|tan|exp|log|log10|sqrt|abs)\.v1$} {
            regexp {\.([a-z0-9]+)\.v1$} $op -> name
            set term [_projectionExpr [lindex $children 0] $nodes $references cache [expr {$depth+1}]]
            set text "${name}($term)"
        }
        default {_projectionRefuse Expression "The installed schema-2 expression cannot represent $op"}
    }
    if {[string length $text]>8192} {_projectionRefuse Expression {The expanded expression exceeds the editable schema-2 size}}
    dict set cache $id $text
    return $text
}

proc ::GX::MathematicsExplorer::_projectionGuardEdge {id nodes constants input inputUnit} {
    set node [dict get $nodes $id]
    set op [dict get $node operator_id]
    set relations {
        gxtxt.math.relation.greater.v1 {lower 0}
        gxtxt.math.relation.greater_equal.v1 {lower 1}
        gxtxt.math.relation.less.v1 {upper 0}
        gxtxt.math.relation.less_equal.v1 {upper 1}
    }
    if {![dict exists $relations $op] || [llength [dict get $node children]]!=2} {
        _projectionRefuse Branches {A branch guard needs an explicit lower or upper coordinate comparison}
    }
    lassign [dict get $node children] left right
    set coordinate [dict get $nodes $left]
    set bound [dict get $nodes $right]
    if {[dict get $coordinate operator_id] ne {gxtxt.math.symbol.reference.v1} ||
        [dict get $coordinate attributes symbol_id] ne $input ||
        [dict get $bound operator_id] ne {gxtxt.math.constant.reference.v1}} {
        _projectionRefuse Branches {A branch bound must compare the declared coordinate with an exact assigned constant}
    }
    set constant [dict get $constants [dict get $bound attributes symbol_id]]
    if {[dict get $constant unit] ne $inputUnit} {
        _projectionRefuse Branches {A branch boundary constant must have the exact declared coordinate Unit}
    }
    return [list {*}[dict get $relations $op] [dict get $constant value]]
}

proc ::GX::MathematicsExplorer::_projectionGuard {id nodes constants input inputUnit {depth 0}} {
    if {$depth>31} {_projectionRefuse Branches {Branch interval alternatives exceed the schema-2 component budget}}
    set node [dict get $nodes $id]
    set children [dict get $node children]
    if {[llength $children]!=2} {_projectionRefuse Branches {A branch guard must specify an exact interval or interval union}}
    lassign $children first second
    switch -- [dict get $node operator_id] {
        gxtxt.math.condition.and.v1 {
            lassign [_projectionGuardEdge $first $nodes $constants $input $inputUnit] side1 closed1 value1
            lassign [_projectionGuardEdge $second $nodes $constants $input $inputUnit] side2 closed2 value2
            if {$side1 ne {lower} || $side2 ne {upper}} {
                _projectionRefuse Branches {The original branch guard must provide both ordered endpoints}
            }
            return [list [list $value1 $value2 $closed1 $closed2]]
        }
        gxtxt.math.condition.or.v1 {
            set intervals [_projectionGuard $first $nodes $constants $input $inputUnit [expr {$depth+1}]]
            if {[llength $intervals]>=32} {_projectionRefuse Branches {A branch has too many interval alternatives}}
            # The saved Workspace producer folds OR from the left, with one exact interval on the right.
            if {[dict get $nodes $second operator_id] ne {gxtxt.math.condition.and.v1}} {
                _projectionRefuse Branches {The branch union does not follow the saved Workspace interval grammar}
            }
            return [concat $intervals [_projectionGuard $second $nodes $constants $input $inputUnit [expr {$depth+1}]]]
        }
        default {_projectionRefuse Branches {General branch predicates cannot be converted to schema-2 interval bounds}}
    }
}

proc ::GX::MathematicsExplorer::_projectionBranch {id label expression intervals} {
    lassign [lindex $intervals 0] lo unused lc
    lassign [lindex $intervals end] unused hi unused uc
    set exclusions {}
    set prior {}
    foreach interval $intervals {
        lassign $interval nextLower upper nextClosed upperClosed
        if {$prior ne {}} {
            lassign $prior previousUpper previousClosed
            if {$nextLower<$previousUpper || ($nextLower==$previousUpper && $previousClosed && $nextClosed)} {
                _projectionRefuse Branches {Intervals within a branch overlap or change source order}
            }
            if {$nextLower>$previousUpper || (!$previousClosed && !$nextClosed)} {
                lappend exclusions [dict create lower $previousUpper upper $nextLower \
                    lower_closed [expr {!$previousClosed}] upper_closed [expr {!$nextClosed}]]
            }
        }
        set prior [list $upper $upperClosed]
    }
    return [dict create id $id label $label expression $expression lower $lo upper $hi lower_closed $lc \
        upper_closed $uc samples 0 sampling uniform explicit_x {} exclusions $exclusions]
}

proc ::GX::MathematicsExplorer::_projectionBranches {root nodes refs constants regions input inputUnit} {
    set branches {}
    set cache {}
    set exprNode [dict get $nodes $root]
    if {[dict get $exprNode operator_id] ne {gxtxt.math.piecewise.v1}} {
        set expression [_projectionExpr $root $nodes $refs cache]
        foreach interval $regions {
            set ordinal [expr {[llength $branches]+1}]
            lappend branches [_projectionBranch region$ordinal "Region $ordinal" $expression [list $interval]]
        }
        return $branches
    }
    set attributes [dict get $exprNode attributes]
    if {[dict get $attributes selection_policy] ne {disjoint_domains} ||
        [dict get $attributes unmatched_policy] ne {undefined}} {
        _projectionRefuse Branches {Overlapping, ordered-choice or default-valued piecewise branches cannot be copied}
    }
    set covered {}
    set previousUpper -Inf
    set previousClosed 0
    foreach case [dict get $exprNode children] {
        set node [dict get $nodes $case]
        if {[dict get $node operator_id] ne {gxtxt.math.piecewise.branch.v1} ||
            [llength [dict get $node children]]!=2} {
            _projectionRefuse Branches {The piecewise source lacks original branch records}
        }
        set id [dict get $node attributes branch_id]
        if {[catch {_m2Id $id}]} {_projectionRefuse Branches {An original branch identity is unavailable in schema 2}}
        lassign [dict get $node children] guard body
        set intervals [_projectionGuard $guard $nodes $constants $input $inputUnit]
        set expression [_projectionExpr $body $nodes $refs cache]
        set branch [_projectionBranch $id $id $expression $intervals]
        set lower [dict get $branch lower]
        if {$lower<$previousUpper || ($lower==$previousUpper && $previousClosed && [dict get $branch lower_closed])} {
            _projectionRefuse Branches {Original branch order or interleaved intervals cannot be copied}
        }
        set previousUpper [dict get $branch upper]
        set previousClosed [dict get $branch upper_closed]
        lappend branches $branch
        lappend covered {*}$intervals
        if {[llength $covered]>32} {_projectionRefuse Branches {Too many explicit branch intervals}}
    }
    if {$covered ne $regions} {
        _projectionRefuse Branches {Exact branch intervals do not match the Function definition and evaluation domains}
    }
    return $branches
}

proc ::GX::MathematicsExplorer::projectFunctionToState2 {source} {
    try {
        return [_projectAdmittedFunction2 $source]
    } trap {GXTXT MathematicsExplorer FunctionProjection} {message options} {
        return -options $options $message
    } on error {message options} {
        _projectionRefuse InvalidSource "The declared Function cannot be copied to an editable schema-2 model: $message"
    }
}

proc ::GX::MathematicsExplorer::_projectAdmittedFunction2 {source} {
    set provider [dict get $source provider provider_id]
    set definition [dict get $source definition]
    if {[dict get $source schema] ne {gxtxt.mathematical.function.proposal.v4} ||
        $provider ni {function.scalar_real_ast_v1 function.quantity_real_ast_v1} ||
        [dict get $definition kind] ne {expression_ast} || [llength [dict get $definition binders]]} {
        _projectionRefuse UnsupportedModel {This Function needs a scientific model or expression construct outside editable schema 2}
    }
    if {[dict get $source inference status] ne {not_applicable} ||
        [llength [dict get $source convergence claims]] || [llength [dict get $source scientific_assumptions]] ||
        [llength [dict get $source evaluation_policy assumptions]] ||
        [llength [dict get $source evaluation_policy finite_policies]]} {
        _projectionRefuse ScientificClaims {Inference, convergence, or scientific assumptions require the original Function owner}
    }
    set domains [dict get $source domains]
    foreach slot {training held_validation} {
        if {[dict get $domains $slot status] ne {not_applicable}} {
            _projectionRefuse ScientificClaims {Training or held validation belongs to the original Function}
        }
    }
    set fingerprint [dict get [::GX::unitRegistryContextCapture] fingerprint_sha256]
    if {[dict get $source unit_context fingerprint_sha256] ne $fingerprint} {
        _projectionRefuse Units {The published Function uses a different Unit Registry context}
    }
    set symbols {}
    set inputs {}
    set outputs {}
    set units {}
    foreach symbol [dict get $source symbols] {
        set id [dict get $symbol id]
        set type [dict get $symbol type]
        set role [dict get $symbol role]
        if {[dict get $type kind] ne {scalar} || [dict get $type number_kind] ne {real} ||
            [llength [dict get $type shape]] || $role ni {free_input output parameter constant}} {
            _projectionRefuse Symbols {Only scalar real input, output, fixed parameters and constants are editable}
        }
        dict set units $id [_projectionUnit [dict get $type unit] $fingerprint]
        dict set symbols $id $symbol
        if {$role eq {free_input}} {lappend inputs $id}
        if {$role eq {output}} {lappend outputs $id}
    }
    if {[llength $inputs]!=1 || [llength $outputs]!=1 || [dict get $definition output_symbol_ids] ne $outputs} {
        _projectionRefuse Symbols {An editable model requires exactly one input and one output}
    }
    lassign $inputs input
    lassign $outputs output
    set inputUnit [dict get $units $input]
    set outputUnit [dict get $units $output]
    set regions [_projectionRegions [dict get $domains definition] $input $inputUnit $fingerprint]
    if {$regions ne [_projectionRegions [dict get $domains admitted_evaluation] $input $inputUnit $fingerprint]} {
        _projectionRefuse Domain {Definition and evaluation support differ and cannot become one editable domain}
    }
    set refs [dict create [list gxtxt.math.symbol.reference.v1 $input] x]
    set parameters {}
    foreach parameter [dict get $source parameters] {
        set id [dict get $parameter symbol_id]
        set value [dict get $parameter value]
        if {[dict get $parameter declaration_role] ne {fixed} || [llength [dict get $parameter constraint_node_ids]] ||
            [dict get $value kind] ne {scalar} || [dict get $value component fit_role] ne {fixed} ||
            [dict get $value component covariance_binding kind] ne {not_applicable}} {
            _projectionRefuse Parameters {Only fixed scalar parameters without constraints or covariance can be copied}
        }
        if {[catch {_m2Id $id}]} {_projectionRefuse Parameters {A parameter name is reserved or unavailable in schema 2}}
        lappend parameters [dict create id $id label [dict get $symbols $id label] description {} group Imported \
            unit [dict get $units $id] value [_projectionScalar [dict get $value value]] slider {mode none min -1 max 1}]
        dict set refs [list gxtxt.math.parameter.reference.v1 $id] $id
    }
    set constants {}
    foreach constant [dict get $source constants] {
        set id [dict get $constant symbol_id]
        set assignment [dict get $symbols $id declared_assignment]
        if {[dict get $assignment kind] ne {scalar}} {
            _projectionRefuse Constants {Only assigned scalar constants can be copied}
        }
        set value [_projectionScalar [dict get $assignment value]]
        set unit [dict get $units $id]
        dict set constants $id [dict create value $value unit $unit]
        if {$unit eq {1}} {dict set refs [list gxtxt.math.constant.reference.v1 $id] "($value)"}
    }
    set nodes {}
    foreach node [dict get $definition nodes] {dict set nodes [dict get $node id] $node}
    set branches [_projectionBranches [dict get $definition root_node_id] $nodes $refs $constants $regions $input $inputUnit]
    set title [dict get $source metadata title]
    set fn [dict create id imported_function label [dict get $symbols $output label] enabled 1 output_unit $outputUnit \
        parameters {} definitions {} branches $branches]
    set state [initialState2]
    set state [dict replace $state title $title xmin [lindex $regions 0 0] xmax [lindex $regions end 1] \
        x_unit $inputUnit parameters $parameters functions [list $fn] selected_function imported_function]
    return [validateState2 $state]
}
