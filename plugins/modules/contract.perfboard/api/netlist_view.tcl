# SPDX-License-Identifier: GPL-3.0-only

proc ::GX::PerfboardUI::netlistLabel {component} {
    set ref [dict get $component identifier]
    set sheet [string trim [value $component sheet_name] /]
    if {$sheet ne {}} {append ref " ($sheet)"}
    return [string range $ref 0 249]
}
proc ::GX::PerfboardUI::netlistValue {component} {
    set label [value [value $component value] expression]
    if {$label eq {}} {set label [value [value $component reference] name [dict get $component type_label]]}
    return [string range $label 0 249]
}
proc ::GX::PerfboardUI::netlistPin {terminal} {
    set pin [value $terminal pin]
    return [expr {$pin eq {} ? [dict get $terminal position] : $pin}]
}
proc ::GX::PerfboardUI::netlistPads {component} {
    set numbers {}
    foreach terminal [dict get $component terminals] {
        set pads [value $terminal footprint_pads]
        if {![llength $pads]} {set pads [list [netlistPin $terminal]]}
        foreach pad $pads {
            # Legacy Perfboard exports used hole addresses here. The
            # canonical terminal number is the package pad in that format.
            if {[regexp {^[^:]+:[0-9]+:[0-9]+$} $pad]} {set pad [netlistPin $terminal]}
            dict set numbers $pad 1
        }
    }
    return [lsort -dictionary [dict keys $numbers]]
}
proc ::GX::PerfboardUI::netlistLoad {w id} {
    variable views
    ::GX::modulePublicApiActivate contract.netlist NETLIST_DATASET_API_v1
    set receipt [::GX::NetlistDataset::read $id]
    set topology [dict get $receipt netlist]
    set definitions {}
    set scopes {}
    set root main
    foreach scope [dict get $topology scopes] {
        set idOfScope [dict get $scope id]
        dict set scopes $idOfScope [value $scope name $idOfScope]
        if {[dict get $scope kind] eq {subcircuit}} {
            dict set definitions $idOfScope 1
        } elseif {[value $scope parent_scope_id] eq {}} {
            set root $idOfScope
        }
    }
    set items {};set parts {};set pinLabels {};set definitionsByPin {};set nets {};set count 0
    foreach device [value $topology device_definitions] {
        foreach pin [value $device pins] {
            set number [value $pin number]
            if {$number ne {}} {dict set definitionsByPin [dict get $device id] $number [value $pin name]}
        }
    }
    foreach part [dict get $topology components] {
        set key [dict get $part id]
        dict set parts $key $part
        foreach terminal [dict get $part terminals] {
            dict set pinLabels [dict get $terminal id] [netlistPin $terminal]
        }
        if {[dict exists $definitions [dict get $part scope_id]] ||
            [string match *_symbol [value $part classification [dict get $part type]]]} continue
        incr count
        if {[llength $items]<1000} {lappend items $key}
    }
    foreach node [dict get $topology nodes] {dict set nets [dict get $node id] $node}
    set sha [dict get $receipt canonical_sha256]
    dict set views $w netlist [dict create id $id sha $sha pin [list $id $sha] items $items parts $parts \
        pins $pinLabels pin_names $definitionsByPin nets $nets count $count \
        scopes $scopes root_scope $root excluded_scopes $definitions]
    dict unset views $w netlist_nets_signature
    dict unset views $w netlist_nets_page
    dict unset views $w netlist_selected
    dict unset views $w netlist_picker_target
    dict unset views $w netlist_adding
}
proc ::GX::PerfboardUI::netlistLocalPin {} {
    # Dataset-backed keys always have a nonempty ID and a verified digest.
    return [list {} workspace]
}
proc ::GX::PerfboardUI::netlistWorkingSource {state} {
    set source [value $state netlist]
    if {$source eq {}} {
        set pin [netlistLocalPin]
        if {![value $state netlist_adding 0] && ![dict exists $state additions $pin]} {return {}}
        set source [dict create id {} sha {} pin $pin count 0 items {} parts {} pins {} pin_names {} \
            nets {} scopes {main Main} root_scope main excluded_scopes {}]
    }
    # Keep the canonical Dataset separate from the Workspace's editable
    # component list. The added terminals have no net identity yet.
    set additions [value [value $state additions] [dict get $source pin]]
    dict for {key added} $additions {
        set terminals {}
        foreach pin [dict get $added pins] {
            set terminal "${key}:terminal:$pin"
            lappend terminals [dict create id $terminal pin $pin \
                position [expr {[llength $terminals]+1}] footprint_pads [list $pin]]
            dict set source pins $terminal $pin
        }
        dict set source parts $key [dict create id $key identifier [dict get $added reference] \
            type_label {} terminals $terminals]
        dict lappend source items $key
        dict incr source count
    }
    # Project workspace branches by terminal ID. Keep the imported node
    # identity when a branch joins a node already in the source Dataset.
    set projected {}
    set changedParts {}
    dict for {id branch} [value [value $state branches] [dict get $source pin]] {
        set name [dict get $branch name]
        set newNode [dict create id $id name $name scope_id [dict get $source root_scope] connections {}]
        set node [value [dict get $source nets] $id $newNode]
        if {[value $node name] eq {}} {dict set node name $name}
        dict for {terminal part} [dict get $branch contacts] {
            dict set projected $part $terminal $id
            dict set changedParts $part 1
            dict lappend node connections [dict create component_id $part terminal_id $terminal]
        }
        dict set source nets $id $node
    }
    # Names are an overlay on stable node IDs. Collect the affected terminal
    # owners so a rename never has to scan unrelated components.
    set names [value [value $state net_names] [dict get $source pin]]
    dict for {id name} $names {
        if {![dict exists $source nets $id]} continue
        dict set source nets $id name $name
        foreach connection [dict get $source nets $id connections] {
            dict set changedParts [dict get $connection component_id] 1
        }
    }
    foreach key [dict keys $changedParts] {
        if {![dict exists $source parts $key]} continue
        set updated {}
        foreach terminal [dict get $source parts $key terminals] {
            set id [dict get $terminal id]
            if {[dict exists $projected $key $id]} {
                set node [dict get $projected $key $id]
                dict set terminal node_id $node
                dict set terminal node_name [dict get $source nets $node name]
                dict set terminal unconnected 0
            } else {
                set node [value $terminal node_id]
                if {[dict exists $names $node]} {dict set terminal node_name [dict get $names $node]}
            }
            lappend updated $terminal
        }
        dict set source parts $key terminals $updated
    }
    return $source
}
proc ::GX::PerfboardUI::netlistReferenceFamily {reference} {
    # Reference prefixes are a recommendation, not a package constraint.
    if {![regexp -nocase {^([a-z]+)(?:[0-9]|\?)} $reference -> prefix]} {return {}}
    return [value {R resistor C {capacitor|electrolytic|ceramic} L {inductor|choke} D {diode|rectifier|LED} LED LED Q {TO-|SOT|transistor|MOSFET} U {^DIP|adapter} IC {^DIP|adapter} X {^DIP|adapter} J {header|connector|terminal block} P {header|connector|terminal block} CONN {header|connector|terminal block}} [string toupper $prefix]]
}
proc ::GX::PerfboardUI::netlistOrderedTerminals {part} {
    set sortKeys [lmap terminal [dict get $part terminals] {list [netlistPin $terminal] $terminal}]
    lmap entry [lsort -dictionary -index 0 $sortKeys] {lindex $entry 1}
}
proc ::GX::PerfboardUI::netlistNodePeers {source node {exclude {}}} {
    set peers {}
    foreach connection [dict get $node connections] {
        set peer [dict get $connection component_id]
        if {$peer eq $exclude || ![dict exists $source parts $peer]} continue
        set ref [netlistLabel [dict get $source parts $peer]]
        set fallback [value $connection pin [value $connection terminal [value $connection position]]]
        set number [value [dict get $source pins] [value $connection terminal_id] $fallback]
        if {$number ne {}} {append ref ":$number"}
        lappend peers $ref
    }
    return [lsort -dictionary -unique $peers]
}
proc ::GX::PerfboardUI::netlistNetLabel {node} {
    set name [value $node name]
    return [expr {$name eq {} ? {Unnamed net} : $name}]
}
proc ::GX::PerfboardUI::netlistConnectionRows {source key} {
    # Join by canonical node and terminal IDs. Equal display names on
    # different schematic sheets do not create an electrical connection.
    set items {}
    set part [dict get $source parts $key]
    foreach terminal [netlistOrderedTerminals $part] {
        set pin [netlistPin $terminal]
        set role [value $terminal role]
        if {$role eq {} || $role eq $pin} {
            set role [value [value [dict get $source pin_names] [value $part device_definition_id]] $pin]
        }
        if {$role ne {} && $role ne $pin} {append pin " · $role"}
        set nodeId [value $terminal node_id]
        set net [value $terminal node_name {Unconnected}]
        if {$net eq {}} {set net {Unconnected}}
        set peers {}
        if {[dict exists $source nets $nodeId]} {
            set node [dict get $source nets $nodeId]
            set net [netlistNetLabel $node]
            set peers [netlistNodePeers $source $node $key]
        }
        set shown [lrange $peers 0 39]
        set summary [join $shown {, }]
        if {[llength $peers]>[llength $shown]} {append summary " (+[expr {[llength $peers]-[llength $shown]}] more)"}
        if {$summary eq {}} {set summary {—}}
        lappend items [list $pin $net $summary]
        if {[llength $items]>=1000} break
    }
    return $items
}
proc ::GX::PerfboardUI::netlistPackageOptions {w part} {
    variable views
    set pads [expr {$part eq {} ? {} : [netlistPads $part]}]
    if {$part ne {} && ![llength $pads]} {return {}}
    if {![dict exists $views $w netlist_packages]} {
        set response [::GX::ScientificLibraryManagerAPIv1::domainRequest package_catalog {{}}]
        dict set views $w netlist_packages [dict get $response packages]
    }
    set cad [string tolower [lindex [split [value $part footprint] :] end]]
    set family [netlistReferenceFamily [value $part identifier]]
    set choices {};set suggested {};set other {}
    foreach package [dict get $views $w netlist_packages] {
        if {[dict get $package layout] ni {axial radial single_th explicit_th dip header} ||
            ($part ne {} && [dict get $package pin_count]!=[llength $pads])} continue
        set name [dict get $package name]
        set id [dict get $package id]
        if {[dict exists $choices $name]} {append name " ($id)"}
        dict set choices $name $id
        if {($cad ne {} && $cad in [lmap alias [dict get $package aliases] {string tolower $alias}]) ||
            ($family ne {} && [regexp -nocase -- $family $name])} {
            lappend suggested $name
        } else {lappend other $name}
    }
    # Keep likely matches first and still let the user choose a different
    # compatible stock package. Never commit a recommendation automatically.
    set ordered {}
    foreach name [concat [lsort -dictionary $suggested] [lsort -dictionary $other]] {
        dict set ordered $name [dict get $choices $name]
    }
    return $ordered
}
proc ::GX::PerfboardUI::netlistShowInspector {w {resetPicker 0}} {
    variable views
    if {![dict exists $::GX::ViewerGui::instances $w widgets netlist_inspector]} return
    set state [dict get $views $w]
    netlistInlineDismiss $w
    set source [netlistWorkingSource $state]
    set key [value $state netlist_selected]
    if {$key ne {} && ![dict exists $source parts $key]} {
        set key {}
        dict unset views $w netlist_selected
    }
    set adding [value $state netlist_adding 0]
    # Older Workspaces can retain the former conditional layout. Keep the
    # inspector mounted and let each View command control its own block.
    ::GX::viewerGuiDesignComponentVisible $w netlist_inspector 1
    set rows {}
    set title {Select a netlist component above.}
    set details {}
    set instructions {Click a pin row. Enter R2 or U3:1. Separate branches with commas.}
    if {$source eq {}} {
        set title {Browse packages}
        set instructions {Add a component or open a netlist to edit connections.}
    } elseif {$adding} {
        set title {Add netlist component}
    } elseif {$key ne {}} {
        set part [dict get $source parts $key]
        set title [netlistLabel $part]
        set designation [netlistValue $part]
        if {$designation ne {}} {append title " · $designation"}
        set footprint [value $part footprint]
        if {$footprint ne {}} {set details "Source footprint: $footprint"}
        set assignment [value [value [value $state footprints] [dict get $source pin]] $key]
        set rows [netlistConnectionRows $source $key]
        set reference [netlistPlacedReference $state $source $key]
        if {$reference ne {}} {
            append details "\nPlaced as $reference"
        }
        if {$assignment ne {}} {append details "\nPackage assignment: [dict get $assignment label]"}
        set details [string trimleft $details "\n"]
    }
    ::GX::viewerGuiDesignComponentVisible $w netlist_package 0
    if {[dict exists $::GX::ViewerGui::instances $w widgets netlist_package_palette]} {
        set apply [dict get [::GX::viewerGuiComponentHost $w netlist_apply] widget]
        set clear [dict get [::GX::viewerGuiComponentHost $w netlist_remove] widget]
        $apply configure -text [expr {$adding ? {Add component} : {Assign package}}]
        $clear configure -text [expr {$adding ? {Cancel} : {Clear assignment}}]
        set target [list $adding $key]
        if {$resetPicker || $target ne [value $state netlist_picker_target]} {
            dict set views $w netlist_picker_target $target
            paletteCategory $w {}
        }
    }
    ::GX::viewerGuiDesignTextSet $w netlist_selection $title
    ::GX::viewerGuiDesignTextSet $w netlist_footprint $details
    ::GX::viewerGuiDesignTableSet $w netlist_connections $rows
    netlistShowNets $w $source
    if {[dict exists $::GX::ViewerGui::instances $w widgets netlist_connection_status]} {
        ::GX::viewerGuiDesignTextSet $w netlist_connection_status $instructions
    }
}
proc ::GX::PerfboardUI::netlistSelect {w values} {
    variable views
    set source [netlistWorkingSource [dict get $views $w]]
    set row [lindex [value $values placements] 0]
    set key {}
    if {[string is integer -strict $row] && $row>=0} {set key [lindex [value $source items] $row]}
    if {$key eq [value [dict get $views $w] netlist_selected]} return
    dict set views $w netlist_selected $key
    dict unset views $w netlist_adding
    netlistShowInspector $w
}
proc ::GX::PerfboardUI::netlistPlacedReferences {state source} {
    set references {}
    set id [dict get $source id]
    set local [value $state netlist_local_id]
    dict for {reference part} [value $state placed_parts] {
        set origin [value $part netlist_instance]
        if {$id eq {}} {
            set matches [expr {$local ne {} && [value $origin draft_id] eq $local}]
        } else {
            set matches [expr {[value $origin dataset_id] eq $id && [value $origin sha256] eq [dict get $source sha]}]
        }
        if {$matches && [dict exists $origin component_id]} {
            dict set references [dict get $origin component_id] $reference
        }
    }
    return $references
}
proc ::GX::PerfboardUI::netlistPlacedReference {state source key} {
    return [value [netlistPlacedReferences $state $source] $key]
}
proc ::GX::PerfboardUI::netlistStockKey {label} {
    set label [regsub {^Perfboard } $label {}]
    return [string trim [regsub -all {[[:space:]·]+} $label { }]]
}
proc ::GX::PerfboardUI::netlistPartTemplate {w choice} {
    variable views
    set state [dict get $views $w]
    if {![dict exists $state netlist_package_choices $choice]} {error {Choose a compatible package in the package picker.}}
    set id [dict get $state netlist_package_choices $choice]
    set template [netlistPackageTemplate $w $id $choice]
    set key [value $state netlist_selected]
    if {$key ne {} && ![value $state netlist_adding 0]} {
        checkNetlistPackagePins $template [dict get [netlistWorkingSource $state] parts $key]
    }
    return $template
}
proc ::GX::PerfboardUI::netlistPackageTemplate {w id choice} {
    variable views
    set state [dict get $views $w]
    if {![dict exists $state netlist_stock]} {
        set stock {}
        dict for {name record} [stockPaletteRecords $w {}] {dict set stock [netlistStockKey $name] $record}
        dict set views $w netlist_stock $stock
    }
    set stockKey [netlistStockKey $id]
    if {[dict exists $views $w netlist_stock $stockKey]} {
        set template [stockPartTemplate $w [dict get $views $w netlist_stock $stockKey]]
    } elseif {[dict exists $views $w templates "catalog:$id"]} {
        set template [dict get $views $w templates "catalog:$id"]
    } else {
        set receipt [::GX::ScientificLibraryManagerAPIv1::domainRequest package_catalog_preview \
            [::GX::Perfboard::encode {record {id text}} [dict create id $id]]]
        set request [list object [dict create label [list text $choice] recipe \
            [::GX::nativeWorkspaceJsonDecode [dict get $receipt recipe_json]]]]
        set template [::GX::nativeWorkspaceJsonDecode [::GX::Perfboard::native catalog_placement_template \
            [::GX::nativeWorkspaceJsonEncode $request]]]
        dict set views $w templates "catalog:$id" $template
    }
    return $template
}
proc ::GX::PerfboardUI::checkNetlistPackagePins {template component} {
    set model [::GX::nativeWorkspaceDecode $template]
    set numbers [lsort -dictionary -unique [lmap terminal [dict get $model package_recipe terminals] {dict get $terminal number}]]
    if {$numbers ne [netlistPads $component]} {error {The package pad numbers do not match this component's terminals.}}
}
proc ::GX::PerfboardUI::netlistPlace {w} {
    variable views
    set state [dict get $views $w]
    set source [netlistWorkingSource $state]
    set table [netlistTable $w placements]
    set row [lindex [$table selection] 0]
    if {$row eq {}} {error {Select a netlist component first.}}
    set key [lindex [value $source items] [$table index $row]]
    if {$key eq {}} {error {Select a netlist component first.}}
    if {[netlistPlacedReference $state $source $key] ne {}} {error {This netlist component is already on the board.}}
    set component [dict get $source parts $key]
    set assignment [value [value [value $state footprints] [dict get $source pin]] $key]
    if {$assignment eq {}} {error {Assign a through-hole package to this component first.}}
    set label [dict get $assignment label]
    set recipe [::GX::nativeWorkspaceJsonDecode [dict get $assignment recipe]]
    # Use the stock lead forming rules when they still describe the saved
    # recipe. A changed catalog must not change a saved footprint.
    if {[catch {netlistPackageTemplate $w [dict get $assignment id] $label} template] ||
        [dict get [lindex $template 1] package_recipe] ne $recipe} {
        set request [list object [dict create label [list text $label] recipe $recipe]]
        set template [::GX::nativeWorkspaceJsonDecode [::GX::Perfboard::native catalog_placement_template \
            [::GX::nativeWorkspaceJsonEncode $request]]]
    }
    checkNetlistPackagePins $template $component
    set origin [dict create component_id $key]
    if {[dict get $source id] eq {}} {
        set draft [value $state netlist_local_id]
        if {$draft eq {}} {set draft "draft-[pid]-[clock microseconds]"}
        dict set origin draft_id $draft
    } else {
        dict set origin dataset_id [dict get $source id]
        dict set origin sha256 [dict get $source sha]
    }
    # Keep the schematic reference when it fits the board contract. Use a
    # unique physical reference for hierarchical or pre-existing duplicates.
    set ref [regsub -all {[^a-zA-Z0-9_.-]} [dict get $component identifier] _]
    if {![regexp {^[a-zA-Z0-9]} $ref]} {set ref "X$ref"}
    set base [string range $ref 0 87]
    set ref $base
    for {set suffix 2} {[dict exists $state placed_parts $ref]} {incr suffix} {set ref "${base}-$suffix"}
    lassign $template kind fields
    dict set fields id [list text $ref]
    set description [netlistValue $component]
    if {$description ne {}} {dict set fields value [list text $description]}
    dict set fields netlist_instance [::GX::nativeWorkspaceEncode {map text} $origin]
    placementStart $w [list $kind $fields]
}
proc ::GX::PerfboardUI::netlistPreviewPackage {w choice {message {}}} {
    variable views
    set state [dict get $views $w]
    if {$message eq {}} {
        if {[value $state netlist_adding 0]} {
            set message {Choose a package and select Add component.}
        } elseif {[value $state netlist_selected] eq {}} {
            set message {Select a component above, or choose Add.}
        } else {
            set message {Choose a package and select Assign package.}
        }
    }
    set choices [value $state netlist_package_choices]
    set template [list object {}]
    if {[dict exists $choices $choice]} {
        if {[catch {netlistPartTemplate $w $choice} result]} {
            set message $result
        } else {
            set template $result
        }
    }
    showPackage $w $template
    ::GX::viewerGuiDesignTextSet $w netlist_placement_status $message
}
proc ::GX::PerfboardUI::netlistAdd {w} {
    variable views
    set state [dict get $views $w]
    if {[value $state netlist_adding 0]} return
    dict set views $w netlist_adding 1
    dict unset views $w netlist_selected
    set table [::GX::uiFieldComponentTableWidget [dict get [::GX::viewerGuiComponentHost $w placements] widget]]
    $table selection set {}
    netlistShowInspector $w
}
proc ::GX::PerfboardUI::netlistAddWithPackage {w source label template assignment} {
    variable views
    if {[llength [dict get $source items]]>=1000} {error {The Components list has reached 1000 rows.}}
    set data [::GX::nativeWorkspaceDecode $template]
    set pins [lmap pin [dict get $data package_recipe terminals] {dict get $pin number}]
    set mount [dict get $data mount]
    set prefix [dict get $mount reference_prefix]
    if {[value $mount component_type] eq {generic} && [dict get $data package_recipe layout] eq {header}} {
        set prefix J
    }
    set used {}
    dict for {id part} [dict get $source parts] {
        dict set used [string toupper [dict get $part identifier]] 1
    }
    set index 1
    while {[dict exists $used "$prefix$index"] || [dict exists $source parts "perfboard-add:$prefix$index"]} {incr index}
    set reference "$prefix$index"
    set key "perfboard-add:$reference"
    set pin [dict get $source pin]
    if {![beginEdit $w]} return
    dict set views $w additions $pin $key [dict create reference $reference pins $pins]
    dict set views $w footprints $pin $key $assignment
    dict unset views $w netlist_adding
    dict set views $w netlist_selected $key
    refreshComponentRows $w
    set table [::GX::uiFieldComponentTableWidget [dict get [::GX::viewerGuiComponentHost $w placements] widget]]
    set row [lindex [$table children {}] [llength [dict get $source items]]]
    $table selection set $row
    $table see $row
    netlistShowInspector $w
    recordEdit $w "Add netlist component · $reference"
    ::GX::viewerGuiDesignTextSet $w netlist_placement_status "Added $reference · $label."
}
proc ::GX::PerfboardUI::netlistAssign {w values clear} {
    variable views
    set state [dict get $views $w]
    set source [netlistWorkingSource $state]
    set key [value $state netlist_selected]
    set adding [value $state netlist_adding 0]
    if {$source eq {} || ($key eq {} && !$adding)} {error {Select a netlist component or choose Add.}}
    set pin [dict get $source pin]
    if {$clear && $adding} {
        dict unset views $w netlist_adding
        netlistShowInspector $w
        return
    }
    set previous [value [value [value $state footprints] $pin] $key]
    if {$clear} {
        if {$previous eq {} || ![beginEdit $w]} return
        dict unset views $w footprints $pin $key
        set action {Clear package assignment}
    } else {
        set label [value $values netlist_palette_part]
        set template [netlistPartTemplate $w $label]
        set recipe [::GX::nativeWorkspaceJsonEncode [dict get [lindex $template 1] package_recipe]]
        set assignment [dict create id [dict get $state netlist_package_choices $label] label $label recipe $recipe]
        if {$adding} {
            netlistAddWithPackage $w $source $label $template $assignment
            return
        }
        if {$previous eq $assignment || ![beginEdit $w]} return
        dict set views $w footprints $pin $key $assignment
        set action {Assign package}
    }
    refreshComponentRows $w
    netlistShowInspector $w $clear
    set reference [netlistLabel [dict get $source parts $key]]
    recordEdit $w "$action · $reference"
    set message [expr {$clear ? "Cleared the package assignment for $reference." : "Assigned $label to $reference."}]
    ::GX::viewerGuiDesignTextSet $w netlist_placement_status $message
}
proc ::GX::PerfboardUI::netlistInterchangeable {part assignment} {
    if {[llength [dict get $part terminals]]!=2} {return 0}
    set description [string tolower [join [list [value $part deviceset] [value $part type] \
        [value $part type_label] [value $part library] [value $part footprint] [value $assignment label]] { }]]
    if {[regexp {polariz|polarised|electrolytic|tantalum|cp_radial|cp_axial|cp_elec} $description]} {
        return [expr {[regexp {non[- ]?polari[sz]} $description] && ![regexp {electrolytic|tantalum} $description]}]
    }
    if {[regexp {(^|[^[:alnum:]])(diode|led|transistor|mosfet|connector|header)([^[:alnum:]]|$)} $description]} {return 0}
    if {[value $part deviceset] in {R C R_Small C_Small} || [value $part type] in {resistor capacitor}} {return 1}
    return [regexp {(^|[^[:alnum:]])(resistor|ceramic|non[- ]?polari[sz]ed)([^[:alnum:]]|$)} $description]
}
proc ::GX::PerfboardUI::netlistTable {w id} {
    return [::GX::uiFieldComponentTableWidget [dict get [::GX::viewerGuiComponentHost $w $id] widget]]
}
proc ::GX::PerfboardUI::mountNetlistEditors {w} {
    foreach {id fieldId action column} {
        netlist_connections netlist_connection_input netlist_connect_focus {}
        netlist_nets netlist_net_input netlist_net_focus #1
    } {
        if {![dict exists $::GX::ViewerGui::instances $w widgets $fieldId]} continue
        set widget [dict get [::GX::viewerGuiComponentHost $w $id] widget]
        set table [netlistTable $w $id]
        set entry [dict get [::GX::viewerGuiComponentHost $w $fieldId] widget]
        grid remove $entry
        # The authored Return event is the only commit. Changing focus
        # cannot apply the pending text to another row.
        bind $entry <FocusOut> {}
        bind $entry <Escape> [list ::GX::PerfboardUI::netlistInlineEscape $w $table]
        bind $table <ButtonRelease-1> +[list ::GX::PerfboardUI::netlistInlineClick $w $table $action $column %x %y]
        bind $table <Return> [list ::GX::viewerCommandInvoke $w $action]
        bind $table <Configure> +[list ::GX::PerfboardUI::netlistInlinePosition $w $table]
        foreach event {<MouseWheel> <Button-4> <Button-5>} {
            bind $table $event +[list ::GX::PerfboardUI::netlistInlineDismiss $w]
        }
        foreach child [winfo children $widget] {
            if {[winfo class $child] eq {TScrollbar}} {
                bind $child <ButtonPress-1> +[list ::GX::PerfboardUI::netlistInlineDismiss $w]
            }
        }
    }
}
proc ::GX::PerfboardUI::netlistInlineDismiss {w} {
    variable views
    set fieldId [value [value [value $views $w] inline_netlist] field]
    dict unset views $w inline_netlist
    if {$fieldId ne {} && [dict exists $::GX::ViewerGui::instances $w widgets $fieldId]} {
        place forget [dict get $::GX::ViewerGui::instances $w widgets $fieldId]
    }
}
proc ::GX::PerfboardUI::netlistInlineEscape {w table} {
    netlistInlineDismiss $w
    focus $table
    return -code break
}
proc ::GX::PerfboardUI::netlistInlineClick {w table action column x y} {
    if {[$table identify region $x $y] ne {cell}} return
    if {$column ne {} && [$table identify column $x $y] ne $column} {
        netlistInlineDismiss $w
        return
    }
    set row [$table identify item $x $y]
    $table selection set $row
    $table focus $row
    ::GX::viewerCommandInvoke $w $action
}
proc ::GX::PerfboardUI::netlistInlineStart {w table row fieldId column target text} {
    variable views
    netlistInlineDismiss $w
    $table see $row
    dict set views $w inline_netlist [dict create table $table row $row field $fieldId column $column target $target]
    field $w $fieldId $text
    netlistInlinePosition $w $table
    set entry [dict get [::GX::viewerGuiComponentHost $w $fieldId] widget]
    focus $entry
    $entry selection range 0 end
}
proc ::GX::PerfboardUI::netlistInlinePosition {w table} {
    variable views
    set editor [value [value $views $w] inline_netlist]
    if {[value $editor table] ne $table} return
    set row [dict get $editor row]
    if {![$table exists $row]} return
    set bounds [$table bbox $row [dict get $editor column]]
    if {[llength $bounds]!=4} return
    lassign $bounds x y width height
    set fieldId [dict get $editor field]
    set x [expr {max(1,$x)}]
    set room [expr {[winfo width $table]-$x-2}]
    if {$fieldId eq {netlist_net_input}} {set room [expr {min($room,$width)}]}
    if {$room<45} return
    set entry [dict get [::GX::viewerGuiComponentHost $w $fieldId] widget]
    place $entry -in $table -x $x -y $y -width $room -height $height
    raise $entry
}
proc ::GX::PerfboardUI::netlistConnectionStart {w} {
    variable views
    set state [dict get $views $w]
    set source [netlistWorkingSource $state]
    set key [value $state netlist_selected]
    if {$key eq {} || [value $state netlist_adding 0] || ![dict exists $source parts $key]} return
    set table [netlistTable $w netlist_connections]
    set row [lindex [$table selection] 0]
    if {$row eq {}} return
    set part [dict get $source parts $key]
    set terminal [lindex [netlistOrderedTerminals $part] [$table index $row]]
    if {$terminal eq {}} return
    netlistInlineStart $w $table $row netlist_connection_input Net [dict get $terminal id] {}
    ::GX::viewerGuiDesignTextSet $w netlist_connection_status \
        "Add to [netlistLabel $part]:[netlistPin $terminal] · Enter to connect. Esc to cancel."
}
proc ::GX::PerfboardUI::planNetlistBranches {source assignments draftNodes anchor input} {
    set components {}
    foreach key [dict get $source items] {
        set part [dict get $source parts $key]
        set reference [dict get $part identifier]
        set aliases [lsort -unique [list $reference [netlistLabel $part]]]
        set terminals [lmap terminal [netlistOrderedTerminals $part] {
            dict create id [dict get $terminal id] pin [netlistPin $terminal] node_id [value $terminal node_id]
        }]
        lappend components [dict create id $key reference $reference aliases $aliases terminals $terminals \
            interchangeable [netlistInterchangeable $part [value $assignments $key]]]
    }
    set shape {record {anchor text branches text draft_nodes {array text} components {array {record {
        id text reference text aliases {array text} interchangeable bool
        terminals {array {record {id text pin text node_id text}}}}}}}}
    set input [::GX::Perfboard::encode $shape [dict create anchor $anchor branches $input \
        draft_nodes $draftNodes components $components]]
    return [::GX::Perfboard::decode [::GX::Perfboard::native netlist_branches $input]]
}
proc ::GX::PerfboardUI::netlistConnectionCommit {w values} {
    variable views
    set state [dict get $views $w]
    set editor [value $state inline_netlist]
    set text [string trim [value $values netlist_connection_input]]
    if {[value $editor field] ne {netlist_connection_input} || $text eq {}} return
    set anchor [dict get $editor target]
    set source [netlistWorkingSource $state]
    set pin [dict get $source pin]
    set assignments [value [value $state footprints] $pin]
    set branchMap [value [value $state branches] $pin]
    set draftNodes {}
    foreach id [dict keys $branchMap] {
        if {![dict exists $state netlist nets $id]} {lappend draftNodes $id}
    }
    if {[catch {planNetlistBranches $source $assignments $draftNodes $anchor $text} plan]} {
        ::GX::viewerGuiDesignTextSet $w netlist_connection_status [string trim $plan]
        return
    }
    set contacts [dict get $plan new_contacts]
    set node [dict get $plan node_id]
    set merged [dict get $plan merged_drafts]
    if {![llength $contacts] && ![llength $merged]} {
        netlistInlineDismiss $w
        ::GX::viewerGuiDesignTextSet $w netlist_connection_status {The selected pins already share this node.}
        return
    }
    set name [value [value [dict get $source nets] $node] name]
    if {$name eq {}} {
        lassign [netlistAutomaticName [dict get $source nets]] generatedId name
        if {$node eq {}} {set node $generatedId}
    }
    if {![beginEdit $w]} return
    dict set views $w branches $pin $node name $name
    foreach contact $contacts {
        dict set views $w branches $pin $node contacts [dict get $contact terminal_id] [dict get $contact component_id]
    }
    foreach draft $merged {
        dict for {terminal part} [dict get $branchMap $draft contacts] {
            dict set views $w branches $pin $node contacts $terminal $part
        }
        dict unset views $w branches $pin $draft
        if {[dict exists $views $w net_names $pin $draft]} {dict unset views $w net_names $pin $draft}
    }
    netlistShowInspector $w
    recordEdit $w "Connect pins · $name"
    ::GX::viewerGuiDesignTextSet $w netlist_connection_status "Connected to $name. Click a pin row to add another branch."
}
proc ::GX::PerfboardUI::netlistAutomaticName {nets} {
    set used {}
    dict for {id node} $nets {
        dict set used [string tolower [value $node name]] 1
    }
    # Keep the stable draft ID independent of its display label. A generated
    # name skips both an occupied ID and any case variant of an existing name.
    for {set number 1} {1} {incr number} {
        set id "perfboard-draft:$number"
        set name [format N%03d $number]
        if {![dict exists $nets $id] && ![dict exists $used [string tolower $name]]} {
            return [list $id $name]
        }
    }
}
proc ::GX::PerfboardUI::netlistShowNets {w source} {
    variable views
    if {![dict exists $::GX::ViewerGui::instances $w widgets netlist_nets]} return
    set state [dict get $views $w]
    set pin [value $source pin]
    set netBranches [value [value $state branches] $pin]
    set names [value [value $state net_names] $pin]
    set signature [list $pin $netBranches $names]
    if {$signature eq [value $state netlist_nets_signature]} return

    set ordered {}
    set counts {}
    dict for {id node} [value $source nets] {
        set scope [value $node scope_id [dict get $source root_scope]]
        if {[value $node unconnected_marker 0] eq {1} || [dict exists $source excluded_scopes $scope]} continue
        set label [netlistNetLabel $node]
        dict incr counts [string tolower $label]
        lappend ordered [list $label $id $scope]
    }
    set pages {}
    set page {}
    set bytes 0
    foreach item [lsort -dictionary -index 0 $ordered] {
        lassign $item label id scope
        if {[dict get $counts [string tolower $label]]>1} {
            set display "$label · [value [dict get $source scopes] $scope $scope]"
        } else {
            set display $label
        }
        set members [netlistNodePeers $source [dict get $source nets $id]]
        set pins [expr {[llength $members] ? [join $members {, }] : {—}}]
        set row [list $id $display $pins]
        incr bytes [expr {1+[string bytelength $row]}]
        # Bound each page through the same Viewer table API used by the
        # component list, while keeping all net identities available.
        if {[llength $page]>=1000 || ($bytes>4000000 && [llength $page])} {
            lappend pages $page
            set page {}
            set bytes [expr {1+[string bytelength $row]}]
        }
        lappend page $row
    }
    lappend pages $page
    dict set views $w netlist_nets_pages $pages
    dict set views $w netlist_nets_signature $signature
    set choices {}
    for {set n 1} {$n<=[llength $pages]} {incr n} {lappend choices $n}
    ::GX::viewerGuiDesignChoicesSet $w netlist_nets_page $choices
    ::GX::viewerGuiDesignComponentVisible $w netlist_nets_page [expr {[llength $choices]>1}]
    set page [value $state netlist_nets_page 1]
    if {$page ni $choices} {set page 1}
    netlistNetsPage $w $page
}
proc ::GX::PerfboardUI::netlistNetsPage {w page} {
    variable views
    set pages [value [dict get $views $w] netlist_nets_pages]
    if {![string is integer -strict $page] || $page<1 || $page>[llength $pages]} return
    netlistInlineDismiss $w
    dict set views $w netlist_nets_page $page
    field $w netlist_nets_page $page
    set rows [lindex $pages [expr {$page-1}]]
    dict set views $w netlist_nets_ids [lmap row $rows {lindex $row 0}]
    ::GX::viewerGuiDesignTableSet $w netlist_nets [lmap row $rows {lrange $row 1 end}]
    ::GX::viewerGuiDesignTextSet $w netlist_net_status {}
}
proc ::GX::PerfboardUI::netlistNameStart {w} {
    variable views
    set state [dict get $views $w]
    set table [netlistTable $w netlist_nets]
    set row [lindex [$table selection] 0]
    if {$row eq {}} return
    set id [lindex [value $state netlist_nets_ids] [$table index $row]]
    set source [netlistWorkingSource $state]
    if {![dict exists $source nets $id]} return
    set name [value [dict get $source nets $id] name]
    netlistInlineStart $w $table $row netlist_net_input {Net name} $id $name
    ::GX::viewerGuiDesignTextSet $w netlist_net_status {Enter to save the name. Esc to cancel.}
}
proc ::GX::PerfboardUI::netlistValidName {name} {
    return [expr {$name ne {} && $name eq [string trim $name] &&
        [string bytelength $name]<=512 && ![regexp {[[:cntrl:]]} $name]}]
}
proc ::GX::PerfboardUI::netlistNameCommit {w values} {
    variable views
    set state [dict get $views $w]
    set editor [value $state inline_netlist]
    if {[value $editor field] ne {netlist_net_input}} return
    set id [dict get $editor target]
    set source [netlistWorkingSource $state]
    if {![dict exists $source nets $id]} return
    set name [string trim [value $values netlist_net_input]]
    if {![netlistValidName $name]} {
        ::GX::viewerGuiDesignTextSet $w netlist_net_status {Enter a net name without control characters.}
        return
    }
    set node [dict get $source nets $id]
    if {$name eq [value $node name]} {
        netlistInlineDismiss $w
        ::GX::viewerGuiDesignTextSet $w netlist_net_status {}
        return
    }
    set root [dict get $source root_scope]
    set scope [value $node scope_id $root]
    dict for {other candidate} [dict get $source nets] {
        if {$other ne $id && [value $candidate unconnected_marker 0] ne {1} &&
            [value $candidate scope_id $root] eq $scope && [string equal -nocase [value $candidate name] $name]} {
            ::GX::viewerGuiDesignTextSet $w netlist_net_status "A net named $name already exists in this scope."
            return
        }
    }
    if {![beginEdit $w]} return
    dict set views $w net_names [dict get $source pin] $id $name
    netlistShowInspector $w
    set old [netlistNetLabel $node]
    recordEdit $w "Rename net · $old to $name"
    ::GX::viewerGuiDesignTextSet $w netlist_net_status "Renamed $old to $name."
}
