# GX-TXT Semantic Registry API v1
# SPDX-License-Identifier: GPL-3.0-or-later
# Public role definitions are independent of persisted dataset role strings.
namespace eval ::GX {
    variable semanticRegistryApiVersion 1
    variable semanticDefinitions
    array set semanticDefinitions {}
}

proc ::GX::semanticRegistryRegister {semanticId definition} {
    variable semanticDefinitions
    if {![regexp {^[A-Za-z_][A-Za-z0-9_.-]*$} $semanticId]} { error "Invalid semantic role ID: $semanticId" }
    set allowed {label description owner_plugin allowed_value_kinds suggested_units aliases manual_only}
    dict for {key value} $definition {
        if {$key ni $allowed} { error "Unknown semantic definition field: $key" }
        if {[regexp {[\r\n]} $value]} { error "Semantic definition fields must be single-line" }
    }
    if {![dict exists $definition label] || [string trim [dict get $definition label]] eq ""} { error "Semantic role requires a label" }
    foreach key {description owner_plugin allowed_value_kinds suggested_units aliases} {
        if {![dict exists $definition $key]} { dict set definition $key {} }
    }
    if {[dict exists $definition manual_only] && ![string is boolean -strict [dict get $definition manual_only]]} {
        error "manual_only must be a boolean"
    }
    foreach kind [dict get $definition allowed_value_kinds] {
        if {$kind ni {number text elapsed_time absolute_time}} { error "Unsupported semantic value kind: $kind" }
    }
    set semanticDefinitions($semanticId) [dict merge [dict create semantic_id $semanticId] $definition]
    return $semanticDefinitions($semanticId)
}

proc ::GX::semanticRegistryRemoveProvider {provider} {
    variable semanticDefinitions
    foreach id [array names semanticDefinitions] {
        if {[dict get $semanticDefinitions($id) owner_plugin] eq $provider} { unset semanticDefinitions($id) }
    }
}

proc ::GX::semanticRegistryDefinition {semanticId} {
    variable semanticDefinitions
    if {![info exists semanticDefinitions($semanticId)]} { return {} }
    set def $semanticDefinitions($semanticId)
    set owner [dict get $def owner_plugin]
    if {$owner ne "" && (![info exists ::GX::moduleCatalog($owner,descriptor)] || ![moduleIsEnabled $owner])} { return {} }
    return $def
}

proc ::GX::semanticRegistryList {{includeManual 1}} {
    variable semanticDefinitions
    set out {}
    foreach id [lsort [array names semanticDefinitions]] {
        if {!$includeManual && [dict exists $semanticDefinitions($id) manual_only] &&
            [dict get $semanticDefinitions($id) manual_only]} continue
        if {[semanticRegistryDefinition $id] ne {}} { lappend out $id }
    }
    return $out
}

proc ::GX::semanticRegistryByProvider {provider} {
    set out {}
    foreach id [semanticRegistryList] {
        if {[dict get [semanticRegistryDefinition $id] owner_plugin] eq $provider} { lappend out $id }
    }
    return $out
}

proc ::GX::semanticRegistryGuiValues {} {
    return [concat {Auto} [semanticRegistryList]]
}

