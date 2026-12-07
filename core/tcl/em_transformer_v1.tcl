# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::EMTransformer {
    variable library [file normalize [file join [file dirname [info script]] .. native em_transformer transformer.so]]
    variable dimensions {
        center_limb_mm {Center limb width (mm)} outer_limb_mm {Outer limb width (mm)}
        window_mm {Window width (mm)} window_length_mm {Window length (mm)}
        yoke_mm {Yoke thickness (mm)} stack_mm {Lamination stack (mm)}
        gap_mm {Mating gap (mm)} stacking_factor {Stacking factor}
        primary_length_mm {Primary winding length (mm)} primary_build_mm {Primary winding build (mm)}
        secondary_length_mm {Secondary winding length (mm)} secondary_build_mm {Secondary winding build (mm)}
        coil_separation_mm {Axial winding separation (mm)} clearance_mm {Core clearance (mm)}
        bobbin_wall_mm {Bobbin wall (mm)} reference_primary_turns {Primary turns (0 if unknown)}
        reference_voltage_rms {Primary RMS voltage (V)} reference_frequency_hz {Frequency (Hz)}
    }
}

proc ::GX::EMTransformer::apiInfo {} {
    return [dict create api_id EM_EI_TRANSFORMER_API_v1 api_version 1 \
        operations {describe materialize publish openRegion standardPackage} unit mm]
}

proc ::GX::EMTransformer::describe {parameters} {
    variable library
    variable dimensions
    if {[llength [info commands ::GX::EMTransformer::geometry]] == 0} {
        load $library Emtransformer
    }
    foreach key [dict keys $parameters] {
        if {$key ni [dict keys $dimensions] && $key ne {provenance}} {error "Unknown transformer parameter: $key"}
    }
    set result [geometry $parameters]
    dict set result parameters $parameters
    dict set result provenance [::GX::datasetPublicationV2DictDefault $parameters provenance {Manual design assumption}]
    return $result
}

proc ::GX::EMTransformer::slug {role} {
    return [string map {{ } -} [string tolower $role]]
}

proc ::GX::EMTransformer::writeResource {resource path} {
    set reader [::GX::interactiveDocumentResourceOpenReader $resource]
    try {
        set fd [open $path wb]
        try {
            while {1} {
                set chunk [::GX::interactiveDocumentResourceNext $reader]
                puts -nonewline $fd [dict get $chunk bytes]
                if {[dict get $chunk eof]} break
            }
        } finally {close $fd}
    } finally {::GX::interactiveDocumentResourceCloseReader $reader}
}

