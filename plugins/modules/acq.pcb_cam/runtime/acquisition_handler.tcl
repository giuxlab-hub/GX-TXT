# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::PCBCam {
    variable executable [file join [file dirname [info script]] pcb-cam]
    variable reviewed {}
    variable choices {{Auto detect} {Copper,Top} {Copper,Bot} {Copper,Inner} Profile
        {SolderMask,Top} {SolderMask,Bot} {SolderPaste,Top} {SolderPaste,Bot}
        {Legend,Top} {Legend,Bot} Mechanical Assembly Drill Plated NonPlated}
}
proc ::GX::PCBCam::value {record key {default {}}} {
    if {[dict exists $record $key]} {return [dict get $record $key]}
    return $default
}

proc ::GX::PCBCam::folder {path} {
    set result {}
    foreach child [lsort -dictionary [glob -nocomplain -directory $path *]] {
        if {[file type $child] eq {link}} continue
        if {[file isdirectory $child]} {lappend result {*}[folder $child]} \
        elseif {[file isfile $child]} {lappend result [file normalize $child]}
    }
    return $result
}

proc ::GX::PCBCam::sourceArguments {originals snapshots} {
    # Use relative names so layer provenance survives relocated source trees.
    set prefix [file split [file dirname [lindex $originals 0]]]
    foreach path [lrange $originals 1 end] {
        set elements [file split [file dirname $path]]
        set index 0
        foreach element $prefix {
            if {$element ne [lindex $elements $index]} break
            incr index
        }
        set prefix [lrange $prefix 0 [expr {$index - 1}]]
    }
    set args {}
    foreach path $originals snapshot $snapshots {
        set name [file join {*}[lrange [file split $path] [llength $prefix] end]]
        lappend args $snapshot $name
    }
    return $args
}

proc ::GX::PCBCam::jsonOptions {options} {
    set output {}
    foreach key {title pcb_id netlist_id base_path base_sha256} {
        if {[dict exists $options $key]} {dict set output $key [list text [dict get $options $key]]}
    }
    if {[dict exists $options functions]} {
        set functions {}
        dict for {name role} [dict get $options functions] {dict set functions $name [list text $role]}
        dict set output functions [list object $functions]
    }
    if {[dict exists $options exclude]} {
        set exclude {}
        foreach name [dict get $options exclude] {lappend exclude [list text $name]}
        dict set output exclude [list array $exclude]
    }
    return [::GX::nativeWorkspaceJsonEncode [list object $output]]
}

proc ::GX::PCBCam::decode {json} {
    return [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $json]]
}

proc ::GX::PCBCam::analyze {sources {options {}}} {
    variable executable
    if {![file executable $executable]} {error {Build the native PCB CAM importer from the module source.}}
    return [decode [exec $executable inspect {} [jsonOptions $options] {*}[sourceArguments $sources $sources]]]
}

proc ::GX::PCBCam::inspect {request} {
    set sources [value $request source_paths]
    if {![llength $sources]} {set sources [list [dict get $request source_path]]}
    if {[catch {analyze $sources} report]} {
        return [dict create recognized 0 warnings [list $report] variables {} metadata {} preview_rows {}]
    }
    set summary [dict get $report summary]
    if {![dict get $summary pcb_documents] && ![dict get $summary schematic_documents]} {
        return [dict create recognized 0 warnings [list {No supported PCB or CAD netlist document was recognized.}] \
            variables {} metadata {} preview_rows {}]
    }
    set metadata [dict create Documents [dict get $summary source_files] \
        {Drill documents} [dict get $summary drill_files] {Placement documents} [dict get $summary placement_files] \
        {Gerber Job documents} [dict get $summary job_files]]
    set cad [value [dict get $report board] source_cad]
    if {$cad ne {}} {dict set metadata {Source CAD} $cad}
    foreach file [dict get $report documents] {
        dict set metadata [dict get $file name] "[dict get $file format] · [dict get $file function role]"
    }
    return [dict create recognized 1 format pcb.cam metadata $metadata variables {} preview_rows {} \
        warnings {} preview_kind metadata preview_metadata $metadata]
}

