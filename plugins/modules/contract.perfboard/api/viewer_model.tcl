# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::PerfboardUI {variable views {}}
source [file join [file dirname [info script]] board_view.tcl]
source [file join [file dirname [info script]] placement_view.tcl]
source [file join [file dirname [info script]] planar_view.tcl]
source [file join [file dirname [info script]] workspace_view.tcl]
source [file join [file dirname [info script]] netlist_view.tcl]
proc ::GX::PerfboardUI::value {values key {default {}}} {
    return [::GX::datasetPublicationV2DictDefault $values $key $default]
}
proc ::GX::PerfboardUI::status {w text} {::GX::viewerGuiDesignTextSet $w work_status $text}
proc ::GX::PerfboardUI::field {w id val} {::GX::viewerGuiDesignValueSet $w $id $val}
proc ::GX::PerfboardUI::dispose {w actual} {
    if {$w ne $actual || ![dict exists $::GX::PerfboardUI::views $w]} return
    if {[dict exists $::GX::PerfboardUI::views $w surface]} {
        catch {[dict get $::GX::PerfboardUI::views $w surface] destroy}
    }
    bareRelease [value [dict get $::GX::PerfboardUI::views $w] bare_allocation]
    dict unset ::GX::PerfboardUI::views $w
}
proc ::GX::PerfboardUI::setup {w canvas {openSource 1}} {
    variable views
    ::GX::modulePublicApiActivate contract.perfboard PERFBOARD_DATASET_API_v1
    dict set views $w [dict create json {} sha {} dirty 0 serial 0 view {} canvas $canvas scene {} pick_ready 0]
    bind $w <Destroy> +[list ::GX::PerfboardUI::dispose $w %W]
    set viewport [dict get $::GX::ViewerGui::instances $w native3d $canvas]
    ::GX::native3DViewportConfigure $viewport {pick_marker 0 compact_chrome 1 context_picking 1}
    ::GX::viewerGuiDesignComponentVisible $w placement_surface 0
    foreach side {top bottom} {
        dict set ::GX::ViewerCommands::windows $w handlers $side checked [list ::GX::PerfboardUI::faceIsSelected $w $side]
    }
    planarMount $w
    placementLayout $w 0
    mountPackagePreview $w
    mountNetlistEditors $w
    netlistShowInspector $w
    set presets [lmap item [dict get [::GX::Perfboard::catalog] boards] {dict get $item label}]
    ::GX::viewerGuiDesignChoicesSet $w board_preset $presets
    field $w board_preset [lindex $presets 0]
    set context [dict get $::GX::ViewerDevelopment::windows $w open_context]
    if {$openSource && [dict exists $context dataset_id] && [dict get $context dataset_id] ne {}} {
        load $w [dict get $context dataset_id]
    } else {
        refreshComponentRows $w
        status $w {Start a new perfboard, open an existing Dataset, or load the two-board demo.}
    }
}
proc ::GX::PerfboardUI::leaveDraft {w} {
    variable views
    if {![dict get $views $w dirty]} {return 1}
    return [expr {[tk_messageBox -parent $w -title {Unsaved perfboard} -message {Discard the unsaved changes?} \
         -type yesno -icon question -default no] eq {yes}}]
}
proc ::GX::PerfboardUI::boardFields {w board {identity 1}} {
    foreach key {pattern rows columns pitch_mm thickness_mm hole_mm pad_mm copper_mm} {
        field $w board_$key [dict get $board $key]
    }
    field $w board_isolated [value $board isolated_rows]
    if {[dict exists $::GX::ViewerGui::instances $w widgets board_color]} {
        ::GX::viewerGuiDesignChoicesSet $w board_substrate [lsort -unique [list FR4 FR2 [dict get $board substrate]]]
        field $w board_substrate [dict get $board substrate]
        field $w board_color [value $board color {}]
    } else {field $w board_substrate [dict get $board substrate]}
    if {$identity} {
        field $w board_id [dict get $board id]
        field $w board_z_mm [dict get $board z_mm]
    }
}
proc ::GX::PerfboardUI::load {w id} {
    variable views
    if {[::GX::datasetField $id contract {}] eq {electronics.perfboard.board}} {
        set row [::GX::Perfboard::boardRead $id]
        bareLoad $w [::GX::nativeWorkspaceJsonDecode [dict get $row json]] $row
        return
    }
    set row [::GX::Perfboard::read $id]
    bareTab $w layout_tab
    dict set views $w sha [dict get $row sha256]
    dict set views $w published $id [dict get $row sha256]
    field $w dataset $id
    field $w title [dict get $row model title]
    boardFields $w [lindex [dict get $row model boards] 0]
    model $w [dict get $row json] 0
}
proc ::GX::PerfboardUI::model {w json dirty {placedProjection {}} {paint 1}} {
    variable views
    dict set views $w json $json
    dict set views $w dirty $dirty
    set revision [expr {[value [dict get $views $w] model_revision 0]+1}]
    dict set views $w model_revision $revision
    set typedModel [::GX::nativeWorkspaceJsonDecode $json]
    set data [::GX::nativeWorkspaceDecode $typedModel]
    dict set views $w typed_model $typedModel
    dict set views $w boards [dict get $data boards]
    set placed {}
    set typed {}
    set occupied {}
    foreach part [lindex [dict get [lindex $typedModel 1] parts] 1] {
        dict set typed [::GX::nativeWorkspaceDecode [dict get [lindex $part 1] id]] $part
    }
    foreach part [dict get $data parts] {
        set ref [dict get $part id]
        dict set placed $ref $part
        foreach terminal [dict get $part terminals] {dict set occupied [dict get $terminal hole] [list $ref [dict get $terminal pin]]}
    }
    dict set views $w placed_parts $placed
    dict set views $w typed_parts $typed
    dict set views $w occupied_holes $occupied
    set state [dict get $views $w]
    if {[value $state placement_mode 0]} {
        if {$placedProjection ne {} && [dict exists $state planar_data]} {
            # Adding a component changes only its footprint. Hole-anchored
            # routes and the already painted board stay in the same frame.
            dict set views $w planar_data parts [dict get $placedProjection id] $placedProjection
            dict set views $w planar_key [list [dict get $state placement_board] [dict get $state board_side] $revision]
        }
        refreshComponentRows $w
    } else {refreshInspector $w}
    if {$paint} {redraw $w}
}
proc ::GX::PerfboardUI::refreshInspector {w} {
    variable views
    set state [dict get $views $w]
    set rows {}
    foreach board [dict get $state boards] {
        lappend rows [list [dict get $board id] [dict get $board pattern] "[dict get $board rows] × [dict get $board columns]" \
             [dict get $board pitch_mm]]
    }
    ::GX::viewerGuiDesignTableSet $w boards $rows
    refreshComponentRows $w
    showReport $w
}
proc ::GX::PerfboardUI::refreshComponentRows {w} {
    variable views
    set state [dict get $views $w]
    set source [netlistWorkingSource $state]
    set rows {}
    set listed {}
    set hint {Use Add to start a working netlist, or open a Netlist Dataset.}
    if {$source ne {}} {
        set count [dict get $source count]
        set assignments [value [value $state footprints] [dict get $source pin]]
        set placements [netlistPlacedReferences $state $source]
        foreach key [dict get $source items] {
            set component [dict get $source parts $key]
            set package [value [value $assignments $key] label Unassigned]
            regsub {^Perfboard } $package {} package
            set placed [value $placements $key]
            if {$placed ne {}} {
                set package "Placed · $placed"
                dict set listed $placed 1
            }
            if {[string length $package]>18} {set package "[string range $package 0 16]…"}
            lappend rows [list [netlistLabel $component] [netlistValue $component] $package]
        }
        set origin [dict get $source id]
        if {$origin eq {}} {set origin {Working netlist}}
        set hint "$origin · $count components · [dict size $assignments] assigned · [dict size $placements] placed"
        if {$count>[llength $rows]} {append hint " (first [llength $rows] shown)"}
    }
    set parts [dict values [value $state placed_parts]]
    foreach part $parts {
        if {[llength $rows]>=1000} break
        if {[dict exists $listed [dict get $part id]]} continue
        set label [dict get $part value]
        if {[dict exists $part component_dataset dataset_id]} {append label " · [dict get $part component_dataset dataset_id]"}
        set holes [join [lmap t [dict get $part terminals] {format {%s → %s} [dict get $t pin] [dict get $t hole]}] {, }]
        set ref [dict get $part id]
        if {$source ne {}} {set ref "Board: $ref"}
        lappend rows [list $ref $label $holes]
    }
    set table [netlistTable $w placements]
    set scroll [$table yview]
    ::GX::viewerGuiDesignTableSet $w placements $rows
    set selected [lsearch -exact [value $source items] [value $state netlist_selected]]
    if {$selected >= 0} {
        set row [lindex [$table children {}] $selected]
        $table selection set $row
        $table focus $row
    }
    $table yview moveto [lindex $scroll 0]
    $table heading Holes -text {Footprint / holes}
    ::GX::viewerGuiDesignTextSet $w hole_guide $hint
}
proc ::GX::PerfboardUI::redraw {w} {
    variable views
    dict set views $w view_mode layout
    set placing [value [dict get $views $w] placement_mode 0]
    pickTargetEnabled $w [expr {!$placing}]
    if {$placing} {
        planarRender $w
        return
    }
    renderModel $w [dict get $views $w json]
}
proc ::GX::PerfboardUI::renderModel {w json} {
    variable views
    set state [dict get $views $w]
    dict set state display_json $json
    dict incr state serial
    dict set state pick_ready 0
    dict set views $w $state
    set id [dict get [::GX::Perfboard::decode $json] id]
    status $w "$id · Preparing 3D geometry…"
    ::GX::Perfboard::scene $json [list ::GX::PerfboardUI::showScene $w [dict get $state serial]]
}
proc ::GX::PerfboardUI::showScene {w serial reply} {
    variable views
    if {![dict exists $views $w] || [dict get $views $w serial]!=$serial || ![::GX::viewerGuiDesignGuard $w]} return
    if {![dict get $reply ok]} {status $w [dict get $reply error];return}
    set canvas [dict get $views $w canvas]
    set scene [dict get $reply scene]
    set data [::GX::Perfboard::decode [dict get $views $w display_json]]
    set viewportKind [dict get $views $w view_mode]
    set handle [dict get $::GX::ViewerGui::instances $w native3d $canvas]
    set camera {}
    set canvasWidget [dict get [::GX::native3DViewportInspect $handle] widget].canvas
    if {![winfo viewable $canvasWidget]} {
        bind $canvasWidget <Map> [list after idle [list ::GX::PerfboardUI::showScene $w $serial $reply]]
        return
    }
    bind $canvasWidget <Map> {}
    if {![value [dict get $views $w] reset_camera 0] && [value [dict get $views $w] scene_mode] eq $viewportKind} {
        catch {set camera [::GX::native3DViewportCamera $handle]}
    }
    dict unset views $w reset_camera
    set source [dict create kind retained_layers directory [dict get $reply directory] \
        layers [dict get $scene layers] caption [dict get $data title]]
    if {[dict exists $views $w surface]} {
        [dict get $views $w surface] destroy
        dict unset views $w surface
    }
    if {[catch {::GX::viewerGuiDesignNative3DSet $w $canvas $source} message]} {
        status $w $message
        return
    }
    dict set views $w scene $scene
    dict set views $w display_boards [dict get $data boards]
    dict set views $w scene_mode $viewportKind
    dict set views $w pick_ready 0
    dict set views $w surface [::GX::native3DViewportSurface $handle]
    if {[dict exists $views $w camera_subscription]} {
        ::GX::native3DViewportUnsubscribe $handle [dict get $views $w camera_subscription]
    }
    set subscription [::GX::native3DViewportSubscribe $handle ready [list ::GX::PerfboardUI::restoreCamera $w $serial $camera]]
    dict set views $w camera_subscription $subscription
    if {$viewportKind eq {bare}} {
        set board [lindex [dict get $data boards] 0]
        set width [expr {[dict get $board columns]*[dict get $board pitch_mm]}]
        set height [expr {[dict get $board rows]*[dict get $board pitch_mm]}]
        status $w "[dict get $board substrate] · [format %.2f $width] × [format %.2f $height] mm · [dict get $board thickness_mm] mm thick"
    } else {
        set condition [expr {[dict get $views $w dirty] ? {Unsaved changes} : {Saved revision}}]
        status $w "[dict get $data title] · $condition · Click a pad to enter its hole."
    }
}
proc ::GX::PerfboardUI::restoreCamera {w serial camera handle event detail} {
    variable views
    if {![dict exists $views $w] || [dict get $views $w serial]!=$serial} return
    if {[dict exists $views $w camera_subscription]} {
        ::GX::native3DViewportUnsubscribe $handle [dict get $views $w camera_subscription]
        dict unset views $w camera_subscription
    }
    set state [dict get $views $w]
    if {$camera eq {}} {
        ::GX::native3DViewportCommand $handle preset fit_scene
    } else {
        ::GX::native3DViewportCamera $handle $camera
    }
    dict set views $w pick_ready [expr {[dict get $state scene_mode] eq {layout}}]
    placementHighlights $w $handle
}
proc ::GX::PerfboardUI::showReport {w} {
    variable views
    set report [::GX::Perfboard::report [dict get $views $w json]]
    set rows {}
    foreach line [dict get $report links] {lappend rows [list [dict get $line id] [dict get $line kind] \
         [dict get $line a] [dict get $line b] [format %.2f [dict get $line length_mm]]]}
    ::GX::viewerGuiDesignTableSet $w routes [lrange $rows 0 999]
    set rows {}
    foreach row [dict get $report nets] {lappend rows [list [dict get $row name] [llength [dict get $row terminals]] [llength [dict get $row holes]]]}
    ::GX::viewerGuiDesignTableSet $w nets [lrange $rows 0 999]
    set notes [lmap issue [dict get $report issues] {list [string totitle [dict get $issue kind]] [dict get $issue message]}]
    ::GX::viewerGuiDesignTableSet $w diagnostics [lrange $notes 0 999]
    return "Connectivity · [llength $rows] nets · [llength $notes] findings"
}
proc ::GX::PerfboardUI::boreAtPointer {w event {through 0}} {
    variable views
    set state [dict get $views $w]
    if {![dict exists $state surface] || ![dict exists $event view_pixel]} {return {}}
    set surface [dict get $state surface]
    set frame [$surface frame]
    if {$frame eq {}} {return {}}
    set camera [dict get [::GX::native3DViewportInspect [dict get [$surface info] owner]] camera]
    set fromTop [expr {[lindex [dict get $camera camera_position] 2]>[lindex [dict get $camera camera_target] 2]}]
    set boards [dict get $state display_boards]
    # The renderer can see a lower layer through a drilled bore. Intersect
    # the actual pointer ray with the board surfaces, nearest side first.
    if {$fromTop} {set boards [lreverse $boards]}
    ::GX::native3DProjectionEnsure
    foreach board $boards {
        set z [dict get $board z_mm]
        if {!$fromTop} {set z [expr {$z-[dict get $board thickness_mm]}]}
        if {!$through && [dict exists $event world_point]} {
            set hitZ [lindex [dict get $event world_point] 2]
            if {$fromTop ? $hitZ>$z+.15 : $hitZ<$z-.15} continue
        }
        set plane [dict create origin [list 0 0 $z] u_axis {1 0 0} v_axis {0 1 0} normal {0 0 1}]
        if {[catch {::GX3DEProjection::create $frame $plane} mapping]} continue
        try {
            set points [dict get [$mapping map to_plane [list [dict get $event view_pixel]]] points]
        } on error {} {
            continue
        } finally {$mapping dispose}
        lassign [lindex $points 0] x y
        if {$x eq {} || $y eq {}} continue
        set pitch [dict get $board pitch_mm]
        set c [expr {round(double($x)/$pitch)}]
        set r [expr {round(double($y)/$pitch)}]
        if {$r<0 || $r>=[dict get $board rows] || $c<0 || $c>=[dict get $board columns]} continue
        set diameter [dict get $board [expr {$through ? {pad_mm} : {hole_mm}}]]
        if {hypot($x-$c*$pitch,$y-$r*$pitch)>$diameter/2.+.10} continue
        set hole "[dict get $board id]:[expr {$r+1}]:[expr {$c+1}]"
        set ordinal [lsearch -exact [dict get $state scene holes] $hole]
        if {$ordinal>=0} {return [list $hole [expr {$ordinal+1}]]}
    }
    return {}
}
proc ::GX::PerfboardUI::picked {w event} {
    variable views
    if {![dict get $views $w pick_ready]} return
    set scene [dict get $views $w scene]
    set logical [value $event logical_cell_id 0]
    set state [dict get $views $w]
    if {[value $state placement_mode 0] || [value $event intent] eq {context_menu}} return
    set part {}
    if {[string is entier -strict $logical] && $logical>[llength [dict get $scene holes]]} {
        set part [lindex [value $scene part_refs] [expr {$logical-[llength [dict get $scene holes]]-1}]]
    }
    set mode [dict get [::GX::viewerGuiDesignValues $w] hole_target]
    set wiring [expr {$mode in {{Wire start} {Wire end}}}]
    set bore [boreAtPointer $w $event $wiring]
    set hole {}
    if {$bore ne {}} {
        lassign $bore hole logical
    } elseif {[string is entier -strict $logical] && $logical>0} {
        set hole [lindex [dict get $scene holes] [expr {$logical-1}]]
    }
    if {$part ne {} && !$wiring} {
        status $w "Selected component $part"
        return
    }
    if {$hole eq {}} return
    switch -- $mode {
        {Wire start} {field $w wire_a $hole;field $w hole_target {Wire end}}
        {Wire end} {field $w wire_b $hole;field $w hole_target {Wire start}}
        {Net or strip cut} {field $w net_hole $hole}
    }
    set h [dict get $::GX::ViewerGui::instances $w native3d [dict get $views $w canvas]]
    set layer "board-[lindex [split $hole :] 0]"
    set rules [dict create $layer [dict create highlighted_cells [list $logical]]]
    set prior [value [dict get $views $w] highlight_layer]
    if {$prior ne {} && $prior ne $layer} {dict set rules $prior highlighted_cells {}}
    dict set views $w highlight_layer $layer
    ::GX::native3DViewportDisplayObjects $h $rules
    status $w "Selected hole $hole · $mode"
}
proc ::GX::PerfboardUI::wire {values} {
    set kind [dict get $values wire_kind]
    set row [dict create id [dict get $values wire_id] kind $kind a [dict get $values wire_a] b [dict get $values wire_b] \
         color [dict get $values wire_color] area_mm2 [dict get $values wire_area] jacket_mm [dict get $values wire_jacket] \
         material [dict get $values wire_material] insulation [dict get $values wire_insulation] solder_alloy SAC305]
    if {$kind eq {solder}} {dict set row material SAC305}
    set points {}
    foreach xyz [split [dict get $values wire_path] {;}] {
        if {[string trim $xyz] eq {}} continue
        set point [split $xyz {,}]
        if {[llength $point]!=3} {error {Use x,y,z for each waypoint, separated by semicolons.}}
        lappend points [lmap n $point {string trim $n}]
    }
    dict set row path_mm $points
    if {$kind eq {cable}} {
        set id [dict get $values cable_dataset]
        if {$id eq {}} {error {Enter the existing Cable Dataset ID.}}
        ::GX::modulePublicApiActivate contract.cable CABLE_API_v1
        set cable [::GX::Cable::read $id]
        dict set row dataset_id $id
        dict set row sha256 [dict get $cable sha256]
        set model [dict get $cable model]
        set section [dict get $model cross_section]
        set index [dict get $values cable_conductor]
        if {![string is integer -strict $index] || $index<1 || $index>[dict get $section conductor_count]} {
            error {Choose a valid one-based conductor number from the Cable Dataset.}
        }
        dict set row conductor $index
        dict set row bend_mm [dict get $model bend_radius_mm]
        dict set row nominal_length_mm [dict get $model nominal_length_mm]
        dict set row outside_mm [dict get $model outside_mm]
        if {[dict exists $section area_mm2]} {dict set row area_mm2 [dict get $section area_mm2]}
        if {[dict exists $model color]} {dict set row color [dict get $model color]}
    }
    return [::GX::nativeWorkspaceEncode {record {id text kind text a text b text color text area_mm2 real jacket_mm real \
         material text insulation text solder_alloy text path_mm {array {array real}} dataset_id text sha256 text conductor int bend_mm real nominal_length_mm real outside_mm real}} $row]
}
proc ::GX::PerfboardUI::apply {w action fields} {
    variable views
    set edited [::GX::Perfboard::edit $action $fields [dict get $views $w json]]
    if {$edited eq [dict get $views $w json] || ![beginEdit $w]} return
    model $w $edited 1
    recordEdit $w [dict get {board {Apply board dimensions} stack {Change board spacing}
        wire {Route conductor} remove_board {Remove board}
        remove_part {Remove component} remove_wire {Remove conductor} net {Name electrical net}
        cut {Cut stripboard track} associate_component {Associate component Dataset}} $action]
}
proc ::GX::PerfboardUI::assemblyReady {w token json which serial reply} {
    variable views
    if {![dict exists $views $w] || ![::GX::viewerGuiDesignGuard $w] ||
        $token ne [::GX::interactiveDocumentSessionToken] || [dict get $views $w serial]!=$serial} return
    if {![dict get $reply ok]} {status $w [dict get $reply error];return}
    if {[catch {::GX::Perfboard::assembly $json $which} id]} {status $w $id;return}
    status $w "Circuit Assembly Dataset published · $id"
}
proc ::GX::PerfboardUI::command {w canvas action event} {
    variable views
    if {![dict exists $views $w]} {setup $w $canvas}
    if {$action eq {ready}} return
    if {[catch {dispatch $w $canvas $action $event} message options]} {
        status $w $message
        if {$action in {top bottom}} {return -options $options $message}
    }
}
proc ::GX::PerfboardUI::dispatch {w canvas action event} {
    variable views
    set values [::GX::viewerGuiDesignValues $w]
    set json [dict get $views $w json]
    set id [dict get $values dataset]
    if {$action eq {choose_dataset}} {chooseDataset $w netlist;return}
    if {$action eq {open_perfboard}} {chooseDataset $w perfboard;return}
    if {$action eq {load}} {openDataset $w $id;return}
    if {$action in {new demo}} {
        if {![leaveDraft $w]} return
        if {[string length $id]>52} {error {Use a Dataset ID at most 52 characters long.}}
        set title [dict get $values title]
        if {$action eq {demo} && $id eq {}} {set id demo.perfboard}
        if {$title eq {}} {set title {New perfboard}}
        set fields [::GX::nativeWorkspaceEncode {map text} [dict create id $id title $title]]
        set edited [::GX::Perfboard::edit $action $fields]
        if {![beginEdit $w]} return
        if {[value [dict get $views $w] placement_mode 0]} {placementMode $w 0 0}
        field $w dataset [dict get [::GX::Perfboard::decode $edited] id]
        boardFields $w [lindex [dict get [::GX::Perfboard::decode $edited] boards] 0]
        dict set views $w sha {}
        field $w title [dict get [::GX::Perfboard::decode $edited] title]
        model $w $edited 1
        recordEdit $w [expr {$action eq {demo} ? {Load demo} : {New perfboard}}]
        return
    }
    if {$action eq {palette_toggle}} {paletteToggle $w;return}
    if {$action eq {palette_cancel}} {placementCancel $w;return}
    if {$action eq {placement_board}} {placementBoard $w [dict get $values placement_board];return}
    if {$action in {move_component move_terminal}} {moveStart $w $action;return}
    if {$action in {rotate_clockwise rotate_counterclockwise}} {rotateSelected $w $action;return}
    if {$action eq {clear_selection}} {
        foreach key {active_part active_pin} {dict unset views $w $key}
        placementCancel $w
        placementHighlights $w [boardViewport $w]
        return
    }
    if {$action eq {netlist_palette_preview}} {
        netlistPreviewPackage $w [dict get $values netlist_palette_part]
        return
    }
    if {[string match netlist_palette_* $action]} {
        set family [string range $action 16 end]
        set category [dict get {r Resistors c Capacitors d Diodes l Inductors q Semiconductors ic {DIP integrated circuits} adapter {SMD adapters}} $family]
        paletteCategory $w $category
        return
    }
    if {$action eq {netlist_net_page}} {netlistNetsPage $w [value $values netlist_nets_page];return}
    if {$action eq {netlist_net_focus}} {netlistNameStart $w;return}
    if {$action eq {netlist_net_commit}} {netlistNameCommit $w $values;return}
    if {$action eq {netlist_connect_focus}} {netlistConnectionStart $w;return}
    if {$action eq {netlist_connect_commit}} {netlistConnectionCommit $w $values;return}
    if {$action eq {netlist_add}} {netlistAdd $w;return}
    if {$action eq {netlist_place}} {netlistPlace $w;return}
    if {$action eq {netlist_select}} {netlistSelect $w $values;return}
    if {$action in {netlist_assign netlist_clear}} {netlistAssign $w $values [expr {$action eq {netlist_clear}}];return}
    if {$action eq {preset}} {
        set preset [dict get $values board_preset]
        foreach item [dict get [::GX::Perfboard::catalog] boards] {
            if {[dict get $item label] ne $preset} continue
            set board [dict get $item board]
            boardFields $w $board 0
            status $w {Preset dimensions loaded. Choose a board ID and apply to the model.}
            return
        }
        error {Choose a nominal board preset.}
    }
    if {$action in {bare_catalog bare_load bare_preview bare_save bare_use bare_color show_layout}} {
        if {[value [dict get $views $w] placement_mode 0]} {placementMode $w 0}
        bareAction $w $action $values
        return
    }
    if {$action eq {save} && [value [dict get $views $w] view_mode] eq {bare}} {
        bareAction $w bare_save $values
        return
    }
    if {$json eq {} && $action ni {top bottom fit_board pick}} {error {Create or open a Perfboard Dataset first.}}
    switch -- $action {
        pick {picked $w $event}
        save {
            set row [::GX::Perfboard::save $json [dict get $views $w sha]]
            dict set views $w sha [dict get $row sha256]
            dict set views $w dirty 0
            set id [dict get [::GX::Perfboard::decode $json] id]
            dict set views $w published $id [dict get $row sha256]
            status $w "Saved Perfboard Dataset · $id"
        }
        board_settings {
            set boardId [dict get $values board_id]
            foreach board [dict get [::GX::Perfboard::decode $json] boards] {
                if {[dict get $board id] ne $boardId} continue
                boardFields $w $board
                status $w "Loaded board settings · $boardId"
                return
            }
            error {Enter an existing board ID to load its settings.}
        }
        board {
            set shape {record {id text pattern text rows int columns int pitch_mm real thickness_mm real \
                hole_mm real pad_mm real copper_mm real substrate text z_mm real isolated_rows {array int}}}
            set row {}
            foreach key {id pattern rows columns pitch_mm thickness_mm hole_mm pad_mm copper_mm substrate z_mm} {
                dict set row $key [dict get $values board_$key]
            }
            if {[dict exists $values board_color] && [dict get $values board_color] ne {}} {
                set fields [lindex $shape 1]
                lappend fields color text
                set shape [list record $fields]
                dict set row color [dict get $values board_color]
            }
            set isolated [regexp -all -inline {\d+} [dict get $values board_isolated]]
            dict set row isolated_rows $isolated
            apply $w board [::GX::nativeWorkspaceEncode $shape $row]
        }
        stack {
            apply $w stack [::GX::nativeWorkspaceEncode {record {spacing_mm real standoffs text}} \
                [dict create spacing_mm [dict get $values spacing] standoffs [dict get $values supports]]]
        }
        associate_selected_part {chooseComponentDataset $w}
        remove_selected_part {removeSelectedPart $w}
        wire {apply $w wire [wire $values]}
        remove_board - remove_wire {
            set control [dict get {remove_board board_id remove_wire wire_id} $action]
            apply $w $action [::GX::nativeWorkspaceEncode {map text} [dict create id [dict get $values $control]]]
        }
        cut - net {
            set row [dict create hole [dict get $values net_hole] net [dict get $values net_label]]
            apply $w $action [::GX::nativeWorkspaceEncode {map text} $row]
        }
        check {status $w [showReport $w]}
        netlist {
            set id [::GX::Perfboard::netlist $json]
            status $w "Netlist Dataset published · $id"
        }
        assembly {
            set chosen [string trim [dict get $values assembly_scope]]
            if {$chosen eq {}} {set chosen all}
            set geometry $json
            if {$chosen ne {all}} {set geometry [::GX::Perfboard::boardView $json $chosen]}
            status $w {Preparing Circuit Assembly assets…}
            ::GX::Perfboard::scene $geometry [list ::GX::PerfboardUI::assemblyReady $w \
                [::GX::interactiveDocumentSessionToken] $json $chosen [dict get $views $w serial]]
        }
        top - bottom - fit_board {
            set state [dict get $views $w]
            if {$action eq {fit_board}} {
                if {[value $state placement_mode 0]} {
                    planarFit $w
                } else {
                    ::GX::native3DViewportCommand [boardViewport $w] preset fit_scene
                }
                return
            }
            if {[value $state placement_mode 0]} {
                placementSide $w $action
            } else {
                dict set views $w board_side $action
                sideCamera $w $action
            }
        }
        default {error {Unknown Perfboard command.}}
    }
}
proc ::GX::PerfboardUI::sideCamera {w action} {
    variable views
    set h [boardViewport $w]
    if {[dict exists $views $w display_boards]} {
        ::GX::native3DViewportCamera $h [boardCameraFit $h [dict get $views $w display_boards] $action]
    }
}
proc ::GX::PerfboardUI::boardCameraFit {handle boards side} {
    set view [dict get [::GX::native3DViewportInspect $handle] widget].canvas
    set aspect [expr {double(max(1,[winfo width $view]))/max(1,[winfo height $view])}]
    set left Inf; set right -Inf; set bottom Inf; set top -Inf
    set low Inf; set high -Inf
    foreach board $boards {
        set pitch [dict get $board pitch_mm]
        set left [expr {min($left,-.5*$pitch)}]
        set right [expr {max($right,([dict get $board columns]-.5)*$pitch)}]
        set bottom [expr {min($bottom,-.5*$pitch)}]
        set top [expr {max($top,([dict get $board rows]-.5)*$pitch)}]
        set surface [dict get $board z_mm]
        set low [expr {min($low,$surface-[dict get $board thickness_mm])}]
        set high [expr {max($high,$surface)}]
    }
    set x [expr {($left+$right)/2.}]
    set y [expr {($bottom+$top)/2.}]
    set z [expr {($low+$high)/2.}]
    set sign [expr {$side eq {top} ? 1 : -1}]
    set distance [expr {max(256.,$right-$left,$top-$bottom,$high-$low)}]
    return [dict create camera_target [list $x $y $z] camera_position [list $x $y [expr {$z+$sign*$distance}]] \
        camera_up [list 0 $sign 0] projection orthographic vertical_fov_degrees 45 near_clip .02 \
        far_clip [expr {4*$distance}] orthographic_height [expr {1.12*max($top-$bottom,($right-$left)/$aspect)}]]
}