proc ::GX::EMTransformer::materialize {parameters directory} {
    variable dimensions
    set model [describe $parameters]
    set directory [file normalize $directory]
    file mkdir $directory
    set modelFile [file join $directory dimensions.csv]
    set artifacts [lmap part [dict get $model solids] {
        file join $directory "[slug [dict get $part role]].step"
    }]
    foreach path [linsert $artifacts 0 $modelFile] {
        if {[file exists $path]} {error "Transformer output already exists: $path"}
    }
    # The Native3D owner builds exact planar profiles and B-Reps. Its temporary
    # document owns the binary contour resources and the STEP export receipts.
    set document [dict get [::GX::interactiveDocumentCreate viewer.engine_3d engine_3d \
        gxtxt.ei_transformer.build.v1 1 [dict remove $model solids]] id]
    set scene {}
    set paths {}
    try {
        set scene [::GX::native3DGeometryOpen $document]
        foreach part [dict get $model solids] path $artifacts {
            set contours {}
            foreach contour [dict get $part contours] {
                set fd [file tempfile tmp]
                try {
                    fconfigure $fd -translation binary -encoding binary
                    puts -nonewline $fd [binary format q* $contour]
                    close $fd
                    set fd {}
                    set resource [::GX::interactiveDocumentResourceImportNumeric $document $tmp \
                        [dict create format native2d.float64_xy_le_v1 point_count [expr {[llength $contour]/2}]]]
                } finally {
                    if {$fd ne {}} {close $fd}
                    file delete -- $tmp
                }
                lappend contours [dict create xy_resource $resource closed 1]
            }
            set profile [::GX::native3DGeometryCall $scene profile [dict create \
                plane [dict get $part plane] contours $contours tolerance 1e-6]]
            set solid [::GX::native3DGeometryCall $scene extrude [dict create \
                profile_token [dict get $profile profile_token] distance [dict get $part distance]]]
            set resource [::GX::native3DGeometryExportResource $scene [dict get $solid object_token] step 1.0]
            lappend paths $path
            writeResource $resource $path
        }
        set fd [open $modelFile w]
        lappend paths $modelFile
        try {
            puts $fd {parameter,value,unit}
            dict for {key label} $dimensions {
                set units [regexp -inline {mm|rms|hz$} $key]
                set unit [::GX::datasetPublicationV2DictDefault {mm mm rms V hz Hz} [lindex $units 0] 1]
                puts $fd "$key,[dict get $parameters $key],$unit"
            }
            foreach {key unit} {core_width_mm mm core_length_mm mm center_area_mm2 mm2 sinusoidal_peak_flux_t T} {
                if {[dict exists $model $key]} {puts $fd "$key,[dict get $model $key],$unit"}
            }
        } finally {close $fd}
    } on error {message options} {
        foreach path $paths {file delete -- $path}
        return -options $options $message
    } finally {
        if {$scene ne {}} {::GX::native3DGeometryClose $scene}
        ::GX::interactiveDocumentDelete $document
    }
    return [dict create report [dict remove $model solids] parameters $modelFile geometries $artifacts]
}

proc ::GX::EMTransformer::metadata {session dataset properties} {
    set previous [::GX::datasetMetadataRead $session $dataset]
    ::GX::datasetMetadataWrite $session $dataset [dict merge $previous $properties]
}

proc ::GX::EMTransformer::acquire {session id output folder} {
    set file [dict get $output parameters]
    set report [dict get $output report]
    set parameterId "$id.dimensions"
    set previous $::GX::cfg(acquisition_module)
    try {
        set ::GX::cfg(acquisition_module) acq.generic_csv
        set row [::GX::genericCsvBatchAdd $file]
        set ::GX::genericCsvBatch($row,dataset_id) $parameterId
        ::GX::genericCsvBatchSetContract $row table.generic
        ::GX::genericCsvBatchEnsureVariables $row
        ::GX::genericCsvBatchImportRowToSession $session $row
    } finally {set ::GX::cfg(acquisition_module) $previous}
    metadata $session $parameterId [dict create em.transformer.parameters [dict get $report parameters] \
        em.transformer.model_level {Nominal homogenized EI geometry} em.transformer.api EM_EI_TRANSFORMER_API_v1]
    set members [list [dict create dataset_id $parameterId role dimensions required 1]]
    foreach path [dict get $output geometries] {
        set part [file rootname [file tail $path]]
        set partId "$id.$part"
        ::GX::acquisitionHandlerImportSourceToSession acq.geometry_3d $session $path $partId model.cad {}
        metadata $session $partId [dict create em.transformer.region $part \
            em.transformer.parameter_dataset $parameterId em.transformer.provenance [dict get $report provenance]]
        lappend members [dict create dataset_id $partId role $part required 1]
    }
    foreach entry $members {
        ::GX::datasetNamespaceSet $session [dict get $entry dataset_id] $folder
    }
    ::GX::datasetGroupCreate $session [dict create group_id $id display_name [string map {. { }} $id] \
        group_contract electromagnetics.ei_transformer.v1 primary_dataset_id $parameterId members $members]
    return [lmap entry $members {dict get $entry dataset_id}]
}

