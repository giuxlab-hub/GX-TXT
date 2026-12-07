#!/usr/bin/env tclsh
# GX-TXT Standard Module API v1 - standard Octave process/output-contract wrapper
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Giuseppe Lanzani / giux-lab.it

proc usage {} {
    puts stderr "usage: standard_octave_exec.tcl --output-dir DIR --expected 'a;b;...' -- command args..."
    exit 2
}

set outputDir ""
set expected ""
set stampPath ""
set stampValue ""
set child {}
set i 0
while {$i < [llength $argv]} {
    set a [lindex $argv $i]
    if {$a eq "--"} {
        set child [lrange $argv [expr {$i+1}] end]
        break
    }
    if {$a eq "--output-dir"} {
        incr i; if {$i >= [llength $argv]} usage
        set outputDir [lindex $argv $i]
    } elseif {$a eq "--expected"} {
        incr i; if {$i >= [llength $argv]} usage
        set expected [lindex $argv $i]
    } elseif {$a eq "--stamp"} {
        incr i; if {$i >= [llength $argv]} usage
        set stampPath [lindex $argv $i]
        incr i; if {$i >= [llength $argv]} usage
        set stampValue [lindex $argv $i]
    } else {
        usage
    }
    incr i
}
if {$outputDir eq "" || [llength $child] == 0} usage

# Optional graph-status contracts are declared by the graph workflow in the
# actual runtime configuration. Do not weaken ordinary file requirements.
proc readContractSection {path wanted} {
    set fd [open $path r]
    fconfigure $fd -encoding utf-8
    set section ""; set out [dict create]
    try {
        while {[gets $fd line] >= 0} {
            set line [string trim $line]
            if {$line eq "" || [string index $line 0] in {";" "#"}} continue
            if {[regexp {^\[([^]]+)\]$} $line -> sectionName]} {
                set section $sectionName
                # A variant runtime appends its own section to the base.
                if {$section eq $wanted} {set out [dict create]}
                continue
            }
            if {$section ne $wanted} continue
            if {![regexp {^([^=]+)=(.*)$} $line -> key value]} {
                error "Malformed INI section $wanted"
            }
            set key [string trim $key]
            if {[dict exists $out $key]} {error "Duplicate INI key $wanted.$key"}
            dict set out $key $value
        }
    } finally {close $fd}
    return $out
}
proc checkOutputPath {rel} {
    if {$rel eq "" || [file pathtype $rel] ne "relative" || ".." in [file split $rel]} {
        error "invalid output contract path: $rel"
    }
}
proc outputFileIdentity {path} {
    if {![file exists $path]} {return {}}
    if {[file type $path] ne "file"} {error "not a regular output file: $path"}
    file stat $path st
    return [list $st(dev) $st(ino) $st(size) $st(mtime) $st(ctime)]
}
proc graphStatusContract {child} {
    set configIndex [lsearch -exact $child --config]
    if {$configIndex < 0} {return {}}
    set config [lindex $child [expr {$configIndex+1}]]
    if {![file isfile $config]} {return {}}
    set d [readContractSection $config graph_status_contract]
    if {$d eq {}} {return {}}
    if {[dict get $d api_version] ne "1"} {error "unsupported graph status contract"}
    set n [dict get $d count]
    if {![string is integer -strict $n] || $n < 1 || $n > 4096} {error "invalid graph status contract count"}
    set pairs [dict create]; set seen {}
    for {set i 1} {$i <= $n} {incr i} {
        set spec [dict create]
        foreach key {graph_id artifact receipt enabled variant_id} {
            dict set spec $key [dict get $d $key.$i]
        }
        set artifact [dict get $spec artifact]
        set receipt [dict get $spec receipt]
        checkOutputPath $artifact
        checkOutputPath $receipt
        if {[file extension $artifact] ne ".png" ||
            $receipt ne "[file rootname $artifact].status.ini" ||
            [dict get $spec graph_id] eq "" ||
            [dict get $spec enabled] ni {0 1} ||
            $artifact in $seen || $receipt in $seen} {
            error "invalid graph status pair: $artifact"
        }
        lappend seen $artifact $receipt
        dict set pairs $artifact $spec
    }
    return $pairs
}
proc validateGraphReceipt {outputDir spec before} {
    set artifact [dict get $spec artifact]
    set receipt [dict get $spec receipt]
    set path [file join $outputDir $receipt]
    set after [outputFileIdentity $path]
    if {$after eq {} || $after eq $before} {error "missing or stale graph status: $receipt"}
    if {[file size $path] > 65536} {error "oversized graph status: $receipt"}
    set d [readContractSection $path graph_status]
    foreach key {api_version graph_id variant_id render_status rendered_series reason} {
        if {![dict exists $d $key]} {error "incomplete graph status: $receipt ($key)"}
    }
    if {[dict get $d api_version] ne "1" ||
        [dict get $d graph_id] ne [dict get $spec graph_id] ||
        [dict get $d variant_id] ne [dict get $spec variant_id]} {
        error "graph status identity mismatch: $receipt"
    }
    set count [dict get $d rendered_series]
    if {![string is integer -strict $count] || $count < 0} {error "invalid rendered_series: $receipt"}
    set image [file join $outputDir $artifact]
    switch -- [dict get $d render_status] {
        rendered {
            if {$count < 1 || ![file isfile $image] || [file size $image] == 0} {
                error "rendered graph lacks its artifact: $artifact"
            }
        }
        unavailable {
            if {$count != 0 || [string trim [dict get $d reason]] eq "" || [file exists $image]} {
                error "inconsistent unavailable graph status: $receipt"
            }
            puts "standard_octave: graph scientifically unavailable: [dict get $spec graph_id] ([dict get $d reason])"
        }
        default {error "unrecognized or unsuccessful graph status: $receipt"}
    }
}
set expectedFiles {}
set graphChecks [dict create]
set priorReceipts [dict create]
if {[catch {
    foreach rel [split $expected ";"] {
        set rel [string trim $rel]
        if {$rel eq ""} continue
        checkOutputPath $rel
        if {$rel ni $expectedFiles} {lappend expectedFiles $rel}
    }
    dict for {artifact spec} [graphStatusContract $child] {
        set receipt [dict get $spec receipt]
        set requested [expr {$artifact in $expectedFiles || $receipt in $expectedFiles}]
        if {![dict get $spec enabled]} {
            foreach name [list $artifact $receipt] {
                set expectedFiles [lsearch -all -inline -not -exact $expectedFiles $name]
            }
        } elseif {$requested} {
            # The pair is verified as one outcome, including freshness. A
            # disabled graph cannot satisfy a different required output.
            foreach name [list $artifact $receipt] {
                set expectedFiles [lsearch -all -inline -not -exact $expectedFiles $name]
            }
            dict set graphChecks $artifact $spec
            dict set priorReceipts $artifact [outputFileIdentity [file join $outputDir $receipt]]
        }
    }
} err]} {
    puts stderr "standard_octave: $err"
    exit 1
}

