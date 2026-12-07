# SPDX-License-Identifier: GPL-3.0-only
# Retained viewport and declared Interface Builder controls bridge admitted
# actions to the native Perfboard placement service.
proc ::GX::PerfboardUI::stockPaletteRecords {w query} {
    variable views
    set library gxtxt-perfboard-components
    if {![value [dict get $views $w] palette_admitted 0]} {
        ::GX::ScientificLibraryManagerAPIv1::domainRequest install_included {{}}
        dict set views $w palette_admitted 1
    }
    set data [::GX::ScientificLibraryManagerAPIv1::domainRequest search \
        [::GX::Perfboard::encode {record {query text library_id text record_type text limit int}} \
            [dict create query $query library_id $library record_type electronics.component limit 100]]]
    set records {}
    foreach entry [dict get $data records] {dict set records [dict get $entry label] $entry}
    return $records
}
proc ::GX::PerfboardUI::paletteCategory {w category} {
    variable views
    set state [dict get $views $w]
    set key [value $state netlist_selected]
    set adding [value $state netlist_adding 0]
    set source [netlistWorkingSource $state]
    set part [value [value $source parts] $key]
    set choices [netlistPackageOptions $w $part]
    set filters {Resistors resistor Capacitors {capacitor|electrolytic|ceramic} Diodes {diode|rectifier} Inductors {inductor|choke} Semiconductors {TO-|transistor|mosfet|regulator} {DIP integrated circuits} {^DIP} {SMD adapters} {→ DIP}}
    set filter [value $filters $category]
    set message {}
    if {$filter ne {}} {
        set filtered {}
        dict for {label id} $choices {
            if {[regexp -nocase -- $filter $label]} {dict set filtered $label $id}
        }
        if {[dict size $filtered]} {
            set choices $filtered
        } else {
            set message {No match in that family. Showing all compatible packages.}
        }
    }
    dict set views $w netlist_package_choices $choices
    set labels [dict keys $choices]
    if {$key eq {} && $category eq {}} {set labels [linsert $labels 0 {Choose a package}]}
    set assignment [value [value [value $state footprints] [value $source pin]] $key]
    set selected [value $assignment label]
    if {![llength $labels]} {
        set labels [list {Choose a package}]
        set message {No compatible package in this catalog.}
    }
    if {$selected ni $labels} {set selected [lindex $labels 0]}
    ::GX::viewerGuiDesignChoicesSet $w netlist_palette_part $labels
    field $w netlist_palette_part $selected
    netlistPreviewPackage $w $selected $message
}
proc ::GX::PerfboardUI::placementMode {w {enable 1} {paint 1}} {
    variable views
    set state [dict get $views $w]
    if {$enable && ([dict get $state json] eq {} || [value $state view_mode] eq {bare})} {
        error {Create or open a perfboard assembly before entering Placement Mode.}
    }
    set handle [boardViewport $w]
    if {$enable} {
        # Discard any outstanding assembly scene callback before showing the
        # independent planar editor.
        dict incr state serial
        dict set state pick_ready 0
        dict set views $w $state
        ::GX::native3DViewportUnbind $handle
    }
    dict set views $w placement_mode $enable
    placementLayout $w $enable
    dict set views $w reset_camera 1
    if {!$enable} {
        placementCancel $w 0
        foreach key {active_part active_pin} {dict unset views $w $key}
        status $w {3D view}
    } else {
        dict unset views $w planar_transform
        set ids [lmap board [dict get $state boards] {dict get $board id}]
        set selected [value [::GX::viewerGuiDesignValues $w] board_id]
        if {$selected ni $ids} {set selected [lindex $ids 0]}
        dict set views $w placement_board $selected
        ::GX::viewerGuiDesignChoicesSet $w placement_board $ids
        field $w placement_board $selected
        set side [value $state board_side top]
        dict set views $w board_side $side
        status $w "[string totitle $side] side · Right-click a netlist component to add it to the board."
    }
    if {$paint && [dict get $state json] ne {} && [value $state view_mode] ne {bare}} {redraw $w}
}
proc ::GX::PerfboardUI::placementLayout {w enable} {
    variable views
    set state [dict get $views $w]
    set canvas [dict get $state canvas]
    set deck [dict get [::GX::viewerGuiComponentHost $w board_deck] widget]
    foreach {component visible} [list $canvas [expr {!$enable}] placement_surface $enable] {
        set row [dict get [::GX::viewerGuiDesignComponent $w $component] layout row]
        grid rowconfigure $deck $row -weight $visible
        ::GX::viewerGuiDesignComponentVisible $w $component $visible
    }
    # Older saved placements hid the inspector. Current placement changes
    # only the board surface, so restore the same Components view.
    ::GX::viewerGuiDesignComponentVisible $w tools 1
    set selector [dict get [::GX::viewerGuiComponentHost $w placement_board] widget]
    ::GX::uiFieldComponentEnabled $selector choice $enable
    pickTargetEnabled $w [expr {!$enable && [value $state view_mode] ne {bare}}]
}
proc ::GX::PerfboardUI::pickTargetEnabled {w enabled} {
    set widget [dict get [::GX::viewerGuiComponentHost $w hole_target] widget]
    ::GX::uiFieldComponentEnabled $widget choice $enabled
}
proc ::GX::PerfboardUI::faceIsSelected {w side} {
    variable views
    set state [value $views $w]
    return [expr {[value $state placement_mode 0] && [value $state board_side top] eq $side}]
}
proc ::GX::PerfboardUI::placementSide {w side} {
    variable views
    set state [dict get $views $w]
    if {$side eq [dict get $state board_side]} {
        planarRender $w
        return
    }
    dict set views $w board_side $side
    # Pins selected for placement and moves refer to the outgoing face.
    # Retain the component template so the first pin can be placed here.
    foreach key {placement_plan move_options active_part active_pin} {dict unset views $w $key}
    if {[dict exists $state placement_template]} {
        dict set views $w placement_holes {}
        status $w "[string totitle $side] side · Click the first terminal hole."
    } else {
        status $w "[string totitle $side] side · Right-click a netlist component to add it to the board."
    }
    planarFit $w
}
proc ::GX::PerfboardUI::paletteToggle {w} {
    variable views
    placementMode $w [expr {![value [dict get $views $w] placement_mode 0]}]
}
proc ::GX::PerfboardUI::boardViewport {w} {
    variable views
    return [dict get $::GX::ViewerGui::instances $w native3d [dict get $views $w canvas]]
}
proc ::GX::PerfboardUI::placementBoard {w selected} {
    variable views
    if {$selected eq [value [dict get $views $w] placement_board]} return
    if {$selected ni [lmap board [dict get $views $w boards] {dict get $board id}]} return
    placementCancel $w 0
    foreach key {active_part active_pin} {dict unset views $w $key}
    dict set views $w placement_board $selected
    planarFit $w
}
proc ::GX::PerfboardUI::placementCancel {w {paint 1}} {
    variable views
    set draft [expr {[dict exists $views $w placement_plan] || [dict exists $views $w move_options]}]
    foreach key {placement_template placement_holes placement_plan move_options} {dict unset views $w $key}
    if {$paint} {status $w {Right-click a netlist component to add it to the board.}}
    if {$paint && $draft} {planarDecorations $w}
}
proc ::GX::PerfboardUI::stockPartTemplate {w record} {
    variable views
    set sha [dict get $record content_sha256]
    if {[dict exists $views $w templates $sha]} {return [dict get $views $w templates $sha]}
    set pin {}
    foreach key {library_id entry_id revision content_sha256} {dict set pin $key [dict get $record $key]}
    set entry [::GX::ScientificLibraryManagerAPIv1::domainRequest detail \
        [::GX::Perfboard::encode {record {reference {map text} component_recipe bool}} \
            [dict create reference $pin component_recipe 1]]]
    set mount [dict get $entry fields perfboard_mount]
    set mount [::GX::nativeWorkspaceEncode {record {component_type text mode text minimum_span_mm real maximum_span_mm real lead_spread_mm real reference_prefix text}} $mount]
    set recipe [::GX::nativeWorkspaceJsonDecode [dict get $entry component_recipe_json]]
    set fields [list object [dict create perfboard_mount $mount package_model $recipe]]
    set data [dict create entry [list object [dict create label [list text [dict get $entry label]] fields $fields]] \
        reference [::GX::nativeWorkspaceEncode {map text} $pin]]
    set template [::GX::nativeWorkspaceJsonDecode [::GX::Perfboard::native placement_template \
        [::GX::nativeWorkspaceJsonEncode [list object $data]]]]
    dict set views $w templates $sha $template
    return $template
}
proc ::GX::PerfboardUI::mountPackagePreview {w} {
    set widgets [dict get $::GX::ViewerGui::instances $w widgets]
    set viewport [dict get $widgets package_canvas]
    set host [dict get $widgets netlist_package_canvas]
    grid $viewport -in $host -row 0 -column 0 -sticky nsew
    grid columnconfigure $host 0 -weight 1
    grid rowconfigure $host 0 -weight 1
    raise $viewport
}
proc ::GX::PerfboardUI::showPackage {w part} {
    variable views
    set recipe [value [lindex $part 1] package_recipe]
    if {$recipe eq [value [dict get $views $w] preview_key]} return
    dict set views $w preview_key $recipe
    set handle [dict get $::GX::ViewerGui::instances $w native3d package_canvas]
    if {[dict exists $views $w package_fit]} {
        ::GX::native3DViewportUnsubscribe $handle [dict get $views $w package_fit]
        dict unset views $w package_fit
    }
    if {$recipe eq {}} {
        ::GX::native3DViewportUnbind $handle
        return
    }
    # Both callers use the nominal package scene, independent of board edits.
    if {![dict exists $views $w package_preview_base]} {
        set stub [::GX::Perfboard::edit new [::GX::nativeWorkspaceEncode {map text} [dict create id package.preview title {Package preview}]]]
        dict set views $w package_preview_base [::GX::nativeWorkspaceJsonDecode $stub]
    }
    lassign [dict get $views $w package_preview_base] kind model
    dict set model library_preview $recipe
    ::GX::Perfboard::scene [::GX::nativeWorkspaceJsonEncode [list $kind $model]] [list ::GX::PerfboardUI::packageReady $w $recipe]
}
proc ::GX::PerfboardUI::packageReady {w recipe reply} {
    variable views
    if {![dict exists $views $w preview_key] || $recipe ne [dict get $views $w preview_key] ||
        ![::GX::viewerGuiDesignGuard $w] || ![dict get $reply ok]} return
    set handle [dict get $::GX::ViewerGui::instances $w native3d package_canvas]
    ::GX::viewerGuiDesignNative3DSet $w package_canvas [dict create kind retained_layers \
        directory [dict get $reply directory] layers [dict get $reply scene layers] caption {Package preview}]
    dict set views $w package_fit [::GX::native3DViewportSubscribe $handle ready [list ::GX::PerfboardUI::packageFit $w]]
}
proc ::GX::PerfboardUI::packageFit {w handle event detail} {
    variable views
    if {![dict exists $views $w package_fit]} return
    ::GX::native3DViewportUnsubscribe $handle [dict get $views $w package_fit]
    dict unset views $w package_fit
    ::GX::native3DViewportCommand $handle preset fit_scene
}
proc ::GX::PerfboardUI::placementStart {w template} {
    variable views
    if {![value [dict get $views $w] placement_mode 0]} {placementMode $w 1}
    placementCancel $w 0
    foreach key {active_part active_pin} {dict unset views $w $key}
    dict set views $w placement_template $template
    dict set views $w placement_holes {}
    showPackage $w $template
    placementHighlights $w [boardViewport $w]
    set reference [dict get [::GX::nativeWorkspaceDecode $template] id]
    status $w "$reference · Click the first terminal hole."
}
proc ::GX::PerfboardUI::placementSelection {w hole part context screenX screenY} {
    variable views
    set state [dict get $views $w]
    if {!$context && [dict exists $state placement_template]} {
        if {$hole ne {}} {placementPick $w $hole}
        return
    }
    if {!$context && [dict exists $state move_options]} {
        if {$hole eq {}} return
        if {$hole ni [dict get $state move_options eligible] && [dict exists $state occupied_holes $hole]} {
            lassign [dict get $state occupied_holes $hole] part pin
            activatePart $w $part $pin
            moveStart $w move_terminal
        } else {
            movePick $w $hole
        }
        return
    }
    set pin {}
    if {$hole ne {} && [dict exists $state occupied_holes $hole]} {
        lassign [dict get $state occupied_holes $hole] part pin
    }
    if {$part eq {}} {
        if {$context && [dict exists $state active_part]} {placementContext $w $screenX $screenY}
        return
    }
    if {$context && ([dict exists $state placement_template] || [dict exists $state move_options])} {placementCancel $w}
    activatePart $w $part $pin
    if {$context} {placementContext $w $screenX $screenY} elseif {$pin ne {}} {moveStart $w move_terminal}
}
proc ::GX::PerfboardUI::placementPick {w hole} {
    variable views
    set selected [concat [dict get $views $w placement_holes] [list $hole]]
    lassign [dict get $views $w placement_template] kind part
    dict set part side [list text [dict get $views $w board_side]]
    set data [dict create model [dict get $views $w typed_model] \
        part [list $kind $part] holes [::GX::nativeWorkspaceEncode {array text} $selected]]
    if {[catch {::GX::Perfboard::native placement [::GX::nativeWorkspaceJsonEncode [list object $data]]} result]} {
        status $w $result
        return
    }
    lassign [::GX::nativeWorkspaceJsonDecode $result] kind typed
    set plan [::GX::Perfboard::decode $result]
    set reference [dict get $plan part id]
    if {[dict get $plan complete]} {
        set edited [::GX::Perfboard::edit part [dict get $typed part] [dict get $views $w json]]
        if {![beginEdit $w]} return
        set origin [dict get $plan part netlist_instance]
        if {[dict exists $origin draft_id]} {dict set views $w netlist_local_id [dict get $origin draft_id]}
        placementCancel $w 0
        dict set views $w active_part $reference
        model $w $edited 1 [dict get $plan projection]
        netlistShowInspector $w
        status $w "Placed $reference · Unsaved changes"
        recordEdit $w "Place $reference"
        return
    }
    dict set views $w placement_holes $selected
    dict set views $w placement_plan $plan
    planarDecorations $w
    status $w "$reference · Terminal [dict get $plan next_pin] · Choose a highlighted hole."
}
proc ::GX::PerfboardUI::placementHighlights {w handle} {
    variable views
    set state [dict get $views $w]
    if {[value $state placement_mode 0]} {planarDecorations $w;return}
    set scene [dict get $state scene]
    if {$scene eq {} || ![dict exists $scene holes]} return
    set holes [dict get $scene holes]
    set layers [lmap layer [dict get $scene layers] {dict get $layer id}]
    set display {}
    if {{components} in $layers} {
        set id [lsearch -exact [value $scene part_refs] [value $state active_part]]
        set ids {}
        if {$id>=0} {
            set lead [value $state active_pin]
            if {$lead eq {}} {lappend ids [expr {[llength $holes]+$id+1}]}
            set part [dict get $state placed_parts [dict get $state active_part]]
            foreach t [dict get $part terminals] {
                if {[dict get $t pin] ne $lead} continue
                set cell [lsearch -exact $holes [dict get $t hole]]
                if {$cell>=0} {lappend ids [expr {$cell+1}]}
            }
        }
        dict set display components highlighted_cells $ids
    }
    if {[dict exists $state highlight_layer] && [dict get $state highlight_layer] in $layers} {
        dict set display [dict get $state highlight_layer] highlighted_cells {}
        dict unset views $w highlight_layer
    }
    if {$display ne {}} {::GX::native3DViewportDisplayObjects $handle $display}
}
proc ::GX::PerfboardUI::activatePart {w id {pin {}}} {
    variable views
    dict set views $w active_part $id
    dict set views $w active_pin $pin
    set part [dict get $views $w placed_parts $id]
    showPackage $w [dict get $views $w typed_parts $id]
    set viewSide [value $part side top]
    status $w "$id · [dict get $part value] · Mounted on the $viewSide side. Choose Move component, select a lead, or rotate the part."
    placementHighlights $w [boardViewport $w]
}
proc ::GX::PerfboardUI::moveStart {w mode} {
    variable views
    set id [value [dict get $views $w] active_part]
    set pin [value [dict get $views $w] active_pin]
    if {$id eq {} || ![value [dict get $views $w] placement_mode 0]} {error {Select a placed component in Placement Mode.}}
    if {$mode eq {move_terminal} && $pin eq {}} {
        status $w {Click one of the selected component's leads to show its destinations.}
        return
    }
    if {$mode ne {move_terminal}} {set pin {}}
    set request [dict create id [list text $id] pin [list text $pin] \
        model [dict get $views $w typed_model]]
    set plan [::GX::Perfboard::decode [::GX::Perfboard::native move_options [::GX::nativeWorkspaceJsonEncode [list object $request]]]]
    placementCancel $w 0
    if {![llength [dict get $plan eligible]]} {
        planarDecorations $w
        status $w "$id · No destinations. Check occupied holes, board edges and rigid copper connections."
        return
    }
    dict set views $w move_options [dict merge $plan [dict create id $id requested_pin $pin]]
    planarDecorations $w
    set guide [expr {[dict get $plan mode] eq {lead} ? {Move lead} : {Move component using terminal}}]
    status $w "$id · $guide [dict get $plan pin] · Click a highlighted hole."
}
proc ::GX::PerfboardUI::movePick {w hole} {
    variable views
    set plan [dict get $views $w move_options]
    if {$hole ni [dict get $plan eligible]} {
        status $w {Choose a highlighted destination, or cancel the move.}
        return
    }
    set fields [::GX::nativeWorkspaceEncode {record {id text pin text target text}} \
        [dict create id [dict get $plan id] pin [dict get $plan requested_pin] target $hole]]
    if {[catch {::GX::Perfboard::edit move_component $fields [dict get $views $w json]} json]} {
        status $w $json
        return
    }
    if {![beginEdit $w]} return
    dict unset views $w move_options
    model $w $json 1
    set id [dict get $plan id]
    status $w "$id · Moved to $hole."
    recordEdit $w "Move $id"
}
proc ::GX::PerfboardUI::rotateSelected {w action} {
    variable views
    set state [dict get $views $w]
    set id [value $state active_part]
    if {$id eq {} || ![value $state placement_mode 0]} {
        status $w {Select a placed component before rotating it.}
        return
    }
    set pin [value $state active_pin]
    # The commands describe screen direction, so the bottom view reverses
    # the signed quarter turn about the board's world Z axis.
    set quarter [expr {($action eq {rotate_clockwise} ? -1 : 1)*([dict get $state board_side] eq {bottom} ? -1 : 1)}]
    set fields [::GX::nativeWorkspaceEncode {record {id text pin text rotation int}} \
        [dict create id $id pin $pin rotation $quarter]]
    if {[catch {::GX::Perfboard::edit move_component $fields [dict get $state json]} json]} {
        status $w $json
        return
    }
    if {![beginEdit $w]} return
    placementCancel $w 0
    model $w $json 1
    if {$pin eq {}} {set pin [dict get [lindex [dict get $state placed_parts $id terminals] 0] pin]}
    status $w "$id · Rotated 90 degrees around terminal $pin."
    recordEdit $w "Rotate $id"
}
proc ::GX::PerfboardUI::placementContext {w screenX screenY} {
    variable views
    set pin [value [dict get $views $w] active_pin]
    for {set i 0} {$i<=[$w.context index end]} {incr i} {
        if {[lindex [$w.context entrycget $i -command] end] eq {move_terminal}} {
            $w.context entryconfigure $i -label [expr {$pin eq {} ? {Move selected lead} : "Move lead $pin"}]
            break
        }
    }
    ::GX::uiMenuPopup $w.context $screenX $screenY
}
proc ::GX::PerfboardUI::removeSelectedPart {w} {
    variable views
    set reference [value [dict get $views $w] active_part]
    if {$reference eq {}} {error {Select a placed component.}}
    apply $w remove_part [::GX::nativeWorkspaceEncode {map text} [dict create id $reference]]
    if {[dict exists $views $w placed_parts $reference]} return
    dict unset views $w active_part
    dict unset views $w active_pin
    placementCancel $w
    status $w "Removed $reference."
}
proc ::GX::PerfboardUI::chooseComponentDataset {w} {
    variable views
    if {$::GX::currentSession eq {}} {error {Open a Session to select a component Dataset.}}
    set reference [value [dict get $views $w] active_part]
    if {$reference eq {}} {error {Select a placed component.}}
    set datasets {}
    foreach id [::GX::datasetRegistryIds] {
        if {[::GX::datasetField $id contract {}] eq {electronics.component.record}} {lappend datasets $id}
    }
    if {![llength $datasets]} {error {The current Session has no Electronic Component Datasets.}}
    set datasets [lsort -dictionary $datasets]
    set form $w.componentAssociation
    ::GX::uiFieldFormCreate $form "Associate $reference" \
        [dict create dataset [dict create type choice label {Electronic Component Dataset} values $datasets]] \
        [dict create dataset [lindex $datasets 0]] [list ::GX::PerfboardUI::associateComponentDataset $w $reference] $w
    wm geometry $form 530x200
    wm minsize $form 430 170
    $form.actions.apply configure -text Associate
    $form.actions.close configure -text Cancel
}
proc ::GX::PerfboardUI::associateComponentDataset {w reference values} {
    variable views
    if {![::GX::viewerGuiDesignGuard $w] || ![dict exists $views $w placed_parts $reference]} {
        error {The selected placement is no longer available.}
    }
    set dataset [dict get $values dataset]
    set payload [::GX::sessionInspectionDatasetPayload $dataset]
    if {[dict get $payload contract] ne {electronics.component.record} || [dict get $payload format] ni {json electronics.component.record}} {
        error {Choose an Electronic Component Dataset in the active Session.}
    }
    set body [::GX::Perfboard::contents [dict get $payload path]]
    set sha [dict get $payload sha256]
    if {[::GX::_datasetPreviewDerivedDigest [::GX::sessionInspectionCurrentSession] $body] ne $sha} {
        error {The component Dataset changed during the read.}
    }
    lassign [::GX::nativeWorkspaceJsonDecode $body] kind record
    set ref [dict create dataset_id $dataset sha256 $sha]
    set fields [dict create id [list text $reference] component_fields [dict get $record fields] \
        reference [::GX::nativeWorkspaceEncode {map text} $ref]]
    apply $w associate_component [list object $fields]
    if {[value [value [dict get $views $w placed_parts $reference] component_dataset] dataset_id] eq $dataset} {
        destroy $w.componentAssociation
        status $w "$reference associated with $dataset."
    }
}
