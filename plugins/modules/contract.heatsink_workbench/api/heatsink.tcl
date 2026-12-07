# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::Heatsink {
    variable root [file normalize [file join [file dirname [info script]] ..]]
}

proc ::GX::Heatsink::get {row key {default {}}} {::GX::datasetPublicationV2DictDefault $row $key $default}
proc ::GX::Heatsink::decode {json} {::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $json]}
proc ::GX::Heatsink::tool {action json args} {
    variable root
    exec -- [::GX::runtimeToolRequired python] -I -B [file join $root api contract_tool.py] $action {*}$args << $json
}
proc ::GX::Heatsink::validate {json} {tool validate $json}
proc ::GX::Heatsink::readFile {path {sha {}}} {
    set data [::GX::_datasetBinaryObjectCapture $path 16777216]
    set bytes [dict get $data bytes]
    if {$sha ne {} && [::GX::NativeDocument::snapshotCache digest $bytes] ne $sha} {error {Source changed while opening.}}
    set json [encoding convertfrom utf-8 $bytes]
    if {[get [decode $json] content_contract] ne {electronics.heatsink}} {error {Choose a Heatsink record.}}
    return $json
}
proc ::GX::Heatsink::readExternal {path} {
    if {[string equal -nocase [file extension $path] .zip]} {
        return [tool open_archive {} $path]
    }
    return [validate [readFile $path]]
}
proc ::GX::Heatsink::read {id} {
    set source [::GX::sessionInspectionDatasetPayload $id]
    if {[dict get $source contract] ne {electronics.heatsink}} {error {Choose a Heatsink Dataset.}}
    set json [readFile [dict get $source path] [dict get $source sha256]]
    return [dict merge $source [dict create json $json record [decode $json] revision [::GX::datasetRevisionToken $id]]]
}
proc ::GX::Heatsink::write {path json} {
    set channel [open $path {WRONLY CREAT EXCL}]
    try {
        fconfigure $channel -encoding utf-8 -translation lf
        puts -nonewline $channel $json
    } finally {close $channel}
}
proc ::GX::Heatsink::release {id} {
    if {$id eq {}} return
    ::GX::resourceManagementRelease $id
    ::GX::resourceManagementCleanup [list $id]
}
proc ::GX::Heatsink::libraryRecord {pin} {
    set resource [::GX::resourceManagementAllocate scientific_library {kind directory lifetime operation retention_seconds 0}]
    try {
        set selection [dict create reference $pin resource_index -1]
        set request [::GX::LibraryEntryAcquisitionDispatchAPIv1::_stageParameters $selection $resource]
        set result [::GX::ScientificLibraryManagerAPIv1::domainRequest stage $request]
        return [readFile [dict get $result source_path] [dict get $result sha256]]
    } finally {release [dict get $resource id]}
}
proc ::GX::Heatsink::save {json id {revision {}}} {
    set session [::GX::sessionInspectionCurrentSession]
    set json [tool save $json]
    set entry [decode $json]
    if {[dict get $entry fields heatsink geometry kind] eq {dataset}} {
        geometrySource [dict get $entry fields heatsink geometry reference]
    }
    set resource [::GX::resourceManagementAllocate scientific_library \
        [dict create kind directory lifetime operation session $session retention_seconds 0]]
    try {
        set path [file join [dict get $resource path] heatsink.json]
        write $path $json
        set options {}
        set staging $id
        if {$revision ne {}} {
            if {$revision ne [::GX::datasetRevisionToken $id $session]} {error {The Dataset changed. Reopen it before updating.}}
            set options [dict create handler_options [dict create target_dataset $id target_revision $revision]]
            set staging "heatsink-update-[pid]-[clock clicks]"
        }
        set ids [::GX::acquisitionHandlerImportSourceToSession acq.electronics_component $session \
            $path $staging electronics.heatsink {} $options]
        if {$ids ne [list $id]} {error {Unexpected Heatsink Dataset result.}}
    } finally {release [dict get $resource id]}
    return [read $id]
}
proc ::GX::Heatsink::format {format} {expr {$format eq {stp} ? {step} : $format}}
proc ::GX::Heatsink::geometrySource {pin} {
    set id [dict get $pin dataset_id]
    set entry [::GX::sessionInspectionDatasetPayload $id]
    set format [format [dict get $entry format]]
    if {$format ni {step stl vtp} || $format ne [format [dict get $pin format]] ||
        [dict get $entry sha256] ne [dict get $pin sha256]} {
        error "Geometry Dataset '$id' changed or uses an incompatible format. Select its current revision explicitly."
    }
    return $entry
}
proc ::GX::Heatsink::rgb {hex} {
    scan $hex {#%2x%2x%2x} r g b
    return "[expr {$r/255.}];[expr {$g/255.}];[expr {$b/255.}]"
}
proc ::GX::Heatsink::prepare {json callback} {
    variable root
    set record [decode $json]
    set sink [dict get $record fields heatsink]
    set geometry [dict get $sink geometry]
    set tint [rgb [get [get $sink finish {}] color #a6adb7]]
    if {[dict get $geometry kind] eq {dataset}} {
        set reference [dict get $geometry reference]
        set source [geometrySource $reference]
        set cache [file join [::GX::sessionInspectionCurrentSession] cache heatsink]
        file mkdir $cache
        set spec [dict create id body dataset_id [dict get $reference dataset_id] \
                     sha256 [dict get $source sha256] format [format [dict get $source format]] color $tint opacity 1]
        set colorArray [::GX::datasetField [dict get $reference dataset_id] geometry.color_array {}]
        if {$colorArray ne {}} {dict set spec color_array $colorArray}
        after 0 [list {*}$callback [dict create kind retained_layers directory $cache layers [list $spec] \
                                        caption [dict get $record label] initial_fit 1] {}]
        return
    }
    set resource [::GX::resourceManagementAllocate scientific_library {kind directory lifetime viewer retention_seconds 0}]
    set allocation [dict get $resource id]
    set directory [dict get $resource path]
    if {[catch {
        if {[dict get $geometry kind] eq {step}} {
            set path [file join $directory original.step]
            foreach item [get $record resources] {
                if {[get $item role] ne {step_model} || ![dict exists $item data_base64]} continue
                set bytes [binary decode base64 -strict [dict get $item data_base64]]
                set channel [open $path {WRONLY CREAT EXCL BINARY}]
                try {puts -nonewline $channel $bytes} finally {close $channel}
                break
            }
            if {![file isfile $path]} {error {The original STEP model is external. Import the model as a geometry Dataset and select it here.}}
            after 0 [list ::GX::Heatsink::prepared $callback $allocation $path step $tint [dict get $record label] {ok 1}]
        } else {
            set typed [::GX::nativeWorkspaceJsonDecode $json]
            set recipe [dict get [lindex [dict get [lindex $typed 1] fields] 1] package_model]
            set path [file join $directory heatsink.vtp]
            set command [list /bin/sh -c {"$1" "$2" >/dev/null && printf 'ok 1\n'} gx-heatsink \
                           [file join $root .. domain.electronics native component-package] $path]
            ::GX::scriptJobAsync $command [::GX::nativeWorkspaceJsonEncode $recipe] \
                [list ::GX::Heatsink::prepared $callback $allocation $path vtp $tint [dict get $record label]] \
                {timeout_ms 15000 max_bytes 8192 separate_stderr 1 ui_lifetime 0 label {Heatsink geometry}}
        }
    } reason options]} {
        release $allocation
        return -options $options $reason
    }
}
proc ::GX::Heatsink::prepared {callback allocation path format tint label result} {
    if {![dict get $result ok] || ![file isfile $path]} {
        release $allocation
        return [{*}$callback {} [get $result diagnostic_tail {The heatsink geometry could not be generated.}]]
    }
    set sha [::GX::sha256File $path]
    set layer [dict create base_color $tint]
    if {$format eq {vtp}} {dict set layer color_array ComponentColor}
    set item [dict create path $path sha256 $sha format $format layer $layer \
        source_identity [dict create api_id HEATSINK_DATASET_API_v1 reference heatsink sha256 $sha]]
    set spec [dict create kind managed_layers module viewer.engine_3d provider engine_3d allocation_id $allocation \
        layers [dict create body $item] caption $label initial_fit 1]
    if {[catch {{*}$callback $spec {}} message options]} {
        release $allocation
        return -options $options $message
    }
}
proc ::GX::Heatsink::properties {json} {
    set record [decode $json]
    set fields [dict get $record fields]
    set sink [dict get $fields heatsink]
    set rows {}
    foreach {key label} {manufacturer Manufacturer mpn {Part number} subcategory Family description Description} {
        if {![dict exists $fields $key]} continue
        if {$key eq {description}} {
            lappend rows [list Identity $label {} {} [dict get $fields $key]]
        } else {lappend rows [list Identity $label [dict get $fields $key] {} {}]}
    }
    dict for {key value} [dict get $sink dimensions_mm] {lappend rows [list Dimensions [string totitle $key] $value mm {}]}
    set physical [get $sink physical]
    foreach {key label unit} {mass_g Mass g volume_mm3 Volume mm³ surface_area_mm2 {Surface area} mm²} {
        if {[dict exists $physical $key]} {lappend rows [list Physical $label [dict get $physical $key] $unit [get $physical source]]}
    }
    foreach region [dict get $sink materials] {
        foreach {key label unit} {material Material {} finish Finish {} color Color {} density_kg_m3 Density kg/m³
                                 conductivity_w_m_k Conductivity W/(m·K) specific_heat_j_kg_k {Specific heat capacity} J/(kg·K)
                                 emissivity Emissivity {}} {
            if {[dict exists $region $key]} {lappend rows [list [dict get $region region] $label [dict get $region $key] $unit [dict get $region source]]}
        }
    }
    foreach {key label} {description Finish color Color emissivity Emissivity} {
        if {[dict exists $sink finish $key]} {lappend rows [list Surface $label [dict get $sink finish $key] {} {}]}
    }
    foreach rating [dict get $sink thermal resistance] {
        set conditions [list [dict get $rating convection] [dict get $rating conditions]]
        foreach {key label unit} {orientation Orientation {} air_velocity_m_s Airflow m/s airflow_direction Direction {}
                                  ambient_c Ambient °C power_w Load W origin Basis {}} {
            if {[dict exists $rating $key]} {lappend conditions "$label [dict get $rating $key] $unit"}
        }
        lappend rows [list Thermal [dict get $rating path] [dict get $rating value] K/W \
             "[join $conditions { · }] · [dict get $rating source]"]
    }
    foreach section {thermal fan} {
        foreach item [get [dict get $sink $section] properties] {
            lappend rows [list [string totitle $section] [dict get $item name] [dict get $item value] [get $item unit] [dict get $item source]]
        }
    }
    lappend rows [list Cooling Method [string totitle [string map {_ { }} [get $sink cooling {Unspecified}]]] {} {}] \
        [list Cooling Fan [dict get $sink fan status] {} {}] \
        [list Mounting Style [dict get $sink mounting style] {} {}] \
        [list Mounting Compatibility [join [dict get $sink mounting compatibility] {, }] {} {}]
    set mounting [dict get $sink mounting]
    set fan [dict get $sink fan]
    foreach {key label unit} {model Model {} mass_g Mass g rated_voltage_v {Rated voltage} V
                             nominal_speed_rpm {Nominal speed} rpm maximum_speed_rpm {Maximum speed} rpm
                             free_air_flow_m3_h {Maximum free-air flow} m³/h power_w {Typical input power} W
                             airflow_direction {Airflow direction} {} rotation_direction {Rotation direction} {} connector Connector {}} {
        if {[dict exists $fan $key]} {lappend rows [list Fan $label [dict get $fan $key] $unit [get $fan source]]}
    }
    foreach key {rotating_assembly stationary_assembly} {
        if {![dict exists $fan $key]} continue
        set assembly [dict get $fan $key]
        set type [expr {$key eq {rotating_assembly} ? {Rotating assembly} : {Stationary assembly}}]
        lappend rows [list Fan $type [dict get $assembly id] {} "Origin [join [dict get $assembly origin_mm] {, }] mm"]
        if {[dict exists $assembly axis]} {lappend rows [list Fan {Rotation axis} [join [dict get $assembly axis] {, }] {} {}]}
    }
    if {![dict exists $fan rotating_assembly]} {
        foreach native [get [get $fields package_model] fan_regions] {
            lappend rows [list Fan {Rotating assembly} [dict get $native impeller_id] {}                 "Origin [join [dict get $native origin_mm] {, }] mm · axis [join [dict get $native axis] {, }]"]                 [list Fan {Stationary assembly} [dict get $native stationary_id] {} {}]
        }
    }
    foreach terminal [get $fan wiring] {
        lappend rows [list Fan "Terminal [dict get $terminal id]" [dict get $terminal function] {} [get $fan source]]
    }
    foreach {key axis} {surfaces normal fixing_points axis} {
        foreach row [get $mounting $key] {
            set properties [dict get $row kind]
            if {[dict exists $row size_mm]} {append properties " · [join [dict get $row size_mm] { × }] mm"}
            if {[dict exists $row diameter_mm]} {append properties " · Ø[dict get $row diameter_mm] mm"}
            if {[dict exists $row width_mm] && [dict exists $row length_mm]} {
                append properties " · [dict get $row width_mm] × [dict get $row length_mm] mm"
            }
            lappend rows [list Mounting [dict get $row id] $properties {} \
                "Position [join [dict get $row position_mm] {, }] mm · $axis [join [dict get $row $axis] {, }]"]
        }
    }
    foreach pipe [get $sink heat_pipes] {
        dict for {key value} [dict remove $pipe id source path_mm] {
            lappend rows [list {Heat pipe} "[dict get $pipe id] · [string map {_ { }} $key]" $value {} [dict get $pipe source]]
        }
    }
    lappend rows [list Geometry Source [dict get $sink geometry kind] {} [dict get $sink geometry source]]
    return [lmap row $rows {
        lassign $row section title value unit source
        if {$unit ne {}} {append value " $unit"}
        list $section $title $value $source
    }]
}
