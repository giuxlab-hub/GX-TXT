# Shared, bounded elementary symbolic expressions and angular conversion plans.
# SPDX-License-Identifier: GPL-3.0-or-later
# The exact rewrite rules originate in Worksheet MP072. This file owns
# the inert tree only; numerical execution stays with the original consumers.
namespace eval ::GX::MathematicalElementary {}
proc ::GX::MathematicalElementary::angleScale {from to} {
    if {$from ni {rad deg} || $to ni {rad deg}} {error {Expected an angular conversion}}
    set plan [::GX::unitRegistryAffinePlan $from $to]
    if {![dict get $plan affine] || [dict get $plan offset]!=0.0 || [dict get $plan scale]<=0} {error {The registered angular conversion must be a positive zero-offset scale}}
    return [dict get $plan scale]
}
proc ::GX::MathematicalElementary::tokenize {source} {
    set remaining [string trim $source]
    if {[string index $remaining 0] eq {=}} {set remaining [string range $remaining 1 end]}
    set tokens {}
    while {[string trim $remaining] ne {}} {
        set remaining [string trimleft $remaining]
        if {[regexp {^([0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?} $remaining match]} {
            set kind number
        } elseif {[regexp {^[A-Za-z_][A-Za-z0-9_.]*} $remaining match]} {
            set kind identifier
        } elseif {[regexp {^[+*/^()-]} $remaining match]} {
            set kind symbol
        } else {error "Invalid symbolic expression character near '[string range $remaining 0 15]'"}
        lappend tokens [list $kind $match]
        if {[llength $tokens]>1536} {error {Symbolic expression exceeds 1536 tokens}}
        set remaining [string range $remaining [string length $match] end]
    }
    lappend tokens [list eof {}]
    return $tokens
}
proc ::GX::MathematicalElementary::parse {text} {
    if {[string length $text]>8192 || [string trim $text] eq {}} {error {Symbolic expression must contain 1–8192 characters}}
    set tokens [tokenize $text]
    if {[llength $tokens]>1537} {error {Symbolic expression exceeds 1536 tokens}}
    set i 0
    set node [parseSum $tokens i 0]
    if {[peek $tokens $i] ne {}} {error "Unexpected symbolic token '[peek $tokens $i]'"}
    budget $node
    return $node
}
proc ::GX::MathematicalElementary::peek {tokens i} {return [lindex $tokens $i 1]}
proc ::GX::MathematicalElementary::take {tokens iv token} {
    upvar 1 $iv i
    if {[peek $tokens $i] ne $token} {error "Expected '$token' in symbolic expression"}
    incr i
}
proc ::GX::MathematicalElementary::parseSum {tokens iv depth} {
    upvar 1 $iv i
    set a [parseProduct $tokens i $depth]
    while {[peek $tokens $i] in {+ -}} {
        set op [peek $tokens $i];incr i
        set a [list binary $op $a [parseProduct $tokens i $depth]]
    }
    return $a
}
proc ::GX::MathematicalElementary::parseProduct {tokens iv depth} {
    upvar 1 $iv i
    set a [parseUnary $tokens i $depth]
    while {[peek $tokens $i] in {* /}} {
        set op [peek $tokens $i];incr i
        set a [list binary $op $a [parseUnary $tokens i $depth]]
    }
    return $a
}
proc ::GX::MathematicalElementary::parseUnary {tokens iv depth} {
    upvar 1 $iv i
    if {$depth>48} {error {Symbolic expression nesting exceeds 48}}
    set op [peek $tokens $i]
    if {$op in {+ -}} {
        incr i;set a [parseUnary $tokens i [expr {$depth+1}]]
        if {$op eq {-}} {return [list neg $a]}
        return $a
    }
    set a [parseAtom $tokens i $depth]
    if {[peek $tokens $i] eq {^}} {
        incr i;set a [list binary ^ $a [parseUnary $tokens i [expr {$depth+1}]]]
    }
    return $a
}
proc ::GX::MathematicalElementary::parseAtom {tokens iv depth} {
    upvar 1 $iv i
    lassign [lindex $tokens $i] kind value
    if {$value eq {(} && $kind eq {symbol}} {
        incr i;set a [parseSum $tokens i [expr {$depth+1}]];take $tokens i {)};return $a
    }
    if {$kind eq {number}} {incr i;return [list number $value]}
    if {$kind ne {identifier}} {error "Expected a number, symbol or trigonometric expression, got '$value'"}
    incr i
    if {[peek $tokens $i] eq {(}} {
        incr i
        if {$value in {pi e}} {take $tokens i {)};return [list symbol $value]}
        if {[string match numeric.* $value]} {set value [string range $value 8 end]}
        if {$value ni {sin cos tan}} {error "Unsupported symbolic function '$value'"}
        set a [parseSum $tokens i [expr {$depth+1}]];take $tokens i {)}
        return [list call $value $a]
    }
    if {![regexp {^[A-Za-z_][A-Za-z0-9_]*$} $value] || [string length $value]>64} {error "Invalid symbolic variable '$value'"}
    return [list symbol $value]
}
proc ::GX::MathematicalElementary::budget {node {depth 0}} {
    if {$depth>48} {error {Symbolic tree nesting exceeds 48}}
    set kind [lindex $node 0];set n 1
    switch -- $kind {
        binary {incr n [budget [lindex $node 2] [expr {$depth+1}]];incr n [budget [lindex $node 3] [expr {$depth+1}]]}
        call {incr n [budget [lindex $node 2] [expr {$depth+1}]]}
        neg {incr n [budget [lindex $node 1] [expr {$depth+1}]]}
    }
    if {$n>512} {error {Symbolic transformation exceeds 512 expression nodes}}
    return $n
}
proc ::GX::MathematicalElementary::num {n} {return [list number $n]}
proc ::GX::MathematicalElementary::isnum {a n} {expr {$a eq [num $n]}}
proc ::GX::MathematicalElementary::isop {a op} {expr {[lindex $a 0] eq {binary} && [lindex $a 1] eq $op}}
proc ::GX::MathematicalElementary::neg {a} {
    if {[isnum $a 0]} {return $a}
    if {[lindex $a 0] eq {neg}} {return [lindex $a 1]}
    return [list neg $a]
}
proc ::GX::MathematicalElementary::trig {f a} {
    if {[isnum $a 0]} {return [num [expr {$f eq {cos}?1:0}]]}
    if {[lindex $a 0] eq {neg}} {
        set a [list call $f [lindex $a 1]]
        if {$f ne {cos}} {return [neg $a]}
        return $a
    }
    return [list call $f $a]
}
proc ::GX::MathematicalElementary::op {o a b} {
    # Small exact structural normalizations, never numerical fitting or
    # cancellation of a divisor. Transformations preserve common real domains.
    switch -- $o {
        + {
            if {[isnum $a 0]} {return $b};if {[isnum $b 0]} {return $a}
            if {$a eq $b} {return [op * [num 2] $a]}
            # Combine a repeated additive term without expanding its factors.
            if {[isop $a +]} {
                if {[lindex $a 2] eq $b} {return [op + [op * [num 2] $b] [lindex $a 3]]}
                if {[lindex $a 3] eq $b} {return [op + [op * [num 2] $b] [lindex $a 2]]}
            }
        }
        - {
            if {[isnum $b 0]} {return $a};if {[isnum $a 0]} {return [neg $b]}
            if {$a eq $b} {return [num 0]}
            if {[isop $a +]} {
                if {[lindex $a 2] eq $b} {return [lindex $a 3]}
                if {[lindex $a 3] eq $b} {return [lindex $a 2]}
            }
            if {[isop $b +]} {
                if {[lindex $b 2] eq $a} {return [neg [lindex $b 3]]}
                if {[lindex $b 3] eq $a} {return [neg [lindex $b 2]]}
            }
        }
        * {
            if {[isnum $a 1]} {return $b};if {[isnum $b 1]} {return $a}
            if {[isnum $a 2] && [isop $b *]} {return [op * [op * $a [lindex $b 2]] [lindex $b 3]]}
            if {[isnum $a 2] && [isop $b /] && [isnum [lindex $b 3] 2]} {return [lindex $b 2]}
            if {[isnum $b 2] && [isop $a /] && [isnum [lindex $a 3] 2]} {return [lindex $a 2]}
        }
        / {if {[isnum $b 1]} {return $a}}
        ^ {if {[isnum $b 1]} {return $a}}
    }
    return [list binary $o $a $b]
}
proc ::GX::MathematicalElementary::isTrig {a} {expr {[lindex $a 0] eq {call} && [lindex $a 1] in {sin cos}}}
proc ::GX::MathematicalElementary::factors {a} {
    if {[isop $a *]} {return [concat [factors [lindex $a 2]] [factors [lindex $a 3]]]}
    return [list $a]
}
proc ::GX::MathematicalElementary::squareTrig {a} {
    if {[isop $a ^] && [isnum [lindex $a 3] 2] && [isTrig [lindex $a 2]]} {return [lindex $a 2]}
    if {[isop $a *] && [lindex $a 2] eq [lindex $a 3] && [isTrig [lindex $a 2]]} {return [lindex $a 2]}
    return {}
}
proc ::GX::MathematicalElementary::reduceSquare {a} {
    set call [squareTrig $a];if {$call eq {}} {return $a}
    lassign $call kind f x
    set double [op * [num 2] $x]
    return [op / [op [expr {$f eq {sin}?{-}:{+}}] [num 1] [trig cos $double]] [num 2]]
}
proc ::GX::MathematicalElementary::productRule {a} {
    set sq [squareTrig $a];if {$sq ne {}} {return [reduceSquare $a]}
    if {![isop $a *]} {return $a}
    set calls {};set rest {}
    foreach f [factors $a] {if {[isTrig $f]} {lappend calls $f} else {lappend rest $f}}
    if {[llength $calls]!=2} {return $a}
    lassign $calls first second
    if {[lindex $first 1] eq {cos} && [lindex $second 1] eq {sin}} {lassign [list $second $first] first second}
    lassign $first kind f x;lassign $second kind g y
    set plus [op + $x $y];set minus [op - $x $y]
    switch -- "$f/$g" {
        sin/sin {set result [op - [trig cos $minus] [trig cos $plus]]}
        cos/cos {set result [op + [trig cos $minus] [trig cos $plus]]}
        sin/cos {set result [op + [trig sin $plus] [trig sin $minus]]}
    }
    set result [op / $result [num 2]]
    foreach f [lreverse $rest] {set result [op * $f $result]}
    return $result
}
proc ::GX::MathematicalElementary::sumRule {a} {
    if {![isop $a +] && ![isop $a -]} {return $a}
    lassign $a kind sign x y
    if {![isTrig $x] || ![isTrig $y] || [lindex $x 1] ne [lindex $y 1]} {return $a}
    set f [lindex $x 1];set x [lindex $x 2];set y [lindex $y 2]
    set avg [op / [op + $x $y] [num 2]]
    set dif [op / [op - $x $y] [num 2]]
    switch -- "$f/$sign" {
        sin/+ {return [op * [num 2] [op * [trig sin $avg] [trig cos $dif]]]}
        sin/- {return [op * [num 2] [op * [trig cos $avg] [trig sin $dif]]]}
        cos/+ {return [op * [num 2] [op * [trig cos $avg] [trig cos $dif]]]}
        cos/- {return [neg [op * [num 2] [op * [trig sin $avg] [trig sin $dif]]]]}
    }
}
proc ::GX::MathematicalElementary::expandRule {a} {
    if {![isTrig $a]} {return $a}
    lassign $a kind f x
    if {[isop $x *] && ([isnum [lindex $x 2] 2] || [isnum [lindex $x 3] 2])} {
        set q [expr {[isnum [lindex $x 2] 2]?[lindex $x 3]:[lindex $x 2]}]
        if {$f eq {sin}} {return [op * [num 2] [op * [trig sin $q] [trig cos $q]]]}
        return [op - [op ^ [trig cos $q] [num 2]] [op ^ [trig sin $q] [num 2]]]
    }
    if {![isop $x +] && ![isop $x -]} {return $a}
    lassign $x kind sign u v
    if {$f eq {sin}} {
        return [op $sign [op * [trig sin $u] [trig cos $v]] [op * [trig cos $u] [trig sin $v]]]
    }
    return [op [expr {$sign eq {+}?{-}:{+}}] [op * [trig cos $u] [trig cos $v]] [op * [trig sin $u] [trig sin $v]]]
}
proc ::GX::MathematicalElementary::simplifyRule {a} {
    if {[isop $a +]} {
        set x [squareTrig [lindex $a 2]];set y [squareTrig [lindex $a 3]]
        if {$x ne {} && $y ne {} && [lindex $x 1] ne [lindex $y 1] && [lindex $x 2] eq [lindex $y 2]} {return [num 1]}
    }
    return $a
}
proc ::GX::MathematicalElementary::walk {node mode} {
    # One bottom-up pass; newly generated terms are not recursively rewritten
    # by the same rule, avoiding expansion/simplification cycles.
    switch -- [lindex $node 0] {
        binary {set node [op [lindex $node 1] [walk [lindex $node 2] $mode] [walk [lindex $node 3] $mode]]}
        call {set node [trig [lindex $node 1] [walk [lindex $node 2] $mode]]}
        neg {set node [neg [walk [lindex $node 1] $mode]]}
    }
    switch -- $mode {
        product_to_sum {set result [productRule $node]}
        sum_to_product {set result [sumRule $node]}
        trig_expand {set result [expandRule $node]}
        power_reduce {set result [reduceSquare $node]}
        trig_simplify {set result [simplifyRule $node]}
        default {error {Unknown symbolic transformation}}
    }
    budget $result
    return $result
}
proc ::GX::MathematicalElementary::precedence {a} {
    switch -- [lindex $a 0] {
        binary {
            switch -- [lindex $a 1] {
                + - - {return 1}
                * - / {return 2}
                ^ {return 4}
            }
        }
        neg {return 3}
        default {return 5}
    }
    error {Unknown symbolic precedence}
}
proc ::GX::MathematicalElementary::render {a {minimum 0}} {
    set kind [lindex $a 0];set prec [precedence $a]
    switch -- $kind {
        number - symbol {set out [lindex $a 1]}
        neg {set out "-[render [lindex $a 1] 3]"}
        call {set out [format {%s(%s)} [lindex $a 1] [render [lindex $a 2]]]}
        binary {
            lassign $a kind op x y
            # Preserve the original associativity. A power is right
            # associative; arithmetic sums and products are left associative.
            set lp [expr {$op eq {^}?$prec+1:$prec}]
            set rp [expr {$op eq {^}?$prec:$prec+1}]
            set out "[render $x $lp] $op [render $y $rp]"
        }
        default {error {Unknown symbolic node}}
    }
    if {$prec<$minimum} {set out "($out)"}
    if {[string length $out]>8192} {error {Symbolic output exceeds 8192 characters}}
    return $out
}