proc ::GX::PCBCam::group {request} {
    variable reviewed
    set sets {}
    set archives {}
    set loose {}
    foreach source [dict get $request source_paths] {
        set source [file normalize $source]
        if {[file isdirectory $source]} {lappend sets [folder $source]} \
        elseif {[string equal -nocase [file extension $source] .zip]} {lappend archives $source} \
        else {lappend loose $source}
    }
    if {[llength $archives] == 1} {lappend sets [concat $archives $loose]} else {
        foreach archive $archives {lappend sets [list $archive]}
        if {[llength $loose]} {lappend sets $loose}
    }
    set groups {}
    foreach sources $sets {
        set sources [lsort -unique -dictionary $sources]
        if {![llength $sources]} continue
        set report [analyze $sources]
        set summary [dict get $report summary]
        if {![dict get $summary pcb_documents] && ![dict get $summary schematic_documents]} continue
        set first [lindex $sources 0]
        set label [file rootname [file tail $first]]
        set prefix [expr {[dict get $summary pcb_documents] ? {pcb} : {schematic}}]
        set datasetId "$prefix.[string tolower [::GX::sanitize $label]]"
        if {[info exists ::GX::interactiveImportQueue] && $::GX::interactiveImportQueue && [llength [info commands toplevel]]} {
            set result [review $report]
            if {$result eq {}} continue
            if {[dict exists $result target_dataset]} {set datasetId [updateId]}
            dict set reviewed $sources $result
        }
        lappend groups [dict create label $label dataset_id $datasetId source_paths $sources]
    }
    return [dict create groups $groups]
}

proc ::GX::PCBCam::updateId {} {return "pcb.update.[pid].[clock microseconds]"}

proc ::GX::PCBCam::enrich {session target sources {netlistId {}}} {
    set options [dict create target_dataset $target target_revision [::GX::datasetRevisionToken $target $session]]
    if {$netlistId ne {}} {dict set options netlist_id $netlistId}
    return [::GX::acquisitionHandlerImportSourcesToSession acq.pcb_cam $session $sources [updateId] geometry.pcb {} \
        [dict create handler_options $options]]
}

proc ::GX::PCBCam::importDirectory {session directory datasetId} {
    return [::GX::acquisitionHandlerImportSourcesToSession acq.pcb_cam $session [folder $directory] $datasetId geometry.pcb {}]
}

proc ::GX::PCBCam::reviewOptions {sources} {
    variable reviewed
    return [value $reviewed [lsort -unique -dictionary $sources]]
}

