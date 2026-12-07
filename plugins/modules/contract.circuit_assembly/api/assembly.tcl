# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::CircuitAssembly {
    variable executable [file normalize [file join [file dirname [info script]] .. runtime circuit-assembly]]
    variable packageCatalog [file normalize [file join [file dirname [info script]] .. .. domain.electronics native packages.json]]
    variable packageRoot {}
    variable packageSnapshot {}
    variable module contract.circuit_assembly
    variable resourceShape {record {kind text role text label text dataset_id text experiment_id text library_id text entry_id text revision text contract text sha256 text format text path text read_kind text color_array text source_ids {array text}}}
    variable jobs {}
}
proc ::GX::CircuitAssembly::apiInfo {} {
    return [dict create api_id CIRCUIT_ASSEMBLY_API_v1 api_version 1 contract circuit.assembly \
        schema gxtxt.circuit_assembly.v1 operations {read discover propose edit save resolve scene mechanicalCatalog} \
        authority {Dataset File Publication, Scientific Libraries and session-local source identities}]
}
proc ::GX::CircuitAssembly::get {object key {default {}}} {
    ::GX::datasetPublicationV2DictDefault $object $key $default
}
proc ::GX::CircuitAssembly::readText {path} {
    set channel [open $path rb]
    try {return [encoding convertfrom utf-8 [::read $channel]]} finally {close $channel}
}
proc ::GX::CircuitAssembly::decode {json} {
    ::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $json]
}
proc ::GX::CircuitAssembly::object {fields} {::GX::nativeWorkspaceJsonEncode [list object $fields]}
proc ::GX::CircuitAssembly::read {id} {
    set payload [::GX::sessionInspectionDatasetPayload $id]
    if {[dict get $payload contract] ne {circuit.assembly} || [dict get $payload format] ne {json}} {
        error {Select a Circuit Assembly Dataset.}
    }
    set bytes [readText [dict get $payload path]]
    if {[::GX::_datasetPreviewDerivedDigest $::GX::currentSession $bytes] ne [dict get $payload sha256]} {
        error {Circuit Assembly changed while reading. Reopen it.}
    }
    set graph [decode $bytes]
    if {[dict get $graph schema] ne {gxtxt.circuit_assembly.v1} || [dict get $graph version] != 1 || [dict get $graph id] ne $id} {
        error {Unsupported Circuit Assembly contract or Dataset identity.}
    }
    return [dict create dataset_id $id sha256 [dict get $payload sha256] graph $graph json $bytes]
}
proc ::GX::CircuitAssembly::role {id contract format record} {
    switch -- $contract {
        geometry.pcb {return pcb}
        circuit.netlist {
            set metadata [::GX::_datasetMetadataReadRecord $::GX::currentSession $id $record]
            if {[get $metadata netlist.source_kind] eq {schematic_connectivity} ||
                [get $metadata netlist.format] in {kicadxml kicadsexpr eagle} ||
                [get $metadata netlist.dialect] in {kicad eagle}} {return cad_netlist}
            if {[string match *.schematic $id]} {return cad_netlist}
            return spice_netlist
        }
        electronics.component.record - electronics.heatsink {return component_definition}
        electronics.cable {return cable_definition}
        mechanical.component {return mechanical_definition}
        electronics.perfboard {return perfboard_design}
    }
    if {$format eq {csv} && ([string match *.cables $id] || [string match *.cable-paths $id])} {return wiring}
    if {$format in {step stp stl obj vtp vtu}} {
        if {[string match *.package_geometry.* $id]} {return package_geometry}
        if {[string match *.enclosure-* $id]} {return enclosure}
        if {[string match *.transformer.* $id]} {return transformer}
        if {[string match *heatsink* $id]} {return thermal_geometry}
        if {[string match *.cable-* $id]} {return wiring}
        return geometry
    }
    if {[string match *steel-reference* $id] || [string match *magnetic-material* $id]} {return material}
    if {[string match *conditions* $id] || [string match document.* $contract]} {return documentation}
    if {[llength [get $record source_dataset_ids]] || $format eq {hdf5} || [string match spectrum.* $contract]} {return result}
    return supporting_data
}
proc ::GX::CircuitAssembly::discover {{ids {}}} {
    set session [::GX::sessionInspectionCurrentSession]
    set records [::GX::_sessionInspectionDatasetRecords $session $ids]
    set rows {}
    foreach id [lsort -dictionary [dict keys $records]] {
        set record [dict get $records $id]
        set contract [get $record contract [get $record kind table.generic]]
        set sha [string tolower [get $record canonical_sha256 [get $record sha256]]]
        set format [string tolower [get $record format]]
        if {$contract eq {circuit.assembly} || ![regexp {^[a-f0-9]{64}$} $sha]} continue
        set role [role $id $contract $format $record]
        set label $id
        if {$role eq {package_geometry} && [regexp {\.package_geometry\.(.+)$} $id -> model]} {set label "$model.step"}
        set row [dict create dataset_id $id kind dataset label $label contract $contract sha256 $sha \
            role $role format [expr {$format eq {stp} ? {step} : $format}] source_ids [::GX::splitList [get $record source_dataset_ids]]]
        if {$contract eq {geometry.mesh} && $format in {vtp vtu vti}} {
            set metadata [::GX::_datasetMetadataReadRecord $session $id $record]
            set colors [get $metadata geometry.color_array]
            if {$colors ne {} && [regexp {^[A-Za-z0-9._-]+$} $colors]} {dict set row color_array $colors}
        }
        set content [expr {$contract in {geometry.pcb circuit.netlist electronics.component.record electronics.heatsink electronics.cable mechanical.component} && $format in {json electronics.component.record electronics.heatsink}}]
        if {[get $record storage_provider] ne {remote} &&
            ($content || ($role eq {wiring} && $format eq {csv})) &&
            ![catch {::GX::_sessionInspectionDatasetLocationFromRecord $session $id $record} location]} {
            dict set row path [dict get $location path]
            dict set row read_kind [expr {$content ? {json} : {cable}}]
            if {$contract eq {circuit.netlist} && $role eq {spice_netlist}} {
                # Netlist imports publish language/source-kind metadata. Older
                # records without that field are classified by the native reader.
                dict set row role spice_netlist
            }
        }
        lappend rows $row
    }
    return $rows
}
proc ::GX::CircuitAssembly::resourceNode {row} {
    variable resourceShape
    ::GX::nativeWorkspaceEncode $resourceShape $row
}
proc ::GX::CircuitAssembly::manifest {id title rows} {
    set nodes [lmap row $rows {resourceNode $row}]
    return [list object [dict create id [list text $id] title [list text $title] resources [list array $nodes]]]
}
proc ::GX::CircuitAssembly::workFiles {json} {
    set dir [file join [::GX::configurationCacheDirectory] circuit_assembly_work]
    file mkdir $dir
    set fd [file tempfile path [file join $dir input-XXXXXX]]
    try {
        fconfigure $fd -encoding utf-8 -translation lf
        puts -nonewline $fd $json
    } finally {close $fd}
    return [list $path "$path.out"]
}
proc ::GX::CircuitAssembly::run {command json} {
    variable executable
    lassign [workFiles $json] path output
    try {
        exec -- $executable $command $path $output
        return [readText $output]
    } finally {file delete -- $path $output}
}
proc ::GX::CircuitAssembly::propose {id title {ids {}} {rows {}}} {
    if {$rows eq {}} {set rows [discover $ids]}
    set message [::GX::nativeWorkspaceJsonEncode [manifest $id $title $rows]]
    return [run build $message]
}
proc ::GX::CircuitAssembly::mechanicalCatalog {} {
    variable mechanicalProfileCache
    if {![info exists mechanicalProfileCache]} {
        set mechanicalProfileCache [decode [run mechanical_catalog {{}}]]
    }
    return $mechanicalProfileCache
}
proc ::GX::CircuitAssembly::editNode {fields} {
    set typed {}
    dict for {key value} $fields {
        switch -- $key {
            ids - targets - geometry {set type {array text}}
            transform_mm {set type {array real}}
            mechanical {
                set format {record {shape text profile text material text width_mm real height_mm real thickness_mm real
                    x_mm real y_mm real z_mm real angle_deg real tilt_x_deg real tilt_y_deg real conductivity_s_m real
                    relative_permeability real contact_surface text interface_material text contact_resistance_k_w real}}
                dict set typed $key [::GX::nativeWorkspaceEncode $format $value]
                continue
            }
            route {
                set format {record {a_object text a_terminal text a_offset {array real} b_object text b_terminal text b_offset {array real}
                    a_contacts {array {record {contact text object text terminal text}}}
                    b_contacts {array {record {contact text object text terminal text}}}
                    via {array {array real}} waypoints {array {record {xyz {array real} object text terminal text offset {array real}}}}
                    net text bundle text length_mode text length_mm real pull_n real min_bend_radius_mm real
                    sheath_modulus_mpa real sheath_area_mm2 real insulation_modulus_mpa real insulation_area_mm2 real
                    bending_n_mm2 real max_moment_nmm real max_bend_strain real max_pull_strain real bond_a text bond_b text}}
                dict set typed $key [::GX::nativeWorkspaceEncode $format $value]
                continue
            }
            resource {dict set typed $key [resourceNode $value];continue}
            request {
                dict set typed $key [manifest [dict get $value id] [dict get $value title] [dict get $value resources]]
                continue
            }
            default {set type text}
        }
        dict set typed $key [::GX::nativeWorkspaceEncode $type $value]
    }
    return [list object $typed]
}
proc ::GX::CircuitAssembly::edit {json fields} {
    return [run edit [object [dict create graph [::GX::nativeWorkspaceJsonDecode $json] edit [editNode $fields]]]]
}
proc ::GX::CircuitAssembly::editBatch {json fields} {
    set edits [lmap edit $fields {editNode $edit}]
    return [run edit [object [dict create graph [::GX::nativeWorkspaceJsonDecode $json] edits [list array $edits]]]]
}
proc ::GX::CircuitAssembly::save {json {expected {}}} {
    variable module
    set session [::GX::sessionInspectionCurrentSession]
    set content [run validate $json]
    set graph [decode $content]
    set id [dict get $graph id]
    lassign [workFiles $content] path output
    try {
        return [::GX::datasetAuthorityTransaction $session ::GX::CircuitAssembly::publish $session $module $id $path $graph $expected]
    } finally {file delete -- $path $output}
}
proc ::GX::CircuitAssembly::publish {session module id path graph expected} {
    set existing [::GX::datasetField $id id {}]
    if {$existing ne {} && $expected eq {}} {error {Circuit Assembly already exists. Reopen it before updating.}}
    if {$existing eq {} && $expected ne {}} {error {The Circuit Assembly was removed while it was open.}}
    # Missing or superseded references remain in the portable graph. Only
    # currently registered targets are exposed through framework provenance.
    set ids {}
    foreach resource [dict get $graph resources] {
        if {[dict get $resource kind] ne {dataset}} continue
        set ds [get $resource dataset_id]
        if {$ds ne {} && $ds ne $id && [::GX::datasetField $ds id {}] ne {}} {lappend ids $ds}
    }
    set request [dict create dataset_id $id contract circuit.assembly format json \
        source_file $path storage_kind text media_type application/json source_dataset_ids $ids \
        producer_version 1.0.0 source {Circuit Assembly Workbench} \
        structured_metadata [dict create circuit_assembly.title [dict get $graph title] circuit_assembly.version 1]]
    if {$expected ne {}} {dict set request replace_owned 1;dict set request expected_sha256 $expected}
    return [::GX::datasetFilePublicationPublish $session $module $request]
}
proc ::GX::CircuitAssembly::resolve {reference} {
    if {[dict get $reference kind] eq {library}} {
        set node [::GX::nativeWorkspaceEncode {map text} [dict create library_id [dict get $reference library_id] \
            entry_id [dict get $reference entry_id] revision [get $reference revision] content_sha256 [dict get $reference sha256]]]
        if {[catch {::GX::ScientificLibraryManagerAPIv1::domainRequest detail [object [dict create reference $node]]} entry]} {
            return [dict create status unavailable reason {Pinned Scientific Libraries record is unavailable.}]
        }
        return [dict create status current kind library record $entry]
    }
    set id [dict get $reference dataset_id]
    set session [::GX::sessionInspectionCurrentSession]
    if {[dict get $reference kind] eq {experiment_dataset} &&
        [catch {experimentSession [dict get $reference experiment_id]} session]} {
        return [dict create status missing dataset_id $id]
    }
    if {[catch {::GX::sessionInspectionDataset $id $session} record]} {return [dict create status missing dataset_id $id]}
    if {[dict get $reference sha256] ne [string tolower [get $record canonical_sha256 [get $record sha256]]] ||
        [dict get $reference contract] ne [get $record contract [get $record kind table.generic]]} {
        return [dict create status superseded dataset_id $id]
    }
    return [dict create status current dataset_id $id session $session]
}
proc ::GX::CircuitAssembly::experimentSession {experiment} {
    set manifest [file join [::GX::sessionInspectionCurrentSession] metadata manifest.ini]
    set project [::GX::datasetPublicationV2DictDefault [::GX::parseIni $manifest] project_link.project_id {}]
    if {$project eq {} || [::GX::projectMembershipField $experiment project_id {}] ne $project} {
        error {The pinned experiment does not belong to the active Project.}
    }
    set path [::GX::projectMembershipField $experiment session_path {}]
    if {$path eq {} || ![file isdirectory $path]} {error {The pinned experiment is unavailable.}}
    return $path
}
proc ::GX::CircuitAssembly::experimentResource {experiment id role} {
    set session [experimentSession $experiment]
    set record [::GX::sessionInspectionDataset $id $session]
    set sha [string tolower [get $record canonical_sha256 [get $record sha256]]]
    return [dict create kind experiment_dataset experiment_id $experiment dataset_id $id \
        role $role contract [get $record contract [get $record kind table.generic]] sha256 $sha \
        format [get $record format] label $id source_ids {}]
}
proc ::GX::CircuitAssembly::sceneInputs {graph} {
    set renderResources [lmap r [dict get $graph resources] {
        set contract [dict get $r contract]
        set format [get $r format]
        if {$contract ni {geometry.pcb electronics.component.record electronics.heatsink electronics.cable mechanical.component} &&
            $format ni {step stp stl obj vtp vtu} &&
            [dict get $r role] ni {geometry enclosure package_geometry thermal_geometry transformer reference_transformer_geometry wiring}} continue
        set r
    }]
    set ids {}
    foreach r $renderResources {if {[dict get $r kind] eq {dataset}} {lappend ids [dict get $r dataset_id]}}
    set current {}
    if {$ids ne {}} {foreach row [discover $ids] {dict set current [dict get $row dataset_id] $row}}
    set rows {}
    foreach r $renderResources {
        set id [get $r dataset_id]
        if {[dict get $r kind] eq {experiment_dataset}} {
            if {![catch {experimentResource [dict get $r experiment_id] $id [dict get $r role]} source] &&
                [dict get $source sha256] eq [dict get $r sha256]} {lappend rows $source}
            continue
        }
        if {$id eq {} || ![dict exists $current $id] || [dict get $current $id sha256] ne [dict get $r sha256]} continue
        set row [dict get $current $id]
        dict set row role [dict get $r role]
        lappend rows $row
    }
    return $rows
}
proc ::GX::CircuitAssembly::sceneRequest {json} {
    set graph [decode $json]
    set rows [sceneInputs $graph]
    lassign [packageInputs] packageDigest definitions
    set typed [dict create graph [::GX::nativeWorkspaceJsonDecode $json] resources [list array [lmap r $rows {resourceNode $r}]] \
        package_definitions $definitions]
    set session [::GX::sessionInspectionCurrentSession]
    set root [file join $session cache circuit_assembly]
    if {[file exists $root] && [file type $root] ne {directory}} {error {Circuit Assembly cache must be an ordinary directory.}}
    file mkdir $root
    set engine [::GX::sha256File $::GX::CircuitAssembly::executable]
    # Keep restores warm after title edits and reviews of electrical links.
    set renderEdges [lmap edge [dict get $graph associations] {
        if {[dict get $edge state] ne {confirmed} || [dict get $edge kind] ni {uses_geometry component_definition replaces_geometry}} continue
        list [dict get $edge kind] [dict get $edge from] [dict get $edge to]
    }]
    set key [::GX::_datasetPreviewDerivedDigest $session [list $engine $packageDigest $rows \
        [dict get $graph resources] [dict get $graph objects] $renderEdges]]
    set directory [file join $root $key]
    if {[file exists $directory] && [file type $directory] ne {directory}} {error {Circuit Assembly cache entry is not an ordinary directory.}}
    file mkdir $directory
    return [dict create directory $directory output [file join $directory scene.json] request [object $typed]]
}
proc ::GX::CircuitAssembly::packageInputs {} {
    variable packageCatalog
    variable packageRoot
    variable packageSnapshot
    if {$packageRoot eq {}} {catch {set packageRoot [::GX::ScientificLibraryManagerAPIv1::libraryRoot]}}
    set paths [list $packageCatalog]
    if {$packageRoot ne {}} {lappend paths [file join $packageRoot registry.json]}
    set witness [::GX::_datasetPreviewFileWitness $paths 1]
    if {$witness ne {} && $packageSnapshot ne {} && $witness eq [lindex $packageSnapshot 0]} {
        return [lrange $packageSnapshot 1 end]
    }
    if {[catch {
        set result [::GX::ScientificLibraryManagerAPIv1::domainRequest package_library {{"action":"definitions"}}]
        set definitions [::GX::nativeWorkspaceJsonDecode [dict get $result definitions_json]]
    }]} {
        set raw [::GX::nativeWorkspaceJsonDecode [readText $packageCatalog]]
        set definitions [dict get [lindex $raw 1] package_variants]
    }
    set digest [::GX::_datasetPreviewDerivedDigest $::GX::currentSession [::GX::nativeWorkspaceJsonEncode $definitions]]
    set packageSnapshot [list $witness $digest $definitions]
    return [lrange $packageSnapshot 1 end]
}
proc ::GX::CircuitAssembly::cachedScene {output} {
    if {![file isfile $output] || [file type $output] ne {file}} {return {}}
    if {[catch {decode [readText $output]} scene] || [get $scene schema] ne {gxtxt.assembly_scene.v1}} {return {}}
    foreach layer [dict get $scene layers] {
        if {![dict exists $layer artifact]} continue
        set name [dict get $layer artifact]
        set path [file join [file dirname $output] $name]
        if {[file tail $name] ne $name || ![file isfile $path] || [file type $path] ne {file} ||
            [::GX::_sessionInspectionVerifiedDigest $::GX::currentSession $path [dict get $layer sha256]] ne [dict get $layer sha256]} {return {}}
    }
    return [dict merge $scene [dict create directory [file dirname $output]]]
}
proc ::GX::CircuitAssembly::scene {json {callback {}}} {
    variable executable
    set request [sceneRequest $json]
    set output [dict get $request output]
    set scene [cachedScene $output]
    if {$scene ne {}} {
        if {$callback eq {}} {return $scene}
        after 0 [list {*}$callback [dict create ok 1 scene $scene cache_hit 1]]
        return {}
    }
    lassign [workFiles [dict get $request request]] input temporary
    if {$callback eq {}} {
        try {
            exec -- $executable scene $input $output
            return [cachedScene $output]
        } finally {file delete -- $input}
    }
    if {[catch {::GX::scriptJobAsync [list $executable scene $input $output] {} \
        [list ::GX::CircuitAssembly::sceneDone [::GX::interactiveDocumentSessionToken] $callback $input $output] \
        {timeout_ms 0 max_bytes 8192 separate_stderr 1 process_group 1 ui_lifetime 1 label {Assembly geometry preparation}}} job]} {
        file delete -- $input
        error $job
    }
    return $job
}
proc ::GX::CircuitAssembly::sceneDone {token callback input output result} {
    file delete -- $input
    if {[catch {::GX::interactiveDocumentSessionToken} current] || $current ne $token} return
    if {[dict get $result ok] && ![catch {cachedScene $output} scene] && $scene ne {}} {
        {*}$callback [dict create ok 1 scene $scene cache_hit 0]
        return
    }
    set message [get $result error {Assembly geometry preparation did not produce a readable scene.}]
    set diagnostics [string trim [get $result diagnostic_tail]]
    if {$diagnostics ne {}} {set message "$diagnostics\n$message"}
    {*}$callback [dict create ok 0 error $message]
}
proc ::GX::CircuitAssembly::libraryEntry {reference} {
    set node [::GX::nativeWorkspaceEncode {map text} $reference]
    return [::GX::ScientificLibraryManagerAPIv1::domainRequest detail [object [dict create reference $node]]]
}
