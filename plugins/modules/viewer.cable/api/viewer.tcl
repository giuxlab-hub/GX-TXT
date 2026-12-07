# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::CableViewer {
    variable root [file dirname [file dirname [info script]]]
    variable windows {}
    variable serial 0
    variable editableProperties {outside_mm dc_ohm_per_m inductance_nh_per_m capacitance_pf_per_m rated_voltage_v
        relative_permeability minimum_temperature_c maximum_temperature_c jacket_thickness_mm twist_pitch_mm
        sheath_modulus_mpa sheath_area_mm2 insulation_modulus_mpa insulation_area_mm2 bending_n_mm2 max_moment_nmm max_bend_strain max_pull_strain}
}
proc ::GX::CableViewer::widget {w id} {dict get $::GX::ViewerGui::instances $w widgets $id}
proc ::GX::CableViewer::note {w message} {[widget $w footer_text] configure -text $message}
proc ::GX::CableViewer::valid {w} {
    variable windows
    expr {[dict exists $windows $w]&&[winfo exists $w]&&[dict get $windows $w token] eq [::GX::interactiveDocumentSessionToken]}
}
proc ::GX::CableViewer::open {operation scene} {
    variable windows
    variable serial
    variable root
    ::GX::modulePublicApiActivate contract.cable CABLE_API_v1
    set w .gxCable[incr serial]
    set design [::GX::viewerGuiDesignRead [file join $root source design.gxtxt-viewer]]
    set handlers {}
    foreach action [dict keys [dict get $design handlers]] {dict set handlers $action ::GX::CableViewer::action}
    ::GX::viewerGuiDesignCompose $design $w viewer.cable cable runtime $handlers
    dict set windows $w [dict create token [::GX::interactiveDocumentSessionToken] record {}]
    bind $w <Destroy> +[list ::GX::CableViewer::destroyed $w %W]
    wm minsize $w 680 440
    libraryRows $w
    set context [::GX::datasetPublicationV2DictDefault $scene open_context {}]
    set id [::GX::datasetPublicationV2DictDefault $context dataset_id {}]
    if {$id eq {}&&[dict exists $context dataset_reference dataset_id]} {set id [dict get $context dataset_reference dataset_id]}
    if {$id ne {}} {load $w $id} else {
        [widget $w edit] state disabled
        [widget $w preview] state disabled
        note $w {Create a cable from the catalog or open a Cable Dataset.}
    }
    return $w
}
proc ::GX::CableViewer::destroyed {w actual} {
    if {$w eq $actual} {dict unset ::GX::CableViewer::windows $w}
}
proc ::GX::CableViewer::table {w id rows widths} {
    set t [::GX::uiFieldComponentTableWidget [widget $w $id]]
    $t delete [$t children {}]
    dict for {key values} $rows {$t insert {} end -id $key -values $values}
    foreach column [$t cget -columns] width $widths {$t column $column -width $width -stretch [expr {$column eq [lindex [$t cget -columns] end]}]}
}
proc ::GX::CableViewer::libraryRows {w} {
    set catalog [::GX::Cable::catalog]
    set cables {};set connectors {};set materials {}
    dict for {key value} [dict get $catalog cables] {
        dict set cables $key [list [dict get $value family] [dict get $value label] [dict get $value construction] [dict get $value conductor_count] \
            [dict get $value outside_mm] [dict get $value source]]
    }
    dict for {key value} [dict get $catalog connectors] {
        dict set connectors $key [list [dict get $value label] [dict get $value family] [dict get $value contacts] \
            [::GX::datasetPublicationV2DictDefault $value pitch_mm {}] [dict get $value source]]
    }
    dict for {key value} [dict get $catalog materials] {
        dict set materials $key [lmap field {label role color resistivity_ohm_m relative_permittivity relative_permeability provenance} {
            ::GX::datasetPublicationV2DictDefault $value $field {}
        }]
    }
    set ordered {}
    foreach {key row} [lsort -stride 2 -index 1 -dictionary $cables] {dict set ordered $key $row}
    table $w cables $ordered {135 285 105 85 100 380}
    table $w connectors $connectors {275 160 75 90 350}
    table $w materials $materials {220 100 90 130 140 140 460}
}
proc ::GX::CableViewer::load {w id} {
    variable windows
    dict set windows $w record [::GX::Cable::read $id]
    set model [dict get $windows $w record model]
    set spec [dict get $model specification]
    [widget $w cable_title] configure -text [dict get $model label]
    foreach control {edit preview} {[widget $w $control] state !disabled}
    set rows {}
    foreach {key label} {type Definition nominal_length_mm {Nominal length (mm)} bend_radius_mm {Bend radius (mm)} outside_mm {Outside (mm)} color {Jacket color} note Notes} {
        dict set rows $key [list $label [dict get $model $key]]
    }
    dict for {key value} $spec {
        if {$key ni {id label color bend_radius_mm outside_mm}} {dict set rows spec.$key [list [string map {_ { }} $key] $value]}
    }
    foreach section {cross_section electrical magnetic mechanical geometry_model} {
        dict for {key value} [::GX::datasetPublicationV2DictDefault $model $section {}] {
            dict set rows $section.$key [list "[string totitle [string map {_ { }} $section]] · [string map {_ { }} $key]" $value]
        }
    }
    dict for {key value} [dict get $model nominal_totals] {
        if {$key ne {length_mm}} {dict set rows total.$key [list [string map {_ { }} $key] $value]}
    }
    set points {}
    foreach terminal [dict get $model connection_points] {
        set key [dict get $terminal id]
        dict set points $key [list $key [string toupper [dict get $terminal end]] [dict get $terminal conductor] \
            [dict get $terminal contact] [dict get $terminal role]]
    }
    table $w properties $rows {275 700}
    table $w points $points {125 120 140 140 410}
    note $w "Opened $id"
}
proc ::GX::CableViewer::action {w operation} {
    after 0 [list ::GX::CableViewer::apply $w $operation]
}
proc ::GX::CableViewer::apply {w operation} {
    if {![valid $w]} return
    if {[catch {
        switch -- $operation {
            create - edit {form $w $operation}
            open {choose $w}
            preview {preview $w}
            connector_import {
                set path [tk_getOpenFile -parent $w -title {Import connector definition} -filetypes {{{Connector definition} {.json}}}]
                if {$path ne {}} {
                    set id [::GX::Cable::installConnector $path]
                    libraryRows $w
                    note $w "Added connector $id"
                }
            }
        }
    } reason]} {note $w $reason}
}
proc ::GX::CableViewer::choose {w} {
    set ids {}
    dict for {id record} [::GX::_sessionInspectionDatasetRecords [::GX::sessionInspectionCurrentSession]] {
        if {[::GX::datasetPublicationV2DictDefault $record contract {}] eq {electronics.cable}} {lappend ids $id}
    }
    if {![llength $ids]} {note $w {This session has no Cable Datasets.};return}
    set dialog $w.choose
    if {[winfo exists $dialog]} {raise $dialog;return}
    ::GX::uiFieldFormCreate $dialog {Open Cable Dataset} \
        [dict create dataset [dict create type choice label {Cable Dataset} values $ids]] \
        [dict create dataset [lindex $ids 0]] [list ::GX::CableViewer::chooseResult $w] $w
}
proc ::GX::CableViewer::chooseResult {w values} {
    if {![valid $w]} {error {The active session changed.}}
    load $w [dict get $values dataset]
}
proc ::GX::CableViewer::form {w operation} {
    variable windows
    variable editableProperties
    set dialog $w.editor
    if {[winfo exists $dialog]} {raise $dialog;return}
    set catalog [::GX::Cable::catalog]
    set defaults [dict create nominal_length_mm 1000 connector_a bare connector_b bare]
    set originalProperties {}
    set expected {}
    if {$operation eq {edit}} {
        set record [dict get $windows $w record]
        set model [dict get $record model]
        set defaults [dict remove $model specification connectors connection_points nominal_totals]
        set expected [dict get $record sha256]
    }
    update idletasks
    set table [::GX::uiFieldComponentTableWidget [widget $w cables]]
    set pick [lindex [$table selection] 0]
    set choices [linsert [dict keys [dict get $catalog cables]] end custom]
    if {![dict exists $defaults type]} {dict set defaults type [expr {$pick eq {} ? [lindex $choices 0] : $pick}]}
    set fields [dict create]
    if {$operation eq {create}} {
        dict set fields id [dict create type string label {Dataset identifier} required 1 section identity]
        dict set defaults id cable.new
    }
    foreach {key label kind section} {
        label Name string identity
        nominal_length_mm {Nominal length (mm)} number identity
        bend_radius_mm {Bend radius (mm), optional} number identity
        color {Jacket color, optional} string identity
        note Notes string identity
        outside_mm {Outside size (mm)} number engineering
        dc_ohm_per_m {DC resistance (Ω/m)} number engineering
        inductance_nh_per_m {Inductance (nH/m)} number engineering
        capacitance_pf_per_m {Capacitance (pF/m)} number engineering
        rated_voltage_v {Rated voltage (V)} number engineering
        relative_permeability {Relative permeability} number engineering
        minimum_temperature_c {Minimum temperature (°C)} number engineering
        maximum_temperature_c {Maximum temperature (°C)} number engineering
        jacket_thickness_mm {Jacket thickness (mm)} number engineering
        twist_pitch_mm {Twist pitch (mm)} number engineering
        sheath_modulus_mpa {Outer sheath modulus (MPa)} number mechanics
        sheath_area_mm2 {Outer sheath effective section (mm²)} number mechanics
        insulation_modulus_mpa {Insulation modulus (MPa)} number mechanics
        insulation_area_mm2 {Insulation effective section (mm²)} number mechanics
        bending_n_mm2 {Cable bending stiffness EI (N·mm²)} number mechanics
        max_moment_nmm {Maximum bending moment (N·mm)} number mechanics
        max_bend_strain {Maximum bending strain (fraction)} number mechanics
        max_pull_strain {Maximum pulling strain (fraction)} number mechanics
    } {
        set required [expr {$key in {label nominal_length_mm}}]
        set descriptor [dict create type $kind label $label section $section required $required]
        if {$kind eq {number}&&!$required} {dict set descriptor allow_inherit 1}
        dict set fields $key $descriptor
    }
    dict set fields type [dict create type choice label {Catalog cable} values $choices section identity]
    foreach {key label} {connector_a {End A connector} connector_b {End B connector}} {
        dict set fields $key [dict create type choice label $label values [linsert [dict keys [dict get $catalog connectors]] 0 bare] section identity]
    }
    dict set fields construction [dict create type choice label Construction values {wire twisted_pair parallel_pair bundle ribbon coax} section custom]
    foreach {key label} {conductor_count Conductors pitch_mm {Ribbon pitch (mm)} impedance_ohm {Characteristic impedance (Ω)} area_mm2 {Conductor cross-section (mm²)}} {
        dict set fields $key [dict create type number label $label section custom allow_inherit 1]
    }
    foreach {key label} {core Conductor insulation Insulation jacket Jacket shield Shield} {
        dict set fields $key [dict create type choice label $label values [linsert [dict keys [dict get $catalog materials]] 0 {Unspecified}] section custom]
    }
    if {$operation eq {edit}} {
        set spec [dict get $model specification]
        foreach key $editableProperties {
            dict unset defaults $key
            if {[dict exists $spec $key]} {
                dict set defaults $key [dict get $spec $key]
                dict set originalProperties $key [dict get $spec $key]
            }
        }
        foreach key {construction conductor_count pitch_mm impedance_ohm area_mm2 core insulation jacket shield} {
            if {[dict exists $spec $key]} {dict set defaults $key [dict get $spec $key]}
        }
    }
    ::GX::uiFieldFormCreate $dialog {Cable definition} $fields $defaults \
        [list ::GX::CableViewer::save $w $expected [::GX::datasetPublicationV2DictDefault $defaults id {}] $originalProperties] $w \
        [dict create identity Cable engineering {Dimensions and electrical properties} mechanics Mechanics custom {Custom cable construction}]
    wm geometry $dialog 680x730
}
proc ::GX::CableViewer::save {w expected id originalProperties values} {
    variable editableProperties
    if {![valid $w]} {error {The active session changed.}}
    if {$expected ne {}} {dict set values id $id}
    set overrides {}
    foreach key $editableProperties {
        set value [::GX::datasetPublicationV2DictDefault $values $key {}]
        if {$value ne {}&&(![dict exists $originalProperties $key]||$value!=[dict get $originalProperties $key])} {
            dict set overrides $key $value
        }
        dict unset values $key
    }
    foreach key {bend_radius_mm color} {
        if {[::GX::datasetPublicationV2DictDefault $values $key {}] eq {}} {dict unset values $key}
    }
    foreach key {construction conductor_count pitch_mm impedance_ohm area_mm2 core insulation jacket shield} {
        set value [::GX::datasetPublicationV2DictDefault $values $key {}]
        if {[dict get $values type] ne {custom} || $value in {{} Unspecified}} {dict unset values $key}
    }
    set published [::GX::Cable::save $values $expected $overrides]
    load $w [dict get $published dataset_id]
    note $w "Saved [dict get $published dataset_id]"
}
proc ::GX::CableViewer::preview {w} {
    variable windows
    set retained [::GX::Cable::sample [dict get $windows $w record json]]
    set dialog $w.model
    if {[winfo exists $dialog]} {destroy $dialog}
    toplevel $dialog
    wm title $dialog {Cable construction preview}
    wm geometry $dialog 850x620
    bind $dialog <Escape> [list destroy $dialog]
    try {
        set h [::GX::native3DViewportCreate $dialog.viewport [dict create optical_zoom 1]]
        pack $dialog.viewport -fill both -expand 1
        ::GX::native3DViewportSubscribe $h ready ::GX::CableViewer::fit
        ::GX::native3DViewportBind $h [dict create kind retained_layers directory [dict get $retained directory] \
            layers [list [dict get $retained layer]] caption {Construction sample (mm). Assembly routes are displayed in Circuit Assembly.}]
    } on error {error options} {destroy $dialog;return -options $options $error}
}
proc ::GX::CableViewer::fit {h event detail} {::GX::native3DViewportCommand $h preset home}
::GX::viewerBackendRegister cable_viewer ::GX::CableViewer::open
