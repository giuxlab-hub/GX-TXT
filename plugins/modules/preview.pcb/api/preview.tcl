# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::PCBPreview {
    variable designFile [file join [file dirname [info script]] .. source design.gxtxt-viewer]
    variable executable [file normalize [file join [file dirname [info script]] .. .. acq.pcb_cam runtime pcb-cam]]
    variable mounts {}
    variable serial 0
    variable ui
}
proc ::GX::PCBPreview::preview {context} {
    return [dict create tabs [list [dict create id pcb label {PCB Dataset} kind gui]]]
}
proc ::GX::PCBPreview::get {object key {default {}}} {
    if {[dict exists $object $key]} {return [dict get $object $key]}
    return $default
}
proc ::GX::PCBPreview::field {object key} {
    set value [get $object $key]
    return [expr {$value eq {} ? {Unavailable} : $value}]
}
proc ::GX::PCBPreview::number {x} {
    return [expr {$x eq {} ? {Unavailable} : [format %.7g $x]}]
}
proc ::GX::PCBPreview::xy {point} {
    return [expr {[llength $point] == 2 ? "[number [lindex $point 0]], [number [lindex $point 1]]" : {Unavailable}}]
}
proc ::GX::PCBPreview::status {host message} {
    ::GX::datasetPreviewGuiControlSet $host footer_text $message
}
proc ::GX::PCBPreview::readFile {path {limit 0}} {
    set input [open $path rb]
    try {
        if {$limit} {return [read $input $limit]}
        return [read $input]
    } finally {close $input}
}
proc ::GX::PCBPreview::job {host kind args} {
    variable executable
    variable mounts
    set run [dict get $mounts $host serial]
    set output [file join [dict get $mounts $host directory path] "$kind-[clock clicks]"]
    set payload [dict get $mounts $host payload]
    set command [list $executable $kind [dict get $payload path] [dict get $payload sha256] {*}$args $output]
    set opts [dict create timeout_ms 90000 max_bytes 8192 process_group 1 ui_lifetime 1 label {PCB Preview}]
    if {[catch {::GX::scriptJobAsync $command {} [list ::GX::PCBPreview::done $host $run $kind $output] $opts} request]} {
        status $host "PCB preview unavailable. $request"
        return
    }
    dict set mounts $host jobs $kind $request
}
proc ::GX::PCBPreview::done {host run kind output result} {
    variable mounts
    try {
        if {![dict exists $mounts $host] || [dict get $mounts $host serial] ne $run} return
        dict unset mounts $host jobs $kind
        if {![dict get $result ok] || ![file isfile $output]} {
            status $host [get $result error {PCB preview worker did not produce an output.}]
        } elseif {$kind eq {catalog}} {
            set pcb [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [readFile $output]]]]
            populate $host $pcb
        } elseif {$kind eq {source}} {
            showSource $host [readFile $output 1048577]
        }
    } on error {message} {if {[dict exists $mounts $host]} {status $host $message}} \
    finally {catch {file delete -- $output}}
}
proc ::GX::PCBPreview::guiMount {host context} {
    variable designFile
    variable mounts
    variable serial
    ::GX::modulePublicApiActivate contract.pcb PCB_DATASET_API_v1
    set id [dict get $context dataset_id]
    set payload [::GX::PCBDataset::payload $id]
    set design [::GX::viewerGuiDesignRead $designFile]
    ::GX::viewerGuiDesignPreviewMount $design $host ::GX::PCBPreview::action
    set directory [::GX::resourceManagementAllocate pcb_preview [dict create kind directory session $::GX::currentSession lifetime computation]]
    dict set mounts $host [dict create serial [incr serial] payload $payload directory $directory jobs {} \
        timer {} pending 0 dataset_id $id opacity {} highlight {} marker {}]
    ::GX::datasetPreviewGuiControlSet $host dataset_header $id
    status $host {Loading PCB information…}
    job $host catalog
}

proc ::GX::PCBPreview::table {host name rows {empty {Information unavailable in the imported documents.}}} {
    variable mounts
    if {![llength $rows]} {set rows [list [list $empty]]}
    dict set mounts $host tables $name $rows
    if {[llength $rows]>100} {
        set panel [::GX::datasetPreviewGuiControlConfigure $host [format %s_pagination $name] {}]
        ttk::label $panel.count
        ttk::button $panel.previous -text Previous -command [list ::GX::PCBPreview::page $host $name -1]
        ttk::button $panel.next -text Next -command [list ::GX::PCBPreview::page $host $name 1]
        pack $panel.count -side left -padx 8
        pack $panel.next $panel.previous -side right -padx 3
    }
    page $host $name 0
}

proc ::GX::PCBPreview::page {host name change} {
    variable mounts
    set rows [dict get $mounts $host tables $name]
    set total [llength $rows]
    set page [get [get [dict get $mounts $host] pages] $name 0]
    set page [expr {max(0,min($page+$change,($total-1)/100))}]
    set first [expr {$page*100}]
    set last [expr {min($total-1,$first+99)}]
    dict set mounts $host pages $name $page
    ::GX::datasetPreviewGuiTableSet $host [format %s_table $name] [lrange $rows $first $last]
    if {$total>100} {
        set panel [::GX::datasetPreviewGuiControlConfigure $host [format %s_pagination $name] {}]
        $panel.count configure -text "[expr {$first+1}]–[expr {$last+1}] of $total"
        $panel.previous state [expr {$first ? {!disabled} : {disabled}}]
        $panel.next state [expr {$last<$total-1 ? {!disabled} : {disabled}}]
    }
}

proc ::GX::PCBPreview::representationName {representation} {
    return [get {manufacturing CAM design Design test_contacts {IPC test}} $representation Unavailable]
}
proc ::GX::PCBPreview::sourceName {host id} {
    variable mounts
    return [get [get [dict get $mounts $host] filenames] $id $id]
}
proc ::GX::PCBPreview::sourceKindLabel {kind} {
    return [get {brd {BRD design} kicad_board {KiCad design} placement {Pick and Place} bom {Bill of materials} {} {CAM declaration}} $kind $kind]
}