proc ::GX::semanticRegistryInfer {variable} {
    set kind [dict get $variable value_kind]
    set unit [string trim [dict get $variable unit]]
    set name [string tolower [string trim [dict get $variable canonical]]]
    set raw [string tolower [string trim [dict get $variable original_header]]]
    if {$kind in {elapsed_time absolute_time}} {
        set temporalRole [expr {[dict get $variable time_reference] eq "absolute" ? "absolute_time" : "elapsed_time"}]
        return [dict create semantic_role $temporalRole semantic_source inferred semantic_reason "Value kind is $kind; time reference is [dict get $variable time_reference]"]
    }
    set candidates [semanticRegistryList 0]
    foreach id $candidates {
        set def [semanticRegistryDefinition $id]
        set kinds [dict get $def allowed_value_kinds]
        if {[llength $kinds] && $kind ni $kinds} continue
        # Temporal semantic roles are never inferred from a numeric variable's
        # name alone. A numeric representation may carry elapsed-time semantics,
        # but that semantic role must be explicit in Variable Schema metadata.
        if {$kind eq "number" && $id in {elapsed_time absolute_time}} continue
        foreach alias [concat [list $id] [dict get $def aliases]] {
            set hint [string tolower [string trim $alias]]
            if {$hint ne "" && ($name eq $hint || $raw eq $hint)} {
                if {$unit ne {} && $id in {length distance width height depth thickness radius diameter position_x position_y position_z area volume} &&
                    $unit ni [dict get $def suggested_units] && !($unit eq {in} && $id ni {area volume})} {
                    return [dict create semantic_role generic semantic_source default semantic_reason "Spatial name '$alias' has no matching physical unit: $unit"]
                }
                return [dict create semantic_role $id semantic_source inferred semantic_reason "Variable name matches registered alias '$alias'"]
            }
        }
    }
    # A unit can be a hint, never a rigid semantic constraint.
    set matches {}
    foreach id $candidates {
        set def [semanticRegistryDefinition $id]
        set kinds [dict get $def allowed_value_kinds]
        if {[llength $kinds] && $kind ni $kinds} continue
        # A physical time unit is representation metadata, not enough evidence
        # to assign elapsed/absolute temporal meaning to an ordinary number.
        if {$kind eq "number" && $id in {elapsed_time absolute_time}} continue
        if {$unit ne "" && [lsearch -exact [dict get $def suggested_units] $unit] >= 0} { lappend matches $id }
    }
    if {[llength $matches] == 1} {
        set id [lindex $matches 0]
        return [dict create semantic_role $id semantic_source inferred semantic_reason "Source unit '$unit' suggests $id; user can override"]
    }
    return [dict create semantic_role generic semantic_source default semantic_reason "No unambiguous semantic hint"]
}

proc ::GX::datasetVariableSemantic {datasetId variableId} {
    set v [datasetVariableById $datasetId $variableId]
    set role [dict get $v semantic_role]
    return [dict create dataset_id $datasetId variable_id $variableId semantic_role $role semantic_source [dict get $v semantic_source] semantic_reason [dict get $v semantic_reason] definition [semanticRegistryDefinition $role]]
}

proc ::GX::datasetVariablesBySemanticRole {semanticId {datasetId ""}} {
    set out {}
    set ids [expr {$datasetId eq "" ? [datasetRegistryIds] : [list $datasetId]}]
    foreach id $ids {
        foreach v [datasetVariableSchema $id] {
            if {[dict get $v semantic_role] eq $semanticId} {
                lappend out [dict merge [dict create dataset_id $id] $v]
            }
        }
    }
    return $out
}

