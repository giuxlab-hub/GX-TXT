# Script Bridge operation policy: configuration_api_v1.script_bridge_policy.json (exact operation scope; no runtime registration).
# GX-TXT Configuration API v1
# SPDX-License-Identifier: GPL-3.0-or-later
# User defaults are distinct from Session manifests and runtime state. Existing
# workspace, preview, module and parallel services remain the owners of their
# respective behavior; this registry supplies persistent defaults to them.
namespace eval ::GX {
    variable configurationSchema [dict create]
    variable configurationFieldsByModule {}
    variable configurationValues [dict create]
    variable configurationSaved [dict create]
    variable configurationLoaded 0
    variable configurationWarnings {}
}

proc ::GX::configurationApiInfo {} {
    return [dict create api_name CONFIGURATION_API_v1 api_version 1 scopes {framework user module session runtime} module_scopes {user session} operations {register fields get set validate save module_discover module_fields resolve scoped_value commit subscribe unsubscribe viewer_command_catalog viewer_commands_attach viewer_command_invoke viewer_commands_detach open_page}]
}

proc ::GX::configurationPath {} {
    return [file join [file dirname [workspaceProfilesPath]] configuration.ini]
}

proc ::GX::configurationRegister {id descriptor} {
    variable configurationSchema
    variable configurationFieldsByModule
    variable configurationValues
    variable configurationSaved
    if {![regexp {^[a-z][a-zA-Z0-9_.-]*$} $id]} { error "Invalid configuration field ID '$id'." }
    foreach required {group label type default scope} {
        if {![dict exists $descriptor $required]} { error "Configuration field '$id' is missing $required." }
    }
    if {[dict get $descriptor scope] ni {framework user module session runtime}} {
        error "Configuration field '$id' has an invalid scope."
    }
    if {[dict get $descriptor type] ni {string path file command integer boolean double number choice color}} {
        error "Configuration field '$id' has an unsupported type."
    }
    if {[dict exists $descriptor module_id]} {
        foreach {key fallback} [list module_key [lindex [split $id .] end] module_type [dict get $descriptor type] scopes [expr {[dict get $descriptor scope] eq "session" ? "session" : "user"}] application next_invocation] {
            if {![dict exists $descriptor $key]} {dict set descriptor $key $fallback}
        }
    }
    if {[dict exists $configurationSchema $id]} {
        set prior [dict get $configurationSchema $id]
        if {$prior eq $descriptor} {return $id}
        # Catalog upgrades may evolve a module-owned schema; preserve its valid
        # value. Unrelated/differently owned duplicate registration still rejects.
        if {![dict exists $descriptor module_id] || ![dict exists $prior module_id] || [dict get $descriptor module_id] ne [dict get $prior module_id] || [dict get $descriptor module_key] ne [dict get $prior module_key]} {error "Configuration field '$id' was registered twice with different metadata."}
        set previous [dict get $configurationValues $id]
        dict set configurationSchema $id $descriptor
        if {[catch {configurationValidate $id $previous} valid]} {
            lappend ::GX::configurationWarnings "$id: saved value needs review after schema update: $valid"
            set valid [configurationValidate $id [dict get $descriptor default]]
        }
        dict set configurationValues $id $valid
        _configurationModuleBind $id
        configurationChanged $id
        return $id
    }
    dict set configurationSchema $id $descriptor
    set module [expr {[dict exists $descriptor module_id] ? [dict get $descriptor module_id] : {}}]
    dict lappend configurationFieldsByModule $module $id
    set value [dict get $descriptor default]
    if {[dict exists $configurationSaved $id] && [dict get $descriptor scope] in {user module}} {
        set value [dict get $configurationSaved $id]
    }
    if {[catch {configurationValidate $id $value} valid]} {
        lappend ::GX::configurationWarnings "$id: $valid"
        # Session descriptors can intentionally require a binding at invocation.
        # An unset factory binding is inspectable, never a valid submitted value.
        if {[dict get $descriptor scope] eq "session" && [dict get $descriptor default] eq {}} {
            set valid {}
        } else {set valid [configurationValidate $id [dict get $descriptor default]]}
    }
    dict set configurationValues $id $valid
    _configurationModuleBind $id
    configurationChanged $id
    return $id
}

proc ::GX::configurationViewerAssociationValidate {value} {
    set value [string trim $value]
    # Associations accept argv-list syntax. Quoting a reserved first word
    # must not turn that token into an external executable name.
    if {![string match -nocase {gxtxt:*} $value] &&
        ![catch {llength $value} count] && $count &&
        [string match -nocase {gxtxt:*} [lindex $value 0]]} {
        if {$count!=1} {error {A GX-TXT Viewer token cannot include external command arguments.}}
        set value [lindex $value 0]
    }
    if {[string match -nocase {gxtxt:*} $value]} {
        if {![regexp {^gxtxt:([A-Za-z_][A-Za-z0-9_.-]*)/([A-Za-z_][A-Za-z0-9_.-]*)$} $value]} {
            error {Malformed GX-TXT Viewer token. Use gxtxt:module-id/viewer-id; it is never an external command.}
        }
    } elseif {$value ni {{} auto internal system}} {
        if {[catch {llength $value} count] || !$count || [lindex $value 0] eq {}} {
            error {External Viewer command must be a nonempty argv-prefix list; no shell is used.}
        }
    }
    return $value
}

