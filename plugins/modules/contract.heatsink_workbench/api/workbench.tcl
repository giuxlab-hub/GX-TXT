# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::HeatsinkWorkbench {
    variable windows {}
    variable serial 0
    variable fields {name manufacturer mpn family cooling length width height mass_g volume_mm3 surface_area_mm2
                       physical_source materials finish thermal fan heat_pipes mounting geometry}
}
proc ::GX::HeatsinkWorkbench::status {w message} {::GX::viewerGuiDesignTextSet $w workbench_status $message}
proc ::GX::HeatsinkWorkbench::example {} {
    return {{
        "entry_id":"heatsink-draft","label":"New heatsink","record_type":"electronics.component",
        "content_contract":"electronics.heatsink","revision":"1","resources":[],"relations":[],
        "provenance":{"source_id":"manual","method":"Heatsink Workbench draft"},
        "fields":{"category":"Heatsinks","component_kind":"heatsink","subcategory":"Parallel-fin extrusion",
            "heatsink":{"schema":"gxtxt.electronics.heatsink.v1","cooling":"passive",
                "dimensions_mm":{"length":30,"width":25,"height":14},
                "materials":[{"region":"Body","material":"Unspecified","source":"User characterization pending"}],
                "finish":{"color":"#9eaaba","description":"Draft appearance"},
                "mounting":{"style":"Flat contact face","compatibility":[],"fixing_points":[],
                    "surfaces":[{"id":"base","kind":"thermal_contact","position_mm":[0,0,0],"normal":[0,0,-1],"size_mm":[30,25]}]},
                "thermal":{"resistance":[],"properties":[]},"fan":{"status":"none","included":false},"heat_pipes":[],
                "geometry":{"kind":"parametric","style":"parallel_fins","source":"GX-TXT editable nominal example",
                    "parameters_mm":{"base_thickness":3,"fin_count":7,"fin_thickness":1.3}}
            }
        }
    }}
}
proc ::GX::HeatsinkWorkbench::values {w} {
    variable fields
    set all [::GX::viewerGuiDesignValues $w]
    set result {}
    foreach key $fields {dict set result $key [dict get $all field_$key]}
    return $result
}
proc ::GX::HeatsinkWorkbench::load {w viewport json origin {dataset {}}} {
    variable windows
    variable fields
    set settings [::GX::Heatsink::decode [::GX::Heatsink::tool display $json]]
    foreach key $fields {
        ::GX::viewerGuiDesignValueSet $w field_$key [::GX::Heatsink::get $settings $key]
    }
    dict set windows $w original $json
    dict set windows $w baseline [values $w]
    dict set windows $w origin $origin
    dict set windows $w dataset $dataset
    draw $w $viewport $json
}
proc ::GX::HeatsinkWorkbench::draft {w} {
    variable windows
    set typed [::GX::nativeWorkspaceJsonDecode [dict get $windows $w original]]
    set values {}
    dict for {key value} [values $w] {dict set values $key [list text $value]}
    ::GX::Heatsink::tool revise [::GX::nativeWorkspaceJsonEncode [list object \
        [dict create entry $typed values [list object $values]]]]
}
proc ::GX::HeatsinkWorkbench::confirm {w} {
    variable windows
    if {![dict exists $windows $w baseline] || [dict get $windows $w baseline] eq [values $w]} {return 1}
    expr {[tk_messageBox -parent $w -icon question -type yesno -title {Unsaved heatsink} \
               -message {Discard the unsaved heatsink edits?}] eq {yes}}
}
proc ::GX::HeatsinkWorkbench::close {w} {if {[confirm $w]} {destroy $w}}
proc ::GX::HeatsinkWorkbench::closed {w actual} {
    variable windows
    if {$w ne $actual || ![dict exists $windows $w]} return
    set allocation [dict get $windows $w allocation]
    dict unset windows $w
    ::GX::Heatsink::release $allocation
}
proc ::GX::HeatsinkWorkbench::renderError {w handle event detail} {
    if {[::GX::viewerGuiDesignGuard $w]} {status $w [dict get $detail message]}
}
proc ::GX::HeatsinkWorkbench::ready {w component} {
    variable windows
    if {[dict exists $windows $w]} return
    ::GX::modulePublicApiActivate contract.heatsink_workbench HEATSINK_DATASET_API_v1
    set viewport [dict get $::GX::ViewerGui::instances $w native3d $component]
    ::GX::native3DViewportSubscribe $viewport error [list ::GX::HeatsinkWorkbench::renderError $w]
    dict set windows $w allocation {}
    bind $w <Destroy> +[list ::GX::HeatsinkWorkbench::closed $w %W]
    wm protocol $w WM_DELETE_WINDOW [list ::GX::HeatsinkWorkbench::close $w]
    set context [dict get $::GX::ViewerDevelopment::windows $w open_context]
    if {[dict exists $context library_reference]} {
        set pin [dict get $context library_reference]
        load $w $component [::GX::Heatsink::libraryRecord $pin] "Library · [dict get $pin library_id]"
    } elseif {[::GX::Heatsink::get $context dataset_id] ne {}} {
        openDataset $w $component [dict get $context dataset_id]
    } else {
        load $w $component [::GX::Heatsink::validate [example]] Draft
    }
}
proc ::GX::HeatsinkWorkbench::openDataset {w viewport id} {
    set data [::GX::Heatsink::read $id]
    load $w $viewport [dict get $data json] "Dataset · $id" [dict create id $id revision [dict get $data revision]]
}
proc ::GX::HeatsinkWorkbench::choose {w component mode} {
    if {![confirm $w]} return
    if {$::GX::currentSession eq {}} {
        error {Open a GX-TXT session first.}
    }
    # Inspect the canonical registry once. The picker carries Dataset IDs and
    # never asks the user to locate the underlying files.
    ::GX::loadDatasetRegistry $::GX::currentSession
    set choices {}
    foreach id [::GX::datasetRegistryIds] {
        set contract [::GX::datasetField $id contract {}]
        set format [::GX::Heatsink::format [::GX::datasetField $id format {}]]
        if {$mode eq {geometry}} {
            if {$format in {step stl vtp}} {dict set choices $id $id}
        } elseif {$contract eq {electronics.heatsink}} {
            set title [::GX::datasetField $id metadata_display_name [::GX::datasetField $id display_name {}]]
            set label [expr {$title eq {} || $title eq $id ? $id : "$title ($id)"}]
            dict set choices $label $id
        }
    }
    if {![dict size $choices]} {
        if {$mode eq {geometry}} {error {Import STEP, STL or polygonal VTP geometry into this session first.}}
        error {The current session has no Heatsink Datasets. Use File → Import… to open an external file.}
    }
    set title [expr {$mode eq {geometry} ? {New Heatsink from Geometry} : {Open Heatsink Dataset}}]
    set labels [lsort -dictionary [dict keys $choices]]
    ::GX::uiFieldFormCreate $w.sources $title \
        [dict create id [dict create type choice label {Session Dataset} values $labels]] \
        [dict create id [lindex $labels 0]] [list ::GX::HeatsinkWorkbench::chosen $w $component $mode $choices] $w
    wm minsize $w.sources 430 170
    wm geometry $w.sources 530x175
    $w.sources.actions.apply configure -text [expr {$mode eq {open} ? {Open Dataset} : {Use Geometry}}]
    $w.sources.actions.close configure -text Cancel
}
proc ::GX::HeatsinkWorkbench::importFile {w component} {
    if {![confirm $w]} return
    set path [::GX::workspaceOpenFile acquisition_dir -parent $w -title {Import Heatsink File} \
        -filetypes {{{Heatsink Files} {.json .zip}}}]
    if {$path eq {} || ![::GX::viewerGuiDesignGuard $w]} return
    if {[catch {
        set json [::GX::Heatsink::readExternal $path]
        load $w $component $json "Imported file · [file tail $path]"
    } reason]} {
        tk_messageBox -parent $w -title {Import Heatsink File} -icon error -message $reason
    }
}
proc ::GX::HeatsinkWorkbench::chosen {w component mode choices data} {
    if {![::GX::viewerGuiDesignGuard $w]} {error {Session changed. Reopen Heatsink Workbench.}}
    set id [dict get $choices [dict get $data id]]
    if {$mode eq {open}} {
        openDataset $w $component $id
    } else {
        set source [::GX::sessionInspectionDatasetPayload $id]
        set pin [dict create dataset_id $id sha256 [dict get $source sha256] format [::GX::Heatsink::format [dict get $source format]]]
        ::GX::Heatsink::geometrySource $pin
        lassign [::GX::nativeWorkspaceJsonDecode [example]] type entry
        set fields [lindex [dict get $entry fields] 1]
        set sink [lindex [dict get $fields heatsink] 1]
        dict set entry label [list text "Heatsink from $id"]
        dict set fields subcategory [list text {Imported geometry}]
        dict set sink cooling {text unspecified}
        dict set sink fan [::GX::nativeWorkspaceJsonDecode {{"status":"unknown","included":false}}]
        dict set sink dimensions_mm {object {}}
        dict set sink mounting {object {style {text {Unspecified}} compatibility {array {}} surfaces {array {}} fixing_points {array {}}}}
        dict set sink finish {object {}}
        dict set sink geometry [list object [dict create kind {text dataset} source [list text "Pinned session geometry · $id"] \
            reference [::GX::nativeWorkspaceEncode {record {dataset_id text sha256 text format text}} $pin]]]
        dict set fields heatsink [list object $sink]
        dict set entry fields [list object $fields]
        load $w $component [::GX::Heatsink::validate [::GX::nativeWorkspaceJsonEncode [list object $entry]]] "Geometry · $id"
    }
    destroy $w.sources
}
proc ::GX::HeatsinkWorkbench::draw {w component json} {
    variable windows
    variable serial
    set signature [dict get [::GX::Heatsink::decode $json] fields heatsink]
    set generation [incr serial]
    dict set windows $w generation $generation
    if {[dict exists $windows $w drawn] && [dict get $windows $w drawn] eq $signature} {
        set viewport [dict get $::GX::ViewerGui::instances $w native3d $component]
        # An equal definition can be reused only while its managed scene is
        # still present. Rebind on reopening if the native host lost it.
        if {[dict get [::GX::native3DViewportInspect $viewport] status] ni {empty stale_source error}} {
            status $w "[dict get $windows $w origin] · Model current"
            return
        }
    }
    status $w {Preparing heatsink model…}
    if {[catch {
        ::GX::Heatsink::prepare $json [list ::GX::HeatsinkWorkbench::drawn $w $component $generation $signature]
    } reason]} {
        modelUnavailable $w $component $reason
    }
}
proc ::GX::HeatsinkWorkbench::modelUnavailable {w component reason} {
    variable windows
    set viewport [dict get $::GX::ViewerGui::instances $w native3d $component]
    ::GX::native3DViewportUnbind $viewport
    ::GX::Heatsink::release [dict get $windows $w allocation]
    dict set windows $w allocation {}
    dict unset windows $w drawn
    status $w "[dict get $windows $w origin] · 3D model unavailable. $reason"
}
proc ::GX::HeatsinkWorkbench::drawn {w component generation signature source message} {
    variable windows
    set allocation [::GX::Heatsink::get $source allocation_id]
    update idletasks
    if {![dict exists $windows $w generation] || [dict get $windows $w generation]!=$generation ||
        ![::GX::viewerGuiDesignGuard $w]} {
        ::GX::Heatsink::release $allocation
        return
    }
    if {$source eq {}} {return [modelUnavailable $w $component $message]}
    if {[catch {::GX::viewerGuiDesignNative3DSet $w $component $source} reason]} {
        ::GX::Heatsink::release $allocation
        return [modelUnavailable $w $component $reason]
    }
    set old [dict get $windows $w allocation]
    dict set windows $w allocation $allocation
    dict set windows $w drawn $signature
    ::GX::Heatsink::release $old
    status $w "[dict get $windows $w origin] · [dict get [values $w] name]"
}
proc ::GX::HeatsinkWorkbench::saveAs {w component data} {
    set id [dict get $data id]
    ::GX::Heatsink::save [draft $w] $id
    openDataset $w $component $id
    destroy $w.saveAs
}
proc ::GX::HeatsinkWorkbench::libraryDestinations {} {
    set choices {}
    foreach library [::GX::ScientificLibraryManagerAPIv1::listRegisteredLibraries] {
        if {[dict get $library state] ne {installed} || [dict get $library mode] ne {managed} ||
            [dict get $library library_type] ni {electronics.heatsinks electronics.components}} continue
        set id [dict get $library library_id]
        set name [dict get $library display_name]
        set label [expr {$name eq $id ? $id : "$name ($id)"}]
        dict set choices $label $id
    }
    return $choices
}
proc ::GX::HeatsinkWorkbench::chooseLibrary {w} {
    set json [draft $w]
    set choices [libraryDestinations]
    if {![dict size $choices]} {
        ::GX::ScientificLibraryManagerAPIv1::domainRequest browser_context {{"install_included":true}}
        set choices [libraryDestinations]
    }
    if {![dict size $choices]} {error {Install or create a managed Heatsink or Electronic Components library in Scientific Libraries first.}}
    set labels [lsort -dictionary [dict keys $choices]]
    set name [dict get [values $w] name]
    ::GX::uiFieldFormCreate $w.saveLibrary {Save Heatsink to Library} \
        [dict create destination [dict create type choice label Library values $labels] \
            name [dict create type string label {Record name} required 1]] \
        [dict create destination [lindex $labels 0] name $name] \
        [list ::GX::HeatsinkWorkbench::saveLibrary $w $choices $json] $w
    wm minsize $w.saveLibrary 430 210
    wm geometry $w.saveLibrary 530x215
    $w.saveLibrary.actions.apply configure -text Save
    $w.saveLibrary.actions.close configure -text Cancel
}
proc ::GX::HeatsinkWorkbench::saveLibrary {w choices json data} {
    if {![::GX::viewerGuiDesignGuard $w] || [draft $w] ne $json} {
        error {The workbench draft changed. Reopen Save to Library.}
    }
    set library [dict get $choices [dict get $data destination]]
    set name [dict get $data name]
    set entry [lindex [::GX::nativeWorkspaceJsonDecode $json] 1]
    set provenance [::GX::Heatsink::get [::GX::Heatsink::decode $json] provenance {}]
    set form [list object [dict create fields [dict get $entry fields] \
        source_id [list text [::GX::Heatsink::get $provenance source_id manual]] \
        pasted_text [list text [::GX::Heatsink::get $provenance original_text {}]]]]
    # Pass a pinned draft snapshot to the standard component copy owner so the
    # Library receives the edited fields, local attachments and source links.
    set allocation [::GX::resourceManagementAllocate scientific_library {kind directory lifetime operation retention_seconds 0}]
    try {
        set path [file join [dict get $allocation path] heatsink.json]
        ::GX::Heatsink::write $path $json
        set source [::GX::nativeWorkspaceEncode {record {path text sha256 text}} \
            [dict create path $path sha256 [::GX::sha256File $path]]]
        set request [::GX::nativeWorkspaceJsonEncode [list object [dict create \
            library_id [list text $library] component_name [list text $name] form $form dataset $source]]]
        set result [::GX::ScientificLibraryManagerAPIv1::domainRequest component_library_copy $request]
    } finally {::GX::Heatsink::release [dict get $allocation id]}
    destroy $w.saveLibrary
    set message "Saved $name to [dict get $data destination]."
    set missing [dict get $result unavailable_resources]
    if {[llength $missing]} {append message " Unavailable attachments: [join $missing {, }]."}
    status $w $message
}
proc ::GX::HeatsinkWorkbench::exportFan {w json choices data} {
    set part [dict get $data part]
    set role [dict get $choices $part]
    set fan [dict get $data fan]
    set target [tk_getSaveFile -parent $w -title {Export Fan Surface STL} \
        -initialfile "$fan-$role.stl" -defaultextension .stl -filetypes {{{STL surface mesh} {.stl}}}]
    if {$target eq {}} return
    ::GX::Heatsink::tool fan_surface $json $fan $role $target
    destroy $w.exportFan
    status $w "Exported $part · model coordinates in mm"
}
proc ::GX::HeatsinkWorkbench::command {w component action event} {
    variable windows
    if {[catch {
        switch -- $action {
            ready {ready $w $component}
            new {if {[confirm $w]} {load $w $component [::GX::Heatsink::validate [example]] Draft}}
            open - geometry {choose $w $component $action}
            import_file {importFile $w $component}
            library_save {chooseLibrary $w}
            apply {draw $w $component [draft $w]}
            save {
                ::GX::sessionInspectionCurrentSession
                draft $w
                set stem [string tolower [dict get [values $w] name]]
                regsub -all {[^a-z0-9._-]+} $stem - stem
                set id "heatsink-[string range [string trim $stem -] 0 52]"
                if {[::GX::datasetField $id id {}] ne {}} {append id -copy}
                ::GX::uiFieldFormCreate $w.saveAs {Save As Heatsink Dataset} \
                    {id {type string label {Dataset identifier} required 1}} [dict create id $id] \
                    [list ::GX::HeatsinkWorkbench::saveAs $w $component] $w
                wm geometry $w.saveAs 500x220
            }
            update {
                set target [dict get $windows $w dataset]
                if {$target eq {}} {error {Open or save a session Dataset before updating it.}}
                set id [dict get $target id]
                ::GX::Heatsink::save [draft $w] $id [dict get $target revision]
                openDataset $w $component $id
            }
            fan_surface {
                set json [draft $w]
                set fields [dict get [::GX::Heatsink::decode $json] fields]
                set model [::GX::Heatsink::get $fields package_model]
                set fans [lmap row [::GX::Heatsink::get $model fan_regions] {dict get $row id}]
                if {![llength $fans]} {error {This model has no native fan surfaces with separately identified geometry.}}
                set choices {{Rotating impeller} impeller {Stationary frame} frame {Stationary motor} motor {Stationary supports} supports}
                ::GX::uiFieldFormCreate $w.exportFan {Export Fan Surface} \
                    [dict create fan [dict create type choice label Fan values $fans] \
                        part [dict create type choice label Surface values [dict keys $choices]]] \
                    [dict create fan [lindex $fans 0] part {Rotating impeller}] \
                    [list ::GX::HeatsinkWorkbench::exportFan $w $json $choices] $w
                wm geometry $w.exportFan 530x235
            }
            export {
                set json [draft $w]
                set target [tk_getSaveFile -parent $w -title {Export Heatsink Definition} \
                    -defaultextension .json -filetypes {{{Heatsink record JSON} {.json}}}]
                if {$target ne {}} {
                    set fd [file tempfile marker [file join [file dirname $target] .heatsink-]]
                    try {
                        fconfigure $fd -encoding utf-8 -translation lf
                        puts -nonewline $fd $json
                        close $fd
                        set fd {}
                        file rename -force -- $marker $target
                    } finally {
                        if {$fd ne {}} {close $fd}
                        file delete -force -- $marker
                    }
                    status $w "Exported [file tail $target]"
                }
            }
        }
    } reason]} {status $w $reason}
}
