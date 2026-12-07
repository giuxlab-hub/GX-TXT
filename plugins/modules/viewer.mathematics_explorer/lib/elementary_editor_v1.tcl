# Explicit editor transformations. No new UI controls or runtime evaluator.
# SPDX-License-Identifier: GPL-3.0-or-later
if {![llength [info commands ::GX::MathematicalElementary::parse]]} {
    source [file normalize [file join [file dirname [info script]] .. .. .. .. core tcl mathematical_elementary_v1.tcl]]
}
namespace eval ::GX::MathematicsExplorer::ElementaryEditor {
    variable names {pi e deg2rad rad2deg sind cosd tand product_to_sum sum_to_product trig_expand power_reduce trig_simplify}
    variable pattern {(^|[^A-Za-z0-9_.])((?:symbolic\.)?(?:product_to_sum|sum_to_product|trig_expand|power_reduce|trig_simplify)|pi|e|deg2rad|rad2deg|sind|cosd|tand)[[:space:]]*\(}
}
proc ::GX::MathematicsExplorer::ElementaryEditor::requested {text} {
    variable pattern
    return [regexp $pattern $text]
}
proc ::GX::MathematicsExplorer::ElementaryEditor::dimensionlessTree {node units} {
    # Trivial structural proof for the bounded elementary grammar only.
    # No SI-unit inference, conversion or numerical evaluation is done here.
    switch -- [lindex $node 0] {
        number {::GX::MathematicsExplorer::finiteNumber [lindex $node 1] {Literal}}
        symbol {
            set id [lindex $node 1]
            if {$id ni {pi e} && (![dict exists $units $id] || [dict get $units $id] ne {1})} {error {Not an explicitly dimensionless symbol}}
        }
        neg {dimensionlessTree [lindex $node 1] $units}
        call {dimensionlessTree [lindex $node 2] $units}
        binary {
            dimensionlessTree [lindex $node 2] $units
            dimensionlessTree [lindex $node 3] $units
        }
        default {error {Not an elementary tree}}
    }
}
proc ::GX::MathematicsExplorer::ElementaryEditor::dimensions {text units {target {}}} {
    # For exact unit-1 symbols and the existing elementary tree, every
    # supported operator has a dimensionless result. All richer expressions
    # and physical units still use the original Numeric dimensional owner.
    # Do not admit Worksheet-only spellings in the Mathematics grammar.
    if {$target in {{} 1} && ![regexp {numeric\.|^\s*=} $text] &&
        ![catch {dimensionlessTree [::GX::MathematicalElementary::parse $text] $units}]} {
        return [dict create dimension_label 1 output_unit 1 proof elementary_dimensionless_tree]
    }
    set fields {}
    foreach id [::GX::MathematicsExplorer::_m2References $text] {
        if {![dict exists $units $id]} {error "Unknown mathematical symbol '$id' in elementary expression"}
        dict set fields $id [::GX::ScientificTransportv1::text [dict get $units $id]]
    }
    ::GX::modulePublicApiActivate math.numeric NUMERIC_API_v1
    set args [list [::GX::ScientificTransportv1::text $text] [::GX::ScientificTransportv1::struct $fields]]
    if {$target ne {}} {lappend args [::GX::ScientificTransportv1::text $target]}
    set receipt [::GX::NumericAPIv1::callOperation expression_dimensions $args]
    if {[dict get $receipt schema] ne {gxtxt.expression_dimensions.v1} || [dict get $receipt expression] ne $text} {error {Unexpected Numeric dimensional receipt}}
    return $receipt
}
proc ::GX::MathematicsExplorer::ElementaryEditor::totalTree {node derived} {
    # The shared elementary rules can eliminate terms. Only apply them to
    # a real expression with no hidden domain restrictions. In particular
    # do not erase a pole, a derived function's excluded region, or a
    # missing variable by reducing a trigonometric identity to a constant.
    switch -- [lindex $node 0] {
        number {
            ::GX::MathematicsExplorer::finiteNumber [lindex $node 1] {Symbolic literal}
        }
        symbol {
            if {[lindex $node 1] in $derived} {error {Expand reusable definitions explicitly before applying a symbolic identity; their domain may be restricted}}
        }
        neg {totalTree [lindex $node 1] $derived}
        call {
            if {[lindex $node 1] ni {sin cos}} {error {Symbolic identity requires sine/cosine expressions without tangent poles}}
            totalTree [lindex $node 2] $derived
        }
        binary {
            lassign $node kind op left right
            totalTree $left $derived;totalTree $right $derived
            if {$op eq {/}} {
                if {[lindex $right 0] eq {number}} {
                    if {[::GX::MathematicsExplorer::finiteNumber [lindex $right 1] Divisor]==0.0} {error {Symbolic identity would change an undefined expression}}
                } elseif {$right ni {{symbol pi} {symbol e}}} {
                    error {Symbolic identity requires a literal nonzero denominator; keep expressions with possible poles unchanged}
                }
            }
            if {$op eq {^}} {
                if {[lindex $right 0] ne {number}} {error {Symbolic identity requires a literal positive integer exponent}}
                set exponent [::GX::MathematicsExplorer::finiteNumber [lindex $right 1] Exponent]
                if {$exponent<1 || $exponent>16 || $exponent!=int($exponent)} {error {Symbolic identity requires an integer exponent from 1 to 16}}
            }
        }
        default {error {Unsupported elementary tree}}
    }
}
proc ::GX::MathematicsExplorer::ElementaryEditor::scaleExpression {from to} {
    set scale [::GX::MathematicalElementary::angleScale $from $to]
    # Prefer the exact conventional symbolic ratio when the current
    # registered scale is that definition. Preserve a different registered
    # positive scale rather than silently assuming the standard one.
    if {$from eq {deg} && $to eq {rad} && $scale==acos(-1.0)/180.0} {return {(pi/180)}}
    if {$from eq {rad} && $to eq {deg} && abs($scale-180.0/acos(-1.0))<=abs($scale)*1e-15} {return {(180/pi)}}
    return [format %.17g $scale]
}
proc ::GX::MathematicsExplorer::ElementaryEditor::expand {text units derived {depth 0} {counterName {}}} {
    variable pattern
    if {$depth>16 || [string length $text]>8192} {error {Elementary editor expression exceeds its size or nesting bound}}
    if {$counterName eq {}} {set counter 0} else {upvar 1 $counterName counter}
    # Ordinary saved expressions pass unchanged. No tokenization or worker
    # startup unless the user explicitly enters one of the new commands.
    while {[regexp -indices $pattern $text match boundary name]} {
        if {[incr counter]>32} {error {At most 32 elementary editor commands per expression}}
        lassign $name first last
        set command [string range $text $first $last]
        set open [lindex $match 1]
        set count 1;set end [expr {$open+1}]
        for {} {$end<[string length $text]} {incr end} {
            set ch [string index $text $end]
            if {$ch eq {(}} {incr count}
            if {$ch eq {)}} {incr count -1;if {$count==0} break}
            if {$count>48} {error {Elementary editor expression nesting exceeds 48}}
        }
        if {$count!=0} {error "Missing ')' after $command"}
        set arg [string range $text [expr {$open+1}] [expr {$end-1}]]
        set short [string map {symbolic. {}} $command]
        if {$short in {pi e}} {
            if {[string trim $arg] ne {}} {error "${short}() takes no arguments"}
            set replacement $short
        } else {
            if {[string trim $arg] eq {}} {error "An expression is required for $command"}
            set arg [expand $arg $units $derived [expr {$depth+1}] counter]
            if {$short in {deg2rad rad2deg sind cosd tand}} {
                # Original Numeric expressions normalize dimensionless
                # quantities. These commands explicitly convert angle
                # coordinates entered with unit 1; typed rad/deg remain
                # available through the existing Trigonometry Study.
                dimensions $arg $units 1
                set scale [scaleExpression deg rad]
                if {$short eq {rad2deg}} {set scale [scaleExpression rad deg]}
                set converted "(($arg)*$scale)"
                if {$short in {sind cosd tand}} {
                    set replacement "[string range $short 0 end-1]($converted)"
                } else {set replacement $converted}
            } else {
                set ast [::GX::MathematicalElementary::parse $arg]
                totalTree $ast $derived
                set transformed [::GX::MathematicalElementary::walk $ast $short]
                set rendered [::GX::MathematicalElementary::render $transformed]
                # The original unit owner's subtraction constraint checks
                # BOTH expressions and requires their dimensions to agree.
                # This avoids launching two Numeric workers for one identity.
                set pair "($arg)-($rendered)"
                if {[string length $pair]<=8192} {
                    dimensions $pair $units
                } else {
                    set before [dimensions $arg $units]
                    set after [dimensions $rendered $units [dict get $before output_unit]]
                    if {[dict get $before dimension_label] ne [dict get $after dimension_label]} {error {Elementary identity changed expression dimensions}}
                }
                set replacement "($rendered)"
            }
        }
        # A standalone command stores the readable result without an
        # unnecessary outer pair. Embedded commands retain grouping.
        if {[string trim [string range $text 0 [expr {$first-1}]]] eq {} && [string trim [string range $text [expr {$end+1}] end]] eq {} &&
            [string index $replacement 0] eq {(} && [string index $replacement end] eq {)}} {
            set replacement [string range $replacement 1 end-1]
        }
        set text [string replace $text $first $end $replacement]
        if {[string length $text]>8192} {error {Expanded elementary expression exceeds 8192 characters}}
    }
    return $text
}
proc ::GX::MathematicsExplorer::ElementaryEditor::field {record key units derived} {
    if {[dict exists $record $key] && [requested [dict get $record $key]]} {
        dict set record $key [expand [dict get $record $key] $units $derived]
    }
    return $record
}
proc ::GX::MathematicsExplorer::ElementaryEditor::normalizeState2 {state} {
    if {![requested $state]} {return $state}
    # Only inspect model expressions; no modification to presentation or
    # workspace schema. On Apply, the existing editor displays the result.
    set units [dict create x [dict get $state x_unit]];set derived {}
    foreach p [dict get $state parameters] {dict set units [dict get $p id] [dict get $p unit]}
    foreach d [dict get $state definitions] {dict set units [dict get $d id] [dict get $d unit];lappend derived [dict get $d id]}
    foreach system [dict get $state systems] {
        foreach u [dict get $system unknowns] {dict set units [dict get $u id] [dict get $u unit];lappend derived [dict get $u id]}
    }
    set items {}
    foreach d [dict get $state definitions] {lappend items [field $d expression $units $derived]}
    dict set state definitions $items
    set systems {}
    foreach system [dict get $state systems] {
        set equations {}
        foreach equation [dict get $system equations] {
            set equation [field $equation rhs $units $derived]
            dict for {key text} [dict get $equation coefficients] {
                if {[requested $text]} {dict set equation coefficients $key [expand $text $units $derived]}
            }
            lappend equations $equation
        }
        dict set system equations $equations;lappend systems $system
    }
    dict set state systems $systems
    set functions {}
    foreach fn [dict get $state functions] {
        set local $units;set localDerived $derived
        foreach p [dict get $fn parameters] {
            set id [dict get $p id];dict set local $id [dict get $p unit]
            set index [lsearch -exact $localDerived $id]
            if {$index>=0} {set localDerived [lreplace $localDerived $index $index]}
        }
        foreach d [dict get $fn definitions] {dict set local [dict get $d id] [dict get $d unit];lappend localDerived [dict get $d id]}
        set definitions {}
        foreach d [dict get $fn definitions] {lappend definitions [field $d expression $local $localDerived]}
        dict set fn definitions $definitions
        set branches {}
        foreach b [dict get $fn branches] {
            foreach key {expression lower upper} {set b [field $b $key $local $localDerived]}
            set exclusions {}
            foreach ex [dict get $b exclusions] {
                foreach key {lower upper} {set ex [field $ex $key $local $localDerived]}
                lappend exclusions $ex
            }
            dict set b exclusions $exclusions;lappend branches $b
        }
        dict set fn branches $branches;lappend functions $fn
    }
    dict set state functions $functions
    return $state
}
