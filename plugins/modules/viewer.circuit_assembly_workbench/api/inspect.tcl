# SPDX-License-Identifier: GPL-3.0-only
proc ::GX::AssemblyWorkbench::rowSelected {w} {
    if {![exists $w]} return
    set row [lindex [[table $w objects] selection] 0]
    selectObject $w $row
}

proc ::GX::AssemblyWorkbench::selectObject {w id} {
    variable windows
    set control [widget $w inspect]
    set previous [dict get $windows $w selected]
    if {[dict exists $windows $w route_canvas]&&[dict get $windows $w route_canvas] ne $id} {stopRouteCanvas $w}
    if {$id eq {} || ![dict exists $windows $w labels $id] || [dict exists $windows $w hidden $id]} {
        dict set windows $w selected {}
        $control state disabled
        [widget $w selected_object] configure -text {No selection}
        if {$previous ne {}} {applyDisplay $w}
        return
    }
    dict set windows $w selected $id
    $control state !disabled
    set label [dict get $windows $w labels $id]
    if {[string length $label]>24} {set label "[string range $label 0 22]…"}
    [widget $w selected_object] configure -text $label
    if {$previous ne $id} {applyDisplay $w}
}

proc ::GX::AssemblyWorkbench::inspectMenu {w} {
    variable windows
    set id [dict get $windows $w selected]
    if {$id eq {}} return
    set item [assemblyObject $w $id]
    if {$item eq {}} return
    set label [::GX::CircuitAssembly::get {board {Open PCB preview} component {Open component editor} pad {Open component editor} cable {Open cable definition}} \
        [dict get $item kind] {Open geometry preview}]
    set menu $w.inspectMenu
    if {[winfo exists $menu]} {destroy $menu}
    menu $menu -tearoff 0
    set inspect [list ::GX::AssemblyWorkbench::inspectSelected $w $id]
    if {[dict get $item kind] eq {accessory}} {set inspect [list ::GX::AssemblyWorkbench::inspectSelected $w $id geometry]}
    $menu add command -label $label -command $inspect
    if {[dict get $item kind] eq {cable}} {
        $menu add command -label {Edit cable route…} -command [list ::GX::AssemblyWorkbench::routeForm $w $id]
        $menu add command -label {Edit waypoints in 3D} -command [list ::GX::AssemblyWorkbench::startRouteCanvas $w $id]
    } elseif {[dict exists $item mechanical]} {
        $menu add command -label {Mechanical properties…} -command [list ::GX::AssemblyWorkbench::mechanicalForm $w {} $id]
        set resource [assemblyResource $w [dict get $item resource]]
        switch -- [::GX::CircuitAssembly::get $resource contract] {
            mechanical.component {set editor {Edit Mechanical Component…}}
            electronics.heatsink {set editor {Open in Heatsink Workbench…}}
            default {set editor {}}
        }
        if {$editor ne {}} {
            $menu add command -label $editor -command [list ::GX::AssemblyWorkbench::inspectSelected $w $id]
        }
    } else {
        $menu add command -label {Set assembly placement…} -command [list ::GX::AssemblyWorkbench::action $w placement]
    }
    $menu add command -label {Copy persistent ID} -command [list ::GX::AssemblyWorkbench::copyObjectId $w $id]
    set button [widget $w inspect]
    tk_popup $menu [winfo rootx $button] [expr {[winfo rooty $button]+[winfo height $button]}]
}

proc ::GX::AssemblyWorkbench::copyObjectId {w id} {
    clipboard clear -displayof $w
    clipboard append -displayof $w -- $id
}

proc ::GX::AssemblyWorkbench::assemblyObject {w id} {
    foreach item [dict get $::GX::AssemblyWorkbench::windows $w graph objects] {
        if {[dict get $item id] eq $id} {return $item}
    }
    return {}
}
proc ::GX::AssemblyWorkbench::assemblyResource {w id} {
    foreach r [dict get $::GX::AssemblyWorkbench::windows $w graph resources] {
        if {[dict get $r id] eq $id} {return $r}
    }
    return {}
}

proc ::GX::AssemblyWorkbench::inspectSelected {w id {mode default}} {
    if {![exists $w]} return
    if {[catch {
        set item [assemblyObject $w $id]
        if {$item eq {}} {error {The selected object is no longer available.}}
        set kind [dict get $item kind]
        switch -- $kind {
            board {inspectBoard $w $item}
            component {inspectComponent $w $item}
            pad {inspectComponent $w [assemblyObject $w [dict get $item parent]]}
            accessory {
                set resource [assemblyResource $w [dict get $item resource]]
                if {$mode eq {geometry} || [::GX::CircuitAssembly::get $resource contract] ni {mechanical.component electronics.heatsink}} {
                    inspectGeometry $w $item
                } else {
                    set current [::GX::CircuitAssembly::resolve $resource]
                    if {[dict get $current status] ne {current}} {error {Accept the current Dataset revision in Resources first.}}
                    ::GX::datasetViewerOpen [dict get $current dataset_id]
                }
            }
            default {inspectGeometry $w $item}
        }
    } reason]} {
        status $w $reason
        tk_messageBox -parent $w -icon error -type ok -title {Inspect assembly object} -message $reason
    }
}