proc ::GX::semanticRegistryLoadCore {} {
    foreach {id label kinds units aliases} {
        elapsed_time {Elapsed time} {number elapsed_time} {s min h} {time elapsed duration}
        absolute_time {Absolute time} {elapsed_time absolute_time} {} {timestamp datetime}
        voltage Voltage number {V mV uV} {voltage volt}
        current Current number {A mA uA} {current ampere}
        temperature Temperature number {K °C} {temperature temp}
        concentration Concentration number {mol/L mmol/L ppm mg/L} {concentration conc}
        pressure Pressure number {Pa kPa bar} {pressure}
        flow_rate {Flow rate} number {m3/s L/min} {flow flowrate}
        conversion Conversion number {%} {conversion conv}
        ph pH number {pH} {ph}
        activity Activity number {} {activity}
        generic Generic {number text elapsed_time absolute_time} {} {}
    } {
        semanticRegistryRegister $id [dict create label $label description "CORE semantic role $label" owner_plugin "" allowed_value_kinds $kinds suggested_units $units aliases $aliases]
    }
    set spatial [unitSpatialSymbols]
    foreach {id label quantity aliases} {
        length Length length {linear_extent}
        distance Distance length {path_length}
        width Width length {breadth}
        height Height length {}
        depth Depth length {}
        thickness Thickness length {}
        radius Radius length {}
        diameter Diameter length {}
        position_x {X position} length {x_position x_coordinate}
        position_y {Y position} length {y_position y_coordinate}
        position_z {Z position} length {z_position z_coordinate}
        area Area area {surface_area cross_sectional_area}
        volume Volume volume {volume_capacity}
    } {
        semanticRegistryRegister $id [dict create label $label description "Spatial $quantity" owner_plugin {} \
            allowed_value_kinds number suggested_units [dict get $spatial $quantity] aliases $aliases]
    }
    # Expose common roles for explicit assignment without changing automatic
    # inference for existing imports that use these names or units.
    foreach {id label kinds units} {
        identifier Identifier {number text} {}
        category Category {number text} {}
        index Index number {1}
        member_identity {Member identity} {number text} {}
        family {Series family} {number text} {}
        independent {Independent variable} {number elapsed_time absolute_time} {}
        dependent {Dependent variable} {number text} {}
        measured {Measured quantity} number {}
        derived {Derived quantity} number {}
        signal Signal number {}
        parameter Parameter {number text} {}
        reference Reference {number text} {}
        auxiliary {Auxiliary variable} {number text} {}
        standard_uncertainty {Standard uncertainty} number {}
        frequency Frequency number {Hz kHz MHz GHz}
        period Period number {s ms us}
        wavelength Wavelength number {m um nm}
        wavenumber Wavenumber number {1/m 1/cm}
        phase Phase number {rad deg}
        amplitude Amplitude number {}
        magnitude Magnitude number {}
        gain Gain number {1 dB}
        resistance Resistance number {Ohm kOhm}
        impedance Impedance number {Ohm kOhm}
        capacitance Capacitance number {F uF nF pF}
        inductance Inductance number {H mH uH nH}
        power Power number {W mW kW}
        energy Energy number {J kJ}
        electric_field {Electric field} number {V/m}
        magnetic_field_strength {Magnetic field strength} number {A/m}
        magnetic_flux_density {Magnetic flux density} number {T mT uT}
        heat_flux {Heat flux} number {W/m^2}
        thermal_conductivity {Thermal conductivity} number {W/(m*K)}
        heat_transfer_coefficient {Heat transfer coefficient} number {W/(m^2*K)}
        mass Mass number {kg g mg}
        density Density number {kg/m^3 g/cm^3}
        velocity Velocity number {m/s}
        acceleration Acceleration number {m/s^2}
        force Force number {N kN}
        amount_of_substance {Amount of substance} number {mol mmol}
    } {
        semanticRegistryRegister $id [dict create label $label allowed_value_kinds $kinds \
            suggested_units $units manual_only 1]
    }
}

proc ::GX::semanticRegistryLoadDescriptors {} {
    variable semanticDefinitions
    foreach id [array names semanticDefinitions] {
        if {[dict get $semanticDefinitions($id) owner_plugin] ne ""} { unset semanticDefinitions($id) }
    }
    foreach module $::GX::moduleOrder {
        set d [moduleField $module dict {}]
        foreach id [splitList [descriptorValue $d semantic_roles ids ""]] {
            set section "semantic_role.$id"
            set def [dict create label [descriptorValue $d $section label $id] description [descriptorValue $d $section description ""] owner_plugin $module allowed_value_kinds [splitList [descriptorValue $d $section allowed_value_kinds ""]] suggested_units [splitList [descriptorValue $d $section suggested_units ""]] aliases [splitList [descriptorValue $d $section aliases ""]]]
            semanticRegistryRegister $id $def
        }
    }
}

::GX::semanticRegistryLoadCore
proc ::GX::loadModuleCatalog_before_unit_registry {} {
    ::GX::loadModuleCatalog_before_semantic_registry
    ::GX::semanticRegistryLoadDescriptors
}
