# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::AssemblyPreview {
    variable designFile [file join [file dirname [info script]] .. source design.gxtxt-viewer]
    variable mounts {}
}
proc ::GX::AssemblyPreview::preview {context} {
    return [dict create tabs [list [dict create id overview label {Circuit Assembly} kind gui]]]
}
proc ::GX::AssemblyPreview::guiMount {host context} {
    variable mounts
    variable designFile
    ::GX::modulePublicApiActivate contract.circuit_assembly CIRCUIT_ASSEMBLY_API_v1
    set id [dict get $context dataset_id]
    set graph [dict get [::GX::CircuitAssembly::read $id] graph]
    ::GX::viewerGuiDesignPreviewMount [::GX::viewerGuiDesignRead $designFile] $host ::GX::AssemblyPreview::action
    set ids {}
    set count {}
    set rows {}
    foreach r [dict get $graph resources] {
        if {[dict get $r kind] eq {dataset}} {lappend ids [dict get $r dataset_id]}
    }
    set available {}
    if {[llength $ids]} {
        foreach r [::GX::CircuitAssembly::discover $ids] {dict set available [dict get $r dataset_id] [dict get $r sha256]}
    }
    foreach r [dict get $graph resources] {
        set dataset [::GX::CircuitAssembly::get $r dataset_id]
        if {[dict get $r kind] eq {library}} {set status {Pinned Library revision}
        } elseif {[dict get $r kind] eq {experiment_dataset}} {
            set status [string totitle [dict get [::GX::CircuitAssembly::resolve $r] status]]
        } elseif {![dict exists $available $dataset]} {set status Missing
        } elseif {[dict get $available $dataset] ne [dict get $r sha256]} {set status Superseded
        } else {set status Current}
        lappend rows [list [dict get $r role] [::GX::CircuitAssembly::get $r label $dataset] $status [dict get $r contract]]
    }
    foreach edge [dict get $graph associations] {dict incr count [dict get $edge state]}
    set n [llength [dict get $graph objects]]
    set c [::GX::CircuitAssembly::get $count confirmed 0]
    set p [::GX::CircuitAssembly::get $count proposed 0]
    set r [::GX::CircuitAssembly::get $count rejected 0]
    set detail "$n objects · $c confirmed · $p for review · $r rejected"
    dict set mounts $host [dict create offset 0 rows $rows details $detail]
    ::GX::datasetPreviewGuiControlSet $host dataset_header "[dict get $graph title] · $id"
    page $host 0
}
proc ::GX::AssemblyPreview::page {host delta} {
    variable mounts
    set rows [dict get $mounts $host rows]
    set n [llength $rows]
    set offset [expr {max(0,min(max(0,(($n-1)/60)*60),[dict get $mounts $host offset]+60*$delta))}]
    dict set mounts $host offset $offset
    ::GX::datasetPreviewGuiTableSet $host overview_table [lrange $rows $offset [expr {$offset+59}]]
    ::GX::datasetPreviewGuiControlState $host previous_page [dict create enabled [expr {$offset > 0}]]
    ::GX::datasetPreviewGuiControlState $host next_page [dict create enabled [expr {$offset+60 < $n}]]
    set summary [dict get $mounts $host details]
    if {$n} {append summary " · resources [expr {$offset+1}]–[expr {min($n,$offset+60)}] of $n"}
    ::GX::datasetPreviewGuiControlSet $host footer_text $summary
}
proc ::GX::AssemblyPreview::action {host command args} {
    switch -- $command {
        previous_page {page $host -1}
        next_page {page $host 1}
    }
}
proc ::GX::AssemblyPreview::guiDispose {host args} {
    dict unset ::GX::AssemblyPreview::mounts $host
}
