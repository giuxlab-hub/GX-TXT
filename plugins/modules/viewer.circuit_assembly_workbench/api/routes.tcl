# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::AssemblyWorkbench {
    variable routeEngineering {
        length_mm {Fixed cable length (mm)}
        pull_n {Permitted pull (N)}
        max_pull_strain {Maximum pulling strain (fraction)}
        min_bend_radius_mm {Minimum bend radius override (mm)}
        bending_n_mm2 {Cable bending stiffness EI (N·mm²)}
        max_moment_nmm {Maximum bending moment (N·mm)}
        max_bend_strain {Maximum bending strain (fraction)}
        sheath_modulus_mpa {Outer sheath modulus (MPa)}
        sheath_area_mm2 {Outer sheath effective section (mm²)}
        insulation_modulus_mpa {Insulation modulus (MPa)}
        insulation_area_mm2 {Insulation effective section (mm²)}
    }
}
proc ::GX::AssemblyWorkbench::routeRows {w} {
    variable windows
    set record [dict get $windows $w]
    set scene [::GX::CircuitAssembly::get $record scene]
    set anchors [::GX::CircuitAssembly::get $scene connection_points]
    set reports [::GX::CircuitAssembly::get $scene cable_routes]
    set rows {}
    foreach object [dict get $record graph objects] {
        if {[dict get $object kind] ne {cable}} continue
        set id [dict get $object id]
        set route [dict get $object route]
        set numbers [::GX::CircuitAssembly::get $reports $id]
        set ends [lmap end {a b} {
            set objectId [dict get $route ${end}_object]
            set terminal [dict get $route ${end}_terminal]
            if {[dict exists $anchors $objectId $terminal]} {
                dict get $anchors $objectId $terminal label
            } else {
                set name [::GX::CircuitAssembly::get [dict get $record labels] $objectId $objectId]
                format {%s · %s} $name $terminal
            }
        }]
        set lengths [lmap key {length_mm minimum_bend_mm} {
            if {[dict exists $numbers $key] && [dict get $numbers $key]>0} {format %.2f [dict get $numbers $key]} else {set blank {}}
        }]
        set status [::GX::CircuitAssembly::get $numbers reason {Awaiting geometry}]
        if {[::GX::CircuitAssembly::get $numbers status] eq {registered}} {
            if {[::GX::CircuitAssembly::get $numbers shortfall_mm 0]>.01} {
                set status [format {Short by %.2f mm} [dict get $numbers shortfall_mm]]
            } elseif {[::GX::CircuitAssembly::get $numbers unplaced_slack_mm 0]>.01} {
                set status [format {%.2f mm slack to place} [dict get $numbers unplaced_slack_mm]]
            } elseif {[dict get $numbers tight_bend]} {
                set status {Check bend radius}
            } elseif {![::GX::CircuitAssembly::get $numbers all_contacts_registered 1]} {
                set status {Contacts unassigned}
            } else {set status Registered}
        }
        set mode [string totitle [::GX::CircuitAssembly::get $numbers length_mode [::GX::CircuitAssembly::get $route length_mode variable]]]
        set spare [::GX::CircuitAssembly::get $numbers slack_mm]
        if {$spare ne {}&&$mode eq {Fixed}} {set spare [format %.2f $spare]} else {set spare {}}
        lappend rows [list $id [list [dict get $object label] {*}$ends $mode {*}$lengths $spare $status]]
    }
    rows $w routes $rows
}
proc ::GX::AssemblyWorkbench::routeAction {w action} {
    if {![exists $w]} return
    if {[catch {
        if {$action eq {cable_viewer}} {
            ::GX::viewerOpen viewer.cable cable {}
            return
        }
        if {$action eq {add_connection}} {
            connectionForm $w
            return
        }
        set selected [lindex [[table $w routes] selection] 0]
        if {$action ne {add_route}&&$selected eq {}} {error {Select a cable route.}}
        if {$action eq {route_3d}} {
            [widget $w contents] select [widget $w assembly_3d]
            selectObject $w $selected
            dict set ::GX::AssemblyWorkbench::windows $w route_canvas $selected
            startRouteCanvas $w $selected
            fitRouteCanvas $w $selected
            return
        }
        if {$action eq {remove_route}} {
            if {[tk_messageBox -parent $w -type yesno -icon question -message {Remove the selected route from this assembly?}] eq {yes}} {
                applyEdit $w [dict create operation remove_cable_route id $selected]
            }
            return
        }
        routeForm $w [expr {$action eq {add_route} ? {} : $selected}]
    } reason options] && [dict get $options -code]!=0} {status $w $reason}
}
proc ::GX::AssemblyWorkbench::connectionForm {w} {
    variable windows
    set dialog $w.connectionEdit
    if {[winfo exists $dialog]} {raise $dialog;return}
    set fields [dict create name [dict create type string label Name required 1]]
    foreach axis {X Y Z} {
        dict set fields $axis [dict create type number label "Assembly $axis (mm)" required 1]
    }
    ::GX::uiFieldFormCreate $dialog {Place a connection point} $fields {X 0 Y 0 Z 0} \
        [list ::GX::AssemblyWorkbench::saveConnection $w [dict get $windows $w generation]] $w
    wm geometry $dialog 500x400
}
proc ::GX::AssemblyWorkbench::saveConnection {w generation fields} {
    variable windows
    if {![exists $w]||$generation!=[dict get $windows $w generation]} {error {Assembly changed. Reopen this form.}}
    set transform [list 1 0 0 0 0 1 0 0 0 0 1 0 [dict get $fields X] [dict get $fields Y] [dict get $fields Z] 1]
    applyEdit $w [dict create operation add_instance kind connection_point instance_key point-[clock clicks] \
        label [dict get $fields name] transform_mm $transform evidence {User placement in assembly coordinates.}]
}
proc ::GX::AssemblyWorkbench::routeForm {w id} {
    variable windows
    variable routeEngineering
    set record [dict get $windows $w]
    if {![dict exists $record scene connection_points]} {error {Wait for the connection points to be prepared.}}
    set endpoints {}
    dict for {instance pins} [dict get $record scene connection_points] {
        dict for {pin point} $pins {
            set label [dict get $point label]
            if {[string match ref*.*.* $label]} {
                set fields [split $label ·]
                set label "[string trim [lindex $fields end]] · [lindex [split [lindex $fields 0] .] end]"
            }
            set net [::GX::CircuitAssembly::get $point net]
            if {$net ne {}} {append label " · $net"}
            if {[dict exists $endpoints $label]} {append label " · [string range $instance end-4 end]"}
            dict set endpoints $label [list $instance $pin]
        }
    }
    set available {}
    foreach resource [::GX::CircuitAssembly::discover] {
        if {[dict get $resource contract] eq {electronics.cable}} {dict set available [dict get $resource dataset_id] $resource}
    }
    if {![dict size $available]} {error {Create a Cable Dataset in Cable Viewer first.}}
    if {[dict size $endpoints]<2} {error {The assembly needs at least two resolved connection points.}}
    set choices [lsort -dictionary [dict keys $endpoints]]
    set mounts [dict values [mechanicalChoices $w {opening accessory}]]
    set guides [lsort -dictionary [dict keys [dict filter $endpoints script {label location} {expr {[lindex $location 0] in $mounts}}]]]
    set bondChoices [dict merge {None {}} [mechanicalChoices $w {accessory}]]
    set defaults [dict create name {} definition [lindex [dict keys $available] 0] a [lindex $choices 0] b [lindex $choices 1] \
        length_mode variable bond_a None bond_b None guide {Choose a guide}]
    set previous {}
    if {$id ne {}} {
        set item [assemblyObject $w $id]
        set previous [dict get $item route]
        dict set defaults name [dict get $item label]
        dict set defaults definition [dict get [assemblyResource $w [dict get $item resource]] dataset_id]
        dict for {label pin} $endpoints {
            foreach end {a b} {
                if {$pin eq [list [dict get $previous ${end}_object] [dict get $previous ${end}_terminal]]} {
                    dict set defaults $end $label
                }
            }
        }
        dict set defaults net [::GX::CircuitAssembly::get $previous net]
        dict set defaults bundle [::GX::CircuitAssembly::get $previous bundle]
        dict set defaults via [join [lmap point [routeWaypoints $previous] {
            if {[dict exists $point xyz]} {
                join [dict get $point xyz] {, }
            } else {
                set location [list [dict get $point object] [dict get $point terminal]]
                set index [lsearch -exact [dict values $endpoints] $location]
                set label [expr {$index<0?"[lindex $location 0]/[lindex $location 1]":[lindex [dict keys $endpoints] $index]}]
                set offset [::GX::CircuitAssembly::get $point offset]
                if {$offset ne {}} {append label " | [join $offset {, }]"}
                set value "@$label"
            }
        }] {; }]
        foreach field [concat length_mode [dict keys $routeEngineering]] {
            if {[dict exists $previous $field]} {dict set defaults $field [dict get $previous $field]}
        }
        foreach end {a b} {
            set entries {}
            foreach mapping [::GX::CircuitAssembly::get $previous ${end}_contacts] {
                set location [list [dict get $mapping object] [dict get $mapping terminal]]
                dict for {label pin} $endpoints {
                    if {$pin eq $location} {lappend entries "[dict get $mapping contact]=$label";break}
                }
            }
            dict set defaults ${end}_contacts [join $entries {; }]
            set index [lsearch -exact [dict values $bondChoices] [::GX::CircuitAssembly::get $previous bond_$end]]
            if {$index>=0} {dict set defaults bond_$end [lindex [dict keys $bondChoices] $index]}
        }
    }
    set fields [dict create \
        name [dict create type string label {Route name} required 1] \
        definition [dict create type choice label {Cable Dataset} values [dict keys $available]] \
        a [dict create type choice label {End A connection point} values $choices] \
        b [dict create type choice label {End B connection point} values $choices] \
        a_contacts [dict create type string label {Other end A contacts, e.g. 2=3}] \
        b_contacts [dict create type string label {Other end B contacts, e.g. 2=3}] \
        via [dict create type string label {Waypoints X,Y,Z (mm), or @guide, separate with ;}] \
        net [dict create type string label {Electrical net, optional}] \
        bundle [dict create type string label {Harness name, optional}]]
    if {[llength $guides]} {dict set fields guide [dict create type choice label {Append opening or support guide} values [linsert $guides 0 {Choose a guide}]]}
    dict set fields length_mode [dict create type choice label {Cable length mode} values {variable fixed} section mechanics]
    dict for {key label} $routeEngineering {dict set fields $key [dict create type number label $label section mechanics allow_inherit 1]}
    foreach end {a b} {
        dict set fields bond_$end [dict create type choice label "Shield bond at end [string toupper $end]" values [dict keys $bondChoices] section electrical]
    }
    dict for {key descriptor} $fields {
        if {![dict exists $descriptor section]} {dict set fields $key section routing}
    }
    set dialog $w.routeEdit
    if {[winfo exists $dialog]} {raise $dialog;return}
    ::GX::uiFieldFormCreate $dialog {Cable route} $fields $defaults \
        [list ::GX::AssemblyWorkbench::saveRoute $w [dict get $record generation] $id $previous $endpoints $available $bondChoices] $w \
        [dict create routing Routing mechanics {Length and mechanics} electrical {Shield bonding}]
    set wheelFields {definition a b length_mode bond_a bond_b}
    if {[llength $guides]} {
        lappend wheelFields guide
        set selector [dict get [::GX::uiFieldFormField $dialog guide] widget].entry
        bind $selector <<ComboboxSelected>> [list ::GX::AssemblyWorkbench::appendRouteGuide $dialog]
    }
    foreach field $wheelFields {
        set control [dict get [::GX::uiFieldFormField $dialog $field] widget].entry
        foreach {event delta} {<MouseWheel> %D <Button-4> 1 <Button-5> -1} {
            bind $control $event [format {%s yview scroll [expr {%s>0 ? -3 : 3}] units; break} \
                [list $dialog.viewport] $delta]
        }
    }
    wm geometry $dialog 815x545
}
proc ::GX::AssemblyWorkbench::appendRouteGuide {dialog} {
    set guide [::GX::uiFieldFormValue $dialog guide]
    if {$guide eq {Choose a guide}} return
    set via [::GX::uiFieldFormValue $dialog via]
    if {[string trim $via] eq {}} {set prefix {}} else {set prefix "$via; "}
    ::GX::uiFieldFormValue $dialog via "${prefix}@$guide"
    ::GX::uiFieldFormValue $dialog guide {Choose a guide}
}
proc ::GX::AssemblyWorkbench::routeWaypoints {route} {
    if {[dict exists $route waypoints]} {return [dict get $route waypoints]}
    return [lmap xyz [::GX::CircuitAssembly::get $route via] {dict create xyz $xyz}]
}
proc ::GX::AssemblyWorkbench::waypointTriplet {value} {
    set xyz [lmap axis [split $value ,] {string trim $axis}]
    if {[llength $xyz]!=3} {error {Enter three coordinates X,Y,Z in millimetres.}}
    return $xyz
}
proc ::GX::AssemblyWorkbench::saveRoute {w generation id previous endpoints available bondChoices values} {
    variable windows
    variable routeEngineering
    if {![exists $w]||$generation!=[dict get $windows $w generation]} {error {Assembly changed. Reopen the routing form.}}
    set definition [dict get $values definition]
    set current [lindex [::GX::CircuitAssembly::discover [list $definition]] 0]
    if {$current eq {}||[dict get $current sha256] ne [dict get $available $definition sha256]} {error {Cable Dataset changed. Reopen the routing form.}}
    set graph [dict get $windows $w graph]
    set resId {}
    foreach ref [dict get $graph resources] {
        if {[::GX::CircuitAssembly::get $ref dataset_id] ne $definition} continue
        if {[dict get $ref sha256] ne [dict get $current sha256]} {
            error {Accept the current Cable Dataset revision in Resources before changing this route.}
        }
        set resId [dict get $ref id]
        break
    }
    set json [dict get $windows $w json]
    if {$resId eq {}} {
        set json [::GX::CircuitAssembly::edit $json [dict create operation add_resource resource $current]]
        foreach ref [dict get [::GX::CircuitAssembly::decode $json] resources] {
            if {[::GX::CircuitAssembly::get $ref dataset_id] eq $definition} {set resId [dict get $ref id];break}
        }
    }
    if {[dict get $values a] eq [dict get $values b]} {error {Choose two different connection points.}}
    set route [dict create waypoints {}]
    foreach end {a b} {
        lassign [dict get $endpoints [dict get $values $end]] object terminal
        dict set route ${end}_object $object
        dict set route ${end}_terminal $terminal
        if {[dict exists $previous ${end}_offset]&&$object eq [dict get $previous ${end}_object]&&$terminal eq [dict get $previous ${end}_terminal]} {
            dict set route ${end}_offset [dict get $previous ${end}_offset]
        }
        foreach pair [split [::GX::CircuitAssembly::get $values ${end}_contacts] {;}] {
            if {[string trim $pair] eq {}} continue
            if {![regexp {^\s*([1-9][0-9]*)\s*=\s*(.+?)\s*$} $pair -> number target]} {
                error {Enter additional contacts as cable pin=terminal. Separate assignments with a semicolon.}
            }
            if {[dict exists $endpoints $target]} {
                lassign [dict get $endpoints $target] targetObject targetTerminal
            } else {
                set targetObject $object
                set targetTerminal $target
                if {[list $object $target] ni [dict values $endpoints]} {error "Unknown connection point $target"}
            }
            dict lappend route ${end}_contacts [dict create contact $number object $targetObject terminal $targetTerminal]
        }
    }
    foreach point [split [::GX::CircuitAssembly::get $values via] {;}] {
        set point [string trim $point]
        if {$point eq {}} continue
        if {[string index $point 0] eq {@}} {
            lassign [split [string range $point 1 end] |] label offset
            set label [string trim $label]
            if {![dict exists $endpoints $label]} {error "Unknown guide $label"}
            lassign [dict get $endpoints $label] object terminal
            set waypoint [dict create object $object terminal $terminal]
            if {[string trim $offset] ne {}} {dict set waypoint offset [waypointTriplet $offset]}
        } else {
            set waypoint [dict create xyz [waypointTriplet $point]]
        }
        dict lappend route waypoints $waypoint
    }
    foreach field {net bundle} {dict set route $field [::GX::CircuitAssembly::get $values $field]}
    dict set route length_mode [dict get $values length_mode]
    foreach key [dict keys $routeEngineering] {
        set value [::GX::CircuitAssembly::get $values $key]
        if {$value ne {}} {dict set route $key $value}
    }
    foreach end {a b} {
        set bond [dict get $bondChoices [dict get $values bond_$end]]
        if {$bond ne {}} {dict set route bond_$end $bond}
    }
    set edit [dict create operation cable_route id $id resource_id $resId label [dict get $values name] route $route]
    if {$id eq {}} {dict set edit instance_key cable-[clock clicks]}
    setGraph $w [::GX::CircuitAssembly::edit $json $edit] 1
}
