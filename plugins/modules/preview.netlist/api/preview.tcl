# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::NetlistPreview {
    variable designFile [file join [file dirname [info script]] .. source design.gxtxt-viewer]
    variable mounts {}
    variable pageSize 80
}

proc ::GX::NetlistPreview::preview {context} {
    return [dict create tabs [list [dict create id netlist label {Netlist Dataset} kind gui]]]
}

proc ::GX::NetlistPreview::field {object key} {
    return [::GX::datasetPublicationV2DictDefault $object $key {}]
}

proc ::GX::NetlistPreview::line {object} {
    lassign [list [dict get $object source first_line] [dict get $object source last_line]] first last
    return [expr {$first == $last ? $first : "$first–$last"}]
}

proc ::GX::NetlistPreview::scopes {netlist} {
    # Label definitions with their enclosing path and line to disambiguate
    # identical names, including duplicate definitions within the same parent.
    set labels {}
    foreach home [dict get $netlist scopes] {
        set id [dict get $home id]
        set name [dict get $home name]
        set parent [field $home parent_scope_id]
        if {$parent ne {}} {
            set name "[dict get $labels $parent] / $name (line [line $home])"
        }
        dict set labels $id $name
    }
    return $labels
}

proc ::GX::NetlistPreview::rows {netlist} {
    set labels [scopes $netlist]
    set schematic [expr {[field $netlist source_kind] eq {schematic_connectivity}}]
    set result [dict create components {} nodes {} parameters {} commands {}]
    set identifiers {}
    foreach item [dict get $netlist components] {
        set id [dict get $item id]
        set name [dict get $item identifier]
        set scope [dict get $labels [dict get $item scope_id]]
        dict set identifiers $id [list $name $scope]
        set terminals {}
        foreach terminal [dict get $item terminals] {
            set position [dict get $terminal position]
            set role [field $terminal role]
            set node [dict get $terminal node_name]
            if {$schematic} {
                if {$node eq {}} {set node Unconnected}
                set gate [field $terminal gate]
                set pad [join [field $terminal footprint_pads] {/}]
                set label [expr {$gate eq {} ? $role : "$gate.$role"}]
                if {$pad ne {}} {append label " → $pad"}
                lappend terminals "$label: $node"
            } else {
                lappend terminals [expr {$role eq {} ? "$position: $node" : "$position ($role): $node"}]
            }
        }
        set value [field [field $item value] expression]
        set association [field $item reference]
        set model [field $association name]
        if {$schematic} {
            set model [join [lsearch -all -inline -not -exact [list [field $item library] [field $item deviceset] [field $item footprint]] {}] { / }]
        } elseif {$model ne {} && [field $association definition_id] eq {}} {append model { (unresolved)}}
        set type [field $item type_label]
        if {$type eq {}} {set type [dict get $item type]}
        dict lappend result components [list $name $scope $type [join $terminals {, }] $value $model]
    }
    foreach node [dict get $netlist nodes] {
        set owner [dict get $labels [dict get $node scope_id]]
        set connections {}
        foreach terminal [dict get $node connections] {
            lassign [dict get $identifiers [dict get $terminal component_id]] name scope
            if {$scope ne $owner} {set name "$scope / $name"}
            if {$schematic} {
                set gate [field $terminal gate]
                if {$gate ne {}} {append name ".$gate"}
                set connection "$name.[field $terminal pin]"
                if {[field $terminal sheet] ne {}} {append connection " (sheet [field $terminal sheet])"}
                lappend connections $connection
            } else {
                lappend connections "$name.[dict get $terminal position]"
            }
        }
        if {$schematic && [llength [field $node supply_symbols]]} {
            set owner "$owner · [llength [field $node supply_symbols]] supply symbols"
        }
        dict lappend result nodes [list [dict get $node name] $owner [join $connections {, }] [llength $connections]]
    }
    foreach parameter [dict get $netlist parameters] {
        set value [field $parameter number]
        if {[dict get $parameter evaluation] eq {unresolved}} {set value Unresolved}
        dict lappend result parameters [list [dict get $parameter name] [dict get $parameter expression] \
            $value [field $parameter unit] [dict get $labels [dict get $parameter scope_id]]]
    }
    set dependencies {}
    foreach dependency [dict get $netlist dependencies] {dict set dependencies [dict get $dependency id] $dependency}
    foreach command [dict get $netlist commands] {
        set status [dict get {recognized Recognized partial {Partly interpreted} preserved {Preserved only}} [dict get $command status]]
        set object [field $command object_id]
        if {[dict exists $dependencies $object]} {
            set state [dict get $dependencies $object resolution]
            append status { · } [dict get {present_at_import {File present at import} missing_at_import {File missing at import} unresolved {Reference unresolved}} $state]
        }
        dict lappend result commands [list [dict get $command name] [dict get $command arguments] \
            [dict get $labels [dict get $command scope_id]] [line $command] $status]
    }
    return $result
}

