# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::AssemblyWorkbench {
    variable root [file dirname [file dirname [info script]]]
    variable windows {}
    variable serial 0
    variable caption
}
proc ::GX::AssemblyWorkbench::widget {w id} {
    dict get $::GX::ViewerGui::instances $w widgets $id
}
proc ::GX::AssemblyWorkbench::status {w text} {
    [widget $w footer_text] configure -text $text
}
proc ::GX::AssemblyWorkbench::exists {w} {
    variable windows
    expr {[winfo exists $w] && [dict exists $windows $w] &&
        ![catch {::GX::interactiveDocumentSessionToken} token] && $token eq [dict get $windows $w token]}
}
proc ::GX::AssemblyWorkbench::open {operation scene} {
    variable windows
    variable root
    variable serial
    ::GX::modulePublicApiActivate contract.circuit_assembly CIRCUIT_ASSEMBLY_API_v1
    set token [::GX::interactiveDocumentSessionToken]
    set context [::GX::datasetPublicationV2DictDefault $scene open_context {}]
    set id [::GX::datasetPublicationV2DictDefault $context dataset_id {}]
    if {$id eq {} && [dict exists $context dataset_reference dataset_id]} {set id [dict get $context dataset_reference dataset_id]}
    if {$id eq {}} {
        set existing [assemblyIds]
        if {[llength $existing]==1} {set id [lindex $existing 0]}
    }
    set w .gxAssembly[incr serial]
    set design [::GX::viewerGuiDesignRead [file join $root source design.gxtxt-viewer]]
    set handlers {}
    foreach action [dict keys [dict get $design handlers]] {dict set handlers $action ::GX::AssemblyWorkbench::action}
    ::GX::viewerGuiDesignCompose $design $w viewer.circuit_assembly_workbench circuit_assembly runtime $handlers
    dict set windows $w [dict create token $token json {} sha {} dirty 0 generation 0 tables {} viewport {} selected {} show_enclosure 1 hidden {} mask_color #225849 scene_ready 0]
    wm minsize $w 760 510
    wm protocol $w WM_DELETE_WINDOW [list ::GX::AssemblyWorkbench::close $w]
    bind $w <Destroy> +[list ::GX::AssemblyWorkbench::destroyed $w %W]
    set sections [widget $w contents]
    bind $sections <<NotebookTabChanged>> +[list ::GX::AssemblyWorkbench::tab $w]
    set filter [widget $w association_filter]
    ttk::label $filter.label -text {Find associations}
    ttk::entry $filter.query
    ttk::combobox $filter.state -state readonly -values {All Proposed Confirmed Rejected} -width 13
    $filter.state set All
    ttk::button $filter.apply -text Apply -command [list ::GX::AssemblyWorkbench::filter $w]
    pack $filter.label $filter.query $filter.state $filter.apply -side left -padx 4 -pady 4
    bind $filter.query <Return> [list ::GX::AssemblyWorkbench::filter $w]
    bind $filter.state <<ComboboxSelected>> [list ::GX::AssemblyWorkbench::filter $w]
    foreach name {resources objects associations} {
        set t [table $w $name]
        $t configure -selectmode extended
    }
    bind [table $w objects] <<TreeviewSelect>> +[list ::GX::AssemblyWorkbench::rowSelected $w]
    [widget $w inspect] state disabled
    foreach controlId {fit_3d reset_3d view_presets solder_mask enclosure show_all} {
        [widget $w $controlId] state disabled
    }
    foreach {name widths} {
        resources {150 400 160 245}
        objects {280 140 210 325}
        associations {160 170 170 100 470}
        routes {160 202 202 70 95 92 92 195}
        mechanical {235 100 180 260 155}
        interferences {210 210 235 135}
        diagnostics {180 745}
    } {
        set t [table $w $name]
        set columns [$t cget -columns]
        foreach column $columns width $widths {$t column $column -width $width -stretch [expr {$column eq [lindex $columns end]}]}
    }
    if {[catch {ensureViewport $w} reason]} {status $w $reason}
    if {$id ne {}} {load $w $id} elseif {[dict get $windows $w viewport] ne {}} {status $w {Open a saved assembly or choose New to select sources.}}
    return $w
}
proc ::GX::AssemblyWorkbench::close {w} {
    variable windows
    if {[dict get $windows $w dirty] &&
        [tk_messageBox -parent $w -type yesno -icon question -message {Discard unsaved assembly changes?}] ne {yes}} return
    destroy $w
}
proc ::GX::AssemblyWorkbench::destroyed {w actual} {
    variable windows
    if {$w ne $actual || ![dict exists $windows $w]} return
    stopRouteCanvas $w
    set h [dict get $windows $w viewport]
    if {$h ne {}} {catch {::GX::native3DViewportRelease $h}}
    dict unset windows $w
}
proc ::GX::AssemblyWorkbench::load {w id} {
    set r [::GX::CircuitAssembly::read $id]
    dict set ::GX::AssemblyWorkbench::windows $w sha [dict get $r sha256]
    status $w "Opened $id"
    setGraph $w [dict get $r json] 0
}
proc ::GX::AssemblyWorkbench::setGraph {w json dirty {incremental 0}} {
    variable windows
    set next [::GX::CircuitAssembly::decode $json]
    if {[dict exists $windows $w graph id]} {
        set h [dict get $windows $w viewport]
        if {[dict get $windows $w graph id] ne [dict get $next id]} {
            stopRouteCanvas $w
            if {$h ne {}} {::GX::native3DViewportUnbind $h}
            dict unset windows $w scene
            dict unset windows $w scene_notes
            dict unset windows $w rejected_layers
            dict unset windows $w route_camera
            dict set windows $w scene_ready 0
            updateCanvasControls $w
        } elseif {$dirty && [dict get $windows $w scene_ready]} {
            dict set windows $w route_camera [::GX::native3DViewportCamera $h]
        }
    }
    dict set windows $w json $json
    dict set windows $w graph $next
    dict set windows $w dirty $dirty
    set revision [dict get $windows $w generation]
    dict set windows $w generation [incr revision]
    if {$incremental} {
        [widget $w assembly_title] configure -text "[dict get $next title] (unsaved)"
    } else {populate $w}
    tab $w
}
proc ::GX::AssemblyWorkbench::assemblyIds {} {
    set ids {}
    dict for {id record} [::GX::_sessionInspectionDatasetRecords [::GX::sessionInspectionCurrentSession]] {
        if {[::GX::CircuitAssembly::get $record contract] eq {circuit.assembly}} {lappend ids $id}
    }
    return [lsort $ids]
}
proc ::GX::AssemblyWorkbench::table {w name} {
    ::GX::uiFieldComponentTableWidget [widget $w [format %s_table $name]]
}
proc ::GX::AssemblyWorkbench::rows {w name rows} {
    set t [table $w $name]
    $t delete [$t children {}]
    foreach row $rows {
        lassign $row id values
        $t insert {} end -id $id -values $values
    }
}
proc ::GX::AssemblyWorkbench::populate {w} {
    variable windows
    set graph [dict get $windows $w graph]
    set labels {}
    set resourceRows {}
    set ids {}
    foreach r [dict get $graph resources] {
        if {[dict get $r kind] eq {dataset}} {lappend ids [dict get $r dataset_id]}
    }
    set current {}
    if {[llength $ids]} {
        foreach r [::GX::CircuitAssembly::discover $ids] {dict set current [dict get $r dataset_id] [dict get $r sha256]}
    }
    foreach r [dict get $graph resources] {
        set id [dict get $r id]
        set ds [::GX::CircuitAssembly::get $r dataset_id]
        set label [::GX::CircuitAssembly::get $r label $ds]
        dict set labels $id $label
        if {[dict get $r kind] eq {library}} {set state {Pinned Library revision}
        } elseif {[dict get $r kind] eq {experiment_dataset}} {
            set state [string totitle [dict get [::GX::CircuitAssembly::resolve $r] status]]
        } elseif {![dict exists $current $ds]} {set state Missing
        } elseif {[dict get $current $ds] ne [dict get $r sha256]} {set state Superseded
        } else {set state Current}
        lappend resourceRows [list $id [list [dict get $r role] $label $state [dict get $r contract]]]
    }
    foreach item [dict get $graph objects] {dict set labels [dict get $item id] [dict get $item label]}
    set instanceRows {}
    foreach item [dict get $graph objects] {
        set id [dict get $item id]
        set parent [::GX::CircuitAssembly::get $labels [::GX::CircuitAssembly::get $item parent]]
        lappend instanceRows [list $id [list [dict get $item label] [dict get $item kind] $parent $id]]
    }
    dict set windows $w labels $labels
    rows $w resources $resourceRows
    rows $w objects $instanceRows
    filter $w
    routeRows $w
    mechanicalRows $w
    diagnostics $w {}
    set suffix [expr {[dict get $windows $w dirty] ? { (unsaved)} : {}}]
    [widget $w assembly_title] configure -text "[dict get $graph title]$suffix"
}
proc ::GX::AssemblyWorkbench::diagnostics {w extra} {
    variable windows
    set index 0
    set rows {}
    foreach note [concat [::GX::CircuitAssembly::get [dict get $windows $w graph] diagnostics] $extra] {
        set source [::GX::CircuitAssembly::get $note resource]
        set label [::GX::CircuitAssembly::get [dict get $windows $w labels] $source $source]
        lappend rows [list diagnostic[incr index] [list $label [dict get $note message]]]
    }
    if {![llength $rows]} {lappend rows [list no_diagnostics [list {} {No diagnostics reported.}]]}
    rows $w diagnostics $rows
    after idle [list ::GX::AssemblyWorkbench::fitDiagnostics [table $w diagnostics]]
}
proc ::GX::AssemblyWorkbench::fitDiagnostics {tree} {
    if {[winfo exists $tree]} {::GX::uiFieldInspectionColumnsFit $tree [dict create fill Message]}
}
proc ::GX::AssemblyWorkbench::filter {w} {
    variable windows
    if {![dict exists $windows $w graph]} return
    set ctrl [widget $w association_filter]
    set query [string tolower [string trim [$ctrl.query get]]]
    set state [string tolower [$ctrl.state get]]
    set labels [dict get $windows $w labels]
    set rows {}
    foreach a [dict get $windows $w graph associations] {
        set stateValue [dict get $a state]
        if {$state ne {all} && $stateValue ne $state} continue
        set values [list [dict get $a kind] [dict get $labels [dict get $a from]] [dict get $labels [dict get $a to]] $stateValue [dict get $a evidence]]
        if {$query ne {} && [string first $query [string tolower [join $values]]] < 0} continue
        lappend rows [list [dict get $a id] $values]
    }
    rows $w associations $rows
}
proc ::GX::AssemblyWorkbench::ask {w title fields {choices {}} {multiple 0}} {
    variable serial
    variable caption
    set dlg $w.d[incr serial]
    toplevel $dlg
    wm title $dlg $title
    wm transient $dlg $w
    set r 0
    set inputs {}
    foreach item $fields {
        lassign $item label default
        ttk::label $dlg.l$r -text $label
        ttk::entry $dlg.e$r -width 58
        $dlg.e$r insert 0 $default
        grid $dlg.l$r -row $r -column 0 -sticky w -padx 8 -pady 5
        grid $dlg.e$r -row $r -column 1 -sticky ew -padx 8 -pady 5
        lappend inputs $dlg.e$r
        incr r
    }
    if {[llength $choices]} {
        ttk::label $dlg.searchLabel -text {Filter}
        ttk::entry $dlg.search -width 38
        grid $dlg.searchLabel -row $r -column 0 -sticky w -padx 8
        grid $dlg.search -row $r -column 1 -sticky ew -padx 8
        incr r
        ttk::treeview $dlg.list -show headings -columns {Item Type} -selectmode [expr {$multiple ? {extended} : {browse}}] -height 13
        $dlg.list heading Item -text Item
        $dlg.list heading Type -text Type
        $dlg.list column Item -width 430
        $dlg.list column Type -width 120
        ttk::scrollbar $dlg.scroll -command [list $dlg.list yview]
        $dlg.list configure -yscrollcommand [list $dlg.scroll set]
        grid $dlg.list -row $r -column 0 -columnspan 2 -sticky nsew -padx {8 0} -pady 4
        grid $dlg.scroll -row $r -column 2 -sticky ns -pady 4
        grid rowconfigure $dlg $r -weight 1
        bind $dlg.search <KeyRelease> [list ::GX::AssemblyWorkbench::choiceFilter $dlg $choices]
        choiceFilter $dlg $choices
        if {$multiple} {ttk::button $dlg.all -text {Select shown} -command [list $dlg.list selection set];$dlg.all configure -command [list ::GX::AssemblyWorkbench::selectShown $dlg]}
        incr r
    }
    ttk::button $dlg.ok -text Apply -command [list ::GX::AssemblyWorkbench::answer $dlg $inputs]
    ttk::button $dlg.cancel -text Cancel -command [list destroy $dlg]
    grid $dlg.ok -row $r -column 0 -sticky e -padx 8 -pady 8
    grid $dlg.cancel -row $r -column 1 -sticky w -padx 8 -pady 8
    if {[winfo exists $dlg.all]} {grid $dlg.all -row $r -column 1 -sticky e -padx 8 -pady 8}
    grid columnconfigure $dlg 1 -weight 1
    bind $dlg <Escape> [list destroy $dlg]
    grab $dlg
    if {[llength $inputs]} {focus [lindex $inputs 0]} elseif {[winfo exists $dlg.search]} {focus $dlg.search}
    tkwait window $dlg
    if {[info exists caption($dlg)]} {
        set result $caption($dlg)
        unset caption($dlg)
        return $result
    }
    return {}
}
proc ::GX::AssemblyWorkbench::selectShown {dlg} {$dlg.list selection set [$dlg.list children {}]}
proc ::GX::AssemblyWorkbench::choiceFilter {dlg choices} {
    set query [string tolower [$dlg.search get]]
    $dlg.list delete [$dlg.list children {}]
    foreach item $choices {
        lassign $item id label role
        if {$query ne {} && [string first $query [string tolower "$label $role"]] < 0} continue
        $dlg.list insert {} end -id $id -values [list $label $role]
    }
}
proc ::GX::AssemblyWorkbench::answer {dlg inputs} {
    variable caption
    set fields [lmap item $inputs {$item get}]
    set selected {}
    if {[winfo exists $dlg.list]} {
        set selected [$dlg.list selection]
        if {![llength $selected]} {bell;return}
    }
    set caption($dlg) [list $fields $selected]
    destroy $dlg
}
proc ::GX::AssemblyWorkbench::guardDraft {w} {
    expr {![dict get $::GX::AssemblyWorkbench::windows $w dirty] ||
        [tk_messageBox -parent $w -type yesno -icon question -message {Discard the unsaved assembly draft?}] eq {yes}}
}
proc ::GX::AssemblyWorkbench::datasetChoices {records} {
    lmap row $records {list [dict get $row dataset_id] [dict get $row label] [dict get $row role]}
}
proc ::GX::AssemblyWorkbench::applyEdit {w fields} {
    setGraph $w [::GX::CircuitAssembly::edit [dict get $::GX::AssemblyWorkbench::windows $w json] $fields] 1
}
proc ::GX::AssemblyWorkbench::action {w operation} {
    variable windows
    if {![exists $w]} {error {This workbench belongs to a previous Session.}}
    set loaded [dict exists $windows $w graph]
    if {!$loaded && $operation ni {new_assembly open_assembly}} {error {Open or create an assembly first.}}
    if {$loaded} {set graph [dict get $windows $w graph]}
    switch -- $operation {
        new_assembly {
            if {![guardDraft $w]} {return {}}
            set catalogue [::GX::CircuitAssembly::discover]
            if {![llength $catalogue]} {error {Import at least one source Dataset into this Session first.}}
            set response [ask $w {New Circuit Assembly} {{Name {Circuit Assembly}} {{Dataset ID} circuit.assembly}} [datasetChoices $catalogue] 1]
            if {$response eq {}} {return {}}
            lassign $response fields ids
            lassign $fields title id
            set draft [::GX::CircuitAssembly::propose $id $title $ids]
            dict set windows $w sha {}
            setGraph $w $draft 1
        }
        open_assembly {
            if {![guardDraft $w]} {return {}}
            set choices [lmap id [assemblyIds] {list $id $id {Circuit Assembly}}]
            if {![llength $choices]} {error {This Session has no saved Circuit Assembly.}}
            set response [ask $w {Open Circuit Assembly} {} $choices]
            if {$response ne {}} {load $w [lindex [lindex $response 1] 0]}
        }
        save_assembly {
            set receipt [::GX::CircuitAssembly::save [dict get $windows $w json] [dict get $windows $w sha]]
            dict set windows $w sha [dict get $receipt sha256]
            dict set windows $w dirty 0
            [widget $w assembly_title] configure -text [dict get $graph title]
            status $w "Saved [dict get $receipt dataset_id]"
        }
        suggest_links {
            set rows [::GX::CircuitAssembly::sceneInputs $graph]
            applyEdit $w [dict create operation refresh request [dict create id [dict get $graph id] title [dict get $graph title] resources $rows]]
            status $w {New candidates added. Existing review decisions are retained.}
        }
        assembly_name {
            set response [ask $w {Assembly name} [list [list Name [dict get $graph title]]]]
            if {$response ne {}} {applyEdit $w [dict create operation rename title [lindex [lindex $response 0] 0]]}
        }
        add_resource {
            set have [lmap r [dict get $graph resources] {::GX::CircuitAssembly::get $r dataset_id}]
            set rows [lmap r [::GX::CircuitAssembly::discover] {if {[dict get $r dataset_id] in $have} continue;set r}]
            set choices [concat [datasetChoices $rows] [list [list @library {Scientific Libraries record…} Library]]]
            set selection [ask $w {Add source resource} {} $choices]
            if {$selection eq {}} {return {}}
            set target [lindex [lindex $selection 1] 0]
            if {$target eq {@library}} {
                set response [ask $w {Add Scientific Libraries record} {{{Library ID} {}} {{Entry ID} {}}}]
                if {$response eq {}} {return {}}
                lassign [lindex $response 0] library entry
                set ref [dict create library_id $library entry_id $entry]
                set entryInfo [::GX::CircuitAssembly::libraryEntry $ref]
                set componentContract electronics.component.record
                if {[::GX::CircuitAssembly::get $entryInfo content_contract] eq {electronics.heatsink}} {
                    set componentContract electronics.heatsink
                }
                set resource [dict merge $ref [dict create kind library role component_library contract $componentContract \
                    sha256 [dict get $entryInfo content_sha256] revision [dict get $entryInfo revision] label [dict get $entryInfo label]]]
            } else {
                set resource [lindex [::GX::CircuitAssembly::discover [list $target]] 0]
            }
            applyEdit $w [dict create operation add_resource resource $resource]
        }
        open_resource - update_resource {
            set id [lindex [[table $w resources] selection] 0]
            if {$id eq {}} {error {Select a resource first.}}
            foreach r [dict get $graph resources] {if {[dict get $r id] eq $id} {set resource $r;break}}
            if {$operation eq {update_resource}} {
                if {[dict get $resource kind] ne {dataset}} {error {Only local Dataset revisions can be updated here.}}
                set current [lindex [::GX::CircuitAssembly::discover [list [dict get $resource dataset_id]]] 0]
                if {$current eq {}} {error {The source is unavailable.}}
                if {[dict get $current sha256] eq [dict get $resource sha256]} {status $w {The source revision is already current.};return {}}
                applyEdit $w [dict create operation repin resource $current]
            } elseif {[dict get $resource kind] eq {library}} {
                set pin [dict create library_id [dict get $resource library_id] entry_id [dict get $resource entry_id] \
                    revision [dict get $resource revision] content_sha256 [dict get $resource sha256]]
                ::GX::viewerOpen viewer.electronic_component_editor electronic_component_editor [dict create library_reference $pin]
            } else {
                set reference [::GX::CircuitAssembly::resolve $resource]
                if {[dict get $reference status] ne {current}} {error {The pinned source is unavailable or has changed.}}
                if {[dict get $resource kind] eq {experiment_dataset}} {
                    status $w "Open experiment [dict get $resource experiment_id] to inspect the pinned source."
                    return {}
                }
                ::GX::datasetViewerOpen [dict get $reference dataset_id]
            }
        }
        add_instance {
            set choices [list [list @none {No source resource} Manual]]
            foreach r [dict get $graph resources] {lappend choices [list [dict get $r id] [dict get $r label] [dict get $r role]]}
            set response [ask $w {Add physical instance} {{Name {}} {Type external_component} {{Stable instance key} {}}} $choices]
            if {$response eq {}} {return {}}
            lassign [lindex $response 0] label kind key
            set resource [lindex [lindex $response 1] 0]
            if {$resource eq {@none}} {set resource {}}
            applyEdit $w [dict create operation add_instance label $label kind $kind instance_key $key resource $resource]
        }
        placement {
            set id [lindex [[table $w objects] selection] 0]
            if {$id eq {}} {error {Select a physical instance first.}}
            foreach item [dict get $graph objects] {if {[dict get $item id] eq $id} {set object $item;break}}
            set identity {1 0 0 0 0 1 0 0 0 0 1 0 0 0 0 1}
            set matrix [::GX::CircuitAssembly::get $object transform_mm $identity]
            set response [ask $w {Place instance in the assembly} [list \
                [list {Affine matrix (column-major, mm)} $matrix] \
                [list {Parent instance ID} [::GX::CircuitAssembly::get $object parent]] \
                [list {Placement evidence} [::GX::CircuitAssembly::get $object placement_evidence {Manually entered placement}]]]]
            if {$response eq {}} {return {}}
            lassign [lindex $response 0] transform parent evidence
            applyEdit $w [dict create operation placement id $id parent $parent transform_mm $transform evidence $evidence]
        }
        associate {
            set choices {}
            dict for {key label} [dict get $windows $w labels] {lappend choices [list $key $label $key]}
            set response [ask $w {Choose association source} {} $choices]
            if {$response eq {}} {return {}}
            set from [lindex [lindex $response 1] 0]
            set response [ask $w {Choose one or more association targets} \
                {{{Relationship} related_resource} {Evidence {Manually confirmed}}} \
                [lmap row $choices {if {[lindex $row 0] eq $from} continue;set row}] 1]
            if {$response eq {}} {return {}}
            lassign [lindex $response 0] kind evidence
            applyEdit $w [dict create operation associate from $from targets [lindex $response 1] kind $kind evidence $evidence]
        }
        confirm - reject - reconsider {
            set selected [[table $w associations] selection]
            if {![llength $selected]} {error {Select one or more associations to review.}}
            set state [dict get {confirm confirmed reject rejected reconsider proposed} $operation]
            applyEdit $w [dict create operation review ids $selected state $state]
            status $w "[llength $selected] association(s) updated."
        }
        refresh_3d {
            dict unset windows $w displayed
            tab $w
        }
        inspect {inspectMenu $w}
        add_route - edit_route - remove_route - cable_viewer - add_connection - route_3d {
            after 0 [list ::GX::AssemblyWorkbench::routeAction $w $operation]
        }
        add_panel - add_opening - add_accessory - edit_mechanical - remove_mechanical {
            after 0 [list ::GX::AssemblyWorkbench::mechanicalAction $w $operation]
        }
        fit_3d {navigatePreset $w fit_scene}
        reset_3d {navigatePreset $w home}
        view_presets {viewMenu $w}
        solder_mask - show_all - enclosure {
            # The retained viewport requires the trusted GUI host context.
            after 0 [list ::GX::AssemblyWorkbench::displayAction $w $operation]
        }
    }
    return {}
}
proc ::GX::AssemblyWorkbench::tab {w} {
    variable windows
    if {![exists $w] || ![dict exists $windows $w graph] ||
        [[widget $w contents] select] ni [list [widget $w assembly_3d] [widget $w routes] [widget $w mechanical]]} return
    set generation [dict get $windows $w generation]
    if {[::GX::CircuitAssembly::get [dict get $windows $w] displayed] eq $generation} return
    dict set windows $w displayed $generation
    status $w {Preparing assembly geometry…}
    if {[catch {::GX::CircuitAssembly::scene [dict get $windows $w json] [list ::GX::AssemblyWorkbench::sceneReady $w $generation]} error]} {
        sceneError $w $error
        dict unset windows $w displayed
    }
}
proc ::GX::AssemblyWorkbench::ensureViewport {w} {
    variable windows
    set h [dict get $windows $w viewport]
    if {$h ne {}} {return $h}
    set host [widget $w viewport]
    if {[catch {::GX::native3DViewportCreate $host.canvas [dict create compact_chrome 1 pick_marker 0 optical_zoom 1]} h options]} {
        if {![winfo exists $host.unavailable]} {
            canvas $host.unavailable -background #1f242e -highlightthickness 0
            pack $host.unavailable -fill both -expand 1
        }
        return -options $options $h
    }
    if {[winfo exists $host.unavailable]} {destroy $host.unavailable}
    dict set windows $w viewport $h
    canvasBindings $w $host.canvas.canvas
    pack $host.canvas -fill both -expand 1
    ::GX::native3DViewportSubscribe $h selected [list ::GX::AssemblyWorkbench::picked $w]
    ::GX::native3DViewportSubscribe $h ready [list ::GX::AssemblyWorkbench::viewportReady $w]
    ::GX::native3DViewportSubscribe $h error [list ::GX::AssemblyWorkbench::viewportError $w]
    return $h
}
proc ::GX::AssemblyWorkbench::sceneError {w reason} {
    variable windows
    set record [dict get $windows $w]
    set notes [::GX::CircuitAssembly::get $record scene_notes]
    lappend notes [dict create resource {Assembly 3D} message $reason]
    diagnostics $w $notes
    status $w "[lindex [split $reason \n] 0] See Diagnostics."
}
proc ::GX::AssemblyWorkbench::sceneReady {w generation result} {
    variable windows
    if {![exists $w] || [dict get $windows $w generation]!=$generation} return
    if {![dict get $result ok]} {sceneError $w [dict get $result error];dict unset windows $w displayed;return}
    set scene [dict get $result scene]
    dict set windows $w scene $scene
    dict set windows $w scene_notes [dict get $scene diagnostics]
    dict set windows $w rejected_layers {}
    routeRows $w
    mechanicalRows $w
    dict set windows $w scene_ready 0
    dict unset windows $w context_at
    updateCanvasControls $w
    if {![llength [dict get $scene layers]]} {
        set h [dict get $windows $w viewport]
        if {$h ne {}} {::GX::native3DViewportUnbind $h}
        sceneError $w {This assembly has no available geometry. Add a PCB, geometry or cable paths.}
        return
    }
    dict set windows $w scene_cache_hit [dict get $result cache_hit]
    presentScene $w $generation
}
proc ::GX::AssemblyWorkbench::presentScene {w generation} {
    variable windows
    if {![exists $w] || [dict get $windows $w generation] != $generation} return
    set scene [dict get $windows $w scene]
    if {[catch {
        ensureViewport $w
        dict set windows $w pick [dict get $scene pick]
        set receipt [bindScene $w]
    } error]} {sceneError $w $error;dict unset windows $w displayed;return}
    set omitted [concat [dict values [dict get $windows $w rejected_layers]] [::GX::CircuitAssembly::get $receipt omitted_layers]]
    set notes [concat [dict get $scene diagnostics] $omitted]
    dict set windows $w scene_notes $notes
    diagnostics $w $notes
    if {[dict get $receipt status] eq {empty}} {
        status $w {No geometry could be displayed. See Diagnostics.}
    } elseif {[llength $omitted]} {
        status $w "Displaying available geometry. [llength $omitted] layer(s) omitted. See Diagnostics."
    } elseif {[llength $notes]} {
        status $w {Displaying available geometry. See Diagnostics for details.}
    } else {
        status $w [expr {[dict get $windows $w scene_cache_hit] ? {Restored cached assembly geometry.} : {Prepared assembly geometry.}}]
    }
}
proc ::GX::AssemblyWorkbench::bindScene {w} {
    variable windows
    set scene [dict get $windows $w scene]
    stopRouteCanvas $w 1
    set rejected [dict get $windows $w rejected_layers]
    set layers [lmap layer [dict get $scene layers] {
        if {[dict exists $rejected [dict get $layer id]]} continue
        dict remove $layer cells mask_available
    }]
    set h [dict get $windows $w viewport]
    if {$layers eq {}} {
        ::GX::native3DViewportUnbind $h
        return [dict create status empty]
    }
    set source [dict create kind retained_layers directory [dict get $scene directory] layers $layers \
        caption {Assembly geometry (mm)} unavailable_policy omit]
    set camera [::GX::CircuitAssembly::get [dict get $windows $w] route_camera]
    if {$camera eq {}} {
        dict set source initial_fit 1
    } else {
        dict set source initial_camera $camera
    }
    ::GX::native3DViewportBind $h $source
}
proc ::GX::AssemblyWorkbench::viewportReady {w h event detail} {
    variable windows
    if {![exists $w]} return
    dict set windows $w scene_ready 1
    dict set windows $w display_rules {}
    updateCanvasControls $w
    dict unset windows $w route_camera
    applyDisplay $w
    if {[dict exists $windows $w route_canvas]} {startRouteCanvas $w [dict get $windows $w route_canvas]}
    if {[dict exists $windows $w route_fit]} {
        set id [dict get $windows $w route_fit]
        dict unset windows $w route_fit
        after 0 [list ::GX::AssemblyWorkbench::fitRouteCanvas $w $id]
    }
}
proc ::GX::AssemblyWorkbench::viewportError {w h event detail} {
    variable windows
    if {[exists $w]} {
        dict set windows $w scene_ready 0
        dict unset windows $w context_at
        updateCanvasControls $w
        set reason [::GX::CircuitAssembly::get $detail message {Unable to display assembly geometry.}]
        set layer [::GX::CircuitAssembly::get $detail failed_layer]
        if {$layer ne {} && ![dict exists $windows $w rejected_layers $layer]} {
            set object [::GX::CircuitAssembly::get [dict get $windows $w pick] $layer $layer]
            dict set windows $w rejected_layers $layer [dict create resource $object message $reason]
            after 0 [list ::GX::AssemblyWorkbench::presentScene $w [dict get $windows $w generation]]
        } else {
            sceneError $w $reason
        }
    }
}
proc ::GX::AssemblyWorkbench::picked {w h event detail} {
    variable windows
    if {![exists $w]} return
    set pick [dict get $detail native_pick]
    dict set windows $w pick_world [::GX::CircuitAssembly::get $pick world_point]
    set values [dict get $windows $w pick]
    set id [::GX::CircuitAssembly::get $values [::GX::CircuitAssembly::get $pick layer_id]]
    if {$id eq {}} {set id [::GX::CircuitAssembly::get $values [::GX::CircuitAssembly::get $pick logical_cell_id]]}
    selectObject $w $id
    set t [table $w objects]
    if {$id ne {} && [$t exists $id]} {$t selection set $id;$t see $id} else {$t selection set {}}
    if {[dict get $detail intent] eq {context_menu}&&[dict exists $windows $w context_at]} {
        set at [dict get $windows $w context_at]
        dict unset windows $w context_at
        if {$id ne {}} {objectMenu $w {*}$at}
    }
}
source [file join $::GX::AssemblyWorkbench::root api inspect.tcl]
source [file join $::GX::AssemblyWorkbench::root api canvas.tcl]
source [file join $::GX::AssemblyWorkbench::root api routes.tcl]
source [file join $::GX::AssemblyWorkbench::root api mechanical.tcl]
source [file join $::GX::AssemblyWorkbench::root api route_canvas.tcl]
::GX::viewerBackendRegister circuit_assembly_workbench ::GX::AssemblyWorkbench::open