set pipeline [concat | $child [list 2>@1]]
if {[catch {set p [open $pipeline r]} err]} {
    puts stderr "standard_octave: cannot start child: $err"
    exit 1
}
fconfigure $p -encoding utf-8 -translation auto -buffering line
while {[gets $p line] >= 0} {
    puts $line
    flush stdout
}
if {[catch {close $p} err opts]} {
    puts stderr "standard_octave: Octave process failed: $err"
    exit 1
}

set missing {}
foreach rel $expectedFiles {
    set pth [file join $outputDir $rel]
    if {![file isfile $pth]} { lappend missing $rel }
}
if {[catch {
    dict for {artifact spec} $graphChecks {
        validateGraphReceipt $outputDir $spec [dict get $priorReceipts $artifact]
    }
} err]} {
    puts stderr "standard_octave: $err"
    exit 1
}
if {[llength $missing]} {
    puts stderr "standard_octave: module exited without required output(s): [join $missing {, }]"
    exit 1
}
if {$stampPath ne ""} {
    set root [file normalize $outputDir]
    set target [file normalize $stampPath]
    if {[string first "$root/" "$target/"] != 0} { puts stderr "standard_octave: stamp must be inside output directory"; exit 1 }
    set sf [open $target w]; puts $sf $stampValue; close $sf
}
puts "standard_octave: output contract satisfied ([llength $expectedFiles] ordinary files; [dict size $graphChecks] graph outcomes)."
exit 0
