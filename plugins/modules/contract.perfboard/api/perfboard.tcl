# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::Perfboard {
    variable executable [file normalize [file join [file dirname [info script]] .. runtime perfboard]]
    variable pending {}
    variable engine {}
}
proc ::GX::Perfboard::input {json} {
    set fd [file tempfile path]
    try {
        fconfigure $fd -encoding utf-8 -translation lf
        puts -nonewline $fd $json
    } finally {close $fd}
    return $path
}
proc ::GX::Perfboard::contents {path} {
    set fd [open $path rb]
    try {return [encoding convertfrom utf-8 [::read $fd]]} finally {close $fd}
}
proc ::GX::Perfboard::decode {json} {
    return [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $json]]
}
proc ::GX::Perfboard::encode {shape data} {
    return [::GX::nativeWorkspaceJsonEncode [::GX::nativeWorkspaceEncode $shape $data]]
}
proc ::GX::Perfboard::native {operation json} {
    variable executable
    set path [input $json]
    try {
        exec -- $executable $operation $path $path.out
        return [contents $path.out]
    } finally {file delete -- $path $path.out}
}
proc ::GX::Perfboard::catalog {} {
    variable catalog
    if {![info exists catalog]} {set catalog [decode [native catalog {{}}]]}
    return $catalog
}
proc ::GX::Perfboard::read {id} {
    set payload [::GX::sessionInspectionDatasetPayload $id]
    if {[dict get $payload contract] ne {electronics.perfboard} || [dict get $payload format] ne {json}} {
        error {Choose a Perfboard Dataset.}
    }
    set json [contents [dict get $payload path]]
    set session [::GX::sessionInspectionCurrentSession]
    set sha [dict get $payload sha256]
    if {[::GX::_datasetPreviewDerivedDigest $session $json] ne $sha} {error {Perfboard Dataset changed during the read.}}
    set data [decode [native validate $json]]
    if {[dict get $data id] ne $id} {error {Perfboard Dataset identity differs from its stored model.}}
    return [dict create json $json sha256 $sha model $data]
}
proc ::GX::Perfboard::boardCatalog {} {
    set result [::GX::ScientificLibraryManagerAPIv1::domainRequest perfboard_library {{"action":"catalog"}}]
    return [dict create boards_json [dict get $result boards_json] warnings [dict get $result warnings]]
}
proc ::GX::Perfboard::boardRead {id} {
    set payload [::GX::sessionInspectionDatasetPayload $id]
    if {[dict get $payload contract] ne {electronics.perfboard.board} || [dict get $payload format] ne {json}} {
        error {Choose a bare Perfboard Dataset.}
    }
    set sha [dict get $payload sha256]
    set json [contents [dict get $payload path]]
    if {[::GX::_datasetPreviewDerivedDigest [::GX::sessionInspectionCurrentSession] $json] ne $sha} {
        error {Bare Perfboard Dataset changed during the read.}
    }
    set definition [decode [native board_validate $json]]
    if {[dict get $definition id] ne $id} {error {Bare Perfboard Dataset identity differs from its stored definition.}}
    return [dict create json $json sha256 $sha definition $definition]
}
proc ::GX::Perfboard::boardSave {json {expected {}}} {
    set json [native board_validate $json]
    set row [decode $json]
    set id [dict get $row id]
    if {$expected eq {} && [::GX::datasetField $id id {}] ne {}} {
        error {Choose a new Dataset ID or open the bare board before replacing its revision.}
    }
    set file [input $json]
    try {
        publishFile $id electronics.perfboard.board json application/json $file {} $expected             [dict create perfboard.title [dict get $row title] perfboard.boards 1]
    } finally {file delete -- $file}
    return [boardRead $id]
}
proc ::GX::Perfboard::boardModel {json} {return [native board_model $json]}
proc ::GX::Perfboard::edit {operation fields {json {{}}}} {
    set request [dict create operation [list text $operation] fields $fields model [::GX::nativeWorkspaceJsonDecode $json]]
    return [native edit [::GX::nativeWorkspaceJsonEncode [list object $request]]]
}
proc ::GX::Perfboard::report {json} {return [decode [native report $json]]}
proc ::GX::Perfboard::publishFile {id contract format mime path sources {expected {}} {metadata {}}} {
    set session [::GX::sessionInspectionCurrentSession]
    set req [dict create dataset_id $id contract $contract format $format media_type $mime \
         source_file $path storage_kind text producer_version 1.0.0 source {Perfboard Workbench} source_dataset_ids $sources \
         structured_metadata $metadata]
    if {$expected ne {}} {dict set req replace_owned 1;dict set req expected_sha256 $expected}
    return [::GX::datasetFilePublicationPublish $session contract.perfboard $req]
}
proc ::GX::Perfboard::save {json {expected {}}} {
    set json [native validate $json]
    set model [decode $json]
    set id [dict get $model id]
    set sources {}
    foreach edge [dict get $model links] {
        if {[dict get $edge kind] ne {cable}} continue
        ::GX::modulePublicApiActivate contract.cable CABLE_API_v1
        set cable [::GX::Cable::read [dict get $edge dataset_id]]
        if {[dict get $cable sha256] ne [dict get $edge sha256]} {error {A cable Dataset has changed. Rebind the affected route.}}
        lappend sources [dict get $edge dataset_id]
    }
    foreach part [dict get $model parts] {
        if {![dict exists $part component_dataset]} continue
        set reference [dict get $part component_dataset]
        set source [dict get $reference dataset_id]
        set payload [::GX::sessionInspectionDatasetPayload $source]
        if {[dict get $payload contract] ne {electronics.component.record} || 
            [dict get $payload sha256] ne [dict get $reference sha256]} {
            error "Component Dataset '$source' changed. Reassociate the affected placement."
        }
        lappend sources $source
    }
    if {$expected eq {} && [::GX::datasetField $id id {}] ne {}} {error {This Dataset exists. Open its current revision before replacing it.}}
    set file [input $json]
    try {
        publishFile $id electronics.perfboard json application/json $file [lsort -unique $sources] $expected \
             [dict create perfboard.title [dict get $model title] perfboard.boards [llength [dict get $model boards]]]
    } finally {file delete -- $file}
}
proc ::GX::Perfboard::netlist {json} {
    set model [decode $json]
    set id [dict get $model id]
    set stored [read $id]
    if {[dict get $stored json] ne $json} {error {Save the current Perfboard revision before generating a Netlist Dataset.}}
    set target "$id.netlist.[string range [dict get $stored sha256] 0 11]"
    if {[::GX::datasetField $target id {}] ne {}} {
        set metadata [::GX::datasetMetadataRead [::GX::sessionInspectionCurrentSession] $target]
        if {[::GX::datasetPublicationV2DictDefault $metadata netlist.perfboard_export {}] eq {2}} {return $target}
        # Preserve older exports and their references. The current version
        # adds canonical terminal links so it can be opened as an input.
        append target .v2
        if {[::GX::datasetField $target id {}] ne {}} {return $target}
    }
    set path [input [native netlist $json]]
    try {
        publishFile $target circuit.netlist json application/json $path [list $id] {} \
             [dict create netlist.source_kind schematic_connectivity netlist.dialect perfboard netlist.format perfboard_connectivity netlist.perfboard_export 2]
        return $target
    } finally {file delete -- $path}
}
proc ::GX::Perfboard::scenePath {json} {
    variable executable
    variable engine
    set session [::GX::sessionInspectionCurrentSession]
    if {$engine eq {}} {set engine [::GX::sha256File $executable]}
    set key [::GX::_datasetPreviewDerivedDigest $session [list $engine $json]]
    set directory [file join $session cache perfboard $key]
    foreach path [list [file dirname $directory] $directory] {
        if {[file exists $path] && [file type $path] ne {directory}} {error {Perfboard cache requires ordinary directories.}}
    }
    file mkdir $directory
    return $directory
}
proc ::GX::Perfboard::cached {directory} {
    set receipt [file join $directory scene.json]
    if {![file isfile $receipt] || [file type $receipt] ne {file} ||
        [catch {decode [contents $receipt]} scene] || ![dict exists $scene schema] ||
        [dict get $scene schema] ne {gxtxt.perfboard.scene.v1} ||
        ![dict exists $scene layers] || ![dict exists $scene holes]} {return {}}
    set session [::GX::sessionInspectionCurrentSession]
    foreach layer [dict get $scene layers] {
        if {![dict exists $layer artifact] || ![regexp {^[A-Za-z0-9._-]+\.vtp$} [dict get $layer artifact]] ||
            ![dict exists $layer sha256] || ![regexp {^[a-f0-9]{64}$} [dict get $layer sha256]]} {return {}}
        set path [file join $directory [dict get $layer artifact]]
        set sha [dict get $layer sha256]
        if {![file isfile $path] || [file type $path] ne {file} ||
            [catch {::GX::_sessionInspectionVerifiedDigest $session $path $sha} actual] || $actual ne $sha} {return {}}
    }
    return $scene
}
proc ::GX::Perfboard::scene {json callback} {
    variable executable
    variable pending
    set dir [scenePath $json]
    set cached [cached $dir]
    if {$cached ne {}} {
        after idle [list {*}$callback [dict create ok 1 scene $cached directory $dir cache_hit 1]]
        return
    }
    if {[dict exists $pending $dir]} {dict lappend pending $dir $callback;return}
    set input [input $json]
    dict set pending $dir [list $callback]
    set group [auto_execok setsid]
    if {[catch {::GX::scriptJobAsync [list {*}$group $executable scene $input $dir] {} \
         [list ::GX::Perfboard::sceneDone $dir $input] \
         [list timeout_ms 0 max_bytes 8192 separate_stderr 1 process_group [expr {$group ne {}}] ui_lifetime 1 label {Perfboard geometry}]} message]} {
        file delete -- $input
        dict unset pending $dir
        error $message
    }
}
proc ::GX::Perfboard::sceneDone {dir input result} {
    variable pending
    file delete -- $input
    set callbacks [dict get $pending $dir];dict unset pending $dir
    if {[dict get $result ok] && ![catch {cached $dir} scene] && $scene ne {}} {
        set response [dict create ok 1 scene $scene directory $dir cache_hit 0]
    } else {
        set reason [string trim [::GX::datasetPublicationV2DictDefault $result diagnostic_tail {}]]
        if {$reason eq {}} {set reason [::GX::datasetPublicationV2DictDefault $result error {Geometry preparation did not produce a usable scene.}]}
        set response [dict create ok 0 error $reason]
    }
    foreach callback $callbacks {after idle [list {*}$callback $response]}
}
proc ::GX::Perfboard::boardView {json board} {
    set request [dict create board [list text $board] model [::GX::nativeWorkspaceJsonDecode $json]]
    return [native extract [::GX::nativeWorkspaceJsonEncode [list object $request]]]
}
proc ::GX::Perfboard::assembly {json {which all}} {
    set model [decode $json];set id [dict get $model id]
    set stored [read $id]
    if {[dict get $stored json] ne $json} {error {Save the current Perfboard revision before assembling it.}}
    set revision [string range [dict get $stored sha256] 0 11]
    set suffix [expr {$which eq {all} ? {} : ".$which"}]
    set target "$id.assembly$suffix.$revision"
    if {[::GX::datasetField $target id {}] ne {}} {return $target}
    set meshJson $json
    if {$which ne {all}} {set meshJson [boardView $json $which]}
    set directory [scenePath $meshJson]
    set scene [cached $directory]
    if {$scene eq {}} {error {Prepare the selected board view before publishing assembly geometry.}}
    ::GX::modulePublicApiActivate contract.circuit_assembly CIRCUIT_ASSEMBLY_API_v1
    set net [netlist $json]
    set ids [list $id $net]
    foreach layer [dict get $scene layers] {
        set layerId [dict get $layer id]
        set resource "$id.mesh$suffix.$revision.$layerId"
        if {[::GX::datasetField $resource id {}] eq {}} {
            publishFile $resource geometry.mesh vtp application/vnd.vtk [file join $directory [dict get $layer artifact]] [list $id] {} \
                [dict create geometry.units mm geometry.color_array perfboard_rgb perfboard.layer $layerId]
        }
        lappend ids $resource
    }
    set graph [::GX::CircuitAssembly::propose $target [dict get $model title] $ids]
    set edits {}
    # Board-coordinate pads are stable physical endpoint targets in Assembly.
    # Place connection points for each exposed connector terminal.
    set boards {}
    foreach board [dict get $model boards] {dict set boards [dict get $board id] $board}
    foreach part [dict get $model parts] {
        if {[dict get $part form] ne {header}} continue
        foreach terminal [dict get $part terminals] {
            lassign [split [dict get $terminal hole] :] board row column
            if {$which ne {all} && $board ne $which} continue
            set bp [dict get $boards $board]
            set pitch [dict get $bp pitch_mm]
            set matrix [list 1 0 0 0 0 1 0 0 0 0 1 0 [expr {($column-1)*$pitch}] \
                [expr {($row-1)*$pitch}] [expr {[dict get $bp z_mm]-[dict get $bp thickness_mm]-[dict get $bp copper_mm]-.18}] 1]
            set ref "[dict get $part id].[dict get $terminal pin]"
            lappend edits [dict create operation add_instance kind connection_point instance_key $ref label $ref \
                transform_mm $matrix evidence {Perfboard connector solder termination at the mapped hole}]
        }
    }
    if {[llength $edits]} {set graph [::GX::CircuitAssembly::editBatch $graph $edits]}
    ::GX::CircuitAssembly::save $graph
    return $target
}