proc ::GX::PCBPreview::populate {host pcb} {
    variable mounts
    dict set mounts $host data $pcb
    set board [dict get $pcb board]
    set summary [dict get $pcb summary]
    set size [get $board geometry_size_mm]
    set dimensions [expr {[llength $size]==2 ? "[number [lindex $size 0]] × [number [lindex $size 1]] mm" : {Unavailable}}]
    set declared [get $board declared_size_mm]
    set missing {}
    foreach {key label} {stackup Stackup materials {Material properties} components {Component placement or pads} nets {Declared connectivity} drills {Machining data}} {
        if {![llength [dict get $pcb $key]]} {lappend missing $label}
    }
    foreach {key label} {thickness_mm {Board thickness} conductive_layer_count {Declared conductive layer count}} {
        if {[get $board $key] eq {}} {lappend missing $label}
    }
    set report [expr {[dict get $summary state] eq {partial} ? {Partial interpretation} : {Recognized source records interpreted}}]
    set slots 0
    set holes 0
    foreach drill [dict get $pcb drills] {
        if {[dict get $drill kind] eq {hole}} {incr holes} else {incr slots}
    }
    ::GX::datasetPreviewGuiControlSet $host dataset_header "[dict get $board name]  ·  [field $board source_cad]  ·  $dimensions"
    set overview [list [list {Dataset ID} [dict get $mounts $host dataset_id]] [list {Project in source} [field $board project_name]] \
        [list {Source CAD} [field $board source_cad]] [list {Interpreted dimensions} $dimensions] \
        [list {Dimension basis} [string map {_ { }} [field $board size_basis]]] \
        [list {CAM-declared width / height (mm)} "[field $declared X] / [field $declared Y]"] \
        [list {CAM-declared thickness (mm)} [number [get $board thickness_mm]]] \
        [list {Design nominal thickness (mm)} [number [get $board nominal_thickness_mm]]] \
        [list {Conductive layers declared in CAM} [field $board conductive_layer_count]] \
        [list {Active design copper layers} [field $board nominal_layer_count]] \
        [list {Copper documents imported} [dict get $summary conductive_documents]] \
        [list {Geometrical layers imported} [llength [dict get $pcb layers]]] \
        [list {Design vias} [get $summary design_vias 0]] \
        [list {IPC test contacts} [get $summary ipc_contacts 0]] [list {IPC contacts associated with design} [get $summary ipc_matched 0]] \
        [list Components [llength [dict get $pcb components]]] [list {Declared nets} [llength [dict get $pcb nets]]] \
        [list {Source files} [dict get $summary source_files]] [list Interpretation $report]]
    set comparison [get $pcb drill_comparison]
    if {$comparison ne {}} {
        lappend overview [list {Drill location comparison} "[dict get $comparison manufacturing_locations] CAM · [dict get $comparison design_locations] design · [dict get $comparison matching_manufacturing_locations] matching"]
    } elseif {$holes || $slots} {
        lappend overview [list {Holes and routed operations displayed} "$holes holes · $slots routed operations"]
    }
    set zones {}
    foreach zone [get $pcb design_zones] {dict incr zones [get $zone fill_state]}
    if {[dict size $zones]} {
        set counts {}
        foreach {state label} {saved {with saved fill} partly_saved {with partial fill} unfilled unfilled keepout {exclusion regions}} {
            if {[dict exists $zones $state]} {lappend counts "[dict get $zones $state] $label"}
        }
        lappend overview [list {KiCad design zones} [join $counts { · }]]
    }
    foreach {key label} {native_format_version {Native format version} auxiliary_origin_mm {Auxiliary origin (mm)} surface_finish {Design surface finish}} {
        if {[get $board $key] ne {}} {lappend overview [list $label [get $board $key]]}
    }
    foreach link [get $pcb dataset_references] {
        lappend overview [list {Related Dataset} "[dict get $link dataset_id] · [string map {_ { }} [get $link role]]"]
    }
    if {[llength $missing]} {lappend overview [list Unavailable [join $missing {, }]]}
    set filenames {}
    foreach doc [dict get $pcb documents] {dict set filenames [dict get $doc id] [file tail [dict get $doc name]]}
    dict set mounts $host filenames $filenames
    foreach item [dict get $pcb diagnostics] {
        set subject [get $filenames [dict get $item source_id] PCB]
        if {[get $item ordinal 0]} {append subject " · [dict get $item ordinal]"}
        lappend overview [list {Import diagnostic} "$subject · [dict get $item message]"]
    }
    table $host overview $overview
    set mats {}
    foreach item [dict get $pcb materials] {dict set mats [dict get $item id] $item}
    set rows {}
    foreach claim [get $board physical_claims] {
        if {[get $claim thickness_mm] eq {}} continue
        set label [expr {[get $claim origin] eq {nominal_design} ? {Design nominal total} : {CAM-declared overall}}]
        lappend rows [list {} $label Overall Unavailable [number [get $claim thickness_mm]] {} {} \
            [string map {_ { }} [get $claim origin]] [sourceName $host [get $claim source_id]]]
    }
    foreach item [dict get $pcb stackup] {
        set material [get $mats [get $item material_id]]
        set properties {}
        set materialProperties [dict merge [get $material properties] [get $item properties]]
        dict for {key value} $materialProperties {
            set label [get {relative_permittivity εr loss_tangent {tan δ}} $key [string map {_ { }} $key]]
            lappend properties "$label [dict get $value value]"
        }
        lappend rows [list [dict get $item order] [field $item name] [string totitle [field $item function]] \
            [field $material name] [number [get $item thickness_mm]] [number [get $item depth_from_top_mm]] \
            [join $properties { · }] [string map {_ { }} [get $item origin {cam_declared}]] [sourceName $host [get $item source_id]]]
    }
    table $host stackup $rows {Physical stackup is unavailable.}
    set stackTable [::GX::uiFieldComponentTableWidget [::GX::datasetPreviewGuiControlConfigure $host stackup_table {}]]
    foreach column [$stackTable cget -columns] width {48 120 80 103 104 83 145 100 150} {
        $stackTable column $column -width $width -stretch [expr {$width>=149}]
    }
    stackDiagram $host [dict get $pcb stackup]
    set rows {}
    foreach item [dict get $pcb drills] {
        set row [list [get $item tool_id] [number [get $item diameter_mm]] [dict get $item kind] \
            [xy [get $item start]] [xy [get $item end]] [get $item tool_count] \
            [string map {_ { }} [field $item plating]] [get $item layer_span [get $item source_layer_codes]] [field $item via_type] \
            [representationName [get $item representation manufacturing]] [get $item access_code]]
        dict set mounts $host drill_index $row $item
        lappend rows $row
    }
    table $host drill $rows {No machining operations available.}
    set rows {}
    foreach item [dict get $pcb components] {
        lassign [get $item position_mm] x y
        set row [list [dict get $item reference] [field $item value] [field $item footprint] [number $x] [number $y] \
            [number [get $item source_rotation_deg]] [field $item side] [llength [get $item pad_ids]] \
            [field $item manufacturer] [field $item part_number] [llength [get $item source_records]]]
        lappend rows $row
        dict set mounts $host component_index $row $item
    }
    table $host components $rows {No placement or component attributes available.}
    set rows {}
    foreach item [dict get $pcb nets] {
        set counts [get $item member_counts]
        set contacts 0
        dict for {kind count} $counts {if {[string match ipc_* $kind]} {incr contacts $count}}
        lappend rows [list [dict get $item name] [dict get $item id] [get $item component_count] \
            [get $counts pad 0] [get $counts trace 0] [get $counts via 0] [get $counts design_polygon 0] \
            $contacts [dict get $item method]]
        dict set mounts $host net_index [dict get $item id] $item
    }
    table $host nets $rows {No declared electrical connectivity is available.}
    set rows {}
    set occurrences {}
    foreach item [dict get $pcb documents] {dict incr occurrences [dict get $item name]}
    foreach item [dict get $pcb documents] {
        set label [dict get $item name]
        if {[dict get $occurrences $label]>1} {append label " · [dict get $item id]"}
        lappend rows [list $label [dict get $item format] [dict get $item size] \
            [field [dict get $item function] declaration] [field $item units] [string totitle [dict get $item status]] \
            [dict get $item diagnostic_count]]
        dict set mounts $host source_index $label $item
    }
    table $host sources $rows
    status $host "$report  ·  [dict get $summary source_files] source files  ·  [dict get $summary diagnostics] diagnostic entries"
    geometry $host
}
proc ::GX::PCBPreview::stackDiagram {host stack} {
    if {![llength $stack]} return
    set panel [::GX::datasetPreviewGuiControlConfigure $host stackup_panel {}]
    ttk::label $panel.label -text {Stackup sequence · schematic, not to scale}
    pack $panel.label -anchor w -padx 8
    set canvas [canvas $panel.scheme -height [expr {min(145,12*[llength $stack]+4)}] \
        -width 270 -highlightthickness 0 -background #18212a]
    pack $canvas -anchor w -padx 8 -pady 3
    set y 2
    foreach item $stack {
        set colors {copper #dd9554 dielectric #83bda3 soldermask #639884}
        set color [get $colors [get $item function] #7b8fa6]
        $canvas create rectangle 2 $y 65 [expr {$y+10}] -fill $color -outline {}
        $canvas create text 71 [expr {$y+5}] -text [field $item name] -fill white -anchor w
        incr y 12
    }
    $canvas configure -scrollregion [list 0 0 270 $y]
    bind $canvas <Button-4> [list $canvas yview scroll -1 units]
    bind $canvas <Button-5> [list $canvas yview scroll 1 units]
}
proc ::GX::PCBPreview::geometry {host} {
    variable mounts
    variable ui
    set w [::GX::datasetPreviewGuiControlConfigure $host geometry_panel {}]
    set key [dict get $mounts $host serial]
    set ui($key,side) Top
    set ui($key,fit) 1
    set ui($key,opacity) 100
    ttk::frame $w.toolbar
    ttk::button $w.toolbar.fit -text Fit -command [list ::GX::PCBPreview::fit $host]
    ttk::button $w.toolbar.zoomin -text {Zoom +} -command [list ::GX::PCBPreview::zoom $host 1.3]
    ttk::button $w.toolbar.zoomout -text {Zoom −} -command [list ::GX::PCBPreview::zoom $host [expr {1/1.3}]]
    ttk::combobox $w.toolbar.side -state readonly -width 8 -values {Top Bottom} -textvariable ::GX::PCBPreview::ui($key,side)
    bind $w.toolbar.side <<ComboboxSelected>> [list ::GX::PCBPreview::queueRender $host]
    ttk::checkbutton $w.toolbar.autofit -text {Fit on resize} -variable ::GX::PCBPreview::ui($key,fit) \
        -command [list ::GX::PCBPreview::resize $host]
    ttk::button $w.toolbar.clear -text {Clear highlight} -command [list ::GX::PCBPreview::clearHighlight $host]
    set views {}
    foreach item [dict get $mounts $host data layers] {
        if {[get $item operation_count 0]==0} continue
        dict set views [get $item representation manufacturing] 1
    }
    set available {}
    foreach kind {manufacturing design test_contacts} {
        if {[dict exists $views $kind]} {lappend available [representationName $kind]}
    }
    if {[llength $available]>1} {lappend available All}
    set ui($key,representation) [lindex $available 0]
    ttk::label $w.toolbar.representation_label -text {Layer set}
    ttk::combobox $w.toolbar.representation -state readonly -width 10 \
        -values $available -textvariable ::GX::PCBPreview::ui($key,representation)
    bind $w.toolbar.representation <<ComboboxSelected>> [list ::GX::PCBPreview::chooseRepresentation $host]
    pack {*}[winfo children $w.toolbar] -side left -padx 3
    grid $w.toolbar -row 0 -column 0 -columnspan 2 -sticky ew -padx 4 -pady 4
    ttk::frame $w.layers
    set tree [ttk::treeview $w.layers.list -columns {visible layer} -show headings -selectmode browse -height 7]
    $tree heading visible -text Show
    $tree heading layer -text Layer
    $tree column visible -width 42 -stretch 0 -anchor center
    $tree column layer -width 200 -stretch 1
    ttk::scrollbar $w.layers.scroll -command [list $tree yview]
    ttk::scrollbar $w.layers.hscroll -orient horizontal -command [list $tree xview]
    $tree configure -yscrollcommand [list $w.layers.scroll set] -xscrollcommand [list $w.layers.hscroll set]
    grid $tree -row 0 -column 0 -columnspan 2 -sticky nsew
    grid $w.layers.scroll -row 0 -column 2 -sticky ns
    grid $w.layers.hscroll -row 1 -column 0 -columnspan 2 -sticky ew
    ttk::button $w.layers.toggle -text Toggle -command [list ::GX::PCBPreview::layer $host toggle]
    ttk::button $w.layers.solo -text Solo -command [list ::GX::PCBPreview::layer $host solo]
    ttk::button $w.layers.all -text All -command [list ::GX::PCBPreview::layer $host all]
    grid $w.layers.toggle -row 2 -column 0 -sticky ew
    grid $w.layers.solo -row 2 -column 1 -sticky ew
    grid $w.layers.all -row 3 -column 0 -columnspan 2 -sticky ew
    ttk::spinbox $w.layers.opacity -from 10 -to 100 -increment 10 -width 5 \
        -textvariable ::GX::PCBPreview::ui($key,opacity) -command [list ::GX::PCBPreview::layer $host opacity]
    ttk::label $w.layers.label -text {Opacity (%)}
    grid $w.layers.label -row 4 -column 0 -sticky w
    grid $w.layers.opacity -row 4 -column 1 -sticky ew
    bind $w.layers.opacity <Return> [list ::GX::PCBPreview::layer $host opacity]
    bind $tree <<TreeviewSelect>> [list ::GX::PCBPreview::layer $host selected]
    bind $tree <Double-1> [list ::GX::PCBPreview::layer $host toggle]
    bind $tree <space> [list ::GX::PCBPreview::layer $host toggle]
    grid rowconfigure $w.layers 0 -weight 1
    grid columnconfigure $w.layers 0 -weight 1
    grid $w.layers -row 1 -column 0 -sticky ns -padx {4 2} -pady 2
    set canvas [canvas $w.map -width 540 -height 340 -background #18212a -highlightthickness 1 -takefocus 1]
    grid $canvas -row 1 -column 1 -sticky nsew -padx {2 4} -pady 2
    set ui($key,info) {Fit, then scroll to zoom or drag to pan.}
    ttk::label $w.info -textvariable ::GX::PCBPreview::ui($key,info)
    grid $w.info -row 2 -column 0 -columnspan 2 -sticky w -padx 6
    set zoneLabels {}
    foreach zone [get [dict get $mounts $host data] design_zones] {
        switch -- [get $zone fill_state] {
            saved {dict set zoneLabels {Dashed light outline} {saved fill boundary}}
            partly_saved - unfilled {dict set zoneLabels {Orange dashes} {fill unavailable}}
            keepout {dict set zoneLabels {Pink dash-dot} keepout}
        }
    }
    if {[dict size $zoneLabels]} {
        set legend {}
        dict for {style label} $zoneLabels {lappend legend "$style · $label"}
        ttk::label $w.legend -text [join $legend {     }]
        grid $w.legend -row 3 -column 0 -columnspan 2 -sticky w -padx 6
    }
    grid rowconfigure $w 1 -weight 1
    grid columnconfigure $w 1 -weight 1
    dict set mounts $host canvas $canvas
    dict set mounts $host layer_tree $tree
    set palette {top #f3985e bottom #63aff2 inner #bc92fa outline #e0e9f1 drill #f9db70 test_contact #79ddc9 milling #c5d3e2 silkscreen #e5e9be solder_mask #6db79a solder_paste #a8c7c9}
    set defaults {copper 1 outline 1 drill 1 test_contact 1 milling 1}
    set colors {}
    foreach item [dict get $mounts $host data layers] {
        if {[get $item operation_count 0]==0} continue
        set id [dict get $item id]
        set function [dict get $item function]
        set role [dict get $function role]
        set side [get $function side]
        if {$side eq {} && [regexp -nocase {(?:^| )(top|bottom)(?: |$)} [get $function declaration] -> suffix]} {
            set side [string tolower $suffix]
        }
        set name [string totitle [string map {_ { }} $role]]
        if {$side ne {}} {set name "[string totitle $side] $name"}
        if {$side eq {inner}} {append name " · L[field $function declared_layer_number]"}
        if {$role eq {drill} && [get $function plating] ne {}} {
            set name "[string totitle [string map {_ {-}} [get $function plating]]] drill"
        }
        if {$role eq {unknown}} {set name [dict get $item name]}
        set color [get $palette $role #a6aebf]
        if {$role eq {copper}} {set color [get $palette [get $function side] #e7ae6f]}
        set representation [get $item representation manufacturing]
        set on [expr {[representationName $representation] eq $ui($key,representation) && [get $defaults $role 0]}]
        if {[dict exists $item tools]} {set color [dict get $palette drill]}
        if {$representation eq {design} && $role ni {copper outline drill}} {set name [dict get $item name]}
        if {[llength $available]>1} {set name "[representationName $representation] · $name"}
        dict set colors $id $color
        dict set mounts $host opacity $id $on
        $tree insert {} end -id $id -values [list [expr {$on ? {Yes} : {No}}] $name] -tags [list $id]
        $tree tag configure $id -foreground #17232c -background "$color"
    }
    dict set mounts $host colors $colors
    bind $canvas <Map> [list ::GX::PCBPreview::resize $host]
    bind $canvas <Configure> [list ::GX::PCBPreview::resize $host]
    bind $canvas <Motion> [list ::GX::PCBPreview::coordinates $host %x %y]
    bind $canvas <ButtonPress-1> [list ::GX::PCBPreview::dragStart $host %x %y]
    bind $canvas <B1-Motion> [list ::GX::PCBPreview::dragMotion $host %x %y]
    bind $canvas <ButtonRelease-1> [list ::GX::PCBPreview::dragEnd $host %x %y]
    bind $canvas <Button-4> [list ::GX::PCBPreview::zoom $host 1.22 %x %y]
    bind $canvas <Button-5> [list ::GX::PCBPreview::zoom $host [expr {1/1.22}] %x %y]
    bind $canvas <Key-plus> [list ::GX::PCBPreview::zoom $host 1.22]
    bind $canvas <Key-minus> [list ::GX::PCBPreview::zoom $host [expr {1/1.22}]]
    foreach {key dx dy} {Left -36 0 Right 36 0 Up 0 -36 Down 0 36} {
        bind $canvas <Key-$key> [list ::GX::PCBPreview::pan $host $dx $dy]
    }
}
proc ::GX::PCBPreview::chooseRepresentation {host} {
    variable mounts
    variable ui
    set key [dict get $mounts $host serial]
    set choice $ui($key,representation)
    set tree [dict get $mounts $host layer_tree]
    set data [dict get $mounts $host data]
    set contextOutline 0
    if {$choice eq {IPC test}} {
        foreach layer [dict get $data layers] {
            if {[get $layer representation] eq {test_contacts} && [llength [get $layer view_offset_mm]]==2} {
                set contextOutline 1
            }
        }
    }
    foreach layer [dict get $data layers] {
        set id [dict get $layer id]
        if {![$tree exists $id]} continue
        set role [get [dict get $layer function] role]
        set show [expr {$choice eq {All} || ([representationName [get $layer representation manufacturing]] eq $choice &&
            $role in {copper outline drill test_contact milling}) ||
            ($contextOutline && $role eq {outline} && [get $layer representation] eq {design})}]
        dict set mounts $host opacity $id $show
        $tree set $id visible [expr {$show ? {Yes} : {No}}]
    }
    if {$ui($key,fit)} {fit $host} else {queueRender $host}
}

proc ::GX::PCBPreview::layer {host operation} {
    variable mounts
    variable ui
    set tree [dict get $mounts $host layer_tree]
    set key [dict get $mounts $host serial]
    set selected [lindex [$tree selection] 0]
    if {$selected eq {} && $operation ne {all}} return
    set opacity [dict get $mounts $host opacity]
    if {$operation eq {selected}} {
        set ui($key,opacity) [expr {[dict get $opacity $selected] > 0 ? round(100*[dict get $opacity $selected]) : 100}]
        return
    }
    switch -- $operation {
        toggle {
            if {![string is integer -strict $ui($key,opacity)]} {set ui($key,opacity) 100}
            dict set opacity $selected [expr {[dict get $opacity $selected] > 0 ? 0 : $ui($key,opacity)/100.}]
        }
        opacity {
            if {![string is integer -strict $ui($key,opacity)]} return
            set ui($key,opacity) [expr {max(10,min(100,$ui($key,opacity)))}]
            dict set opacity $selected [expr {$ui($key,opacity)/100.}]
        }
        solo - all {
            foreach id [dict keys $opacity] {
                dict set opacity $id [expr {$operation eq {all} || $id eq $selected ? 1 : 0}]
            }
        }
    }
    dict set mounts $host opacity $opacity
    dict for {id value} $opacity {$tree set $id visible [expr {$value>0 ? {Yes} : {No}}]}
    queueRender $host
}
proc ::GX::PCBPreview::fit {host} {
    variable mounts
    if {![dict exists $mounts $host canvas]} return
    set canvas [dict get $mounts $host canvas]
    set board [dict get $mounts $host data board]
    set box [get $board display_bounds_mm [get $board bounds_mm [get $board test_contact_bounds_mm]]]
    set active {}
    foreach layer [dict get $mounts $host data layers] {
        set id [dict get $layer id]
        if {[get [dict get $mounts $host opacity] $id 0]<=0} continue
        set bounds [get $layer centerline_bounds_mm [get $layer bounds_mm]]
        if {[llength $bounds]!=4} continue
        lassign $bounds bx0 by0 bx1 by1
        lassign [get $layer view_offset_mm {0 0}] dx dy
        if {[llength $active]==0} {
            set active [list [expr {$bx0+$dx}] [expr {$by0+$dy}] [expr {$bx1+$dx}] [expr {$by1+$dy}]]
        } else {
            lassign $active ax0 ay0 ax1 ay1
            set active [list [expr {min($ax0,$bx0+$dx)}] [expr {min($ay0,$by0+$dy)}] \
                [expr {max($ax1,$bx1+$dx)}] [expr {max($ay1,$by1+$dy)}]]
        }
    }
    if {[llength $active]==4} {set box $active}
    if {[llength $box]!=4} return
    lassign $box x0 y0 x1 y1
    set width [winfo width $canvas]
    set height [winfo height $canvas]
    if {$width<32 || $height<32} return
    set size [expr {min(($width-22)/max(.001,$x1-$x0),($height-22)/max(.001,$y1-$y0))}]
    dict set mounts $host center [list [expr {($x0+$x1)/2.}] [expr {($y0+$y1)/2.}]]
    dict set mounts $host scale $size
    queueRender $host
}
proc ::GX::PCBPreview::resize {host} {
    variable mounts
    variable ui
    if {![dict exists $mounts $host canvas]} return
    set key [dict get $mounts $host serial]
    if {!$ui($key,fit) && [dict exists $mounts $host scale]} return
    if {[dict exists $mounts $host resize]} {after cancel [dict get $mounts $host resize]}
    dict set mounts $host resize [after 230 [list ::GX::PCBPreview::fit $host]]
}
proc ::GX::PCBPreview::screenPosition {host x y} {
    variable mounts
    variable ui
    set canvas [dict get $mounts $host canvas]
    set side $ui([dict get $mounts $host serial],side)
    set scale [dict get $mounts $host scale]
    lassign [dict get $mounts $host center] cx cy
    return [list [expr {$cx + ($x-[winfo width $canvas]/2.)/$scale*($side eq {Bottom} ? -1 : 1)}] \
        [expr {$cy - ($y-[winfo height $canvas]/2.)/$scale}]]
}
proc ::GX::PCBPreview::coordinates {host x y} {
    variable mounts
    variable ui
    if {![dict exists $mounts $host image]} return
    set state [dict get $mounts $host]
    set photo [dict get $state image]
    set view [dict get $state displayed]
    set canvas [dict get $state canvas]
    lassign [$canvas coords image] left top
    lassign [dict get $view center] cx cy
    set scale [dict get $view scale]
    # The displayed image retains its own transform when a smaller pane clips it.
    set x [expr {$cx+($x-$left-[image width $photo]/2.)/$scale*([dict get $view side] eq {Bottom} ? -1 : 1)}]
    set y [expr {$cy-($y-$top-[image height $photo]/2.)/$scale}]
    set ui([dict get $state serial],info) [format {X %.3f mm    Y %.3f mm} $x $y]
}
proc ::GX::PCBPreview::zoom {host multiplier {x {}} {y {}}} {
    variable mounts
    if {![dict exists $mounts $host scale]} return
    set scale [dict get $mounts $host scale]
    if {$x ne {}} {lassign [screenPosition $host $x $y] ax ay}
    dict set mounts $host scale [expr {max(.000001,min(10000000,$scale*$multiplier))}]
    if {$x ne {}} {
        lassign [screenPosition $host $x $y] bx by
        lassign [dict get $mounts $host center] cx cy
        dict set mounts $host center [list [expr {$cx+$ax-$bx}] [expr {$cy+$ay-$by}]]
    }
    queueRender $host
}
proc ::GX::PCBPreview::dragStart {host x y} {
    variable mounts
    focus [dict get $mounts $host canvas]
    dict set mounts $host drag [list $x $y]
}
proc ::GX::PCBPreview::dragMotion {host x y} {
    variable mounts
    if {![dict exists $mounts $host drag]} return
    set canvas [dict get $mounts $host canvas]
    lassign [dict get $mounts $host drag] ax ay
    $canvas coords image [expr {$x-$ax}] [expr {$y-$ay}]
}
proc ::GX::PCBPreview::dragEnd {host x y} {
    variable mounts
    if {![dict exists $mounts $host drag]} return
    lassign [dict get $mounts $host drag] ax ay
    dict unset mounts $host drag
    pan $host [expr {$ax-$x}] [expr {$ay-$y}]
}
proc ::GX::PCBPreview::pan {host dx dy} {
    variable mounts
    variable ui
    if {![dict exists $mounts $host scale] || ($dx==0 && $dy==0)} return
    set scale [dict get $mounts $host scale]
    set side $ui([dict get $mounts $host serial],side)
    lassign [dict get $mounts $host center] x y
    dict set mounts $host center [list [expr {$x+$dx/$scale*($side eq {Bottom} ? -1 : 1)}] [expr {$y-$dy/$scale}]]
    queueRender $host
}
proc ::GX::PCBPreview::queueRender {host} {
    variable mounts
    if {![dict exists $mounts $host scale]} return
    dict set mounts $host pending 1
    after cancel [dict get $mounts $host timer]
    dict set mounts $host timer [after 115 [list ::GX::PCBPreview::render $host]]
}
proc ::GX::PCBPreview::render {host} {
    variable mounts
    variable ui
    if {![dict exists $mounts $host canvas] || [dict exists $mounts $host frame_pending]} return
    set canvas [dict get $mounts $host canvas]
    if {![winfo ismapped $canvas]} return
    dict set mounts $host pending 0
    set view [dict get $mounts $host]
    set options [dict create width [list int [winfo width $canvas]] height [list int [winfo height $canvas]] \
        center_mm [::GX::nativeWorkspaceEncode {array real} [dict get $view center]] \
        pixels_per_mm [list real [dict get $view scale]] \
        bottom [list bool [expr {$ui([dict get $view serial],side) eq {Bottom}}]] \
        layers [::GX::nativeWorkspaceEncode {map real} [dict get $view opacity]] \
        colors [::GX::nativeWorkspaceEncode {map text} [dict get $view colors]] \
        geometry_ids [::GX::nativeWorkspaceEncode {array text} [dict get $view highlight]]]
    if {[dict exists $view last_options] && [dict get $view last_options] eq $options &&
        [dict get $view marker] eq [dict get $view rendered marker]} return
    dict set mounts $host last_options $options
    dict set mounts $host rendered [dict create center [dict get $view center] scale [dict get $view scale] \
        side $ui([dict get $view serial],side) marker [dict get $view marker]]
    if {[catch {sendFrame $host $options} message]} {
        dict unset mounts $host last_options
        status $host $message
    }
}

proc ::GX::PCBPreview::sendFrame {host options} {
    variable executable
    variable mounts
    set state [dict get $mounts $host]
    set folder [dict get $state directory path]
    set run [dict get $state serial]
    if {![dict exists $state jobs view]} {
        set payload [dict get $state payload]
        set command [list $executable render-session [dict get $payload path] [dict get $payload sha256] $folder]
        set managed [dict create duplex 1 send_pending_bytes 2097152 max_bytes 8192 process_group 1 ui_lifetime 1 label {PCB Geometry}]
        set request [::GX::scriptJobAsync $command {} [list ::GX::PCBPreview::viewClosed $host $run] $managed]
        dict set mounts $host jobs view $request
    } else {
        set request [dict get $state jobs view]
    }
    set frame [expr {[get $state next_frame 0]+1}]
    set message [::GX::nativeWorkspaceJsonEncode [list object [dict create frame [list int $frame] view [list object $options]]]]
    ::GX::scriptJobRequestSend $request $message
    dict set mounts $host next_frame $frame
    dict set mounts $host frame_pending $frame
    dict set mounts $host frame_deadline [expr {[clock milliseconds]+90000}]
    dict set mounts $host frame_poll [after 25 [list ::GX::PCBPreview::pollFrame $host $run]]
}

proc ::GX::PCBPreview::pollFrame {host run} {
    variable mounts
    if {![dict exists $mounts $host frame_pending] || [dict get $mounts $host serial] ne $run} return
    set state [dict get $mounts $host]
    set request [dict get $state jobs view]
    if {[catch {::GX::scriptJobRequestDrain $request 1} result]} {
        viewClosed $host $run [dict create error $result]
        return
    }
    set reply [lindex [dict get $result messages] 0]
    if {$reply eq {}} {
        if {[clock milliseconds]>[dict get $state frame_deadline]} {
            ::GX::scriptJobRequestCancel $request timeout
            return
        }
        dict set mounts $host frame_poll [after 25 [list ::GX::PCBPreview::pollFrame $host $run]]
        return
    }
    set expected [dict get $state frame_pending]
    dict unset mounts $host frame_pending
    set path [file join [dict get $state directory path] "frame-$expected.png"]
    try {
        set response [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $reply]]
        if {[dict get $response frame]!=$expected} {error {Wrong PCB frame returned}}
        if {![dict get $response ok]} {error [dict get $response error]}
        showImage $host $path
    } on error {message} {status $host $message; dict unset mounts $host last_options}     finally {catch {file delete -- $path}}
    if {[dict get $mounts $host pending]} {queueRender $host}
}

proc ::GX::PCBPreview::viewClosed {host run response} {
    variable mounts
    if {![dict exists $mounts $host] || [dict get $mounts $host serial] ne $run} return
    catch {after cancel [dict get $mounts $host frame_poll]}
    dict unset mounts $host frame_pending
    dict unset mounts $host last_options
    dict unset mounts $host jobs view
    status $host [get $response error {PCB Geometry worker closed.}]
}

proc ::GX::PCBPreview::showImage {host path} {
    variable mounts
    set canvas [dict get $mounts $host canvas]
    if {![winfo exists $canvas]} return
    if {[dict exists $mounts $host image]} {image delete [dict get $mounts $host image]}
    set image [image create photo -file $path]
    dict set mounts $host image $image
    $canvas delete all
    $canvas create image 0 0 -image $image -anchor nw -tags image
    set frame [dict get $mounts $host rendered]
    dict set mounts $host displayed $frame
    set scale [dict get $frame scale]
    set mm [expr {pow(10.,floor(log10(90./$scale)))}]
    if {$mm*$scale<30} {set mm [expr {2*$mm}]}
    set y [expr {[image height $image]-27}]
    set end [expr {16+$mm*$scale}]
    $canvas create line 16 $y $end $y -fill white -width 2
    foreach x [list 16 $end] {$canvas create line $x [expr {$y-3}] $x [expr {$y+3}] -fill white -width 2}
    $canvas create text 16 [expr {$y+6}] -anchor nw -fill white -text "[format %.6g $mm] mm"
    if {[llength [dict get $frame marker]]==2} {
        lassign [dict get $frame marker] mx my
        lassign [dict get $frame center] cx cy
        set x [expr {[image width $image]/2.+($mx-$cx)*$scale*([dict get $frame side] eq {Bottom} ? -1 : 1)}]
        set y [expr {[image height $image]/2.-($my-$cy)*$scale}]
        $canvas create oval [expr {$x-7}] [expr {$y-7}] [expr {$x+7}] [expr {$y+7}] -outline white -width 2
        $canvas create line [expr {$x-10}] $y [expr {$x+10}] $y -fill white
        $canvas create line $x [expr {$y-10}] $x [expr {$y+10}] -fill white
    }
}
proc ::GX::PCBPreview::clearHighlight {host} {
    variable mounts
    dict set mounts $host highlight {}
    dict set mounts $host marker {}
    queueRender $host
}
proc ::GX::PCBPreview::selected {host table} {
    set widget [::GX::datasetPreviewGuiControlConfigure $host [format %s_table $table] {}]
    return [lindex [dict get [::GX::uiFieldComponentTableRead $widget 1] rows] 0]
}
proc ::GX::PCBPreview::action {host event} {
    variable mounts
    set control [dict get $event control_id]
    switch -- $control {
        source_open {
            set row [selected $host sources]
            if {![llength $row] || [dict exists $mounts $host jobs source]} return
            set doc [get [dict get $mounts $host source_index] [lindex $row 0]]
            if {$doc eq {}} return
            dict set mounts $host source $doc
            job $host source [dict get $doc id]
        }
        component_details {
            set row [selected $host components]
            if {![llength $row]} return
            set component [get [get [dict get $mounts $host] component_index] $row]
            if {$component ne {}} {componentDetails $host $component}
        }
        net_details {
            set row [selected $host nets]
            if {![llength $row]} return
            set net [get [get [dict get $mounts $host] net_index] [lindex $row 1]]
            if {$net ne {}} {netDetails $host $net}
        }
        drill_locate - component_locate - net_locate {
            set table [dict get {drill_locate drill component_locate components net_locate nets} $control]
            set row [selected $host $table]
            if {![llength $row] || ![dict exists $mounts $host canvas]} return
            set point {}
            set ids {}
            if {$control eq {drill_locate}} {
                set object [get [dict get $mounts $host drill_index] $row]
                set point [get $object aligned_start_mm [get $object start]]
                if {$object ne {}} {
                    lappend ids [dict get $object id]
                    showLayer $host [get $object layer_id]
                }
            } elseif {$control eq {component_locate}} {
                set object [get [dict get $mounts $host component_index] $row]
                set point [get $object aligned_position_mm [get $object position_mm]]
                set ids [get $object pad_ids]
                foreach terminal [get $object terminals] {
                    foreach geom [get $terminal geometry] {
                        lappend ids [dict get $geom geometry_id]
                        showLayer $host [dict get $geom layer_id]
                    }
                }
            } else {
                set object [get [dict get $mounts $host net_index] [lindex $row 1]]
                foreach member [get $object members] {
                    set geometry [get $member geometry]
                    if {[get $member geometry_id] ne {}} {
                        lappend geometry [dict create geometry_id [get $member geometry_id] layer_id [get $member layer_id]]
                    }
                    if {![llength $geometry] && [get $member test_geometry_id] ne {}} {
                        lappend geometry [dict create geometry_id [get $member test_geometry_id] layer_id [get $member test_layer_id]]
                    }
                    foreach entry $geometry {
                        lappend ids [dict get $entry geometry_id]
                        showLayer $host [dict get $entry layer_id]
                    }
                }
            }
            if {![llength $point] && ![llength $ids]} return
            dict set mounts $host marker $point
            dict set mounts $host highlight $ids
            set panel [winfo parent [::GX::datasetPreviewGuiControlConfigure $host geometry_panel {}]]
            set notebook [winfo parent $panel]
            if {[winfo class $notebook] eq {TNotebook}} {$notebook select $panel}
            if {[llength $point]==2 && [dict exists $mounts $host scale]} {dict set mounts $host center $point}
            queueRender $host
        }
    }
}
proc ::GX::PCBPreview::showLayer {host id} {
    variable mounts
    if {$id eq {} || ![dict exists $mounts $host opacity $id]} return
    dict set mounts $host opacity $id 1
    [dict get $mounts $host layer_tree] set $id visible Yes
}

proc ::GX::PCBPreview::componentDetails {host component} {
    set reference [dict get $component reference]
    set lines [list $reference {}]
    foreach claim [get $component source_records] {
        set title [sourceKindLabel [get $claim source_kind]]
        set name [sourceName $host [get $claim source_id]]
        lappend lines "$title · $name"
        foreach {key label} {value Value designation Designation footprint Footprint library Library manufacturer Manufacturer part_number {Part number} side Side source_rotation_deg {Rotation (°)} description Description} {
            if {[get $claim $key] ne {}} {lappend lines "  $label  [get $claim $key]"}
        }
        if {[get $claim unmounted] ne {}} {
            lappend lines "  Assembly  [expr {[get $claim unmounted] ? {Do not populate} : {Populated}}]"
        }
        if {[llength [get $claim position_mm]]==2} {
            lappend lines "  Position (mm)  [xy [get $claim position_mm]]"
        } elseif {[llength [get $claim source_position]]==2} {
            lappend lines "  Source position (units unavailable)  [xy [get $claim source_position]]"
        }
        if {[llength [get $claim aligned_position_mm]]==2 && [get $claim position_mm] ne [get $claim aligned_position_mm]} {
            lappend lines "  Registered board position (mm)  [xy [get $claim aligned_position_mm]]"
        }
        lappend lines {}
    }
    foreach pad [get $component terminals] {
        set terminal [get $pad terminal]
        if {$terminal eq {}} continue
        lappend lines "Pad $terminal · [string map {_ { }} [get $pad kind]] · [xy [get $pad position_mm]] mm"
    }
    foreach contact [get $component ipc_terminals] {
        set terminal [get $contact terminal]
        set net [field $contact net]
        lappend lines "IPC terminal $terminal · $net · [sourceName $host [get $contact source_id]]"
    }
    details $host component_details "$reference · Terminals and sources" $lines
}

proc ::GX::PCBPreview::netDetails {host net} {
    variable mounts
    set lines [list "[dict get $net name] · [dict get $net method]" {}]
    set layers {}
    foreach layer [dict get $mounts $host data layers] {dict set layers [dict get $layer id] [dict get $layer name]}
    foreach member [dict get $net members] {
        set reference [get $member component_reference]
        set terminal [get $member terminal]
        if {$terminal ne {}} {append reference ".$terminal"}
        set layer [get $layers [get $member layer_id] [get $member layer_id]]
        set source [sourceName $host [get $member source_id]]
        set kind [string map {_ { }} [dict get $member kind]]
        set id [get $member pad_id [get $member geometry_id [get $member contact_id]]]
        lappend lines "$kind · [string trim "$reference $id $layer"] · $source"
    }
    details $host net_details "[dict get $net name] · Net members" $lines
}

proc ::GX::PCBPreview::details {host control title lines} {
    variable mounts
    set anchor [::GX::datasetPreviewGuiControlConfigure $host $control {}]
    set w $anchor.details
    if {[winfo exists $w]} {destroy $w}
    toplevel $w
    wm title $w $title
    wm transient $w [winfo toplevel $anchor]
    wm geometry $w 760x460
    ::GX::sourceSurfaceCreate $w.members [dict create mode read_only language plaintext notice $title]
    ::GX::sourceSurfaceSet $w.members [join $lines \n]
    pack $w.members -fill both -expand 1
    ttk::button $w.close -text Close -command [list destroy $w]
    pack $w.close -side right -padx 8 -pady 5
    bind $w <Escape> [list destroy $w]
    dict set mounts $host dialogs $control $w
    if {$control eq {net_details}} {dict set mounts $host net_dialog $w}
}

proc ::GX::PCBPreview::showSource {host bytes} {
    variable mounts
    set doc [dict get $mounts $host source]
    set anchor [::GX::datasetPreviewGuiControlConfigure $host source_open {}]
    set w $anchor.document
    if {[winfo exists $w]} {destroy $w}
    toplevel $w
    wm title $w [file tail [dict get $doc name]]
    wm transient $w [winfo toplevel $anchor]
    wm geometry $w 820x550
    set limited [expr {[string length $bytes]>1048576}]
    if {$limited} {set bytes [string range $bytes 0 1048575]}
    set notice {Original CAM document · read only}
    if {[regexp {[\x00-\x08\x0e-\x1f]} $bytes]} {
        set bytes {}
        set notice {Binary source preserved in the Dataset. Text display is unavailable.}
    } elseif {$limited} {
        append notice { · first 1 MiB shown}
    }
    ::GX::sourceSurfaceCreate $w.source [dict create mode read_only language plaintext notice $notice]
    pack $w.source -fill both -expand 1
    set lines {}
    foreach issue [dict get $mounts $host data diagnostics] {
        if {[dict get $issue source_id] ne [dict get $doc id]} continue
        set line "[dict get $issue ordinal] · [dict get $issue message]"
        if {[get $issue original] ne {}} {append line " · [dict get $issue original]"}
        lappend lines $line
    }
    if {[llength $lines]} {
        ttk::label $w.issue -text [join [lrange $lines 0 5] \n] -wraplength 750
        pack $w.issue -fill x -padx 6 -pady 4
    }
    set display [encoding convertfrom utf-8 $bytes]
    if {[encoding convertto utf-8 $display] ne $bytes} {set display [encoding convertfrom iso8859-1 $bytes]}
    ::GX::sourceSurfaceSet $w.source $display
    ttk::button $w.close -text Close -command [list destroy $w]
    pack $w.close -side right -padx 8 -pady 5
    bind $w <Escape> [list destroy $w]
    dict set mounts $host dialog $w
}
proc ::GX::PCBPreview::guiDispose {host context reason} {
    variable mounts
    variable ui
    if {![dict exists $mounts $host]} return
    set state [dict get $mounts $host]
    foreach timer {timer resize frame_poll} {catch {after cancel [get $state $timer]}}
    foreach request [dict values [dict get $state jobs]] {catch {::GX::scriptJobRequestCancel $request}}
    if {[dict exists $state image]} {catch {image delete [dict get $state image]}}
    if {[dict exists $state dialog]} {catch {destroy [dict get $state dialog]}}
    foreach window [dict values [get $state dialogs]] {catch {destroy $window}}
    if {[dict exists $state directory id]} {
        set allocation [dict get $state directory id]
        catch {::GX::resourceManagementRelease $allocation}
        catch {::GX::resourceManagementCleanup [list $allocation]}
    }
    array unset ui "[dict get $state serial],*"
    dict unset mounts $host
}
