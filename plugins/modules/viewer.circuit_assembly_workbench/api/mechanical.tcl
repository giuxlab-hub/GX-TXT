# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::AssemblyWorkbench {
    variable mechanicalAxes {
        XY {1 0 0 0 0 1 0 0 0 0 1 0}
        XZ {1 0 0 0 0 0 1 0 0 -1 0 0}
        YZ {0 1 0 0 0 0 1 0 1 0 0 0}
    }
}
proc ::GX::AssemblyWorkbench::mechanicalRows {w} {
    variable windows
    set state [dict get $windows $w]
    set labels [dict get $state labels]
    set scene [::GX::CircuitAssembly::get $state scene]
    set profiles [::GX::CircuitAssembly::get $scene mechanical_items]
    set items {}
    foreach object [dict get $state graph objects] {
        if {![dict exists $object mechanical]} continue
        set id [dict get $object id]
        set props [dict get $object mechanical]
        set kind [dict get $object kind]
        set size {}
        if {$kind eq {panel}} {
            set size "[dict get $props width_mm] × [dict get $props height_mm] × [dict get $props thickness_mm] mm"
        } elseif {$kind eq {opening}} {
            set size "[dict get $props width_mm] × [dict get $props height_mm] mm · [dict get $props shape]"
        } elseif {[dict exists $profiles $id profile label]} {
            set size [dict get $profiles $id profile label]
        }
        set material [::GX::CircuitAssembly::get $props material]
        if {[dict exists $profiles $id material label]} {set material [dict get $profiles $id material label]}
        lappend items [list $id [list [dict get $object label] [string totitle $kind] \
            [::GX::CircuitAssembly::get $labels [dict get $object parent]] $size $material]]
    }
    rows $w mechanical $items
    set problems {}
    set number 0
    foreach contact [::GX::CircuitAssembly::get $scene interferences] {
        set a [dict get $contact first]
        set b [dict get $contact second]
        set gap [::GX::CircuitAssembly::get $contact clearance_mm]
        if {$gap ne {}} {set gap [format %.3f $gap]}
        lappend problems [list hit[incr number] [list [dict get $labels $a] [dict get $labels $b] \
            [string map {- { }} [dict get $contact method]] $gap]]
    }
    rows $w interferences $problems
    if {[dict exists $scene interferences]} {
        set unchecked [llength [::GX::CircuitAssembly::get $scene unchecked_geometry]]
        set summary "[llength $problems] interference candidates"
        if {$unchecked} {append summary " · $unchecked linked CAD layers outside the check"}
        [widget $w interference_summary] configure -text $summary
    }
}
proc ::GX::AssemblyWorkbench::mechanicalChoices {w kinds} {
    variable windows
    set map {}
    foreach o [dict get $windows $w graph objects] {
        if {[dict get $o kind] ni $kinds} continue
        set text [dict get $o label]
        set id [dict get $o id]
        if {[dict exists $map $text]} {append text " · [string range $id end-5 end]"}
        dict set map $text $id
    }
    return $map
}
proc ::GX::AssemblyWorkbench::mechanicalForm {w kind {id {}}} {
    variable windows
    variable mechanicalAxes
    set dialog $w.mechanicalEdit
    if {[winfo exists $dialog]} {raise $dialog;return}
    set catalog [::GX::CircuitAssembly::mechanicalCatalog]
    set parentMap {}
    set definitions {}
    set sourceMap {{Choose if replacing imported geometry} {}}
    set original {}
    set defaults {}
    if {$id ne {}} {
        set original [assemblyObject $w $id]
        set kind [dict get $original kind]
        set defaults [dict merge [dict get $original mechanical] [dict create name [dict get $original label]]]
    }
    set fields [dict create name [dict create type string label Name required 1]]
    set dimensionFields {}
    switch -- $kind {
        panel {
            set defaults [dict merge {name Panel width_mm 120 height_mm 65 thickness_mm 1.6 material steel axis XZ x_mm 0 y_mm 0 z_mm 0} $defaults]
            if {[dict exists $original transform_mm]} {
                lassign [lrange [dict get $original transform_mm] 12 14] x y z
                set defaults [dict merge $defaults [dict create axis Current x_mm $x y_mm $y z_mm $z]]
            }
            set dimensionFields {width_mm {Panel width (mm)} height_mm {Panel height (mm)} thickness_mm {Thickness (mm)}
                x_mm {Assembly origin X (mm)} y_mm {Assembly origin Y (mm)} z_mm {Assembly origin Z (mm)}}
            dict set fields axis [dict create type choice label {Panel plane} values [expr {$original eq {}?{XY XZ YZ}:{Current XY XZ YZ}}]]
            if {$original eq {}} {
                foreach r [dict get $windows $w graph resources] {
                    if {[dict get $r role] eq {enclosure}} {dict set sourceMap [dict get $r label] [dict get $r id]}
                }
                dict set fields source [dict create type choice label {Source enclosure panel, optional} values [dict keys $sourceMap]]
                dict set defaults source [lindex [dict keys $sourceMap] 0]
            }
        }
        opening {
            set parentMap [mechanicalChoices $w {panel}]
            if {![dict size $parentMap]} {error {Add an editable panel first.}}
            set defaults [dict merge {name {Cable opening} shape round x_mm 30 y_mm 25 width_mm 14 height_mm 14 angle_deg 0} $defaults]
            dict set fields shape [dict create type choice label Shape values {round rectangle slot}]
            set dimensionFields {x_mm {Center X on panel (mm)} y_mm {Center Y on panel (mm)}
                width_mm {Diameter or width (mm)} height_mm {Height for rectangle or slot (mm)} angle_deg {Rotation on panel (degrees)}}
        }
        accessory {
            set parentMap [dict merge {{Assembly coordinates} {}} [mechanicalChoices $w {panel opening board external_component enclosure component}]]
            set profileMap {}
            dict for {key profile} [dict get $catalog accessories] {dict set profileMap [dict get $profile label] $key}
            set defaults [dict merge {name {Cable accessory} profile grommet-10 material Default x_mm 0 y_mm 0 z_mm 0 angle_deg 0} $defaults]
            set originalResource [::GX::CircuitAssembly::get $original resource]
            set selected {}
            foreach stored [dict get $windows $w graph resources] {
                if {[dict get $stored id] eq $originalResource} {set selected [dict get $stored dataset_id];break}
            }
            foreach row [::GX::CircuitAssembly::discover] {
                if {[dict get $row contract] ni {mechanical.component electronics.heatsink} || ![dict exists $row path]} continue
                set dataset [dict get $row dataset_id]
                dict set definitions "Dataset · $dataset" $row
                dict set profileMap "Dataset · $dataset" $dataset
            }
            if {$selected ne {} && ![dict exists $definitions "Dataset · $selected"]} {
                dict set definitions "Dataset · $selected" [dict create dataset_id $selected]
                dict set profileMap "Dataset · $selected" $selected
            }
            set index [lsearch -exact [dict values $profileMap] [dict get $defaults profile]]
            dict set defaults profile [expr {$selected ne {} ? "Dataset · $selected" : [lindex [dict keys $profileMap] $index]}]
            dict set fields profile [dict create type choice label {Mechanical Component or Heatsink Dataset} values [dict keys $profileMap]]
            set dimensionFields {x_mm {Mount offset X (mm)} y_mm {Mount offset Y (mm)} z_mm {Mount offset Z (mm)}
                angle_deg {Rotation about mount (degrees)}}
            foreach {name label} {tilt_x_deg {Tilt X (degrees)} tilt_y_deg {Tilt Y (degrees)}
                                  contact_resistance_k_w {Thermal interface resistance (K/W)}} {
                dict set fields $name [dict create type number label $label allow_inherit 1]
            }
            dict set fields contact_surface [dict create type string label {Heatsink contact surface ID}]
            dict set fields interface_material [dict create type string label {Thermal interface material}]
        }
        default {error {Select a panel, opening or accessory.}}
    }
    if {$parentMap ne {}} {
        set parent [::GX::CircuitAssembly::get $original parent]
        if {$original eq {}} {
            set candidate [lindex [[table $w mechanical] selection] 0]
            if {$candidate in [dict values $parentMap]} {set parent $candidate}
        }
        set index [lsearch -exact [dict values $parentMap] $parent]
        dict set defaults parent [lindex [dict keys $parentMap] [expr {max(0,$index)}]]
        dict set fields parent [dict create type choice label {Mount on} values [dict keys $parentMap]]
    }
    foreach {key label} $dimensionFields {dict set fields $key [dict create type number label $label required 1]}
    if {$kind ne {opening}} {
        set materials [dict keys [dict get $catalog materials]]
        if {$kind eq {accessory}} {set materials [linsert $materials 0 Default]}
        dict set fields material [dict create type choice label Material values $materials]
        dict set fields conductivity_s_m [dict create type number label {Conductivity override (S/m)} allow_inherit 1]
        dict set fields relative_permeability [dict create type number label {Relative permeability override} allow_inherit 1]
    }
    if {$kind ne {accessory}} {set profileMap {}}
    ::GX::uiFieldFormCreate $dialog "[string totitle $kind] properties" $fields $defaults \
        [list ::GX::AssemblyWorkbench::saveMechanical $w [dict get $windows $w generation] $kind $id $parentMap $sourceMap $profileMap $definitions] $w
    wm geometry $dialog [format {620x%d} [expr {min(740,[winfo screenheight $w]-95)}]]
}
proc ::GX::AssemblyWorkbench::saveMechanical {w generation kind id parents sources profiles definitions data} {
    variable windows
    variable mechanicalAxes
    if {![exists $w]||$generation!=[dict get $windows $w generation]} {error {Assembly changed. Reopen the properties.}}
    set key mechanical-[clock clicks]
    set operation [dict create operation mechanical id $id kind $kind instance_key $key label [dict get $data name]]
    set props [dict remove $data name parent source axis]
    if {$parents ne {}} {dict set operation parent [dict get $parents [dict get $data parent]]}
    if {$kind eq {panel}} {
        set axis [dict get $data axis]
        set basis [expr {$axis eq {Current} ? [lrange [dict get [assemblyObject $w $id] transform_mm] 0 11] : [dict get $mechanicalAxes $axis]}]
        dict set operation transform_mm [list {*}$basis [dict get $data x_mm] [dict get $data y_mm] [dict get $data z_mm] 1]
        set props [dict remove $props x_mm y_mm z_mm]
    }
    if {$kind eq {opening}&&[dict get $data shape] eq {round}} {dict set props height_mm [dict get $props width_mm]}
    set json [dict get $windows $w json]
    set geometryId {}
    if {$kind eq {accessory}} {
        set choice [dict get $data profile]
        if {[dict exists $definitions $choice]} {
            set definition [dict get $definitions $choice]
            lassign [mechanicalResource $w $json $definition] json resourceId
            dict set operation resource_id $resourceId
            dict set props profile {}
            if {[::GX::CircuitAssembly::get $definition contract] eq {electronics.heatsink}} {
                ::GX::modulePublicApiActivate contract.heatsink_workbench HEATSINK_DATASET_API_v1
                set sink [dict get [::GX::Heatsink::read [dict get $definition dataset_id]] record fields heatsink]
                set surface [string trim [::GX::CircuitAssembly::get $props contact_surface]]
                if {$surface ne {}} {
                    set known [lmap row [dict get $sink mounting surfaces] {dict get $row id}]
                    if {$surface ni $known} {error "Choose a contact surface ID listed in the heatsink properties: [join $known {, }]."}
                    dict set props contact_surface $surface
                }
                if {[dict get $sink geometry kind] eq {dataset}} {
                    set pin [dict get $sink geometry reference]
                    ::GX::Heatsink::geometrySource $pin
                    set source [lindex [::GX::CircuitAssembly::discover [list [dict get $pin dataset_id]]] 0]
                    lassign [mechanicalResource $w $json $source] json geometryId
                }
            }
        } else {
            dict set props profile [dict get $profiles $choice]
        }
    }
    foreach field {material conductivity_s_m relative_permeability tilt_x_deg tilt_y_deg
                   contact_surface interface_material contact_resistance_k_w} {
        if {[::GX::CircuitAssembly::get $props $field] in {{} Default}} {dict unset props $field}
    }
    dict set operation mechanical $props
    set json [::GX::CircuitAssembly::edit $json $operation]
    if {$geometryId ne {}} {
        set mount $id
        if {$mount eq {}} {
            foreach object [dict get [::GX::CircuitAssembly::decode $json] objects] {
                if {[dict get $object entity] eq $key} {set mount [dict get $object id];break}
            }
        }
        set json [::GX::CircuitAssembly::edit $json [dict create operation associate kind uses_geometry from $mount             targets [list $geometryId] evidence {Geometry revision pinned by the heatsink definition.}]]
    }
    set source [::GX::CircuitAssembly::get $sources [::GX::CircuitAssembly::get $data source]]
    if {$source ne {}} {
        foreach object [dict get [::GX::CircuitAssembly::decode $json] objects] {
            if {[dict get $object entity] ne $key} continue
            set json [::GX::CircuitAssembly::edit $json [dict create operation associate kind replaces_geometry from [dict get $object id] \
                targets [list $source] evidence {Editable mechanical panel replaces imported display geometry. Original source retained.}]]
            break
        }
    }
    setGraph $w $json 1
}
proc ::GX::AssemblyWorkbench::mechanicalResource {w json definition} {
    variable windows
    set dataset [dict get $definition dataset_id]
    set current [lindex [::GX::CircuitAssembly::discover [list $dataset]] 0]
    if {$current eq {} || ![dict exists $definition sha256] ||
        [dict get $current sha256] ne [dict get $definition sha256]} {
        error {The selected Dataset changed or is unavailable. Reopen this form.}
    }
    foreach ref [dict get [::GX::CircuitAssembly::decode $json] resources] {
        if {[dict get $ref kind] ne {dataset} || [dict get $ref dataset_id] ne $dataset} continue
        if {[dict get $ref sha256] ne [dict get $current sha256]} {
            error {Accept the current Dataset revision in Resources before changing this mount.}
        }
        return [list $json [dict get $ref id]]
    }
    set json [::GX::CircuitAssembly::edit $json [dict create operation add_resource resource $current]]
    foreach ref [dict get [::GX::CircuitAssembly::decode $json] resources] {
        if {[dict get $ref kind] eq {dataset} && [dict get $ref dataset_id] eq $dataset} {
            return [list $json [dict get $ref id]]
        }
    }
    error {The assembly did not retain the mechanical definition.}
}
proc ::GX::AssemblyWorkbench::mechanicalAction {w action} {
    if {![exists $w]} return
    if {[catch {
        set selected [lindex [[table $w mechanical] selection] 0]
        switch -- $action {
            add_panel {mechanicalForm $w panel}
            add_opening {mechanicalForm $w opening}
            add_accessory {mechanicalForm $w accessory}
            edit_mechanical {
                if {$selected eq {}} {error {Select a mechanical instance.}}
                mechanicalForm $w {} $selected
            }
            remove_mechanical {
                if {$selected eq {}} {error {Select a mechanical instance.}}
                if {[tk_messageBox -parent $w -type yesno -icon question -message {Remove this mechanical instance?}] eq {yes}} {
                    applyEdit $w [dict create operation remove_mechanical id $selected]
                }
            }
        }
    } reason]} {status $w $reason}
}