proc ::GX::NetlistPreview::guiMount {host context} {
    variable designFile
    variable mounts
    set id [dict get $context dataset_id]
    ::GX::modulePublicApiActivate contract.netlist NETLIST_DATASET_API_v1
    set capture [::GX::NetlistDataset::read $id]
    set netlist [dict get $capture netlist]
    set source [dict get $netlist source]
    set summary [dict get $netlist summary]
    set schematic [expr {[field $netlist source_kind] eq {schematic_connectivity}}]
    set tableRows [rows $netlist]
    set design [::GX::viewerGuiDesignRead $designFile]
    ::GX::viewerGuiDesignPreviewMount $design $host ::GX::NetlistPreview::action
    dict set mounts $host [dict create rows $tableRows pages {} diagnostics [dict get $netlist diagnostics] \
        dependencies [dict get $netlist dependencies] schematic $schematic]
    set label $id
    if {[field $netlist title] ne {}} {append label { · } [dict get $netlist title]}
    set format [string toupper [dict get $source format]]
    set dialect [field $source dialect]
    if {$dialect eq {}} {set dialect {dialect unspecified}}
    set version [field [field $source generator] version]
    if {$version ne {}} {append dialect " $version"}
    set counts "[dict get $summary components] instances  ·  [dict get $summary nodes] nodes  ·  [dict get $summary parameters] parameters  ·  [dict get $summary subcircuits] subcircuits"
    set sourceNotice {Original netlist · read only}
    if {$schematic} {
        set format {Schematic connectivity}
        set counts "[dict get $summary sheets] sheets · [dict get $summary physical_components] physical components · [dict get $summary nodes] electrical nets · [dict get $summary schematic_symbols] schematic-only symbols"
        switch -- [dict get $source format] {
            perfboard_connectivity {
                set format {Perfboard connectivity}
                set counts "[dict get $summary physical_components] physical components · [dict get $summary nodes] electrical nets"
                set sourceNotice {Original Perfboard Dataset JSON · read only}
            }
            kicadxml {set sourceNotice {Original KiCad XML netlist · read only}}
            kicadsexpr {set sourceNotice {Original KiCad S-expression netlist · read only}}
            default {set sourceNotice {Original EAGLE schematic XML · read only}}
        }
        set pane [::GX::datasetPreviewGuiControlConfigure $host components_table {}]
        set tree [::GX::uiFieldComponentTableWidget $pane]
        set cols [$tree cget -columns]
        $tree heading [lindex $cols end] -text {Library / Device / Footprint}
    } else {
        append counts { (definition scopes, before expansion)}
    }
    ::GX::datasetPreviewGuiControlSet $host dataset_header "$label\n[dict get $source filename]  ·  $format · $dialect\n$counts"

    set state [dict get {complete {Fully interpreted within importer support} partial {Partial interpretation}} [dict get $summary state]]
    set report "$state  ·  [dict get $summary recognized] recognized  ·  [dict get $summary preserved] preserved or partly interpreted"
    append report "\n[dict get $summary unresolved_parameters] unresolved parameters  ·  [dict get $summary unresolved_values] unresolved component values or arguments"
    append report "  ·  [dict get $summary missing_dependencies] missing files  ·  [dict get $summary warnings] warnings  ·  [dict get $summary errors] errors"
    if {$schematic} {
        set report "$state  ·  Schematic connectivity · [dict get $summary warnings] warnings"
        foreach alternate [field $netlist alternate_sources] {
            append report "\nAdditional original export · [field [field $alternate source] filename] · [field $alternate electrical_comparison]"
        }
    } else {
        append report "\nSimulation readiness was not evaluated."
    }
    ::GX::datasetPreviewGuiControlSet $host import_status $report

    set panel [::GX::datasetPreviewGuiControlConfigure $host source_panel {}]
    set original [dict get $capture original_bytes]
    set encoding [dict get {UTF-8 utf-8 ISO-8859-1 iso8859-1} [dict get $source encoding]]
    set display [string map [list \r\n \n \r \n] [encoding convertfrom $encoding $original]]
    set originals [list [list [dict get $source filename] $display]]
    foreach alternate [field $netlist alternate_sources] {
        set origin [dict get $alternate source]
        set bytes [binary decode base64 -strict [dict get $origin original_base64]]
        if {[::GX::NativeDocument::snapshotCache digest $bytes] ne [dict get $origin sha256]} {
            error {Alternate KiCad export differs from its stored identity.}
        }
        set contents [string map [list \r\n \n \r \n] [encoding convertfrom utf-8 $bytes]]
        lappend originals [list [dict get $origin filename] $contents]
    }
    if {[llength $originals]>1} {
        dict set mounts $host originals $originals
        ttk::frame $panel.original
        ttk::label $panel.original.label -text {Original export}
        ttk::combobox $panel.original.pick -state readonly -width 30 -values [lmap doc $originals {lindex $doc 0}]
        $panel.original.pick current 0
        bind $panel.original.pick <<ComboboxSelected>> [list ::GX::NetlistPreview::showOriginal $host $panel]
        pack $panel.original.label $panel.original.pick -side left -padx 4
        pack $panel.original -fill x
        set sourceNotice {Original KiCad export · read only}
    }
    ::GX::sourceSurfaceCreate $panel.source [dict create mode read_only language plaintext notice $sourceNotice]
    pack $panel.source -fill both -expand 1
    ::GX::sourceSurfaceSet $panel.source $display
    set text $panel.source.text
    set palette [::GX::sourceSurfacePalette]
    foreach {kind color} {comment comment command keyword title definition} {
        $text tag configure netlist_$kind -foreground [dict get $palette $color]
    }
    # Reuse the parser's physical-line locations to style the original cards.
    foreach statement [dict get $netlist statements] {
        set kind [dict get $statement kind]
        if {$kind ni {comment command title}} continue
        $text tag add netlist_$kind [dict get $statement source first_line].0 \
            [dict get $statement source last_line].end
    }
    foreach table {components nodes parameters commands} {page $host $table 0}
}