proc ::GX::PCBCam::import {request} {
    variable executable
    variable reviewed
    set stagingId [dict get $request dataset_id]
    set session [dict get $request session_path]
    set sources [dict get $request source_paths]
    set snapshots [dict get $request raw_paths]
    set options [value $request handler_options [reviewOptions $sources]]
    set title [value [value $request config] title]
    if {$title ne {}} {dict set options title $title}
    set target [value $options target_dataset]
    set pcbId [expr {$target eq {} ? $stagingId : $target}]
    set netId [value $options netlist_id "$pcbId.schematic"]
    if {![regexp {^[A-Za-z0-9._-]+$} $pcbId] || ![regexp {^[A-Za-z0-9._-]+$} $netId]} {
        error {Invalid PCB or schematic Dataset identity.}
    }
    dict set options pcb_id $pcbId
    dict set options netlist_id $netId
    if {$target ne {}} {
        set revision [dict get $options target_revision]
        if {[::GX::datasetField $target source_module {}] ne {acq.pcb_cam} ||
            [::GX::datasetRevisionToken $target $session] ne $revision} {
            error {The selected PCB changed or is not owned by this importer. Review it again before enrichment.}
        }
        ::GX::modulePublicApiActivate contract.pcb PCB_DATASET_API_v1
        set prior [::GX::PCBDataset::payload $target $session]
        dict set options base_path [dict get $prior path]
        dict set options base_sha256 [dict get $prior sha256]
    }
    set relative "$stagingId.pcb.json"
    set out [dict get $request output_dir]
    set command [list $executable import [file join $out $relative] \
        [jsonOptions $options] {*}[sourceArguments $sources $snapshots]]
    ::GX::acquisitionHandlerExecuteWorker $command $request
    set receiptPath [file join $out "$relative.receipt"]
    set channel [open $receiptPath r]
    try {
        fconfigure $channel -encoding utf-8
        set receipt [decode [read $channel]]
    } finally {close $channel; file delete -- $receiptPath}
    set summary [dict get $receipt summary]
    set board [dict get $receipt board]
    set outputs {}
    if {[dict get $receipt has_pcb]} {
        set metadata [dict create pcb.schema gxtxt.pcb.v1 pcb.name [dict get $board name] \
            pcb.source_cad [value $board source_cad] pcb.interpretation [dict get $summary state] \
            pcb.documents [dict get $summary source_files] pcb.design_vias [dict get $summary design_vias] \
            pcb.ipc_contacts [dict get $summary ipc_contacts]]
        if {[dict exists $board nominal_thickness_mm]} {dict set metadata pcb.nominal_thickness_mm [dict get $board nominal_thickness_mm]}
        if {[dict exists $board thickness_mm]} {dict set metadata pcb.cam_thickness_mm [dict get $board thickness_mm]}
        set pcb [dict create dataset_id $pcbId contract geometry.pcb format json path $relative \
            storage_kind binary media_type application/vnd.gxtxt.pcb+json variables {} units {} semantic_roles {} \
            source {PCB design, fabrication and test documents} \
            provenance {PCB source records and distinct design, manufacturing, and test representations.} structured_metadata $metadata]
        if {$target ne {}} {dict set pcb replace_revision $revision}
        lappend outputs $pcb
    }
    if {[dict get $receipt has_schematic]} {
        # A standalone schematic uses the caller's proposed Dataset ID.
        if {![dict get $receipt has_pcb]} {set netId $stagingId}
        set netPath "$netId.netlist.json"
        file rename -- [file join $out "$relative.netlist"] [file join $out $netPath]
        set format [dict get $receipt schematic_format]
        set dialect [dict get $receipt schematic_dialect]
        set sourceLabel [expr {[string match kicad* $format] ? {KiCad electrical netlist} : {EAGLE / Fusion Electronics schematic}}]
        lappend outputs [dict create dataset_id $netId contract circuit.netlist format json path $netPath \
            storage_kind binary media_type application/vnd.gxtxt.netlist+json variables {} units {} semantic_roles {} \
            source $sourceLabel provenance {Electrical schematic connectivity and exact source document.} \
            structured_metadata [dict create netlist.schema gxtxt.electrical_netlist.v1 netlist.format $format \
            netlist.dialect $dialect netlist.filename [dict get $receipt schematic_source] \
            netlist.interpretation [dict get $receipt schematic_summary state] netlist.electrical_intent schematic_connectivity]]
    }
    set result [dict create datasets $outputs]
    if {[llength $outputs]==2} {
        set groupId [::GX::datasetGroupForDataset $session $pcbId]
        set groupRevision {}
        set members [list [dict create dataset_id $pcbId role pcb required 1] [dict create dataset_id $netId role schematic required 0]]
        if {$groupId eq {}} {
            set groupId "$pcbId.project"
        } else {
            set group [::GX::datasetGroupGet $session $groupId]
            if {[dict get $group producer_module] ne {acq.pcb_cam}} {
                error {The PCB belongs to a separately managed Group. Import the schematic separately to keep that Group intact.}
            }
            set groupRevision [dict get $group revision]
            set members [list [dict create dataset_id $netId role schematic required 0]]
        }
        set group [dict create group_id $groupId group_contract circuit.project primary_dataset_id $pcbId \
            display_name [dict get $board name] members $members]
        if {$groupRevision ne {}} {dict set group expected_revision $groupRevision}
        dict set result dataset_group $group
    }
    return $result
}