proc ::GX::AssemblyWorkbench::inspectBoard {w item} {
    variable serial
    set resource [assemblyResource $w [dict get $item resource]]
    set result [::GX::CircuitAssembly::resolve $resource]
    if {[dict get $result status] ne {current} || [dict get $resource kind] ne {dataset}} {
        error {The pinned PCB Dataset is unavailable in this experiment.}
    }
    set pcb [dict get $result dataset_id]
    set dialog $w.board[incr serial]
    toplevel $dialog
    wm title $dialog "PCB Preview · [dict get $item label]"
    wm geometry $dialog 1050x720
    ttk::frame $dialog.content
    pack $dialog.content -fill both -expand 1
    try {
        ::GX::_datasetPreviewGuiMount preview.pcb $pcb $dialog.content {} {} [list ::GX::AssemblyWorkbench::exists $w] pcb
    } on error {error options} {
        destroy $dialog
        return -options $options $error
    }
}

proc ::GX::AssemblyWorkbench::inspectComponent {w item} {
    variable windows
    set id [dict get $item id]
    set resources {}
    foreach edge [dict get $windows $w graph associations] {
        if {[dict get $edge from] ne $id || [dict get $edge kind] ne {component_definition} ||
            [dict get $edge state] ne {confirmed}} continue
        set resource [assemblyResource $w [dict get $edge to]]
        if {$resource ne {}} {lappend resources $resource}
    }
    if {[llength $resources]>1} {
        set choices [lmap r $resources {list [dict get $r id] [dict get $r label] [dict get $r kind]}]
        set response [ask $w {Choose component definition} {} $choices]
        if {$response eq {}} return
        set resources [list [assemblyResource $w [lindex [lindex $response 1] 0]]]
    }
    if {[llength $resources]} {
        set resource [lindex $resources 0]
        set result [::GX::CircuitAssembly::resolve $resource]
        if {[dict get $result status] ne {current}} {error {The selected component definition revision is unavailable.}}
        if {[dict get $resource kind] eq {library}} {
            set reference [dict create library_id [dict get $resource library_id] entry_id [dict get $resource entry_id] \
                revision [dict get $resource revision] content_sha256 [dict get $resource sha256]]
            return [::GX::viewerOpen viewer.electronic_component_editor electronic_component_editor [dict create library_reference $reference]]
        }
        if {[dict get $resource kind] eq {dataset}} {return [::GX::datasetViewerOpen [dict get $result dataset_id]]}
        error {Open the experiment that owns this component definition to edit its Dataset.}
    }
    set scene [::GX::CircuitAssembly::get [dict get $windows $w] scene]
    set details [::GX::CircuitAssembly::get [::GX::CircuitAssembly::get $scene items] $id]
    set label [dict get $item label]
    set value [::GX::CircuitAssembly::get $details value]
    set footprint [::GX::CircuitAssembly::get $details footprint]
    set notes "PCB placement $label"
    if {$value ne {}} {append notes "\nValue: $value"}
    if {$footprint ne {}} {append notes "\nFootprint: $footprint"}
    set draft [dict create label [string trim "$label $value"] description $notes parameter_variant [::GX::CircuitAssembly::get $details variant]]
    return [::GX::viewerOpen viewer.electronic_component_editor electronic_component_editor [dict create assembly_draft $draft]]
}

proc ::GX::AssemblyWorkbench::inspectGeometry {w item} {
    variable windows
    variable serial
    set id [dict get $item id]
    set scene [::GX::CircuitAssembly::get [dict get $windows $w] scene]
    set pick [::GX::CircuitAssembly::get $scene pick]
    set layers [lmap layer [::GX::CircuitAssembly::get $scene layers] {
        if {[::GX::CircuitAssembly::get $pick [dict get $layer id]] ne $id} continue
        dict replace $layer opacity 1
    }]
    if {![llength $layers]} {
        set resource [assemblyResource $w [dict get $item resource]]
        if {$resource eq {}} {error {The selected object has no displayable geometry or source Dataset.}}
        set result [::GX::CircuitAssembly::resolve $resource]
        if {[dict get $result status] ne {current} || [dict get $resource kind] ne {dataset}} {
            error {The selected source Dataset is unavailable in this experiment.}
        }
        return [::GX::datasetViewerOpen [dict get $result dataset_id]]
    }
    set dialog $w.geometry[incr serial]
    toplevel $dialog
    set label [dict get $item label]
    wm title $dialog "Geometry Preview · $label"
    wm geometry $dialog 840x650
    set h [::GX::native3DViewportCreate $dialog.viewport [dict create optical_zoom 1]]
    pack $dialog.viewport -fill both -expand 1
    ::GX::native3DViewportSubscribe $h ready ::GX::AssemblyWorkbench::fitGeometryPreview
    try {
        ::GX::native3DViewportBind $h [dict create kind retained_layers directory [dict get $scene directory] layers $layers caption $label]
    } on error {error options} {
        destroy $dialog
        return -options $options $error
    }
}
proc ::GX::AssemblyWorkbench::fitGeometryPreview {h event detail} {
    ::GX::native3DViewportCommand $h preset home
}