proc ::GX::NetlistPreview::showOriginal {host panel} {
    variable mounts
    set index [$panel.original.pick current]
    if {$index<0 || ![dict exists $mounts $host originals]} return
    ::GX::sourceSurfaceSet $panel.source [lindex [dict get $mounts $host originals] $index 1]
}

proc ::GX::NetlistPreview::page {host table index} {
    variable mounts
    variable pageSize
    set rows [dict get $mounts $host rows $table]
    if {![llength $rows] && [dict get $mounts $host schematic]} {
        if {$table eq {commands}} {set rows [list [list {No simulation directives in the schematic}]]}
        if {$table eq {parameters}} {set rows [list [list {Component values are listed in Components}]]}
    }
    set count [llength $rows]
    set limit [expr {max(1, ($count + $pageSize - 1) / $pageSize)}]
    set index [expr {max(0, min($index, $limit - 1))}]
    set start [expr {$index * $pageSize}]
    ::GX::datasetPreviewGuiTableSet $host ${table}_table [lrange $rows $start [expr {$start + $pageSize - 1}]]
    set info [expr {$count ? "[expr {$start + 1}]–[expr {min($count, $start + $pageSize)}] of $count" : "No entries"}]
    ::GX::datasetPreviewGuiControlSet $host ${table}_page $info
    ::GX::datasetPreviewGuiControlState $host ${table}_previous [dict create enabled [expr {$index > 0}]]
    ::GX::datasetPreviewGuiControlState $host ${table}_next [dict create enabled [expr {$index + 1 < $limit}]]
    dict set mounts $host pages $table $index
}