proc ::GX::PCBCam::review {report} {
    variable choices
    variable reviewResult
    set w .pcb_cam_review
    if {[winfo exists $w]} {raise $w; return {}}
    set oldFocus [focus]
    set oldGrab [grab current]
    set reviewResult {}
    toplevel $w
    wm title $w {Review PCB and Schematic Documents}
    wm geometry $w 1160x510
    if {[winfo exists .]} {wm transient $w .}
    ttk::label $w.info -text {Select the documents and choose whether to create or enrich a PCB Dataset.}
    grid $w.info -row 0 -column 0 -columnspan 2 -sticky w -padx 8 -pady 6
    ttk::treeview $w.files -columns {file format information target layer units size status include} -show headings -selectmode browse
    foreach {column title width} {file {Source File} 280 format Format 140 information Information 130 target {Target Dataset} 140 layer {Layer / Function} 110 units Units 48 size {Size (bytes)} 79 status Status 91 include Import 56} {
        $w.files heading $column -text $title
        $w.files column $column -width $width -stretch [expr {$column eq {file}}]
    }
    ttk::scrollbar $w.y -orient vertical -command [list $w.files yview]
    ttk::scrollbar $w.x -orient horizontal -command [list $w.files xview]
    $w.files configure -yscrollcommand [list $w.y set] -xscrollcommand [list $w.x set]
    grid $w.files -row 1 -column 0 -sticky nsew -padx {8 0}
    grid $w.y -row 1 -column 1 -sticky ns -padx {0 8}
    grid $w.x -row 2 -column 0 -sticky ew -padx {8 0}
    grid columnconfigure $w 0 -weight 1
    grid rowconfigure $w 1 -weight 1
    foreach file [dict get $report documents] {
        set layer [dict get $file function declaration]
        if {$layer eq {}} {set layer Unknown}
        $w.files insert {} end -id [dict get $file id] -values [list [dict get $file name] \
            [dict get $file format] [information [dict get $file format]] \
            [expr {[isNetlist [dict get $file format]] ? {New Netlist Dataset} : {New PCB Dataset}}] \
            $layer [dict get $file units] [dict get $file size] [string totitle [dict get $file status]] Yes] -tags [list $layer]
    }
    ttk::frame $w.destination
    ttk::label $w.destination.label -text {PCB destination}
    set targets [list {New PCB Dataset}]
    if {$::GX::currentSession ne {}} {
        foreach id [::GX::datasetRegistryIds] {
            if {[::GX::datasetField $id contract {}] eq {geometry.pcb} &&
                [::GX::datasetField $id source_module {}] eq {acq.pcb_cam} &&
                ![string is true -strict [::GX::datasetField $id immutable 0]]} {lappend targets $id}
        }
    }
    ttk::combobox $w.destination.choice -state readonly -width 45 -values $targets
    $w.destination.choice current 0
    bind $w.destination.choice <<ComboboxSelected>> [list ::GX::PCBCam::reviewTarget $w]
    pack $w.destination.label $w.destination.choice -side left -padx 4
    grid $w.destination -row 4 -column 0 -sticky w -padx 4
    ttk::frame $w.tools
    ttk::button $w.tools.toggle -text {Include / Exclude} -command [list ::GX::PCBCam::reviewChange $w toggle]
    ttk::combobox $w.tools.layer -values $choices -state readonly -width 21
    $w.tools.layer current 0
    ttk::button $w.tools.apply -text {Apply Layer} -command [list ::GX::PCBCam::reviewChange $w layer]
    ttk::button $w.tools.cancel -text Cancel -command [list destroy $w]
    ttk::button $w.tools.ok -text {Add to Import Queue} -command [list ::GX::PCBCam::reviewAccept $w]
    pack $w.tools.toggle $w.tools.layer $w.tools.apply -side left -padx 4
    pack $w.tools.ok $w.tools.cancel -side right -padx 4
    grid $w.tools -row 5 -column 0 -columnspan 2 -sticky ew -padx 4 -pady 8
    set summary [dict get $report summary]
    set available {}
    foreach {key label} {drill_files Drill placement_files Placement job_files {Gerber Job}} {
        lappend available "$label [dict get $summary $key]"
    }
    set nativeStackup 0
    foreach file [dict get $report documents] {
        if {[value [dict get $file attributes] stackup_declared_in_header 0]} {set nativeStackup 1}
    }
    if {$nativeStackup} {lappend available {Native stackup declared}}
    if {[dict get $summary stackup_layers]} {lappend available "CAM stackup [dict get $summary stackup_layers] layers"} \
    elseif {!$nativeStackup} {lappend available {Stackup unavailable}}
    foreach item [dict get $report diagnostics] {
        if {[dict get $item message] ne {Document preserved without interpretation}} {
            lappend available [dict get $item message]
            break
        }
    }
    ttk::label $w.summary -text [join $available {  ·  }] -wraplength 900
    grid $w.summary -row 3 -column 0 -columnspan 2 -sticky w -padx 8 -pady 4
    bind $w.files <space> [list ::GX::PCBCam::reviewChange $w toggle]
    bind $w.files <Double-1> [list ::GX::PCBCam::reviewChange $w toggle]
    bind $w <Escape> [list destroy $w]
    focus $w.files
    grab $w
    tkwait window $w
    if {$oldGrab ne {} && [winfo exists $oldGrab]} {grab $oldGrab}
    if {$oldFocus ne {} && [winfo exists $oldFocus]} {focus $oldFocus}
    return $reviewResult
}