proc ::GX::EMTransformer::publish {session id parameters folder} {
    if {[file normalize $session] ne $::GX::currentSession} {
        error {Open the target Session before publishing transformer geometry.}
    }
    if {$id eq {} || [::GX::datasetPublicationV2RequestedId $id transformer] ne $id} {
        error {Enter a canonical Dataset group identifier.}
    }
    if {$id in [lmap group [::GX::datasetGroupList $session] {dict get $group group_id}]} {error "Transformer model group '$id' already exists"}
    foreach suffix {dimensions e-laminations i-laminations insulating-bobbin primary-winding-region secondary-winding-region} {
        if {[::GX::datasetField "$id.$suffix" id {}] ne {}} {
            error "A Dataset already uses '$id.$suffix'. Choose a different group identifier."
        }
    }
    set fd [file tempfile directory]
    close $fd
    file delete -- $directory
    try {
        set output [materialize $parameters $directory]
        return [::GX::datasetAuthorityTransaction $session ::GX::EMTransformer::acquire $session $id $output $folder]
    } finally {file delete -force -- $directory}
}

proc ::GX::EMTransformer::openRegion {id} {
    set metadata [::GX::datasetMetadataRead $::GX::currentSession $id]
    if {![dict exists $metadata em.transformer.region] || [::GX::datasetField $id contract {}] ne {model.cad}} {
        error {Choose a persisted EI transformer geometry Dataset.}
    }
    return [::GX::datasetViewerOpen $id]
}

proc ::GX::EMTransformer::openForm {window token values} {
    if {$token ne [::GX::interactiveDocumentSessionToken]} {error {The active Session changed. Reopen this form.}}
    openRegion [dict get $values dataset]
}

proc ::GX::EMTransformer::chooseRegion {window} {
    if {![::GX::viewerGuiDesignGuard $window]} return
    set choices {}
    foreach group [::GX::datasetGroupList $::GX::currentSession] {
        if {[dict get $group group_contract] ne {electromagnetics.ei_transformer.v1}} continue
        foreach member [dict get $group members] {
            if {[dict get $member role] ne {dimensions}} {lappend choices [dict get $member dataset_id]}
        }
    }
    if {$choices eq {}} {
        tk_messageBox -parent $window -title {EI transformer geometry} -message {This Session has no EI transformer geometry.}
        return
    }
    ::GX::uiFieldFormCreate $window.eiRegion {Open EI transformer geometry} \
        [dict create dataset [dict create type choice label {Geometry region (coordinates in mm)} values $choices]] \
        [dict create dataset [lindex $choices 0]] \
        [list ::GX::EMTransformer::openForm $window [::GX::interactiveDocumentSessionToken]] $window
    wm minsize $window.eiRegion 460 180
    wm geometry $window.eiRegion 650x205
    $window.eiRegion.actions.apply configure -text {Open 3D geometry}
}

proc ::GX::EMTransformer::applyForm {window token values} {
    if {$token ne [::GX::interactiveDocumentSessionToken] || ![::GX::viewerGuiDesignGuard $window]} {
        error {The active Session changed. Reopen this form.}
    }
    set id [dict get $values dataset_id]
    set result [publish $::GX::currentSession $id [dict remove $values dataset_id] geometry/transformers]
    tk_messageBox -parent $window -title {EI transformer geometry} \
        -message "Published [llength $result] transformer Datasets. Open a region from the Transformer menu."
}

proc ::GX::EMTransformer::createForm {window} {
    variable dimensions
    if {![::GX::viewerGuiDesignGuard $window]} return
    set fields [dict create dataset_id [dict create type string label {Group identifier} required 1 section core]]
    dict for {key label} $dimensions {
        set section core
        if {[string match reference_* $key]} {
            set section reference
        } elseif {[regexp {^(primary|secondary|coil|clearance|bobbin)_} $key]} {
            set section windings
        }
        dict set fields $key [dict create type number label $label required 1 section $section]
    }
    dict set fields provenance [dict create type string label {Source and assumptions} required 1 section reference]
    set defaults [dict create dataset_id transformer.ei gap_mm 0 stacking_factor 1 \
        reference_primary_turns 0 reference_voltage_rms 0 reference_frequency_hz 0]
    ::GX::uiFieldFormCreate $window.eiCreate {Create EI transformer geometry} $fields $defaults \
        [list ::GX::EMTransformer::applyForm $window [::GX::interactiveDocumentSessionToken]] $window \
        [dict create core {Core} windings {Windings and bobbin} reference {Reference and provenance}]
    $window.eiCreate.actions.apply configure -text {Create geometry}
}