proc ::GX::_configurationNormalize {id value} {
    variable configurationSchema
    if {![dict exists $configurationSchema $id]} { error "Unknown configuration field '$id'." }
    set descriptor [dict get $configurationSchema $id]
    if {[dict get $descriptor type] in {double number choice color file} || ([dict get $descriptor type] eq "integer" && [dict exists $descriptor module_id])} {return [uiFieldNormalize $descriptor $value]}
    switch -- [dict get $descriptor type] {
        integer {
            if {$id eq {viewers.native3d.worker_smp_threads}} {
                if {![string is entier -strict $value] || $value < 0 || $value > 2147483647} {
                    error {External Native 3D CPU threads require a representable nonnegative thread count.}
                }
                return $value
            }
            set native3dBudgets [dict create viewers.native3d.display_triangle_budget {1 1} \
                viewers.native3d.worker_rss_budget_mib {128 1048576} \
                viewers.native3d.worker_address_space_budget_mib {512 1048576} \
                viewers.native3d.lod_cache_entries {0 1} viewers.native3d.lod_cache_mib {0 1048576} \
                viewers.native3d.mesh_cache_payload_mib {0 1048576} viewers.native3d.scientific_cache_payload_mib {0 1048576} \
                viewers.native3d.timeline_cache_entries {0 1} viewers.native3d.timeline_cache_mib {0 1048576} \
                viewers.native3d.lod_preparation_workers {0 1} viewers.native3d.viewport_workers {0 1} \
                viewers.native3d.framebuffer_mib {0 1048576} \
                viewers.native3d.texture_source_mib {0 1048576} viewers.native3d.texture_decode_mib {0 1048576} \
                viewers.native3d.scientific_input_elements {0 1} viewers.native3d.scientific_surface_elements {0 1} viewers.native3d.scientific_volume_points {0 1} \
                viewers.native3d.scientific_tube_lines {0 1} viewers.native3d.scientific_tube_points {0 1} viewers.native3d.scientific_sphere_glyphs {0 1} viewers.native3d.scientific_vector_glyphs {0 1} \
                viewers.native3d.scientific_source_mib {0 1} viewers.native3d.scientific_decode_mib {0 1} viewers.native3d.scientific_source_points {0 1} viewers.native3d.scientific_source_cells {0 1} viewers.native3d.scientific_source_references {0 1} viewers.native3d.scientific_source_arrays {0 1} viewers.native3d.scientific_source_components {0 1} \
                viewers.native3d.model_source_mib {0 1048576} viewers.native3d.mesh_import_mib {0 1048576} viewers.native3d.step_assembly_nodes {0 1} viewers.native3d.model_tessellation_triangles {0 1} viewers.native3d.model_tessellation_mib {0 1048576} \
                viewers.native3d.overlay_markers {0 1} viewers.native3d.overlay_measurements {0 1} \
                viewers.native3d.overlay_gizmos {0 1} viewers.native3d.overlay_segments {0 1}]
            if {$id in {viewers.native3d.shadow_map_side viewers.native3d.maximum_peels}} {
                if {![string is entier -strict $value] || $value < 0 || $value > 2147483647} {
                    error "Configuration '$id' requires a nonnegative OpenGL resource value representable as an integer."
                }
                return $value
            }
            if {$id eq {viewers.native3d.glyph_batch_instances}} {
                if {![string is entier -strict $value] || $value < 0 ||
                    ($value>0 && $value<8) || $value>9223372036854775807} {
                    error "Configuration '$id' requires zero for automatic grouping or at least eight instances."
                }
                return $value
            }
            if {[dict exists $native3dBudgets $id]} {
                lassign [dict get $native3dBudgets $id] minimum multiplier
                if {![string is entier -strict $value] || $value < $minimum ||
                    $value > 9223372036854775807 / $multiplier} {
                    error "Configuration '$id' requires a representable resource budget of at least $minimum."
                }
                return $value
            }
            if {$id in {viewers.native2d.grid_cartesian_lines viewers.native2d.grid_polar_rings
                        viewers.native2d.grid_polar_radials viewers.native2d.grid_polar_ring_segments}} {
                set minimum [expr {$id eq {viewers.native2d.grid_polar_ring_segments} ? 1 : 0}]
                set maximum [expr {$minimum ? 9223372036854775807 / 16 - 1 : 9223372036854775807}]
                if {![string is entier -strict $value] || $value < $minimum || $value > $maximum} {
                    error "Configuration '$id' requires a representable resource budget of at least $minimum."
                }
                return $value
            }
            if {$id eq {viewers.native2d.canvas_sample_points}} {
                if {![string is entier -strict $value] || $value < 6 || $value > 9223372036854775807} {
                    error "Configuration '$id' requires a representable sample budget of at least six."
                }
                return $value
            }
            if {$id in {viewers.native2d.category_cache_mib viewers.native2d.category_cache_entries
                        viewers.native2d.raster_cache_mib viewers.native2d.raster_cache_entries viewers.native2d.framebuffer_mib
                        viewers.native2d.raster_preview_cache_entries viewers.native2d.raster_preview_cache_mib viewers.native2d.reference_raster_mib
                        viewers.native2d.canvas_assets_mib viewers.native2d.canvas_asset_entries viewers.native2d.canvas_source_encoded_mib \
                        viewers.native2d.canvas_scene_objects viewers.native2d.canvas_scene_points viewers.native2d.canvas_observation_mib viewers.native2d.canvas_color_entries
                        viewers.native2d.series_objects viewers.native2d.series_points
                        graphics.cache.disk_mib graphics.cache.retention_days}} {
                set multiplier [expr {[string match *_mib $id] ? 1048576 : 1}]
                if {![string is entier -strict $value] || $value < 0 ||
                    $value > 9223372036854775807 / $multiplier} {
                    error "Configuration '$id' requires a nonnegative representable budget."
                }
                return $value
            }
            set minimum [expr {$id in {preview.cache_mib dataset.registry_cache_mib} ? 0 : 1}]
            if {![string is integer -strict $value] || $value < $minimum} { error "Configuration '$id' requires an integer >= $minimum." }
        }
        boolean {
            if {![string is boolean -strict $value]} { error "Configuration '$id' requires a boolean." }
            set value [expr {$value ? 1 : 0}]
        }
        command - path {
            set value [string trim $value]
            if {[string first "\n" $value] >= 0 || [string first "\r" $value] >= 0} {
                error "Configuration '$id' cannot contain a line break."
            }
        }
        default { set value [string trim $value] }
    }
    if {$id in {viewers.text viewers.image viewers.pdf viewers.audio viewers.video viewers.spectrum viewers.binary viewers.mesh}} {
        set value [configurationViewerAssociationValidate $value]
    }
    if {[string match diagnostics.stderr_* $id]} {
        if {[dict get $descriptor type] eq {integer} && ($value<[dict get $descriptor min] || $value>[dict get $descriptor max])} {error {Diagnostic limit is outside its supported range}}
        if {$id eq {diagnostics.stderr_log_directory} && ($value eq {} || [file pathtype $value] ne {absolute} || [string length $value]>4096 || [string first \x00 $value]>=0)} {error {Diagnostic log directory must be a nonempty absolute path}}
    }
    if {$id eq {graphics.resources.preset} && $value ni {Low Medium High {Very High} Custom}} {
        error {Graphics resources preset must be Low, Medium, High, Very High, or Custom.}
    }
    if {$id eq "ui.graphics_profile" && $value ni {Low Medium Fast}} {
        error {Graphics profile must be Low, Medium or Fast.}
    }
    if {$id eq "ui.x11_popup_repair_delay_ms" && ($value < 25 || $value > 2000)} {
        error "Delay after popup mapping must be an integer from 25 to 2000 ms."
    }
    if {$id eq "ui.font_size" && $value ne "system" &&
        (![string is integer -strict $value] || $value < 8 || $value > 24)} {
        error "GUI font size must be System/default or an integer from 8 to 24 points."
    }
    if {$id in {ui.theme ui.font_family} && ($value eq {} || [regexp {[\r\n]} $value])} {
        error "Configuration '$id' requires a nonempty single-line choice."
    }
    if {[string match {viewers.native3d.*} $id]} {
        set key [string range $id [string length {viewers.native3d.}] end]
        set choices [dict create preset {Low Medium High Ultra Custom} execution {Auto Hardware Software} \
            normal_quality {Preview Low Medium High Full} interaction_lod {Off On} \
            interaction_quality {Preview Low Medium High} msaa {Off 2x 4x 8x} \
            transparency {Standard {Depth peeling}} shadow_rendering {Off {Opaque objects only} {Opaque and translucent objects}}]
        if {[dict exists $choices $key] && $value ni [dict get $choices $key]} {
            error "Configuration '$id' must be one of: [join [dict get $choices $key] {, }]."
        }
        set limits [dict create export_supersampling {1 4}]
        if {[dict exists $limits $key]} {
            lassign [dict get $limits $key] low high
            if {![string is integer -strict $value] || $value < $low || $value > $high} {
                error "Configuration '$id' requires an integer from $low to $high."
            }
        }
        if {$key eq "gpu_budget_mib" && $value ne "auto" &&
            (![string is entier -strict $value] || $value < 0 || ($value > 0 && $value < 16) || $value > 9223372036854775807 / 1048576)} {
            error "Configuration '$id' requires auto, 0 (unlimited), or a representable budget of at least 16 MiB."
        }
    }
    return $value
}

