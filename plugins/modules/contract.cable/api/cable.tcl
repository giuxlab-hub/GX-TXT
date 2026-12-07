# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::Cable {
    variable root [file dirname [file dirname [info script]]]
}
proc ::GX::Cable::apiInfo {} {
    return [dict create api_id CABLE_API_v1 contract electronics.cable schema gxtxt.cable.v1 \
        operations {catalog installConnector normalize read save sample} coordinate_unit mm]
}
proc ::GX::Cable::contents {path} {
    set fd [open $path r]
    try {fconfigure $fd -encoding utf-8;return [::read $fd]} finally {close $fd}
}
proc ::GX::Cable::decode {json} {::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $json]}
proc ::GX::Cable::connectorDirectory {} {
    file join [file dirname [::GX::configurationPath]] cable-connectors
}
proc ::GX::Cable::catalogNode {} {
    variable root
    set node [::GX::nativeWorkspaceJsonDecode [contents [file join $root catalog.json]]]
    set rootNode [lindex $node 1]
    set connectors [lindex [dict get $rootNode connectors] 1]
    foreach source [lsort [glob -nocomplain -directory [connectorDirectory] *.json]] {
        set id [file rootname [file tail $source]]
        if {[dict exists $connectors $id] || [file size $source]>65536} continue
        if {[catch {::GX::nativeWorkspaceJsonDecode [contents $source]} entry]} continue
        if {[catch {validateConnector [::GX::nativeWorkspaceDecode $entry]} key] || $key ne $id} continue
        dict set connectors $id $entry
    }
    dict set rootNode connectors [list object $connectors]
    return [list object $rootNode]
}
proc ::GX::Cable::catalog {} {
    ::GX::nativeWorkspaceDecode [catalogNode]
}
proc ::GX::Cable::validateConnector {entry} {
    foreach key {id label family source interface contacts geometry} {
        if {![dict exists $entry $key] || [dict get $entry $key] eq {}} {error "Connector requires $key"}
    }
    set id [dict get $entry id]
    if {![regexp {^[a-z][a-z0-9-]{0,62}$} $id] || $id eq {bare}} {error {Use a unique lower-case connector identifier.}}
    if {[dict get $entry interface] ni {wire idc coax}} {error {Connector interface must be wire, idc or coax.}}
    if {![string is entier -strict [dict get $entry contacts]] || [dict get $entry contacts]<1 || [dict get $entry contacts]>128} {
        error {The connector must have 1–128 contacts.}
    }
    set mesh [dict get $entry geometry]
    set shape [dict get $mesh shape]
    if {$shape in {plug jack coax_plug}} {
        set dimensions {length_mm diameter_mm pin_diameter_mm}
    } elseif {$shape in {blade block eyelet}} {
        set dimensions {length_mm width_mm height_mm}
    } else {error {Unsupported connector geometry.}}
    foreach field $dimensions {
        set value [dict get $mesh $field]
        set limit [expr {$field in {length_mm width_mm} ? 150 : 100}]
        if {![string is double -strict $value] || !($value>=.1 && $value<=$limit)} {error "Invalid connector dimension $field"}
    }
    return $id
}
proc ::GX::Cable::installConnector {source} {
    if {[file size $source]>65536} {error {Connector definition exceeds 64 KiB.}}
    set json [contents $source]
    set id [validateConnector [decode $json]]
    if {[dict exists [catalog] connectors $id]} {error "Connector $id is already present in the library."}
    set directory [connectorDirectory]
    file mkdir $directory
    set fd [file tempfile tmp [file join $directory connector-XXXXXX]]
    try {
        try {
            fconfigure $fd -encoding utf-8
            puts -nonewline $fd $json
        } finally {close $fd}
        file rename -- $tmp [file join $directory $id.json]
    } finally {file delete -- $tmp}
    return $id
}
proc ::GX::Cable::invoke {operation json output} {
    variable root
    set fd [file tempfile tmp]
    set catalogFile [file tempfile catalogPath]
    try {
        try {
            fconfigure $fd -encoding utf-8 -translation lf
            puts -nonewline $fd $json
        } finally {close $fd}
        try {
            fconfigure $catalogFile -encoding utf-8 -translation lf
            puts -nonewline $catalogFile [::GX::nativeWorkspaceJsonEncode [catalogNode]]
        } finally {close $catalogFile}
        exec -- [file join $root runtime cable-worker] $operation $catalogPath $tmp $output
    } finally {catch {close $catalogFile};file delete -- $tmp $catalogPath}
}
proc ::GX::Cable::typed {fields} {
    set nodes {}
    dict for {key value} $fields {
        set kind [expr {$key in {nominal_length_mm bend_radius_mm conductor_count pitch_mm impedance_ohm area_mm2} ? {real} : {text}}]
        dict set nodes $key [::GX::nativeWorkspaceEncode $kind $value]
    }
    return [list object $nodes]
}
proc ::GX::Cable::normalize {fields {previous {}} {overrides {}}} {
    set request [lindex [typed $fields] 1]
    if {$previous ne {}} {
        set old [lindex [::GX::nativeWorkspaceJsonDecode $previous] 1]
        set model [::GX::nativeWorkspaceDecode [dict get $old type]]
        if {$model eq [dict get $fields type]} {
            foreach key {specification connectors materials catalog_version} {
                if {[dict exists $old $key]} {dict set request $key [dict get $old $key]}
            }
        }
    }
    if {[dict get $fields type] eq {custom}} {
        set spec [dict create id {text custom} label {text {Custom cable}} source {text {User-entered values}}]
        if {[dict exists $request specification]} {set spec [lindex [dict get $request specification] 1]}
        foreach key {construction conductor_count pitch_mm impedance_ohm area_mm2 core insulation jacket shield series} {
            if {[dict exists $request $key]} {dict set spec $key [dict get $request $key]}
        }
        dict set request specification [list object $spec]
    }
    if {$overrides ne {}} {
        if {[dict exists $request specification]} {
            set spec [lindex [dict get $request specification] 1]
        } else {
            variable root
            set raw [lindex [::GX::nativeWorkspaceJsonDecode [contents [file join $root catalog.json]]] 1]
            set spec [lindex [dict get [lindex [dict get $raw cables] 1] [dict get $fields type]] 1]
        }
        dict for {key value} $overrides {
            if {$key ni {outside_mm dc_ohm_per_m capacitance_pf_per_m inductance_nh_per_m rated_voltage_v
                relative_permeability minimum_temperature_c maximum_temperature_c jacket_thickness_mm twist_pitch_mm
                sheath_modulus_mpa sheath_area_mm2 insulation_modulus_mpa insulation_area_mm2 bending_n_mm2 max_moment_nmm max_bend_strain max_pull_strain}} {
                error "Unsupported cable property $key"
            }
            dict set spec $key [::GX::nativeWorkspaceEncode real $value]
        }
        dict set spec override_provenance [list text {User-entered values}]
        dict set request specification [list object $spec]
    }
    set fd [file tempfile path];close $fd
    try {
        invoke normalize [::GX::nativeWorkspaceJsonEncode [list object $request]] $path
        return [contents $path]
    } finally {file delete -- $path}
}
proc ::GX::Cable::read {id} {
    set payload [::GX::sessionInspectionDatasetPayload $id]
    if {[dict get $payload contract] ne {electronics.cable} || [dict get $payload format] ne {json}} {
        error {Select a Cable Dataset.}
    }
    set json [contents [dict get $payload path]]
    set model [decode $json]
    if {[dict get $model schema] ne {gxtxt.cable.v1} || [dict get $model id] ne $id} {
        error {Invalid Cable Dataset identity.}
    }
    return [dict create json $json model $model sha256 [dict get $payload sha256]]
}
proc ::GX::Cable::save {fields {expected {}} {overrides {}}} {
    set id [dict get $fields id]
    set previous {}
    if {$expected ne {}} {
        set current [read $id]
        if {[dict get $current sha256] ne $expected} {error {Cable Dataset has changed. Open the current revision.}}
        set previous [dict get $current json]
    }
    set json [normalize $fields $previous $overrides]
    if {$previous eq $json} {return [dict create dataset_id $id sha256 $expected]}
    set fd [file tempfile path]
    try {
        try {
            fconfigure $fd -encoding utf-8 -translation lf
            puts -nonewline $fd $json
        } finally {close $fd}
        set request [dict create dataset_id $id contract electronics.cable format json source_file $path \
            storage_kind text media_type application/json producer_version 1.0.0 source {Cable Viewer} \
            structured_metadata [dict create cable.label [dict get $fields label] cable.type [dict get $fields type]]]
        if {$expected ne {}} {dict set request replace_owned 1;dict set request expected_sha256 $expected}
        return [::GX::datasetFilePublicationPublish [::GX::sessionInspectionCurrentSession] contract.cable $request]
    } finally {file delete -- $path}
}
proc ::GX::Cable::sample {json} {
    variable root
    set session [::GX::sessionInspectionCurrentSession]
    set key [::GX::_datasetPreviewDerivedDigest $session [list $json [::GX::sha256File [file join $root runtime cable-worker]]]]
    set directory [file join $session cache cable_model $key]
    file mkdir $directory
    set artifact sample.vtp
    set path [file join $directory $artifact]
    if {![file isfile $path]} {invoke sample $json $path}
    set color [dict get [decode $json] color]
    scan $color #%2x%2x%2x r g b
    set values [join [lmap n [list $r $g $b] {expr {$n/255.}}] {;}]
    return [dict create directory $directory layer [dict create id cable_sample artifact $artifact format vtp \
        sha256 [::GX::sha256File $path] color $values color_array ComponentColor opacity 1]]
}