proc ::GX::EMTransformer::standardPackage {} {
    set base [file join $::GX::scriptDir plugins modules domain.electronics native]
    set fd [open [file join $base packages.json] r]
    try {
        fconfigure $fd -encoding utf-8
        set catalog [lindex [::GX::nativeWorkspaceJsonDecode [read $fd]] 1]
    } finally {close $fd}
    set rows [lindex [dict get $catalog package_variants] 1]
    set definition {EI66-23 Myrra 44380}
    set recipe [lindex [dict get $rows $definition] 1]
    dict set recipe version [dict get $catalog version]
    dict set recipe definition [list text $definition]
    return [dict create definition $definition builder [file join $base component-package] \
        recipe [::GX::nativeWorkspaceJsonEncode [list object $recipe]]]
}

proc ::GX::EMTransformer::previewPackage {window} {
    if {![::GX::viewerGuiDesignGuard $window]} return
    set dialog $window.eiPackage
    if {[winfo exists $dialog]} {raise $dialog;return}
    if {[catch {
        set package [standardPackage]
        set builder [dict get $package builder]
        set recipe [dict get $package recipe]
        set session [::GX::sessionInspectionCurrentSession]
        set key [::GX::_datasetPreviewDerivedDigest $session [list $recipe [::GX::sha256File $builder]]]
        set directory [file join $session cache transformer_package $key]
        file mkdir $directory
        set path [file join $directory transformer.vtp]
        if {![file isfile $path]} {
            set fd [file tempfile tmp [file join $directory build-XXXXXXXX]]
            close $fd
            try {
                exec -- $builder $tmp << $recipe
                file rename -force -- $tmp $path
            } finally {file delete -- $tmp}
        }
        set label [dict get $package definition]
        toplevel $dialog
        wm title $dialog "$label · Sectioned package"
        wm geometry $dialog 900x740
        set viewport [::GX::native3DViewportCreate $dialog.viewport [dict create optical_zoom 1]]
        pack $dialog.viewport -fill both -expand 1
        ::GX::native3DViewportSubscribe $viewport ready ::GX::EMTransformer::fitPackage
        set layer [dict create id ei_package artifact transformer.vtp format vtp sha256 [::GX::sha256File $path] \
            color_array ComponentColor color {0.32;0.38;0.44} opacity 1]
        ::GX::native3DViewportBind $viewport [dict create kind retained_layers directory $directory layers [list $layer] \
            caption {Sectioned EI package · documented envelope and pinout · nominal winding and lamination details}]
    } reason]} {
        if {[winfo exists $dialog]} {destroy $dialog}
        tk_messageBox -parent $window -icon error -title {EI transformer package} -message $reason
    }
}
proc ::GX::EMTransformer::fitPackage {handle event detail} {
    ::GX::native3DViewportCommand $handle preset home
}

proc ::GX::EMTransformer::mountMenu {window} {
    if {![winfo exists $window] || ![::GX::viewerGuiDesignGuard $window]} return
    set bar $window.menus
    if {$bar eq {} || [winfo exists $bar.eiTransformer]} return
    menu $bar.eiTransformer -tearoff 0
    $bar.eiTransformer add command -label {Create EI transformer geometry…} \
        -command [list ::GX::EMTransformer::createForm $window]
    $bar.eiTransformer add command -label {Open EI transformer geometry…} \
        -command [list ::GX::EMTransformer::chooseRegion $window]
    $bar.eiTransformer add command -label {Preview standard EI66-23 package…} \
        -command [list ::GX::EMTransformer::previewPackage $window]
    set position end
    if {![catch {$bar index Model} model] && $model ne {none}} {
        set position [expr {$model + 1}]
    }
    $bar insert $position cascade -label Transformer -menu $bar.eiTransformer
}
