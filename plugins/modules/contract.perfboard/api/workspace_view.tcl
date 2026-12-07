# SPDX-License-Identifier: GPL-3.0-only
# Workspace and History retain the canonical draft. Dataset publication and
# optimistic update checks continue to belong to the perfboard service.

proc ::GX::PerfboardUI::beginEdit {w} {
    if {![dict exists $::GX::ScientificHistory::viewers $w]} {return 1}
    return [::GX::scientificHistoryViewerPrepareEdit $w]
}
proc ::GX::PerfboardUI::recordEdit {w description} {
    if {[dict exists $::GX::ScientificHistory::viewers $w]} {
        ::GX::scientificHistoryViewerRecordOperation $w $description
        ::GX::viewerGuiActionsRefresh $w
    }
}
proc ::GX::PerfboardUI::chooseDataset {w kind} {
    variable views
    if {$::GX::currentSession eq {}} {error {Open a Session to select a Dataset.}}
    set choices {}
    if {$kind eq {netlist} && [dict exists $views $w additions [netlistLocalPin]]} {
        dict set choices {Netlist · Working netlist (Workspace)} {}
    }
    foreach id [::GX::datasetRegistryIds] {
        set contract [::GX::datasetField $id contract {}]
        if {$kind eq {netlist}} {
            if {$contract ne {circuit.netlist}} continue
            set type Netlist
        } else {
            switch -- $contract {
                electronics.perfboard {set type Perfboard}
                electronics.perfboard.board {set type {Bare board}}
                default continue
            }
        }
        set title [::GX::datasetField $id metadata_display_name [::GX::datasetField $id display_name {}]]
        set label [expr {$title eq {} || $title eq $id ? $id : "$title ($id)"}]
        dict set choices "$type · $label" $id
    }
    set title [expr {$kind eq {netlist} ? {Open Netlist} : {Open Perfboard}}]
    if {![dict size $choices]} {error "The current Session has no $kind to open."}
    set labels [lsort -dictionary [dict keys $choices]]
    ::GX::uiFieldFormCreate $w.sources $title \
        [dict create id [dict create type choice label {Session Dataset} values $labels]] \
        [dict create id [lindex $labels 0]] [list ::GX::PerfboardUI::chosenDataset $w $choices] $w
    wm minsize $w.sources 430 170
    $w.sources.actions.apply configure -text $title
    $w.sources.actions.close configure -text Cancel
}
proc ::GX::PerfboardUI::chosenDataset {w choices fields} {
    if {![::GX::viewerGuiDesignGuard $w]} {error {Session changed. Reopen Perfboard Workbench.}}
    set id [dict get $choices [dict get $fields id]]
    if {$id eq {}} {
        openNetlist $w {}
        destroy $w.sources
    } elseif {[openDataset $w $id]} {
        destroy $w.sources
    }
}
proc ::GX::PerfboardUI::openDataset {w id} {
    variable views
    if {[::GX::datasetField $id contract {}] eq {circuit.netlist}} {
        openNetlist $w $id
        return 1
    }
    if {![leaveDraft $w]} {return 0}
    if {![beginEdit $w]} {return 0}
    if {[value [dict get $views $w] placement_mode 0]} {placementMode $w 0 0}
    load $w $id
    recordEdit $w "Open $id"
    return 1
}
proc ::GX::PerfboardUI::openNetlist {w id} {
    variable views
    if {$id eq {}} {
        foreach key {netlist netlist_selected netlist_adding netlist_picker_target netlist_nets_signature netlist_nets_page} {
            dict unset views $w $key
        }
    } else {
        netlistLoad $w $id
    }
    if {[value [dict get $views $w] placement_mode 0]} {placementCancel $w}
    refreshComponentRows $w
    set table [::GX::uiFieldComponentTableWidget [dict get [::GX::viewerGuiComponentHost $w placements] widget]]
    $table selection set {}
    bareTab $w parts_tab
    netlistShowInspector $w
    status $w [expr {$id eq {} ? {Opened the Workspace working netlist.} : "Opened Netlist Dataset $id."}]
}
proc ::GX::PerfboardUI::workspaceMount {w canvas} {
    set context [dict get $::GX::ViewerDevelopment::windows $w open_context]
    set workspaceId [value $context workspace_id]
    setup $w $canvas [expr {$workspaceId in {{} new}}]
}
# History stores a changed top-level field as a whole. Compress large model
# snapshots once per edit so that repeated captures reuse the same bytes.
proc ::GX::PerfboardUI::workspacePackModel {json} {
    if {[string bytelength $json]<32768} {return [list json $json]}
    set packed [zlib compress [encoding convertto utf-8 $json] 1]
    return [list zlib [binary encode base64 $packed]]
}
proc ::GX::PerfboardUI::workspaceUnpackModel {codec payload} {
    if {$codec eq {json}} {return $payload}
    set stream [zlib stream decompress]
    try {
        $stream put [binary decode base64 -strict $payload]
        # Match the existing Perfboard worker's input boundary.
        set bytes [$stream get 33554433]
        if {[string length $bytes]>33554432 || ![$stream eof]} {error {Invalid or oversized Perfboard Workspace model.}}
        return [encoding convertfrom utf-8 $bytes]
    } finally {$stream close}
}
# Workspace-only changes use a separate key from each imported revision.
proc ::GX::PerfboardUI::workspaceNetlistPinValid {pin} {
    return [expr {$pin eq [netlistLocalPin] || ([llength $pin]==2 && [lindex $pin 0] ne {} &&
        [regexp {^[a-f0-9]{64}$} [lindex $pin 1]])}]
}
proc ::GX::PerfboardUI::workspaceNetlistSpec {} {
    return {record {id text sha text local_id text footprints {map {map {record {id text label text recipe text}}}}
        additions {map {map {record {reference text pins {array text}}}}}
        branches {map {map {record {name text contacts {map text}}}}}
        net_names {map {map text}}}}
}
proc ::GX::PerfboardUI::workspaceRestoreNetlist {w restored navigating} {
    variable views
    set data [value $restored components_state]
    foreach key {footprints additions branches net_names netlist_adding netlist_local_id} {dict unset views $w $key}
    if {$data eq {}} {
        if {!$navigating} {dict unset views $w netlist}
        return
    }
    set retained [::GX::Perfboard::decode $data]
    dict set views $w footprints [dict get $retained footprints]
    dict set views $w additions [value $retained additions]
    dict set views $w branches [value $retained branches]
    dict set views $w net_names [value $retained net_names]
    dict set views $w netlist_local_id [value $retained local_id]
    set id [dict get $retained id]
    set sha [dict get $retained sha]
    set current [value [dict get $views $w] netlist]
    if {$navigating || ($id ne {} && $sha eq [value $current sha])} return
    dict unset views $w netlist
    dict unset views $w netlist_selected
    if {$id eq {}} return
    if {[catch {netlistLoad $w $id} reason]} {
        dict set views $w netlist_restore_notice "Saved netlist is unavailable. $reason"
    } elseif {[dict get $views $w netlist sha] ne $sha} {
        dict unset views $w netlist
        dict set views $w netlist_restore_notice "Saved netlist '$id' has a different revision. Open it again to inspect the new revision."
    }
}
proc ::GX::PerfboardUI::workspaceCapture {w} {
    variable views
    set state [value $views $w]
    set saved [value $state bare_saved]
    set fields {}
    set json [value $state json]
    if {$json eq {}} {
        set packed [list json {}]
    } elseif {[value $state captured_json] eq $json} {
        set packed [dict get $state captured_payload]
    } else {
        set packed [workspacePackModel $json]
        dict set views $w captured_json $json
        dict set views $w captured_payload $packed
    }
    lassign $packed codec payload
    dict set fields json [list text $payload]
    dict set fields json_codec [list text $codec]
    foreach {key fallback} {sha {} dirty 0 view_mode layout board_side top placement_mode 0 placement_board {} bare_display {}} {
        dict set fields $key [list text [value $state $key $fallback]]
    }
    set source [value $state netlist]
    set footprints [value $state footprints]
    set additions [value $state additions]
    set branches [value $state branches]
    set names [value $state net_names]
    if {$source ne {} || [dict size $footprints] || [dict size $additions] || [dict size $branches] || [dict size $names]} {
        set data [dict create id [value $source id] sha [value $source sha] \
            local_id [value $state netlist_local_id] footprints $footprints additions $additions branches $branches net_names $names]
        dict set fields components_state [list text [::GX::Perfboard::encode [workspaceNetlistSpec] $data]]
    }
    dict set fields bare_template [list text {}]
    if {[dict exists $state bare_template]} {
        dict set fields bare_template [list text [::GX::nativeWorkspaceJsonEncode [dict get $state bare_template]]]
    }
    foreach key {id sha256} {
        set data $saved
        if {$key eq {id}} {set data [value $saved definition]}
        dict set fields bare_$key [list text [value $data $key]]
    }
    return [list object $fields]
}
proc ::GX::PerfboardUI::workspaceValidate {typed} {
    lassign $typed kind fields
    if {$kind ne {object} || [lsort [dict keys [dict remove $fields components_state]]] ne
        {bare_display bare_id bare_sha256 bare_template board_side dirty json json_codec placement_board placement_mode sha view_mode}} {
        error {Invalid Perfboard Workspace state.}
    }
    dict for {key field} $fields {
        if {[llength $field] != 2 || [lindex $field 0] ne {text}} {error "Invalid Perfboard Workspace field '$key'."}
    }
    set state [::GX::nativeWorkspaceDecode $typed]
    if {[dict exists $state components_state]} {
        set data [dict get $state components_state]
        if {[string bytelength $data]>4194304} {error {Oversized saved footprint assignments.}}
        set decoded [::GX::Perfboard::decode $data]
        if {[lsort [dict keys [dict remove $decoded additions branches net_names local_id]]] ne {footprints id sha} ||
            ([dict get $decoded id] ne {} && ![regexp {^[a-f0-9]{64}$} [dict get $decoded sha]])} {
            error {Invalid saved netlist and footprint state.}
        }
        set local [value $decoded local_id]
        if {$local ne {} && ![regexp {^draft-[0-9]+-[0-9]+$} $local]} {
            error {Invalid local netlist identity.}
        }
        dict for {pin parts} [dict get $decoded footprints] {
            if {![workspaceNetlistPinValid $pin]} {
                error {Invalid footprint source revision.}
            }
            dict for {key package} $parts {
                if {$key eq {} || [lsort [dict keys $package]] ne {id label recipe} || [dict get $package id] eq {}} {
                    error {Invalid saved footprint selection.}
                }
            }
        }
        dict for {pin parts} [value $decoded additions] {
            if {![workspaceNetlistPinValid $pin]} {
                error {Invalid added component source revision.}
            }
            dict for {key added} $parts {
                set ref [value $added reference]
                set pins [value $added pins]
                if {[lsort [dict keys $added]] ne {pins reference} || $key ne "perfboard-add:$ref" ||
                    ![regexp {^[A-Z]+[0-9]+$} $ref] || ![llength $pins] ||
                    [llength [lsort -unique $pins]]!=[llength $pins] || {} in $pins} {
                    error {Invalid added netlist component.}
                }
            }
        }
        dict for {pin nodes} [value $decoded branches] {
            if {![workspaceNetlistPinValid $pin]} {
                error {Invalid connection source revision.}
            }
            set seen {}
            dict for {node branch} $nodes {
                if {$node eq {} || [lsort [dict keys $branch]] ne {contacts name} ||
                    [dict get $branch name] eq {} || ![dict size [dict get $branch contacts]]} {
                    error {Invalid working netlist node.}
                }
                dict for {terminal part} [dict get $branch contacts] {
                    if {$terminal eq {} || $part eq {} || [dict exists $seen $terminal]} {
                        error {Invalid or multiply assigned working netlist terminal.}
                    }
                    dict set seen $terminal 1
                }
            }
        }
        dict for {pin names} [value $decoded net_names] {
            if {![workspaceNetlistPinValid $pin]} {
                error {Invalid net name source revision.}
            }
            dict for {node name} $names {
                if {$node eq {} || ![netlistValidName $name]} {error {Invalid working netlist name.}}
            }
        }
    }
    foreach key {sha bare_sha256} {
        set digest [dict get $state $key]
        if {$digest ne {} && ![regexp {^[a-f0-9]{64}$} $digest]} {error {Invalid Perfboard Dataset revision.}}
    }
    if {[dict get $state view_mode] ni {layout bare} || [dict get $state board_side] ni {top bottom} ||
        [dict get $state placement_mode] ni {0 1} || [dict get $state dirty] ni {0 1} ||
        [dict get $state json_codec] ni {json zlib}} {
        error {Invalid Perfboard Workspace options.}
    }
}
proc ::GX::PerfboardUI::workspaceRestore {canvas w typed} {
    variable views
    if {![dict exists $views $w]} {setup $w $canvas 0}
    set restored [::GX::nativeWorkspaceDecode $typed]
    set prior [dict get $views $w]
    set json [workspaceUnpackModel [dict get $restored json_codec] [dict get $restored json]]
    set mode [dict get $restored view_mode]
    set template [dict get $restored bare_template]
    set display [dict get $restored bare_display]
    if {$json ne {} && $json ne [dict get $prior json]} {::GX::Perfboard::native validate $json}
    if {$template ne {}} {
        if {![dict exists $prior bare_template] || $template ne [::GX::nativeWorkspaceJsonEncode [dict get $prior bare_template]]} {
            ::GX::Perfboard::native board_validate $template
        }
        set template [::GX::nativeWorkspaceJsonDecode $template]
    }
    if {$display ne {} && $display ne [value $prior bare_display]} {::GX::Perfboard::native board_validate $display}
    if {$mode eq {bare} && $display eq {}} {error {The saved bare-board preview has no board definition.}}
    # Undo/Redo changes the model while the user continues editing the same
    # side. Reopening a Workspace restores its saved presentation as well.
    set navigating [expr {[dict exists $::GX::ScientificHistory::viewers $w] &&
        [dict get [::GX::scientificHistoryViewerRestoreContext $w] mode] in {undo redo}}]
    workspaceRestoreNetlist $w $restored $navigating
    set view [expr {$navigating ? $prior : $restored}]
    set enable [expr {$mode eq {layout} && $json ne {} && [value $view placement_mode 0]}]
    set before [value $prior placement_mode 0]
    placementCancel $w 0
    foreach key {active_part active_pin bare_display bare_template bare_saved} {dict unset views $w $key}
    foreach key {sha dirty} {dict set views $w $key [dict get $restored $key]}
    if {$json ne {}} {
        set id [dict get [::GX::Perfboard::decode $json] id]
        if {$navigating && [dict exists $prior published $id]} {
            if {[dict get $prior published $id] ne [dict get $restored sha]} {dict set views $w dirty 1}
            dict set views $w sha [dict get $prior published $id]
        } elseif {[dict get $restored sha] ne {}} {dict set views $w published $id [dict get $restored sha]}
    }
    if {$template ne {}} {dict set views $w bare_template $template}
    if {[dict get $restored bare_sha256] ne {}} {
        dict set views $w bare_saved [dict create sha256 [dict get $restored bare_sha256] definition [dict create id [dict get $restored bare_id]]]
    }
    if {!$enable && $before} {placementMode $w 0 0}
    dict set views $w board_side [value $view board_side top]
    dict set views $w view_mode $mode
    if {$json ne {}} {
        # The restored presentation (including the current board) is applied
        # before drawing. The stable planar transform survives ordinary Undo.
        set paint [expr {$mode eq {layout} && !$enable}]
        model $w $json [dict get $views $w dirty] {} $paint
    } else {
        dict incr prior serial
        dict set views $w serial [dict get $prior serial]
        foreach {key data} {json {} placed_parts {} typed_parts {} occupied_holes {} boards {} pick_ready 0} {
            dict set views $w $key $data
        }
        ::GX::native3DViewportUnbind [boardViewport $w]
        ::GX::viewerGuiDesignTableSet $w boards {}
        refreshComponentRows $w
        status $w {Start a new perfboard, open an existing Dataset, or load the two-board demo.}
    }
    if {$enable} {
        if {!$before} {placementMode $w 1 0}
        set board [value $view placement_board]
        if {$board ni [lmap item [dict get $views $w boards] {dict get $item id}]} {
            set board [dict get [lindex [dict get $views $w boards] 0] id]
        }
        dict set views $w placement_board $board
        field $w placement_board $board
        placementLayout $w 1
        redraw $w
    } else {
        placementLayout $w 0
        if {$mode eq {bare}} {bareDisplay $w $display}
    }
    if {![value [dict get $views $w] placement_mode 0] && !$navigating &&
        [netlistWorkingSource [dict get $views $w]] ne {}} {
        bareTab $w parts_tab
        # Workspace restore suppresses change events. Restore the inspector
        # and its real table selection from the same saved component row.
        set values [::GX::viewerGuiDesignValues $w]
        set index [lindex [value $values placements] 0]
        if {[string is integer -strict $index] && $index>=0} {
            set table [::GX::uiFieldComponentTableWidget [dict get [::GX::viewerGuiComponentHost $w placements] widget]]
            set row [lindex [$table children {}] $index]
            if {$row ne {}} {
                $table selection set $row
                $table see $row
                netlistSelect $w $values
            }
        }
    }
    netlistShowInspector $w 1
    if {[dict exists $views $w netlist_restore_notice]} {
        status $w [dict get $views $w netlist_restore_notice]
        dict unset views $w netlist_restore_notice
    }
}
