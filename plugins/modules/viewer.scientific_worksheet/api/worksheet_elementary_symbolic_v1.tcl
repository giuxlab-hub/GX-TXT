# Worksheet-owned elementary formula extensions.
# SPDX-License-Identifier: GPL-3.0-or-later
# No evaluation of user-supplied Tcl, Python or Octave code. The symbolic
# grammar has a finite vocabulary and explicit, bounded rewrite rules.
namespace eval ::GX::ScientificWorksheet::Elementary {
    variable catalog {}
}
proc ::GX::ScientificWorksheet::Elementary::catalog {} {
    variable catalog
    if {[dict size $catalog]} {return $catalog}
    foreach {name arguments summary example} {
        pi {} {Mathematical constant pi (circle constant)} {pi()}
        e {} {Mathematical constant e (Euler's number)} {e()}
        deg2rad {angle} {Convert degrees to radians using the CORE Unit Registry} {deg2rad(45)}
        rad2deg {angle} {Convert radians to degrees using the CORE Unit Registry} {rad2deg(pi()/4)}
        sind {angle} {Sine of an angle explicitly expressed in degrees} {sind(30)}
        cosd {angle} {Cosine of an angle explicitly expressed in degrees} {cosd(60)}
        tand {angle} {Tangent of an angle explicitly expressed in degrees} {tand(45)}
        symbolic.product_to_sum {expression} {Product-to-sum identities for sine and cosine, including squared terms} {symbolic.product_to_sum("2*cos(w*t+phi)*cos(w*t)")}
        symbolic.sum_to_product {expression} {Sum-to-product identities for sine and cosine (Werner inverse / prosthaphaeresis)} {symbolic.sum_to_product("sin(a)+sin(b)")}
        symbolic.trig_expand {expression} {Expand sine and cosine of a sum, difference or double angle} {symbolic.trig_expand("sin(a+b)")}
        symbolic.power_reduce {expression} {Reduce squared sine and cosine to half-angle power identities} {symbolic.power_reduce("sin(a)^2")}
        symbolic.trig_simplify {expression} {Simplify selected exact trigonometric identities, including the Pythagorean identity} {symbolic.trig_simplify("sin(a)^2+cos(a)^2")}
        symbolic.evaluate {expression bindings} {Evaluate a bounded symbolic expression at explicit real scalar bindings, dimensionless or rad; angles in radians} {symbolic.evaluate("sin(a)+cos(b)",record("a",pi()/2,"b",0))}
    } {
        set meta [dict create id $name worksheet_name $name provider_id viewer.scientific_worksheet api_id SCIENTIFIC_WORKSHEET_API_v1 summary $summary arguments $arguments signature {} worksheet_category formula worksheet_local_formula 1 worksheet_template $example worksheet_example "=$example"]
        # Tcl variable interpolation must not treat a signature as an array.
        dict set meta signature [format {%s(%s)} $name [join $arguments {, }]]
        if {$name in {deg2rad rad2deg}} {
            dict set meta shape_semantics {scalar/vector/matrix, same shape; at most 20000 elements}
            dict set meta unit_behavior {Accepts an unlabelled value or the declared source angle unit; returns the target angle unit}
        } elseif {$name in {sind cosd tand}} {
            dict set meta shape_semantics {scalar/vector/matrix, same shape; at most 20000 elements}
            dict set meta unit_behavior {Input degrees; output dimensionless}
        } elseif {[string match symbolic.* $name]} {
            dict set meta shape_semantics {Bounded expression text; transformations return text, evaluation returns a scalar}
            dict set meta unit_behavior {Real symbolic variables; trigonometric arguments are radians; evaluation accepts dimensionless or radian scalar bindings}
        } else {
            dict set meta shape_semantics scalar
            dict set meta unit_behavior dimensionless
        }
        dict set catalog $name $meta
    }
    return $catalog
}
proc ::GX::ScientificWorksheet::Elementary::find {query exact} {
    set result {}
    dict for {name meta} [catalog] {
        if {$exact ? $name eq $query : ($query eq {} || [string first [string tolower $query] [string tolower "$name [dict get $meta summary]"]] >= 0)} {
            dict set result $name $meta
        }
    }
    return $result
}
proc ::GX::ScientificWorksheet::Elementary::constant {name} {
    switch -- $name {
        pi {return [expr {acos(-1.0)}]}
        e {return [expr {exp(1.0)}]}
        default {error {Unknown elementary constant}}
    }
}
proc ::GX::ScientificWorksheet::Elementary::finite {value} {
    if {![string is double -strict $value] || [catch {expr {abs(double($value))<Inf}} ok] || !$ok} {error {A finite real number is required}}
    return [expr {double($value)}]
}
proc ::GX::ScientificWorksheet::Elementary::angle {item from to} {
    set kind [dict get $item kind];set unit [dict get $item unit]
    if {$kind ni {scalar vector matrix} || ([dict exists $item mixed_units] && [dict get $item mixed_units])} {error {Angle conversion requires a homogeneous real scalar, vector or matrix}}
    if {$unit ni [list {} 1 $from]} {error "Angle conversion requires $from, not '$unit'"}
    set values [dict get $item value];set n [llength $values]
    if {$n<1 || $n>20000 || ($kind eq {scalar} && $n!=1)} {error {Invalid bounded angle array size}}
    if {$kind eq {matrix}} {
        lassign [dict get $item shape] rows cols
        if {$rows<1 || $cols<1 || $rows*$cols!=$n} {error {Invalid angle matrix shape}}
    }
    # CORE is the unit-definition authority. Obtain its affine conversion
    # once, rather than parsing the registered expression for every sample.
    set scale [::GX::MathematicalElementary::angleScale $from $to]
    set result [lmap x $values {finite [expr {[finite $x]*$scale}]}]
    set out [::GX::ScientificWorksheet::_value [expr {$kind eq {scalar}?[lindex $result 0]:$result}] $to $kind]
    if {$kind eq {matrix}} {dict set out shape [dict get $item shape]}
    return $out
}
proc ::GX::ScientificWorksheet::Elementary::degreeTrig {name item} {
    set rad [angle $item deg rad]
    set action [string range $name 0 end-1]
    set kind [dict get $rad kind];set values [dict get $rad value];set shape {}
    if {$kind eq {matrix}} {
        set shape [dict get $rad shape];lassign $shape rows cols
        set nested {}
        for {set i 0} {$i<$rows} {incr i} {lappend nested [lrange $values [expr {$i*$cols}] [expr {($i+1)*$cols-1}]]}
        set values $nested
    }
    # Use the original Numeric kernel, including its error policy.
    ::GX::modulePublicApiActivate math.numeric NUMERIC_API_v1
    set raw [::GX::NumericAPIv1::arrayUnary $action [dict create kind $kind value $values]]
    set result [dict get $raw values]
    set type [dict get [::GX::NumericAPIv1::resultTypes] values]
    if {$type eq {matrix}} {set result [concat {*}$result]}
    if {[llength $result]!=[llength [dict get $rad value]]} {error {Unexpected angle function result shape}}
    set out [::GX::ScientificWorksheet::_value $result {} $kind]
    if {$shape ne {}} {dict set out shape $shape}
    return $out
}
proc ::GX::ScientificWorksheet::Elementary::call {name args} {
    set meta [dict get [catalog] $name]
    if {[llength $args]!=[llength [dict get $meta arguments]]} {error "Wrong number of arguments for $name"}
    switch -- $name {
        pi - e {return [::GX::ScientificWorksheet::_value [constant $name]]}
        deg2rad {return [angle [lindex $args 0] deg rad]}
        rad2deg {return [angle [lindex $args 0] rad deg]}
        sind - cosd - tand {return [degreeTrig $name [lindex $args 0]]}
    }
    set source [lindex $args 0]
    if {[dict get $source kind] ne {text}} {error {A symbolic expression must be supplied as quoted text or a text cell}}
    set ast [parse [dict get $source value]]
    if {$name eq {symbolic.evaluate}} {
        set binding [lindex $args 1]
        if {[dict get $binding kind] ne {record}} {error {Symbol bindings must be a record of named scalar values}}
        set bindings {}
        dict for {key item} [dict get $binding value] {
            if {$key in {pi e} || ![regexp {^[A-Za-z_][A-Za-z0-9_]*$} $key] || [dict get $item kind] ne {scalar} || [dict get $item unit] ni {{} 1 rad} || ([dict exists $item mixed_units] && [dict get $item mixed_units])} {error "Invalid dimensionless or radian scalar binding '$key'"}
            dict set bindings $key [finite [dict get $item value]]
        }
        return [::GX::ScientificWorksheet::_value [evaluate $ast $bindings]]
    }
    set mode [string range $name [string length symbolic.] end]
    return [::GX::ScientificWorksheet::_value [render [walk $ast $mode]] {} text]
}
# Parser reuses the Worksheet tokenizer, but never the Worksheet evaluator:
# identifiers inside the quoted expression are symbolic variables, not cells.
# Conventional precedence: exponentiation before unary minus, right associative.
# Both Viewers use the same inert symbolic tree and rewrite rules.
if {![llength [info commands ::GX::MathematicalElementary::parse]]} {
    source [file normalize [file join [file dirname [info script]] .. .. .. .. core tcl mathematical_elementary_v1.tcl]]
}
proc ::GX::ScientificWorksheet::Elementary::parse {text} {return [::GX::MathematicalElementary::parse $text]}
proc ::GX::ScientificWorksheet::Elementary::walk {node mode} {return [::GX::MathematicalElementary::walk $node $mode]}
proc ::GX::ScientificWorksheet::Elementary::render {node} {return [::GX::MathematicalElementary::render $node]}
proc ::GX::ScientificWorksheet::Elementary::evaluate {a bindings} {
    # The Worksheet's scalar arithmetic is the existing numerical owner.
    # This interpreter dispatches only fixed real operations, no source eval.
    switch -- [lindex $a 0] {
        number {
            if {[scan [lindex $a 1] %f result]!=1} {error {Invalid numeric literal}}
            return [finite $result]
        }
        symbol {
            set name [lindex $a 1]
            if {$name in {pi e}} {return [constant $name]}
            if {![dict exists $bindings $name]} {error "Missing symbolic binding '$name'"}
            return [dict get $bindings $name]
        }
        neg {return [finite [expr {-[evaluate [lindex $a 1] $bindings]}]]}
        call {
            set x [evaluate [lindex $a 2] $bindings]
            switch -- [lindex $a 1] {
                sin {return [finite [expr {sin($x)}]]}
                cos {return [finite [expr {cos($x)}]]}
                tan {return [finite [expr {tan($x)}]]}
            }
        }
        binary {
            set x [evaluate [lindex $a 2] $bindings];set y [evaluate [lindex $a 3] $bindings]
            set result [::GX::ScientificWorksheet::_binary [lindex $a 1] [::GX::ScientificWorksheet::_value $x] [::GX::ScientificWorksheet::_value $y]]
            return [finite [dict get $result value]]
        }
    }
    error {Unknown symbolic evaluation node}
}