proc ::GX::configurationValidate {id value} {
    set descriptor [dict get [configurationFields] $id]
    if {[datasetPublicationV2DictDefault $descriptor module_type {}] eq "table"} {
        if {$value eq {} && [dict get $descriptor scope] eq "session"} {return {}}
        return [repeatableConfigValidateSnapshot [dict get $descriptor module_id] [dict get $descriptor module_key] $value]
    }
    set value [_configurationNormalize $id $value]
    if {[dict exists $descriptor validator]} {set value [uplevel #0 [list {*}[dict get $descriptor validator] $value]]}
    return $value
}

proc ::GX::configurationFields {} {
    variable configurationSchema
    return $configurationSchema
}

proc ::GX::configurationGet {id} {
    variable configurationValues
    if {![dict exists $configurationValues $id]} { error "Unknown configuration field '$id'." }
    return [dict get $configurationValues $id]
}

proc ::GX::configurationSet {id value} {
    variable configurationSchema
    variable configurationValues
    if {![dict exists $configurationSchema $id]} { error "Unknown configuration field '$id'." }
    if {[dict get $configurationSchema $id scope] in {framework runtime session}} {
        error "Configuration '$id' is read-only."
    }
    if {$id eq {preview.module_enabled}} {_modulePreviewRequireHost;_modulePreviewSelectionIds}
    set value [configurationValidate $id $value]
    dict set configurationValues $id $value
    if {$id eq {preview.module_enabled}} {_modulePreviewSyncProjection}
    if {$id eq {dataset.registry_cache_mib} && [info commands ::GX::_sessionInspectionRegistryApplyBudget] ne {}} {
        _sessionInspectionRegistryApplyBudget
    }
    if {$id eq "viewers.native3d.preset" && $value ne "Custom"} {
        dict for {key setting} [native3dGraphicsPresetFields $value] {
            dict set configurationValues viewers.native3d.$key $setting
        }
    } elseif {$id in {viewers.native3d.normal_quality viewers.native3d.interaction_lod
                       viewers.native3d.interaction_quality viewers.native3d.msaa
                       viewers.native3d.transparency viewers.native3d.shadow_rendering}} {
        dict set configurationValues viewers.native3d.preset [native3dGraphicsPresetDetect $configurationValues]
    }
    set resourceChanges {}
    if {$id eq {graphics.resources.preset}} {
        if {$value ne {Custom}} {
            set budget [graphicsResourcePresetFields $value]
            set configurationValues [dict merge $configurationValues $budget]
            set resourceChanges [dict keys $budget]
        }
    } else {
        set preset [dict get $configurationValues graphics.resources.preset]
        if {$preset ne {Custom}} {
            set budget [graphicsResourcePresetFields $preset]
            if {[dict exists $budget $id] && $value ne [dict get $budget $id]} {
                dict set configurationValues graphics.resources.preset Custom
                set resourceChanges {graphics.resources.preset}
            }
        }
    }
    if {!$::GX::Configuration::syncing} {
        set descriptor [dict get $configurationSchema $id]
        if {[dict exists $descriptor module_id] && [datasetPublicationV2DictDefault $::GX::Configuration::inherited $id 1]} {
            set ::GX::Configuration::syncing 1
            try {set ::GX::moduleCfg([dict get $descriptor module_id],[dict get $descriptor module_key]) [dict get $configurationValues $id]} finally {set ::GX::Configuration::syncing 0}
        }
        configurationChanged $id
        foreach changed $resourceChanges {configurationChanged $changed}
    }
    return [dict get $configurationValues $id]
}

proc ::GX::native2DApplyGridResources {scene} {
    ::GX::Native2D::core grid_resources $scene \
        [configurationGet viewers.native2d.grid_cartesian_lines] \
        [configurationGet viewers.native2d.grid_polar_rings] \
        [configurationGet viewers.native2d.grid_polar_radials] \
        [configurationGet viewers.native2d.grid_polar_ring_segments]
}

proc ::GX::graphicsResourcePresetFields {preset} {
    set fields {viewers.native3d.gpu_budget_mib viewers.native3d.display_triangle_budget
                viewers.native3d.lod_cache_entries viewers.native3d.lod_cache_mib viewers.native3d.lod_preparation_workers
                viewers.native3d.worker_rss_budget_mib viewers.native3d.worker_address_space_budget_mib
                viewers.native3d.worker_smp_threads viewers.native3d.viewport_workers viewers.native3d.framebuffer_mib
                viewers.native3d.texture_source_mib viewers.native3d.texture_decode_mib
                viewers.native3d.scientific_input_elements viewers.native3d.scientific_surface_elements viewers.native3d.scientific_volume_points
                viewers.native3d.scientific_tube_lines viewers.native3d.scientific_tube_points viewers.native3d.scientific_sphere_glyphs viewers.native3d.scientific_vector_glyphs
                viewers.native3d.mesh_cache_payload_mib viewers.native3d.scientific_cache_payload_mib
                viewers.native3d.timeline_cache_entries viewers.native3d.timeline_cache_mib
                viewers.native2d.raster_cache_entries viewers.native2d.raster_cache_mib viewers.native2d.framebuffer_mib
                viewers.native2d.raster_preview_cache_entries viewers.native2d.raster_preview_cache_mib viewers.native2d.reference_raster_mib
                viewers.native2d.category_cache_entries viewers.native2d.category_cache_mib
                viewers.native2d.canvas_assets_mib viewers.native2d.canvas_asset_entries viewers.native2d.canvas_source_encoded_mib
                viewers.native3d.scientific_source_mib viewers.native3d.scientific_decode_mib viewers.native3d.scientific_source_points viewers.native3d.scientific_source_cells viewers.native3d.scientific_source_references viewers.native3d.scientific_source_arrays viewers.native3d.scientific_source_components
                viewers.native2d.canvas_scene_objects viewers.native2d.canvas_scene_points viewers.native2d.canvas_observation_mib viewers.native2d.canvas_color_entries viewers.native2d.canvas_sample_points
                viewers.native3d.model_source_mib viewers.native3d.mesh_import_mib viewers.native3d.step_assembly_nodes viewers.native3d.model_tessellation_triangles viewers.native3d.model_tessellation_mib
                viewers.native2d.grid_cartesian_lines viewers.native2d.grid_polar_rings
                viewers.native2d.grid_polar_radials viewers.native2d.grid_polar_ring_segments
                viewers.native3d.overlay_markers viewers.native3d.overlay_measurements
                viewers.native3d.overlay_gizmos viewers.native3d.overlay_segments viewers.native3d.glyph_batch_instances \
                viewers.native3d.shadow_map_side viewers.native3d.maximum_peels
                viewers.native2d.series_objects viewers.native2d.series_points}
    switch -- $preset {
        Low {set budgets {auto 5000000 512 1024 2 2048 4096 2 4 512 256 512 1000000 4000000 4000000 100000 150000 100000 20000 0 0 128 512 64 256 256 8 128 256 1024 2 256 4096 128 256 512 4000000 4000000 16000000 128 16 16384 4000000 128 4096 1024 256 1024 50000 4000000 512 512 16 48 64 4096 4096 128 1000000 0 0 64 10000 8000000}}
        Medium {set budgets {auto 110000000 4096 4096 8 4096 8192 0 8 1024 512 1024 8000000 16000000 10000000 300000 600000 500000 200000 0 0 512 2048 256 1024 512 32 512 1024 4096 8 1024 16384 512 1024 2048 32000000 32000000 128000000 512 64 65536 16000000 512 16384 4096 1024 4096 250000 16000000 2048 1024 24 64 64 32768 32768 1024 4000000 0 0 64 65536 16000000}}
        High {set budgets {auto 250000000 16384 8192 12 8192 16384 0 16 2048 2048 4096 20000000 32000000 24000000 1000000 2400000 1200000 500000 0 0 2048 4096 512 2048 1024 128 2048 2048 16384 32 4096 65536 2048 4096 8192 128000000 128000000 512000000 1024 128 262144 64000000 2048 65536 65536 4096 12288 1000000 64000000 8192 4096 96 256 64 131072 131072 4096 16000000 0 0 64 262144 64000000}}
        {Very High} {set budgets {auto 500000000 65536 16384 0 16384 32768 0 0 0 0 0 0 0 0 0 0 0 0 0 0 8192 8192 2048 4096 0 0 0 0 65536 128 0 0 0 0 0 0 0 0 0 0 0 0 0 0 262144 0 0 0 0 0 16384 384 1024 64 0 0 0 0 0 0 64 0 0}}
        default {error "Unknown graphics resources preset '$preset'."}
    }
    set result {}
    foreach id $fields value $budgets {dict set result $id $value}
    return $result
}

proc ::GX::native3dGraphicsPresetFields {preset} {
    switch -- $preset {
        Low {return [dict create normal_quality Low interaction_lod On interaction_quality Preview msaa Off transparency Standard shadow_rendering Off]}
        Medium {return [dict create normal_quality Medium interaction_lod On interaction_quality Low msaa 2x transparency Standard shadow_rendering {Opaque objects only}]}
        High {return [dict create normal_quality High interaction_lod On interaction_quality Medium msaa 4x transparency {Depth peeling} shadow_rendering {Opaque and translucent objects}]}
        Ultra {return [dict create normal_quality Full interaction_lod Off interaction_quality High msaa 8x transparency {Depth peeling} shadow_rendering {Opaque and translucent objects}]}
        default {error "Unknown Native 3D graphics preset '$preset'."}
    }
}

proc ::GX::native3dGraphicsPresetDetect {values} {
    foreach preset {Low Medium High Ultra} {
        set match 1
        dict for {key setting} [native3dGraphicsPresetFields $preset] {
            if {[dict get $values viewers.native3d.$key] ne $setting} {set match 0;break}
        }
        if {$match} {return $preset}
    }
    return Custom
}

proc ::GX::native3dGraphicsPolicy {} {
    set policy [dict create]
    foreach key {preset execution normal_quality interaction_lod interaction_quality msaa transparency shadow_rendering \
        export_supersampling display_triangle_budget gpu_budget_mib worker_rss_budget_mib \
        worker_address_space_budget_mib lod_cache_entries lod_cache_mib mesh_cache_payload_mib scientific_cache_payload_mib \
        timeline_cache_entries timeline_cache_mib lod_preparation_workers worker_smp_threads framebuffer_mib texture_source_mib texture_decode_mib \
        scientific_input_elements scientific_surface_elements scientific_volume_points \
        scientific_tube_lines scientific_tube_points scientific_sphere_glyphs scientific_vector_glyphs \
        scientific_source_mib scientific_decode_mib scientific_source_points scientific_source_cells scientific_source_references scientific_source_arrays scientific_source_components \
        model_source_mib mesh_import_mib step_assembly_nodes model_tessellation_triangles model_tessellation_mib \
        overlay_markers overlay_measurements overlay_gizmos overlay_segments glyph_batch_instances shadow_map_side maximum_peels} {
        dict set policy $key [configurationGet viewers.native3d.$key]
    }
    dict set policy gpu_budget_bytes [expr {[dict get $policy gpu_budget_mib] eq "auto" ? 9223372036854775807 :
        wide([dict get $policy gpu_budget_mib])*1048576}]
    return $policy
}

# Scope runtime compatibility to isolated renderer children, never the GUI or
# scientific Jobs. NVIDIA 390's late pthread interposition can call a null
# pthread_create trampoline when a Tcl worker loads VTK/TBB dynamically on
# current glibc. Loading the system pthread SONAME at process startup is the
# vendor-documented initialization-order remedy. Keep existing preload entries.
proc ::GX::_native3dWorkerLaunch {command} {
    if {$::tcl_platform(os) ne {Linux}} {return $command}
    set preload [expr {[info exists ::env(LD_PRELOAD)] ? $::env(LD_PRELOAD) : {}}]
    set present 0
    foreach library [split [string map {: { }} $preload]] {
        if {[file tail $library] eq {libpthread.so.0}} {set present 1;break}
    }
    if {!$present} {set preload [string trim "libpthread.so.0 $preload"]}
    set environment [list LD_PRELOAD=$preload]
    set threads [configurationGet viewers.native3d.worker_smp_threads]
    if {$threads > 0} {lappend environment VTK_SMP_MAX_THREADS=$threads}
    return [concat [list env {*}$environment] $command]
}
proc ::GX::_native3dGuiFrameTransport {} {
    # Existing PNG protocol and exact RGBA pixels; faster lossless encoding of
    # intermediate Linux GUI frames. Explicit scientific exports are unchanged.
    return [expr {$::tcl_platform(os) eq {Linux} ? {fast_png} : {png}}]
}

proc ::GX::configurationHome {} {
    if {[info exists ::env(USERPROFILE)] && $::env(USERPROFILE) ne ""} { return $::env(USERPROFILE) }
    if {[info exists ::env(HOME)] && $::env(HOME) ne ""} { return $::env(HOME) }
    return [pwd]
}

proc ::GX::configurationRegisterBuiltins {} {
    configurationRegister preview.module_enabled [dict create group Viewers label {Framework-wide Preview activation} type string default {} scope user visible 0 application immediate validator ::GX::_modulePreviewChoicesValidate]
    foreach target {open preview} {
        configurationRegister contracts.${target}_visualizers [dict create group Contracts label "Contract $target visualizer preferences" type string default {} scope user application immediate validator ::GX::contractVisualizerPreferencesValidate]
    }
    if {[info exists ::env(XDG_STATE_HOME)] && $::env(XDG_STATE_HOME) ne {}} {set diagnosticState $::env(XDG_STATE_HOME)} else {set diagnosticState [file join [configurationHome] .local state]}
    foreach {id label type default} [list \
        diagnostics.stderr_capture_enabled {Process diagnostics: enable optional STDERR capture} boolean 0 \
        diagnostics.stderr_log_directory {Process diagnostics: diagnostic log directory} path [file join $diagnosticState gxtxt_pipeline diagnostics stderr] \
        diagnostics.stderr_max_file_mib {Process diagnostics: maximum file size (MiB)} integer 10 \
        diagnostics.stderr_max_files {Process diagnostics: retained files (includes active file)} integer 5 \
        diagnostics.stderr_ram_buffer_mib {Process diagnostics: bounded RAM buffer (MiB)} integer 8] {
        set field [dict create group Runtime label $label type $type default $default scope user application on_apply]
        if {$id eq {diagnostics.stderr_log_directory}} {dict set field validator ::GX::stderrDiagnosticsDirectoryValidate}
        if {$type eq {integer}} {dict set field min 1;dict set field max [expr {$id eq {diagnostics.stderr_max_files}?100:($id eq {diagnostics.stderr_ram_buffer_mib}?64:1024)}]}
        configurationRegister $id $field
    }
    foreach kind {markdown html} {configurationRegister runtime.${kind}_viewer [dict create group Runtime label "[string totitle $kind] Dataset viewer (internal or argv prefix)" type string default internal scope user]}
    sourceSurfaceConfigurationRegister
    configurationRegister ui.projects.organization [dict create group General label {Project navigator state} type string default {selected {} opened {} y 0 query {}} scope user scopes {user} application on_reopen validator ::GX::projectOrganizationGuiStateValidate]
    foreach {id label type default} {printing.dock_width {Print Studio dock width (px)} integer 350 printing.log_height {Print Studio diagnostics height (px)} integer 150 printing.cups_timeout_ms {CUPS operation timeout (ms)} integer 3000 printing.log_visible {Show Print Studio diagnostics} boolean 0 printing.last_printer {Last verified printer} string {} printing.capabilities_cache {Verified printer metadata cache} string {}} {
        configurationRegister $id [dict create group Printing label $label type $type default $default scope user scopes {user} application immediate]
    }
    set home [configurationHome]
    set threads [parallelExecutionHardwareThreads]
    foreach {id label type default} {
        ui.graphics_profile {Intensive graphical update profile} string Low
        ui.adaptive_grid_density {Adaptive Grid Density} boolean 1
        ui.theme {Theme} string system
        ui.font_family {Proportional GUI font family} string system
        ui.font_size {GUI font size (points)} string system
        ui.x11_tooltip_opaque {Opaque tooltip painting} boolean 1
        ui.x11_tooltip_premap {Position tooltip before mapping} boolean 1
        ui.x11_popup_repair_enabled {Enable remote X11 popup recovery} boolean 1
        ui.x11_popup_repair_delay_ms {Delay after popup mapping (ms)} integer 150
    } {
        configurationRegister $id [dict create group Appearance label $label type $type default $default scope user]
    }
    foreach {id group label type default scope} [list \
        storage.session_root Storage {Session and Project root} path {} user \
        storage.temp_dir Storage {Temporary directory} path [file join $home .cache gxtxt_pipeline tmp] user \
        storage.cache_dir Storage {Cache directory} path [file join $home .cache gxtxt_pipeline] user \
        storage.export_dir Storage {Default export directory} path {} user \
        storage.package_dir Storage {Framework package directory} path [file join $::GX::scriptDir plugin_packages] framework \
        runtime.octave Runtime {Octave CLI} command auto user \
        runtime.python Runtime {Python} command auto user \
        runtime.latex Runtime {LaTeX build driver / engine} command auto user \
        runtime.bibtex Runtime {BibTeX bibliography tool} command auto user \
        runtime.biber Runtime {Biber bibliography tool} command auto user \
        runtime.ffmpeg Runtime {FFmpeg} command auto user \
        runtime.ffprobe Runtime {FFprobe} command auto user \
        runtime.tesseract Runtime {Tesseract OCR} command auto user \
        runtime.spice Runtime {SPICE tool} command auto user \
        runtime.gmsh Runtime {Gmsh mesh generator} command auto user \
        runtime.getdp Runtime {GetDP finite element solver} command auto user \
        runtime.mpi Runtime {MPI launcher} command auto user \
        runtime.magick Runtime {ImageMagick} command auto user \
        runtime.pdftoppm Runtime {PDF thumbnailer} command auto user \
        runtime.mutool Runtime {MuPDF tools} command auto user \
        runtime.qpdf Runtime {QPDF} command auto user \
        acquisition.ram_mib Runtime {RAM budget (MiB)} integer 2048 user \
        acquisition.max_jobs Runtime {Maximum concurrent acquisition jobs} integer 8 user \
        dataset.registry_cache_mib Runtime {RAM budget (MiB)} integer 512 user \
        computation.default_workers Computation {Default workers} integer [expr {max(1, int(ceil($threads * 0.8)))}] user \
        computation.max_workers Computation {Maximum workers} integer $threads user \
        libraries.scientific_root Libraries {GX-TXT Library Root} path [file join [expr {[info exists ::env(XDG_DATA_HOME)] ? $::env(XDG_DATA_HOME) : [file join $home .local share]}] gxtxt_pipeline scientific_libraries] user \
        scripts.user_root Scripts {User script library} path [file join $home gxtxt scripts] user \
        features.script_workspace Scripts {Show Script Workspace in Analysis} boolean 0 user \
        preview.cache_enabled Viewers {Prepare Dataset previews after publication} boolean 1 user \
        preview.cache_mib Viewers {Session Preview cache limit (MiB, 0 = unlimited)} integer 0 user \
        plugins.package_chooser_directory Modules {Default plugin package directory} path {} user \
        viewers.text Viewers {Text / CSV viewer} command auto user \
        viewers.image Viewers {Image viewer} command auto user \
        viewers.pdf Viewers {PDF viewer} command auto user \
        viewers.audio Viewers {Audio viewer} command auto user \
        viewers.video Viewers {Video viewer} command auto user \
        viewers.spectrum Viewers {Spectrum viewer} command auto user \
        viewers.binary Viewers {Binary / HDF5 viewer} command auto user \
        viewers.native2d.category_cache_mib Viewers {Native 2D category cache (MiB, 0 = unlimited)} integer 8 user \
        viewers.native2d.category_cache_entries Viewers {Native 2D category cache keys per column (0 = unlimited)} integer 4096 user \
        viewers.native2d.raster_cache_entries Viewers {Native 2D reference images per renderer (0 = unlimited)} integer 256 user \
        viewers.native2d.raster_preview_cache_entries Viewers {Native 2D reference preview frames per canvas (0 = unlimited)} integer 32 user \
        viewers.native2d.raster_preview_cache_mib Viewers {Native 2D reference preview cache per canvas (MiB, 0 = unlimited)} integer 512 user \
        viewers.native3d.glyph_batch_instances Viewers {Native 3D GPU instances per draw (0 = automatic)} integer 0 user \
        viewers.native3d.shadow_map_side Viewers {Native 3D shadow map side in pixels (0 = automatic)} integer 0 user \
        viewers.native3d.maximum_peels Viewers {Native 3D depth peeling passes (0 = unlimited)} integer 64 user \
        viewers.native3d.overlay_markers Viewers {Native 3D viewport markers (0 = unlimited)} integer 32768 user \
        viewers.native3d.overlay_measurements Viewers {Native 3D viewport measurements (0 = unlimited)} integer 32768 user \
        viewers.native3d.overlay_gizmos Viewers {Native 3D viewport gizmos (0 = unlimited)} integer 1024 user \
        viewers.native3d.overlay_segments Viewers {Native 3D section and profile line segments (0 = unlimited)} integer 4000000 user \
        viewers.native2d.grid_cartesian_lines Viewers {Native 2D Cartesian grid lines per axis (0 = unlimited)} integer 1024 user \
        viewers.native2d.grid_polar_rings Viewers {Native 2D polar grid rings (0 = unlimited)} integer 24 user \
        viewers.native2d.grid_polar_radials Viewers {Native 2D polar grid radials (0 = unlimited)} integer 64 user \
        viewers.native2d.grid_polar_ring_segments Viewers {Native 2D segments per polar grid ring} integer 64 user \
        viewers.native2d.reference_raster_mib Viewers {Native 2D reference image source budget (MiB, 0 = unlimited)} integer 1024 user \
        viewers.native2d.framebuffer_mib Viewers {Native 2D RGBA frame budget (MiB, 0 = unlimited)} integer 512 user \
        viewers.native2d.raster_cache_mib Viewers {Native 2D reference image cache per renderer (MiB, 0 = unlimited)} integer 1024 user \
        viewers.native2d.canvas_sample_points Viewers {Native 2D Canvas sampled points per object} integer 4096 user \
        viewers.native2d.canvas_scene_objects Viewers {Native 2D Canvas objects per scene (0 = unlimited)} integer 65536 user \
        viewers.native2d.canvas_scene_points Viewers {Native 2D Canvas geometry points per scene (0 = unlimited)} integer 16000000 user \
        viewers.native2d.series_objects Viewers {Native 2D series result objects (0 = unlimited)} integer 65536 user \
        viewers.native2d.series_points Viewers {Native 2D series copied geometry points (0 = unlimited)} integer 16000000 user \
        viewers.native2d.canvas_observation_mib Viewers {Native 2D Canvas native observation per object (MiB) (0 = unlimited)} integer 512 user \
        viewers.native2d.canvas_color_entries Viewers {Native 2D Canvas color cache entries (0 = unlimited)} integer 16384 user \
        viewers.native2d.canvas_assets_mib Viewers {Native 2D Canvas display assets (MiB, 0 = unlimited)} integer 1024 user \
        viewers.native2d.canvas_asset_entries Viewers {Native 2D Canvas display asset count (0 = unlimited)} integer 16384 user \
        viewers.native2d.canvas_source_encoded_mib Viewers {Native 2D Canvas encoded image budget (MiB, 0 = unlimited)} integer 512 user \
        viewers.mesh Viewers {3D mesh viewer} command auto user] {
        configurationRegister $id [dict create group $group label $label type $type default $default scope $scope]
    }
    foreach {key label type default} {
        preset {Graphics preset} string High
        execution {Rendering execution} string Auto
        normal_quality {Normal geometry quality} string High
        interaction_lod {Interactive LOD} string On
        interaction_quality {Interaction quality} string Medium
        msaa {MSAA} string 4x
        transparency {Transparency quality} string {Depth peeling}
        shadow_rendering {Shadow rendering} string {Opaque and translucent objects}
        export_supersampling {Export supersampling factor} integer 1
        display_triangle_budget {Display triangle budget} integer 110000000
        gpu_budget_mib {GPU budget (MiB, auto = 75% of VRAM, 0 = unlimited)} string auto
        worker_rss_budget_mib {External renderer RSS budget (MiB)} integer 4096
        worker_address_space_budget_mib {Export/external address space (MiB)} integer 8192
        worker_smp_threads {External Native 3D CPU threads on Linux (0 = automatic)} integer 0
        viewport_workers {Independent Native 3D viewports (0 = unlimited)} integer 8
        framebuffer_mib {Native 3D RGBA frame budget (MiB, 0 = unlimited)} integer 1024
        texture_source_mib {Native 3D encoded texture budget per image (MiB, 0 = unlimited)} integer 512
        texture_decode_mib {Native 3D decoded texture budget per image (MiB, 0 = unlimited)} integer 1024
        scientific_input_elements {Native 3D scientific input points or cells (0 = unlimited)} integer 8000000
        scientific_surface_elements {Native 3D scientific surface points or cells (0 = unlimited)} integer 16000000
        scientific_volume_points {Native 3D scientific volume points (0 = unlimited)} integer 10000000
        scientific_tube_lines {Native 3D scientific tube lines (0 = unlimited)} integer 300000
        scientific_tube_points {Native 3D scientific tube input points (0 = unlimited)} integer 600000
        scientific_sphere_glyphs {Native 3D scientific sphere glyphs (0 = unlimited)} integer 500000
        scientific_vector_glyphs {Native 3D scientific vector glyphs (0 = unlimited)} integer 200000
        scientific_source_mib {Native 3D encoded scientific source per dataset (MiB) (0 = unlimited)} integer 1024
        scientific_decode_mib {Native 3D decoded scientific data per dataset (MiB) (0 = unlimited)} integer 2048
        scientific_source_points {Native 3D scientific source points per dataset (0 = unlimited)} integer 32000000
        scientific_source_cells {Native 3D scientific source cells per dataset (0 = unlimited)} integer 32000000
        scientific_source_references {Native 3D scientific source cell references per dataset (0 = unlimited)} integer 128000000
        scientific_source_arrays {Native 3D scientific source arrays (0 = unlimited)} integer 512
        scientific_source_components {Native 3D scientific source components per array (0 = unlimited)} integer 64
        lod_cache_entries {Native 3D RAM geometry cache entries (0 = unlimited)} integer 4096
        lod_cache_mib {Native 3D RAM geometry cache (MiB, 0 = unlimited)} integer 4096
        lod_preparation_workers {Native 3D geometry preparation workers (0 = automatic)} integer 8
        mesh_cache_payload_mib {Native 3D mesh disk cache per entry (MiB, 0 = unlimited)} integer 0
        model_source_mib {Native 3D encoded OBJ STL or STEP input per model (MiB) (0 = unlimited)} integer 1024
        mesh_import_mib {Native 3D decoded OBJ or STL import workspace (MiB) (0 = unlimited)} integer 4096
        step_assembly_nodes {Native 3D sTEP assembly nodes per document (0 = unlimited)} integer 250000
        model_tessellation_triangles {Native 3D cAD tessellation triangles per model (0 = unlimited)} integer 16000000
        model_tessellation_mib {Native 3D cAD tessellation output per model (MiB) (0 = unlimited)} integer 2048
        scientific_cache_payload_mib {Native 3D scientific disk cache per entry (MiB, 0 = unlimited)} integer 0
        timeline_cache_entries {Native 3D timeline cache frames (0 = unlimited)} integer 512
        timeline_cache_mib {Native 3D timeline cache (MiB, 0 = unlimited)} integer 2048
    } {
        configurationRegister viewers.native3d.$key [dict create group Viewers label $label type $type default $default scope user]
    }
    configurationRegister graphics.resources.preset [dict create group Viewers label {Memory and resources preset} type string default Medium scope user]
    configurationRegister graphics.cache.disk_mib [dict create group Maintenance label {Persistent graphics cache maximum (MiB, 0 = unlimited)} type integer default 0 scope user]
    configurationRegister graphics.cache.retention_days [dict create group Maintenance label {Expire after last use (days, 0 = disabled)} type integer default 30 scope user]
}

proc ::GX::configurationLoad {{preservePreview 0}} {
    variable configurationLoaded
    variable configurationSaved
    variable configurationValues
    variable configurationSchema
    variable configurationWarnings
    if {![string is boolean -strict $preservePreview]} {error {Preview preservation flag must be boolean}}
    if {!$preservePreview} {_modulePreviewRequireHost}
    set retainedPreview [_modulePreviewChoices]
    set configurationWarnings {}
    set configurationSaved [dict create]
    set path [configurationPath]
    if {[file isfile $path]} {
        set ini [parseIni $path]
        dict for {key value} $ini {
            if {[string match {user.*} $key]} {
                dict set configurationSaved [string range $key 5 end] $value
            }
        }
    }
    set configurationValues [dict create]
    set configurationSchema [dict create]
    set ::GX::configurationFieldsByModule {}
    configurationRegisterBuiltins
    if {$preservePreview} {dict set configurationValues preview.module_enabled [configurationValidate preview.module_enabled $retainedPreview]}
    if {[llength [info commands ::GX::viewerCommandSchemasRestore]]} {viewerCommandSchemasRestore}
    dict set configurationValues viewers.native3d.preset [native3dGraphicsPresetDetect $configurationValues]
    set resourcePreset [dict get $configurationValues graphics.resources.preset]
    if {![dict exists $configurationSaved graphics.resources.preset]} {
        set medium [graphicsResourcePresetFields Medium]
        set legacy [dict merge $medium {viewers.native3d.gpu_budget_mib 512 viewers.native3d.display_triangle_budget 1000000}]
        # The previous shipped defaults become Medium. Explicit non-default
        # allocations in an existing profile migrate to Custom.
        dict for {id fallback} $legacy {
            if {[dict exists $configurationSaved $id] && [dict get $configurationValues $id] ni [list $fallback [dict get $medium $id]]} {
                set resourcePreset Custom
                break
            }
        }
    }
    if {$resourcePreset ne {Custom}} {
        set configurationValues [dict merge $configurationValues [graphicsResourcePresetFields $resourcePreset]]
    }
    dict set configurationValues graphics.resources.preset $resourcePreset
    set configurationLoaded 1
    _modulePreviewSyncProjection
    configurationApply
    return $configurationValues
}

proc ::GX::configurationApply {} {
    variable cfg
    variable workspaceDir
    # Named Storage Profiles are applied host preferences. Session initialization
    # may reload user defaults, but must not silently replace that profile's root.
    set named [expr {[info exists ::GX::workspaceProfileCurrent] && $::GX::workspaceProfileCurrent ne {}}]
    set root [configurationGet storage.session_root]
    if {$named && [info exists workspaceDir(session_root)] && $workspaceDir(session_root) ne {}} {
        set cfg(output_root) $workspaceDir(session_root)
    } elseif {$root ne ""} {
        set cfg(output_root) $root
        if {!$named} {set workspaceDir(session_root) $root}
    }
    set export [configurationGet storage.export_dir]
    if {$named && [info exists workspaceDir(export_dir)] && $workspaceDir(export_dir) ne {}} {set cfg(export_dir) $workspaceDir(export_dir)} elseif {$export ne ""} {set cfg(export_dir) $export}
    set ::env(GXTXT_SCIENTIFIC_LIBRARY_ROOT) [configurationGet libraries.scientific_root]
    configurationApplyRuntime
    if {[llength [info commands ::GX::_graphicsCacheReschedule]]} {_graphicsCacheReschedule}
    if {[llength [info commands ::GX::stderrDiagnosticsConfigurationApply]]} {stderrDiagnosticsConfigurationApply}
    # Theme/font changes are startup-only. Recovery policy is safe for subsequent
    # maps immediately; Session/default reloads must not restyle existing windows.
    if {[llength [info commands winfo]] && [winfo exists .] &&
        [info exists ::GX::ui(appearanceInitialized)]} {uiFieldComboboxInstall}
}

proc ::GX::configurationApplyRuntime {} {
    variable cfg
    if {[info commands ::GX::_sessionInspectionRegistryApplyBudget] ne {}} {_sessionInspectionRegistryApplyBudget}
    if {[catch {set cfg(octave_cmd) [runtimeToolResolve octave]} reason]} {
        set cfg(octave_cmd) ""
        lappend ::GX::configurationWarnings "runtime.octave: $reason"
    }
    parallelExecutionConfigure [dict create \
        max_workers [configurationGet computation.max_workers] \
        default_workers [configurationGet computation.default_workers]]
}

proc ::GX::configurationTempDirectory {} {
    set value [string trim [configurationGet storage.temp_dir]]
    if {$value eq ""} { error "Configure a temporary directory in Configuration > Storage." }
    set path [file normalize $value]
    file mkdir $path
    return $path
}

proc ::GX::configurationCacheDirectory {} {
    set value [string trim [configurationGet storage.cache_dir]]
    if {$value eq ""} { error "Configure a cache directory in Configuration > Storage." }
    set path [file normalize $value]
    file mkdir $path
    return $path
}

proc ::GX::configurationSave {{fields {}} {apply 1}} {
    variable configurationSchema
    variable configurationValues
    variable configurationSaved
    if {$fields eq {} || {preview.module_enabled} in $fields} {_modulePreviewRequireHost}
    if {![string is boolean -strict $apply]} {error {Configuration apply flag must be boolean}}
    foreach id $fields {
        if {![dict exists $configurationSchema $id] || [dict get $configurationSchema $id scope] ni {user module}} {error "Cannot persist Configuration field: $id"}
    }
    set path [configurationPath]
    if {[file exists $path] && ![file isfile $path]} {error {Configuration target is not a regular file}}
    file mkdir [file dirname $path]
    set temp "${path}.[pid].tmp"
    set fd [open $temp w]
    fconfigure $fd -encoding utf-8 -translation lf
    try {
        puts $fd "; GX-TXT Configuration API v1 user defaults"
        puts $fd "\[user\]"
        set saved $configurationSaved
        dict for {id descriptor} $configurationSchema {
            if {[dict get $descriptor scope] in {user module} && ($fields eq {} || $id in $fields)} {dict set saved $id [configurationValidate $id [dict get $configurationValues $id]]}
        }
        foreach id [lsort -dictionary [dict keys $saved]] {putKV $fd $id [dict get $saved $id]}
    } finally { close $fd }
    set existed [file isfile $path]
    set backup ${path}.[pid].previous
    if {$existed} {file copy -force -- $path $backup}
    try {
        file rename -force -- $temp $path
        if {$apply} {configurationApply}
        set configurationSaved $saved
    } on error {message options} {
        if {$existed} {file rename -force -- $backup $path} else {file delete -force -- $path}
        return -options $options $message
    } finally {file delete -force -- $temp $backup}
    return $path
}

proc ::GX::runtimeToolDetect {name} {
    if {$name eq {quantitative_raster_native}} {
        # This trusted CORE tool has one bundled identity. It is never resolved
        # from a caller path, configurable command or the executable search path.
        set path [file join $::GX::scriptDir core quantitative_raster_native gxtxt_quantitative_extract]
        if {[file isfile $path] && [file type $path] ne {link} && [file executable $path]} {return [file normalize $path]}
        return {}
    }
    if {$name eq {magick} && $::tcl_platform(platform) eq {unix} && $::tcl_platform(os) eq {Linux} && $::tcl_platform(machine) in {x86_64 amd64}} {
        # AUTO only: runtimeToolResolve preserves explicit administrator values.
        # The unchanged signed managed engine owns its closure validation.
        set managedPlatform 0
        if {[file isfile /etc/os-release]} {
            set releaseChannel [open /etc/os-release r]
            try {set release [read $releaseChannel 16385]} finally {close $releaseChannel}
            if {[string length $release] <= 16384 && [regexp -line {^ID="?debian"?$} $release] && [regexp -line {^VERSION_ID="?13"?$} $release]} {set managedPlatform 1}
        }
        if {$managedPlatform} {
            set managed [file join $::GX::scriptDir core runtime imagemagick_q16hdri_debian13_amd64 bin magick]
            if {![file isfile $managed] || [file type $managed] eq {link} || ![file executable $managed]} {error {Managed ImageMagick runtime is missing or nonordinary; repair the installation or select an explicit administrator runtime.}}
            return [file normalize $managed]
        }
    }
    set candidates [dict create octave {octave octave-cli} python {python3 python} \
        ffmpeg {ffmpeg} ffprobe {ffprobe} tesseract {tesseract} spice {ngspice} gmsh {gmsh} getdp {getdp} mpi {mpirun mpiexec} latex {latexmk pdflatex xelatex lualatex} bibtex {bibtex} biber {biber} \
        magick {magick} pdftoppm {pdftoppm} mutool {mutool} qpdf {qpdf}]
    if {![dict exists $candidates $name]} { error "Unknown runtime tool '$name'." }
    if {$::tcl_platform(platform) eq "windows"} {
        set installation [file dirname $::GX::scriptDir]
        set localNames [dict create \
            octave {runtime/octave/Octave-11.3.0/mingw64/bin/octave-cli.exe} \
            python {runtime/msys64/ucrt64/bin/python.exe} \
            ffmpeg {tools/ffmpeg/ffmpeg.exe} ffprobe {tools/ffmpeg/ffprobe.exe} \
            tesseract {runtime/msys64/ucrt64/bin/tesseract.exe} \
            spice {runtime/msys64/ucrt64/bin/ngspice.exe} \
            mpi {runtime/msys64/ucrt64/bin/mpiexec.exe} \
            magick {runtime/msys64/ucrt64/bin/magick.exe} \
            pdftoppm {runtime/msys64/ucrt64/bin/pdftoppm.exe} \
            mutool {runtime/msys64/ucrt64/bin/mutool.exe} \
            qpdf {runtime/msys64/ucrt64/bin/qpdf.exe}]
        set localPath {}
        if {[dict exists $localNames $name]} {set localPath [file join $installation [dict get $localNames $name]]}
        if {[file isfile $localPath]} { return [file normalize $localPath] }
    }
    foreach command [dict get $candidates $name] {
        set resolved [auto_execok $command]
        if {$resolved ne ""} { return $resolved }
    }
    if {$name eq "octave" && $::tcl_platform(platform) eq "windows"} {
        set known {C:/Program Files/GNU Octave/Octave-11.3.0/mingw64/bin/octave-cli.exe}
        if {[file isfile $known]} { return $known }
    }
    return ""
}

proc ::GX::runtimeToolResolve {name} {
    if {$name eq {quantitative_raster_native}} {return [runtimeToolDetect $name]}
    set value [configurationGet runtime.$name]
    if {$value eq "auto" || $value eq ""} { return [runtimeToolDetect $name] }
    if {[file isfile $value]} { return $value }
    set found [auto_execok $value]
    if {$found ne ""} { return $found }
    error "Configured runtime tool '$name' was not found: $value"
}

proc ::GX::runtimeToolRequired {name} {
    set path [runtimeToolResolve $name]
    if {$path eq ""} { error "Required runtime tool '$name' is unavailable; configure it in Configuration > Runtime." }
    return $path
}

proc ::GX::runtimeToolStatus {name} {
    if {[catch {set path [runtimeToolResolve $name]} reason] || $path eq ""} {
        return [dict create available 0 path "" message [expr {[info exists reason] ? $reason : "Not detected"}]]
    }
    set flag [expr {$name in {ffmpeg ffprobe} ? "-version" : ($name in {pdftoppm mutool} ? "-v" : "--version")}]
    if {[catch {exec $path $flag 2>@1} output]} {
        if {$name eq {spice}} {return [dict create available 0 path $path message "Found $path; version test failed: [lindex [split $output "\n"] 0]"]}
        return [dict create available 0 path $path message [lindex [split $output "\n"] 0]]
    }
    if {$name eq {spice}} {
        # NGspice surrounds its version banner with a line of asterisks.
        foreach line [split $output "\n"] {
            set line [string trim $line "* \t\r"]
            if {[regexp -nocase {ngspice[-[:space:]]+[0-9]} $line]} {return [dict create available 1 path $path version $line]}
        }
        return [dict create available 1 path $path version {NGspice responded; version not advertised}]
    }
    return [dict create available 1 path $path version [lindex [split $output "\n"] 0]]
}

proc ::GX::defaults_before_core_ui_surfaces {} {
    set preservePreview $::GX::configurationLoaded
    ::GX::defaults_before_configuration_v1
    configurationLoad $preservePreview
}

proc ::GX::openSessionPath {path} {
    set result [::GX::openSessionPath_before_configuration_v1 $path]
    # Session manifests may carry an old machine's runtime path. A configured
    # user override remains authoritative for this installation after reopen.
    if {$::GX::configurationLoaded} { configurationApply }
    return $result
}

source [file join [file dirname [info script]] configuration_modules_v1.tcl]
source [file join [file dirname [info script]] configuration_viewer_commands.tcl]
source [file join [file dirname [info script]] configuration_latex_v1.tcl]
