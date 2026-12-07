# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::MechanicalComponentEditor {
    variable windows {}
    variable serial 0
    variable fields {id id name name category category properties properties         materials materials mounting mounting passages passages attachments attachments geometry geometry}
}
proc ::GX::MechanicalComponentEditor::status {window message} {
    ::GX::viewerGuiDesignTextSet $window editor_status $message
}
proc ::GX::MechanicalComponentEditor::template {} {
    return {{
        "schema":"gxtxt.mechanical.component.v1","id":"mechanical-part","name":"New mechanical part",
        "category":"Mechanical parts","coordinates":"right-handed-mm-z-outward","dimensions_mm":[10,10,2],
        "materials":{"body":{"name":"Unspecified material","color":"#71849a","finish":"Unspecified"}},
        "properties":[],"mounting":{"surfaces":[],"fixings":[]},"passages":[],"attachments":[],
        "geometry":{"parts":[{"id":"body","shape":"box","material":"body","origin_mm":[0,0,0],"size_mm":[10,10,2]}]},
        "source":{"kind":"manual","limitations":"Editable starting geometry."}
    }}
}
proc ::GX::MechanicalComponentEditor::closed {window actual} {
    variable windows
    if {$window ne $actual || ![dict exists $windows $window]} return
    set allocation [dict get $windows $window allocation]
    dict unset windows $window
    ::GX::MechanicalComponent::release $allocation
}
proc ::GX::MechanicalComponentEditor::load {window component json {dataset {}} {origin {}}} {
    variable windows
    variable fields
    set json [::GX::MechanicalComponent::validate $json]
    set model [::GX::MechanicalComponent::decode $json]
    set display [::GX::MechanicalComponent::decode [exec -- [::GX::runtimeToolRequired python] -I -B         [file join $::GX::MechanicalComponent::root api schema.py] display << $json]]
    foreach {field key} $fields {
        ::GX::viewerGuiDesignValueSet $window component_$field [dict get [expr {$field in {id name category} ? $model : $display}] $key]
    }
    foreach key {length width height} value [dict get $model dimensions_mm] {
        ::GX::viewerGuiDesignValueSet $window component_$key $value
    }
    set materials [dict keys [dict get $model materials]]
    ::GX::viewerGuiDesignChoicesSet $window material_choice $materials
    ::GX::viewerGuiDesignValueSet $window material_choice [lindex $materials 0]
    dict set windows $window dataset $dataset
    dict set windows $window origin $origin
    dict set windows $window baseline [::GX::viewerGuiDesignValues $window]
    dict set windows $window original $json
    render $window $component $json
}
proc ::GX::MechanicalComponentEditor::draft {window} {
    variable windows
    variable fields
    set values [::GX::viewerGuiDesignValues $window]
    lassign [::GX::nativeWorkspaceJsonDecode [dict get $windows $window original]] type model
    foreach {field key} $fields {
        set value [dict get $values component_$field]
        if {$field in {id name category}} {
            dict set model $key [list text [string trim $value]]
        } else {
            if {[catch {::GX::nativeWorkspaceJsonDecode $value} parsed]} {
                error "Invalid JSON for [string map {_ { }} $key]: $parsed"
            }
            dict set model $key $parsed
        }
    }
    set dimensions [lmap key {length width height} {
        set value [::GX::uiFieldNormalize {type number required 1 min .001 max 1000000} [dict get $values component_$key]]
        ::GX::nativeWorkspaceEncode real $value
    }]
    dict set model dimensions_mm [list array $dimensions]
    return [::GX::MechanicalComponent::validate [::GX::nativeWorkspaceJsonEncode [list object $model]]]
}
proc ::GX::MechanicalComponentEditor::keepDraft {window} {
    variable windows
    if {![dict exists $windows $window baseline]} {return 1}
    set now [dict remove [::GX::viewerGuiDesignValues $window] sections material_choice]
    set before [dict remove [dict get $windows $window baseline] sections material_choice]
    expr {$now eq $before || [tk_messageBox -parent $window -icon question -type yesno         -title {Unsaved edits} -message {Discard the unsaved component edits?}] eq {yes}}
}
proc ::GX::MechanicalComponentEditor::closeRequest {window} {
    if {[keepDraft $window]} {destroy $window}
}
proc ::GX::MechanicalComponentEditor::ready {window component} {
    variable windows
    ::GX::modulePublicApiActivate contract.mechanical_component MECHANICAL_COMPONENT_API_v1
    if {[dict exists $windows $window]} return
    dict set windows $window allocation {}
    set viewport [dict get $::GX::ViewerGui::instances $window native3d $component]
    ::GX::native3DViewportSubscribe $viewport error [list ::GX::MechanicalComponentEditor::nativeError $window]
    bind $window <Destroy> +[list ::GX::MechanicalComponentEditor::closed $window %W]
    wm protocol $window WM_DELETE_WINDOW [list ::GX::MechanicalComponentEditor::closeRequest $window]
    set context [::GX::datasetPublicationV2DictDefault [dict get $::GX::ViewerDevelopment::windows $window] open_context {}]
    if {[dict exists $context library_reference]} {
        set pin [dict get $context library_reference]
        set resource [::GX::resourceManagementAllocate scientific_library {kind directory lifetime operation retention_seconds 0}]
        try {
            set request [format {{"reference":%s,"resource_index":-1,"output_dir":%s}}                 [::GX::LibraryBrowser::object $pin] [::GX::viewerDevelopmentJsonString [dict get $resource path]]]
            set reply [::GX::ScientificLibraryManagerAPIv1::domainRequest stage $request]
            if {[dict get $reply content_contract] ne {mechanical.component}} {error {Choose a mechanical component record.}}
            ::GX::acquisitionHandlerLoadModule acq.mechanical_component
            set json [::GX::MechanicalComponentAcquisition::definition [dict get $reply source_path]]
            load $window $component $json {} "Library · [dict get $pin library_id]"
        } finally {::GX::MechanicalComponent::release [dict get $resource id]}
    } elseif {[dict exists $context dataset_id] && [dict get $context dataset_id] ne {}} {
        openDataset $window $component [dict get $context dataset_id]
    } else {
        load $window $component [template] {} Draft
    }
}
proc ::GX::MechanicalComponentEditor::nativeError {window viewport event detail} {
    if {[::GX::viewerGuiDesignGuard $window]} {status $window [dict get $detail message]}
}
proc ::GX::MechanicalComponentEditor::openDataset {window component id} {
    set data [::GX::MechanicalComponent::read $id]
    load $window $component [dict get $data json] [dict create id $id revision [dict get $data revision]] "Dataset · $id"
}
proc ::GX::MechanicalComponentEditor::open {window component} {
    if {![keepDraft $window]} return
    set ids {}
    if {$::GX::currentSession ne {}} {
        set ids [lmap id [::GX::sessionInspectionDatasetIds] {
            if {[::GX::datasetField $id contract {}] eq {mechanical.component}} {set id} else continue
        }]
    }
    if {![llength $ids]} {return [openFile $window $component {}]}
    set choices [linsert $ids 0 {JSON definition file…}]
    ::GX::uiFieldFormCreate $window.open_component {Open Mechanical Component}         [dict create selection [dict create type choice label Source values $choices]]         [dict create selection [lindex $ids 0]] [list ::GX::MechanicalComponentEditor::openFile $window $component] $window
}
proc ::GX::MechanicalComponentEditor::openFile {window component form} {
    if {$form ne {} && [dict get $form selection] ne {JSON definition file…}} {
        openDataset $window $component [dict get $form selection]
        destroy $window.open_component
        return
    }
    set filename [tk_getOpenFile -parent $window -title {Open Mechanical Component}                       -filetypes {{{Mechanical component JSON} {.json}} {{All files} *}}]
    if {$filename eq {}} return
    ::GX::acquisitionHandlerLoadModule acq.mechanical_component
    load $window $component [::GX::MechanicalComponentAcquisition::definition $filename] {} [file tail $filename]
}
proc ::GX::MechanicalComponentEditor::render {window component json} {
    variable windows
    variable serial
    if {[dict exists $windows $window rendered] && [dict get $windows $window rendered] eq $json} {
        status $window "[dict get $windows $window origin] · Model current"
        return
    }
    set generation [incr serial]
    dict set windows $window generation $generation
    status $window {Preparing component geometry…}
    ::GX::MechanicalComponent::model $json [list ::GX::MechanicalComponentEditor::rendered $window $component $generation $json]
}
proc ::GX::MechanicalComponentEditor::rendered {window component generation json source message} {
    variable windows
    if {![dict exists $windows $window generation] || [dict get $windows $window generation]!=$generation ||
        ![::GX::viewerGuiDesignGuard $window]} {
        if {$source ne {}} {::GX::MechanicalComponent::release [dict get $source allocation_id]}
        return
    }
    if {$source eq {}} {return [status $window $message]}
    # Settle the freshly composed Tk canvas before requesting drawing pixels.
    # Otherwise its first render can use the native host's 160px minimum.
    update idletasks
    if {![dict exists $windows $window generation] || [dict get $windows $window generation]!=$generation ||
        ![::GX::viewerGuiDesignGuard $window]} {
        ::GX::MechanicalComponent::release [dict get $source allocation_id]
        return
    }
    set old [dict get $windows $window allocation]
    ::GX::viewerGuiDesignNative3DSet $window $component $source
    dict set windows $window allocation [dict get $source allocation_id]
    dict set windows $window rendered $json
    ::GX::MechanicalComponent::release $old
    status $window "[dict get $windows $window origin] · [dict get [::GX::MechanicalComponent::decode $json] name]"
}
proc ::GX::MechanicalComponentEditor::saveAs {window component form} {
    ::GX::viewerGuiDesignValueSet $window component_id [dict get $form id]
    set data [::GX::MechanicalComponent::save [draft $window]]
    openDataset $window $component [dict get $data dataset_id]
    destroy $window.save_component
}
proc ::GX::MechanicalComponentEditor::editMaterial {window component} {
    set json [draft $window]
    set materials [dict get [::GX::MechanicalComponent::decode $json] materials]
    set ids [dict keys $materials]
    set key [dict get [::GX::viewerGuiDesignValues $window] material_choice]
    ::GX::viewerGuiDesignChoicesSet $window material_choice $ids
    if {$key ni $ids} {
        set key [lindex $ids 0]
        ::GX::viewerGuiDesignValueSet $window material_choice $key
    }
    ::GX::uiFieldFormCreate $window.editMaterial "Material · $key" {
        name {type string label Name required 1}
        color {type color label Color required 1}
        finish {type string label {Surface finish}}
    } [dict get $materials $key] [list ::GX::MechanicalComponentEditor::saveMaterial $window $component $key] $window
    wm geometry $window.editMaterial 460x405
}
proc ::GX::MechanicalComponentEditor::saveMaterial {window component key changes} {
    set json [draft $window]
    lassign [::GX::nativeWorkspaceJsonDecode $json] type model
    lassign [dict get $model materials] kind materials
    lassign [dict get $materials $key] kind material
    dict for {field value} $changes {
        if {$value eq {} && $field eq {finish}} {
            dict unset material $field
        } else {
            dict set material $field [list text $value]
        }
    }
    dict set materials $key [list object $material]
    dict set model materials [list object $materials]
    set json [::GX::MechanicalComponent::validate [::GX::nativeWorkspaceJsonEncode [list object $model]]]
    set display [::GX::MechanicalComponent::decode [exec -- [::GX::runtimeToolRequired python] -I -B \
        [file join $::GX::MechanicalComponent::root api schema.py] display << $json]]
    ::GX::viewerGuiDesignValueSet $window component_materials [dict get $display materials]
    destroy $window.editMaterial
    render $window $component $json
}
proc ::GX::MechanicalComponentEditor::command {window component action event} {
    variable windows
    if {[catch {
        switch -- $action {
            ready {ready $window $component}
            new {if {[keepDraft $window]} {load $window $component [template] {} Draft}}
            open {open $window $component}
            apply {render $window $component [draft $window]}
            edit_material {editMaterial $window $component}
            fit {
                set viewport [dict get $::GX::ViewerGui::instances $window native3d $component]
                ::GX::native3DViewportCommand $viewport preset fit_scene
            }
            export {
                set json [draft $window]
                set target [tk_getSaveFile -parent $window -title {Export Mechanical Definition}                                 -defaultextension .json -filetypes {{{Mechanical component JSON} {.json}}}]
                if {$target ne {}} {
                    set temporary [file tempfile marker [file join [file dirname $target] .mechanical-]]
                    close $temporary
                    file delete -- $marker
                    try {
                        ::GX::MechanicalComponent::write $marker $json
                        file rename -force -- $marker $target
                    } finally {file delete -force -- $marker}
                    status $window "Exported [file tail $target]"
                }
            }
            save {
                ::GX::sessionInspectionCurrentSession
                draft $window
                set id [dict get [::GX::viewerGuiDesignValues $window] component_id]
                if {[::GX::datasetField $id id {}] ne {}} {append id -copy}
                ::GX::uiFieldFormCreate $window.save_component {Save Mechanical Component as Dataset}                     {id {type string label {Dataset identifier} required 1}} [dict create id $id]                     [list ::GX::MechanicalComponentEditor::saveAs $window $component] $window
                wm geometry $window.save_component 450x220
            }
            update {
                set target [dict get $windows $window dataset]
                if {$target eq {}} {error {Save as Dataset or open an existing Mechanical Component Dataset first.}}
                set id [dict get $target id]
                if {[dict get [::GX::viewerGuiDesignValues $window] component_id] ne $id} {
                    error {Use Save as Dataset to change the identifier.}
                }
                ::GX::MechanicalComponent::save [draft $window] [dict get $target revision]
                openDataset $window $component $id
            }
        }
    } reason]} {status $window $reason}
}
