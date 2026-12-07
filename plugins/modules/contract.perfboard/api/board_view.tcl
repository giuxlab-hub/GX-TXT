# SPDX-License-Identifier: GPL-3.0-only
# Retained model actions for the Interface Builder Bare Boards tab.

proc ::GX::PerfboardUI::bareTab {w tab} {
    set widgets [dict get $::GX::ViewerGui::instances $w widgets]
    [dict get $widgets tools] select [dict get $widgets $tab]
}
proc ::GX::PerfboardUI::bareLoadCatalog {w} {
    variable views
    set catalog [::GX::Perfboard::boardCatalog]
    lassign [::GX::nativeWorkspaceJsonDecode [dict get $catalog boards_json]] kind entries
    set byChoice {}
    foreach entry $entries {
        set row [::GX::nativeWorkspaceDecode $entry]
        set label [dict get $row definition title]
        if {[dict get $row library] ne {Built in}} {append label " · [dict get $row library]"}
        if {[dict exists $byChoice $label]} {append label " ([dict get $row key])"}
        dict set byChoice $label [dict get [lindex $entry 1] definition]
    }
    dict set views $w bare_catalog $byChoice
    set choices [dict keys $byChoice]
    ::GX::viewerGuiDesignChoicesSet $w bare_stock $choices
    field $w bare_stock [lindex $choices 0]
    set message "[llength $choices] board definitions available."
    if {[llength [dict get $catalog warnings]]} {append message " [join [dict get $catalog warnings] { · }]"}
    status $w $message
}
proc ::GX::PerfboardUI::bareLoad {w typed {saved {}}} {
    variable views
    set definition [::GX::nativeWorkspaceDecode $typed]
    set board [dict get $definition board]
    foreach key {pattern substrate rows columns pitch_mm thickness_mm hole_mm pad_mm copper_mm color isolated_rows} {
        field $w bare_$key [dict get $board $key]
    }
    field $w bare_id [dict get $definition id]
    field $w bare_title [dict get $definition title]
    dict set views $w bare_template $typed
    dict set views $w bare_saved $saved
    bareTab $w bare_tab
    bareDisplay $w [::GX::nativeWorkspaceJsonEncode $typed]
}
proc ::GX::PerfboardUI::bareDraft {w values} {
    variable views
    set row {}
    foreach key {pattern substrate rows columns pitch_mm thickness_mm hole_mm pad_mm copper_mm color} {
        dict set row $key [dict get $values bare_$key]
    }
    set isolated [string trim [dict get $values bare_isolated_rows]]
    if {$isolated ne {} && ![regexp {^[0-9]+([ ,]+[0-9]+)*$} $isolated]} {
        error {Enter isolated row numbers separated by spaces or commas.}
    }
    dict set row isolated_rows [regexp -all -inline {[0-9]+} $isolated]
    set shape {record {pattern text substrate text rows int columns int pitch_mm real thickness_mm real
        hole_mm real pad_mm real copper_mm real color text isolated_rows {array int}}}
    set fields [dict create schema [list text gxtxt.perfboard.board.v1] version [list int 1] units [list text mm] \
        id [list text [string trim [dict get $values bare_id]]] title [list text [string trim [dict get $values bare_title]]] \
        board [::GX::nativeWorkspaceEncode $shape $row]]
    if {[dict exists $views $w bare_template]} {
        set template [lindex [dict get $views $w bare_template] 1]
        foreach key {source material_properties} {
            if {[dict exists $template $key]} {dict set fields $key [dict get $template $key]}
        }
        set original [::GX::nativeWorkspaceDecode [dict get $template board]]
        if {[dict get $original substrate] ne [dict get $row substrate]} {dict unset fields material_properties}
    }
    return [::GX::Perfboard::native board_validate [::GX::nativeWorkspaceJsonEncode [list object $fields]]]
}
proc ::GX::PerfboardUI::bareDisplay {w definition} {
    variable views
    dict set views $w view_mode bare
    dict set views $w bare_display $definition
    pickTargetEnabled $w 0
    if {$::GX::currentSession ne {}} {
        renderModel $w [::GX::Perfboard::boardModel $definition]
        return
    }
    set serial [expr {[dict get $views $w serial]+1}]
    dict set views $w serial $serial
    dict set views $w pick_ready 0
    set allocation [::GX::resourceManagementAllocate scientific_library         [dict create kind directory lifetime viewer retention_seconds 0]]
    set input [::GX::Perfboard::input $definition]
    set artifact [file join [dict get $allocation path] bare-board.vtp]
    set group [auto_execok setsid]
    set command [list {*}$group $::GX::Perfboard::executable board_mesh $input $artifact]
    set options [dict create timeout_ms 30000 max_bytes 8192 separate_stderr 1         process_group [expr {$group ne {}}] ui_lifetime 1 label {Bare perfboard geometry}]
    status $w {Preparing bare board geometry…}
    set callback [list ::GX::PerfboardUI::bareArtifactReady $w $serial $input $allocation $artifact]
    if {[catch {::GX::scriptJobAsync $command {} $callback $options} message options]} {
        file delete -- $input
        bareRelease $allocation
        return -options $options $message
    }
}
proc ::GX::PerfboardUI::bareRelease {allocation} {
    if {$allocation eq {}} return
    set id [dict get $allocation id]
    catch {::GX::resourceManagementRelease $id}
    catch {::GX::resourceManagementCleanup [list $id]}
}
proc ::GX::PerfboardUI::bareArtifactReady {w serial input allocation artifact result} {
    variable views
    set digest [::GX::sha256File $input]
    set name [dict get [::GX::Perfboard::decode [::GX::Perfboard::contents $input]] title]
    file delete -- $input
    if {![dict exists $views $w] || [dict get $views $w serial] != $serial || ![::GX::viewerGuiDesignGuard $w]} {
        bareRelease $allocation
        return
    }
    if {![dict get $result ok] || ![file isfile $artifact]} {
        bareRelease $allocation
        set detail [string trim [::GX::datasetPublicationV2DictDefault $result diagnostic_tail {}]]
        if {$detail eq {}} {set detail [::GX::datasetPublicationV2DictDefault $result error {The geometry worker produced no file.}]}
        status $w "Bare board preview: $detail"
        return
    }
    set canvas [dict get $views $w canvas]
    set viewport [dict get $::GX::ViewerGui::instances $w native3d $canvas]
    set source [dict create kind managed_artifact module viewer.engine_3d provider engine_3d         allocation_id [dict get $allocation id] path $artifact sha256 [::GX::sha256File $artifact] format vtp         layer {color_array perfboard_rgb} source_identity         [dict create api_id PERFBOARD_DATASET_API_v1 reference $name sha256 $digest]]
    if {[catch {::GX::viewerGuiDesignNative3DSet $w $canvas $source} message]} {
        bareRelease $allocation
        status $w $message
        return
    }
    bareRelease [value [dict get $views $w] bare_allocation]
    dict set views $w bare_allocation $allocation
    set subscription [::GX::native3DViewportSubscribe $viewport ready         [list ::GX::PerfboardUI::restoreCamera $w $serial {}]]
    dict set views $w camera_subscription $subscription
    status $w "$name · Open a Session to save a bare Dataset."
}
proc ::GX::PerfboardUI::bareAction {w action values} {
    variable views
    switch -- $action {
        bare_catalog {bareLoadCatalog $w}
        bare_load {
            if {![dict exists $views $w bare_catalog [dict get $values bare_stock]]} {error {Refresh the library and choose a board.}}
            bareLoad $w [dict get $views $w bare_catalog [dict get $values bare_stock]]
        }
        bare_color {
            set color [dict get $values bare_color]
            if {![regexp {^#[0-9A-Fa-f]{6}$} $color]} {set color #396a45}
            set color [tk_chooseColor -parent $w -title {Substrate color} -initialcolor $color]
            if {$color ne {}} {field $w bare_color $color}
        }
        bare_preview {bareDisplay $w [bareDraft $w $values]}
        bare_save {
            if {$::GX::currentSession eq {}} {error {Open or create a Session to save a bare Perfboard Dataset.}}
            set draft [bareDraft $w $values]
            set id [dict get [::GX::Perfboard::decode $draft] id]
            set expected {}
            set saved [value [dict get $views $w] bare_saved]
            if {$saved ne {} && [dict get $saved definition id] eq $id} {set expected [dict get $saved sha256]}
            set saved [::GX::Perfboard::boardSave $draft $expected]
            dict set views $w bare_saved $saved
            status $w "Bare Perfboard Dataset saved · $id"
        }
        bare_use {
            set draft [::GX::Perfboard::decode [bareDraft $w $values]]
            boardFields $w [dict get $draft board] 0
            bareTab $w layout_tab
            status $w {Board dimensions copied to the layout editor. Choose a board ID and apply them to the assembly.}
        }
        show_layout {
            set json [dict get $views $w json]
            if {$json eq {}} {error {Create or open a perfboard assembly on the Boards tab.}}
            bareTab $w layout_tab
            redraw $w
        }
    }
}