proc ::GX::NetlistPreview::action {host event} {
    variable mounts
    set id [dict get $event control_id]
    if {$id eq {import_details}} {details $host; return}
    if {$id eq {component_details}} {componentDetails $host; return}
    if {[regexp {^(components|nodes|parameters|commands)_(previous|next)$} $id -> table direction]} {
        set offset [expr {$direction eq {next} ? 1 : -1}]
        page $host $table [expr {[dict get $mounts $host pages $table] + $offset}]
    }
}

proc ::GX::NetlistPreview::details {host} {
    variable mounts
    set record [dict get $mounts $host]
    set lines {}
    foreach item [dict get $record dependencies] {
        set section [field $item section]
        set reference "[dict get $item reference] [expr {$section eq {} ? {} : "($section)"}]"
        lappend lines "Dependency · Line [line $item] · $reference · [dict get $item detail]"
    }
    foreach item [dict get $record diagnostics] {
        if {[dict get $item code] in {dependency_missing_at_import dependency_unresolved}} continue
        lappend lines "[string totitle [dict get $item severity]] · Line [line $item] · [dict get $item message]"
    }
    if {![llength $lines]} {set lines [list {No import diagnostics.}]}
    showDetails $host import_details {Netlist Import Details} [join $lines \n]
}

proc ::GX::NetlistPreview::componentDetails {host} {
    variable mounts
    set table [::GX::datasetPreviewGuiControlConfigure $host components_table {}]
    set rows [dict get [::GX::uiFieldComponentTableRead $table 1] rows]
    if {![llength $rows]} {
        showDetails $host component_details {Component Details} {Select a component row to inspect.}
        return
    }
    set detail {}
    foreach row $rows {
        lassign $row identifier scope type terminals value model
        lappend detail "$identifier · $type" "Scope   $scope" "Terminals / Nodes   $terminals"
        if {$value ne {}} {lappend detail "Value   $value"}
        if {$model ne {}} {
            set kind [expr {[dict get $mounts $host schematic] ? {Library / Device / Footprint} : {Model}}]
            lappend detail "$kind   $model"
        }
        lappend detail {}
    }
    showDetails $host component_details {Component Details} [join $detail \n]
}

proc ::GX::NetlistPreview::showDetails {host anchor title content} {
    variable mounts
    set pane [::GX::datasetPreviewGuiControlConfigure $host $anchor {}]
    set dialog $pane.details
    if {![winfo exists $dialog]} {
        toplevel $dialog
        wm title $dialog $title
        set parent [winfo toplevel $pane]
        wm transient $dialog $parent
        wm geometry $dialog 760x350+[expr {[winfo rootx $parent] + 45}]+[expr {[winfo rooty $parent] + 90}]
        text $dialog.details -wrap word -font TkDefaultFont -padx 8 -pady 8 -exportselection 0
        ttk::scrollbar $dialog.scroll -command [list $dialog.details yview]
        $dialog.details configure -yscrollcommand [list $dialog.scroll set]
        grid $dialog.details -row 0 -column 0 -sticky nsew
        grid $dialog.scroll -row 0 -column 1 -sticky ns
        grid rowconfigure $dialog 0 -weight 1
        grid columnconfigure $dialog 0 -weight 1
        ttk::button $dialog.close -text Close -command [list destroy $dialog]
        grid $dialog.close -row 1 -column 0 -columnspan 2 -sticky e -padx 8 -pady 6
        bind $dialog <Escape> [list destroy $dialog]
        ::GX::uiTextEditingAttach $dialog [list $dialog.details]
        dict set mounts $host dialogs $anchor $dialog
    }
    $dialog.details configure -state normal
    $dialog.details delete 1.0 end
    $dialog.details insert end $content
    $dialog.details configure -state disabled
    raise $dialog
    focus $dialog.details
}

proc ::GX::NetlistPreview::guiDispose {host context reason} {
    variable mounts
    if {[dict exists $mounts $host dialogs]} {
        foreach dialog [dict values [dict get $mounts $host dialogs]] {catch {destroy $dialog}}
    }
    dict unset mounts $host
}