proc ::GX::PCBCam::reviewChange {w action} {
    set row [lindex [$w.files selection] 0]
    if {$row eq {}} return
    if {$action eq {toggle}} {
        $w.files set $row include [expr {[$w.files set $row include] eq {Yes} ? {No} : {Yes}}]
    } else {
        set orig [lindex [$w.files item $row -tags] 0]
        set label [$w.tools.layer get]
        $w.files set $row layer [expr {$label eq {Auto detect} ? $orig : "$label (manual)"}]
    }
}

proc ::GX::PCBCam::reviewAccept {w} {
    variable reviewResult
    set excluded {}
    set functions {}
    set recognized 0
    foreach row [$w.files children {}] {
        set name [$w.files set $row file]
        if {[$w.files set $row include] eq {No}} {lappend excluded $name; continue}
        if {[$w.files set $row format] ne {Unrecognized}} {incr recognized}
        set label [$w.files set $row layer]
        if {[string match {* (manual)} $label]} {dict set functions $name [string range $label 0 end-9]}
    }
    if {!$recognized} {
        tk_messageBox -parent $w -icon warning -message {Include at least one recognized CAM document.}
        return
    }
    set reviewResult [dict create exclude $excluded functions $functions]
    if {[$w.destination.choice current] > 0} {
        set target [$w.destination.choice get]
        if {[catch {::GX::datasetRevisionToken $target $::GX::currentSession} revision]} {
            tk_messageBox -parent $w -icon error -message $revision
            return
        }
        dict set reviewResult target_dataset $target
        dict set reviewResult target_revision $revision
    }
    destroy $w
}


proc ::GX::PCBCam::reviewTarget {w} {
    set label [$w.destination.choice get]
    foreach row [$w.files children {}] {
        if {![isNetlist [$w.files set $row format]]} {$w.files set $row target $label}
    }
}
proc ::GX::PCBCam::isNetlist {format} {
    expr {$format in {{EAGLE Schematic XML} {KiCad Netlist XML} {KiCad Netlist S-expression}}}
}
proc ::GX::PCBCam::information {format} {
    switch -- $format {
        {KiCad PCB S-expression} - {EAGLE Board XML} {return {Design and connectivity}}
        {KiCad Netlist XML} - {KiCad Netlist S-expression} - {EAGLE Schematic XML} {return {Electrical schematic connectivity}}
        IPC-D-356 {return {Test contacts}}
        {KiCad BOM} - {Fusion BOM} {return {Assembly parts}}
        {Fusion Placement} - {KiCad Placement} {return {Component placement}}
        Excellon {return {Machining}}
        {Gerber Job} {return {Fabrication declarations}}
        {Gerber RS-274X} - {Gerber X2} {return {Fabrication geometry}}
        default {return {Original source}}
    }
}
