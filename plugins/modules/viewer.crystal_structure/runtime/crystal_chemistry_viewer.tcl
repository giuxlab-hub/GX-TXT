# SPDX-License-Identifier: GPL-3.0-or-later
# Crystal and density semantics stay here; Native 3D receives VTP/VTI layers.
namespace eval ::GX::CrystalViewer {
    variable window .crystal_chemistry_viewer
    variable dataset ""
    variable field ""
    variable supercell 1
    variable isovalues "0.05"
    variable opacity 0.48
    variable sliceAxis z
    variable sliceFraction 0.5
    variable contourLevel 0.05
    variable atoms {}
    variable summary {}
    variable renderedBinding {}
    variable work {}
    variable catalog {}
    variable lattices {}
    variable latticeSerial 0
    variable librarySearch ""
    variable message "Choose a CIF crystal or CUBE density source."
}

proc ::GX::CrystalViewer::_session {} {
    if {![info exists ::GX::currentSession] || $::GX::currentSession eq ""} {
        error "Crystal Chemistry Viewer requires an open Session"
    }
    return $::GX::currentSession
}
proc ::GX::CrystalViewer::_root {} {
    return [file dirname [file dirname [::GX::moduleField viewer.crystal_structure descriptor]]]
}
proc ::GX::CrystalViewer::_plugin {} {
    return [file dirname [::GX::moduleField viewer.crystal_structure descriptor]]
}
proc ::GX::CrystalViewer::_statePath {} {
    return [file join [_session] metadata crystal_chemistry_viewer.ini]
}
proc ::GX::CrystalViewer::saveState {} {
    variable dataset; variable field; variable supercell; variable isovalues
    variable opacity; variable sliceAxis; variable sliceFraction; variable contourLevel
    variable window; variable latticeExtra; variable work
    set path [_statePath]
    file mkdir [file dirname $path]
    set fd [::open $path w]
    fconfigure $fd -encoding utf-8 -translation lf
    try {
        puts $fd "\[crystal_viewer\]"
        foreach key {dataset field supercell isovalues opacity sliceAxis sliceFraction contourLevel} {
            set value [set $key]
            if {[regexp {[\r\n]} $value]} {error "Invalid viewer state value"}
            if {$key in {dataset field} && [dict exists $work local $value]} {set value {}}
            puts $fd "$key=$value"
        }
        foreach axis {a b c} {
            if {[info exists latticeExtra($window,$axis)] && [regexp {^[0-9]+$} $latticeExtra($window,$axis)]} {
                puts $fd "lattice_$axis=$latticeExtra($window,$axis)"
            }
        }
    } finally {close $fd}
    ::GX::sessionPersistenceCommit
    return $path
}
proc ::GX::CrystalViewer::loadState {} {
    set path [_statePath]
    if {![file isfile $path]} {return {}}
    set ini [::GX::parseIni $path]
    set state [dict create]
    foreach key {dataset field supercell isovalues opacity sliceAxis sliceFraction contourLevel lattice_a lattice_b lattice_c} {
        dict set state $key [::GX::descriptorValue $ini crystal_viewer $key ""]
    }
    return $state
}
proc ::GX::CrystalViewer::_catalog {} {
    variable catalog
    set path [file join [_plugin] library index.tsv]
    set fd [::open $path r]
    fconfigure $fd -encoding utf-8
    try {set data [read $fd]} finally {close $fd}
    set catalog {}
    foreach line [lrange [split $data "\n"] 1 end] {
        if {$line eq ""} continue
        set f [split $line "\t"]
        if {[llength $f] != 9} continue
        lassign $f kind id title rel digest rights url citation paired
        dict set catalog $id [dict create kind $kind id $id title $title relative_path $rel \
            sha256 $digest rights $rights url $url citation $citation paired_structure $paired]
    }
    return $catalog
}
proc ::GX::CrystalViewer::libraryEntries {} {return [_catalog]}
proc ::GX::CrystalViewer::_datasetIds {kind} {
    if {$::GX::currentSession eq {}} {return {}}
    return [::GX::sessionInspectionDatasetIds $::GX::currentSession [list $kind]]
}

proc ::GX::CrystalViewer::_librarySource {id} {
    variable catalog
    set item [dict get $catalog $id]
    set path [file join [_plugin] library [dict get $item relative_path]]
    set sha [dict get $item sha256]
    if {[::GX::sha256File $path] ne $sha} {
        error {The library source failed its recorded SHA-256 check.}
    }
    return [dict create origin library library_id $id label [dict get $item title] path $path \
        format [dict get $item kind] sha256 $sha identity [dict create \
        api_id SCIENTIFIC_LIBRARY_MANAGER_API_v1 reference $id sha256 $sha] provenance [dict create \
        URL [dict get $item url] Rights [dict get $item rights] Citation [dict get $item citation]]]
}

proc ::GX::CrystalViewer::_source {id} {
    variable work
    if {$id eq {}} {error {Choose a structure source.}}
    if {[dict exists $work local $id]} {
        set source [dict get $work local $id]
        if {![file isfile [dict get $source path]] || [::GX::sha256File [dict get $source path]] ne [dict get $source sha256]} {
            error {The original source changed or is unavailable. Reopen it to use the current file.}
        }
        return $source
    }
    set payload [::GX::sessionInspectionDatasetPayload $id [_session]]
    set format [string tolower [dict get $payload format]]
    if {$format ni {cif cube} || [dict get $payload path] eq {}} {
        error {Choose a readable CIF or Gaussian CUBE Dataset.}
    }
    set provenance {}
    set metadata [::GX::datasetMetadataRead [_session] $id]
    foreach {key label} {chemistry.source_url URL chemistry.license Rights chemistry.citation Citation} {
        if {[dict exists $metadata $key]} {dict set provenance $label [dict get $metadata $key]}
    }
    return [dict merge $payload [dict create origin session label $id format $format provenance $provenance \
        identity [dict create api_id SESSION_INSPECTION_API_v1 reference $id sha256 [dict get $payload sha256]]]]
}

proc ::GX::CrystalViewer::_sourcePath {id} {
    return [dict get [_source $id] path]
}

# Identity checks for menus and measurements use registry revisions. Explicit
# opening and asynchronous completion also verify the original payload.
proc ::GX::CrystalViewer::_binding {{verify 0}} {
    variable work; variable dataset; variable field
    set key {}
    foreach id [list $dataset $field] {
        if {$id eq {}} {lappend key {};continue}
        if {$verify && $id ni [lmap item $key {lindex $item 0}]} {_source $id}
        if {[dict exists $work local $id]} {
            lappend key [list $id [dict get $work local $id identity]]
        } else {
            set record [::GX::sessionInspectionDataset $id [_session]]
            lappend key [list $id [::GX::interactiveDocumentSessionToken] [dict get $record canonical_sha256] \
                [::GX::datasetPublicationV2DictDefault $record structured_metadata_revision {}]]
        }
    }
    return $key
}

proc ::GX::CrystalViewer::_sourceChoices {formats} {
    variable work
    set choices {}
    foreach format $formats {lappend choices {*}[_datasetIds $format]}
    dict for {label source} [dict get $work local] {
        if {[dict get $source format] in $formats} {lappend choices $label}
    }
    return $choices
}

proc ::GX::CrystalViewer::_refresh {} {
    variable window; variable dataset; variable field; variable atoms; variable summary; variable work
    if {![winfo exists $window]} return
    set fields [_sourceChoices {cube}]
    set structures [concat [_sourceChoices {cif}] $fields]
    if {$dataset ni $structures} {set dataset {}}
    if {$field ni $fields} {set field {}}
    dict set work structure_format [expr {$dataset eq {} ? {} : ($dataset in $fields ? {cube} : {cif})}]
    _synchronizeResult
    $window.left.source configure -values $structures
    $window.left.field configure -values [linsert $fields 0 {}]
    _populateSites $window.right.views.siteBox.sites $atoms
    set lines {}
    foreach {id role} [list $dataset Structure $field {Density field}] {
        if {$id eq {}} continue
        if {[catch {_source $id} source]} {
            lappend lines "$role: $source"
            continue
        }
        lappend lines "$role: [dict get $source label]" "SHA-256: [dict get $source sha256]"
        dict for {key value} [dict get $source provenance] {lappend lines "$key: $value"}
    }
    foreach {key label} {formula Formula space_group {Space group} cell {Cell a,b,c,α,β,γ} cell_counts {Displayed cells}
        expanded_count {Sites per cell} density_range {Density range} density_unit {Field units}} {
        if {[dict exists $summary $key]} {lappend lines "$label: [dict get $summary $key]"}
    }
    set detail $window.right.detailBox.details
    $detail configure -state normal
    $detail delete 1.0 end
    $detail insert end [join $lines "\n"]
    $detail configure -state disabled
    ::GX::viewerGuiActionsRefresh $window
}

proc ::GX::CrystalViewer::_selectLibrary {} {
    variable window; variable work; variable dataset; variable field
    set selected [$window.left.libraryBox.list selection]
    if {![llength $selected]} return
    set entry [lindex $selected 0]
    set source [_librarySource $entry]
    set label "Library · [dict get $source label] ($entry)"
    dict set work local $label $source
    _selectStructure $label
    variable catalog
    set paired [dict get $catalog $entry paired_structure]
    if {$paired ne {}} {
        set source [_librarySource $paired]
        set dataset "Library · [dict get $source label] ($paired)"
        dict set work local $dataset $source
        set field $label
        _sourceSelectionChanged
    }
}

proc ::GX::CrystalViewer::_localFile {path} {
    variable work
    set path [file normalize $path]
    set ext [string tolower [file extension $path]]
    if {$ext ni {.cif .cube .cub} || ![file isfile $path]} {error {Choose a local CIF or Gaussian CUBE file.}}
    set label "File · $path"
    set sha [::GX::sha256File $path]
    set format [expr {$ext eq {.cif} ? {cif} : {cube}}]
    dict set work local $label [dict create origin file label [file tail $path] path $path format $format sha256 $sha \
        identity [dict create api_id RESOURCE_MANAGEMENT_API_v1 reference [file tail $path] sha256 $sha] provenance [dict create File $path]]
    _selectStructure $label
    return $label
}

proc ::GX::CrystalViewer::_chooseLocal {title} {
    variable window
    return [tk_getOpenFile -parent $window -title $title \
        -filetypes {{{Crystal structures and electron density} {.cif .cube .cub}}}]
}

proc ::GX::CrystalViewer::_importSources {items {newFile 0}} {
    variable window; variable dataset; variable field; variable work
    _session
    _workspaceMode sources
    set ticket [clock clicks]
    dict set work importing [dict create ticket $ticket remaining $items selected [list $dataset $field] new_file $newFile targets {} operation {}]
    _importNext $ticket
}

proc ::GX::CrystalViewer::_importNext {ticket} {
    variable window; variable work; variable message; variable dataset; variable field
    if {![dict exists $work importing ticket] || [dict get $work importing ticket] ne $ticket ||
        ![::GX::viewerGuiDesignGuard $window]} return
    try {
        while {[dict size [dict get $work importing remaining]]} {
            set remaining [dict get $work importing remaining]
            set id [lindex [dict keys $remaining] 0]
            set source [dict get $remaining $id]
            dict unset work importing remaining $id
            if {[dict get $source origin] eq {library}} {
                dict set work importing targets $id [installLibraryEntry [dict get $source library_id]]
                continue
            }
            set path [dict get $source path]
            set prefix [expr {[string equal -nocase [file extension $path] {.cif}] ? {crystal.local} : {density.local}}]
            set stem [string tolower [regsub -all {[^A-Za-z0-9._-]} [file rootname [file tail $path]] _]]
            set base "$prefix.$stem"
            set proposed $base
            set count 2
            set known [::GX::sessionInspectionDatasetIds]
            while {$proposed in $known} {set proposed "${base}_$count";incr count}
            # Publication is owned by Acquisition's worker. Running the
            # importer on the Viewer's menu stack would falsely attribute the
            # importer-owned scientific metadata to this Viewer.
            set receipt [::GX::acquisitionHandlerImportSourcesAsync acq.crystal_density [_session] [list $path] \
                $proposed {} {} {} [list ::GX::CrystalViewer::_importCompleted $ticket $id]]
            dict set work importing operation [dict get $receipt operation_id]
            set message "Importing [file tail $path] into the current Session…"
            return
        }
        set state [dict get $work importing]
        dict set work importing {}
        set targets [dict get $state targets]
        if {[list $dataset $field] eq [dict get $state selected]} {
            if {[dict get $state new_file]} {
                openDataset [lindex [dict values $targets] 0]
            } else {
                set dataset [::GX::datasetPublicationV2DictDefault $targets $dataset $dataset]
                set field [::GX::datasetPublicationV2DictDefault $targets $field $field]
            }
        }
        _refresh
        set message "Imported [join [dict values $targets] {, }] into the current Session."
    } on error {reason} {
        set message $reason
        dict set work importing {}
        _refresh
    } finally {::GX::viewerGuiActionsRefresh $window}
}

proc ::GX::CrystalViewer::_importCompleted {ticket source reply} {
    variable window; variable work; variable message
    if {![dict exists $work importing ticket] || [dict get $work importing ticket] ne $ticket ||
        ![::GX::viewerGuiDesignGuard $window]} return
    if {[dict get $reply ok] && [dict get $reply result status] eq {completed}} {
        dict set work importing targets $source [lindex [dict get $reply result dataset_ids] 0]
        dict set work importing operation {}
        _importNext $ticket
    } else {
        set message [::GX::datasetPublicationV2DictDefault $reply error {Import cancelled.}]
        dict set work importing {}
        _refresh
    }
}

proc ::GX::CrystalViewer::_importSelected {} {
    variable dataset; variable field; variable work
    set items {}
    foreach id [lsort -unique [list $dataset $field]] {
        if {[dict exists $work local $id]} {dict set items $id [_source $id]}
    }
    _importSources $items
}

proc ::GX::CrystalViewer::_sessionPicker {} {
    variable window; variable dataset
    set ids [concat [_datasetIds cif] [_datasetIds cube]]
    if {![llength $ids]} {error {This Session has no CIF or Gaussian CUBE Datasets.}}
    set d $window.sessionSource
    if {[winfo exists $d]} {raise $d;return}
    toplevel $d
    wm title $d {Open Session Dataset}
    wm transient $d $window
    ttk::label $d.label -text {CIF or Gaussian CUBE Dataset in the current Session}
    ttk::combobox $d.dataset -state readonly -width 52 -values $ids
    $d.dataset current [expr {$dataset in $ids ? [lsearch -exact $ids $dataset] : 0}]
    ttk::frame $d.actions
    ttk::button $d.actions.open -text Open -command [list ::GX::CrystalViewer::_sessionPickerCommit $d [::GX::interactiveDocumentSessionToken]]
    ttk::button $d.actions.cancel -text Cancel -command [list destroy $d]
    pack $d.label $d.dataset -fill x -padx 12 -pady 5
    pack $d.actions.open $d.actions.cancel -side left -padx 4
    pack $d.actions -anchor e -padx 8 -pady 7
    bind $d <Return> [list $d.actions.open invoke]
    bind $d <Escape> [list destroy $d]
    focus $d.dataset
}

proc ::GX::CrystalViewer::_sessionPickerCommit {dialog token} {
    if {[catch {::GX::interactiveDocumentSessionToken} current] || $current ne $token} {
        destroy $dialog
        return
    }
    if {[_guard [list ::GX::CrystalViewer::openDataset [$dialog.dataset get]]]} {destroy $dialog}
}

proc ::GX::CrystalViewer::_workspaceActionEnabled {w action} {
    variable work; variable dataset; variable field
    if {$work eq {}} {return 0}
    set session [expr {$::GX::currentSession ne {}}]
    set scene [expr {[dict get $work mode] eq {scene}}]
    switch -- $action {
        open_file {return 1}
        open_session {return $session}
        import_file {return [expr {$session && [dict get $work importing] eq {}}]}
        import_selected {return [expr {$session && [dict get $work importing] eq {} &&
            ([dict exists $work local $dataset] || [dict exists $work local $field])}]}
        open_structure {return [expr {$dataset ne {} && [dict get $work pending] eq {}}]}
        back_to_sources {return $scene}
        lattice_repetitions {return [expr {[dict get $work structure_format] eq {cif}}]}
        default {return [expr {$scene && [dict get [::GX::native3DViewportInspect [dict get $work viewport]] status] eq {ready}}]}
    }
}

proc ::GX::CrystalViewer::_workspaceAction {w action} {
    variable work; variable message
    if {![_workspaceActionEnabled $w $action]} return
    try {
        switch -- $action {
            open_file {
                set path [_chooseLocal {Open local crystal structure or electron density}]
                if {$path ne {}} {_localFile $path}
            }
            open_session {_sessionPicker}
            import_file {
                set token [::GX::interactiveDocumentSessionToken]
                set path [_chooseLocal {Import crystal structure or electron density into Session}]
                if {$path ne {}} {
                    if {[::GX::interactiveDocumentSessionToken] ne $token} {error {The Session changed. Choose the file again.}}
                    _importSources [dict create file [dict create origin file path $path]] 1
                }
            }
            import_selected {_importSelected}
            open_structure {showScene}
            back_to_sources {_workspaceMode sources}
            lattice_repetitions {
                _workspaceMode sources
                grid $w.right.views.lattice -row 1 -column 0 -sticky ew
                focus $w.right.views.lattice.a
            }
            default {
                set preset [dict get {fit_structure fit_scene isometric_view isometric front_view front top_view top} $action]
                ::GX::native3DViewportCommand [dict get $work viewport] preset $preset
            }
        }
    } on error {reason} {
        _workspaceMode sources
        set message $reason
        return [dict create status failed message $reason]
    }
    return [dict create status completed]
}
proc ::GX::CrystalViewer::installLibraryEntry {libraryId} {
    variable catalog
    if {$catalog eq ""} {_catalog}
    if {![dict exists $catalog $libraryId]} {error "Unknown library entry '$libraryId'"}
    set item [dict get $catalog $libraryId]
    set source [dict get [_librarySource $libraryId] path]
    set kind [dict get $item kind]
    set id [expr {$kind eq "cif" ? "crystal.cod.$libraryId" : "density.$libraryId"}]
    if {$id in [::GX::sessionInspectionDatasetIds]} {
        set payload [_source $id]
        if {[dict get $payload sha256] ne [dict get $item sha256]} {
            error "Existing Dataset '$id' conflicts with library source SHA-256"
        }
        return $id
    }
    set contract [expr {$kind eq "cif" ? "structure.crystal" : "field.scalar_3d"}]
    set media [expr {$kind eq "cif" ? "chemical/x-cif" : "chemical/x-gaussian-cube"}]
    set md [dict create chemistry.format $kind chemistry.source_id $libraryId \
        chemistry.title [dict get $item title] chemistry.source_url [dict get $item url] \
        chemistry.license [dict get $item rights] chemistry.citation [dict get $item citation] \
        chemistry.source_sha256 [dict get $item sha256]]
    ::GX::datasetFilePublicationPublish [_session] viewer.crystal_structure [dict create \
        dataset_id $id contract $contract format $kind source_file $source \
        storage_kind binary media_type $media producer_version 1.0.0 \
        source [dict get $item url] \
        provenance "[dict get $item title]; [dict get $item citation]; rights=[dict get $item rights]; original SHA-256=[dict get $item sha256]" \
        structured_metadata $md]
    return $id
}
proc ::GX::CrystalViewer::_decode {value} {
    return [encoding convertfrom utf-8 [binary decode base64 -strict $value]]
}
proc ::GX::CrystalViewer::_helper {action source {out ""} {xyz {}}} {
    variable supercell; variable sliceAxis; variable sliceFraction; variable contourLevel
    set python [::GX::runtimeToolRequired python]
    set script [file join [_plugin] runtime crystal_data.py]
    set cmd [list $python -B $script $action $source --tcl]
    if {$action eq "render"} {
        lappend cmd --out $out --supercell $supercell --slice-axis $sliceAxis \
            --slice-fraction $sliceFraction --contour $contourLevel
    } elseif {$action eq "sample"} {
        lappend cmd --xyz {*}$xyz
    }
    return [_decodeResult [exec {*}$cmd]]
}
proc ::GX::CrystalViewer::_decodeResult {raw} {
    set lines [split [string trim $raw] "\n"]
    if {[lindex $lines 0] ne "GXCRYSTAL1" || [lindex $lines end] ne "OK"} {
        error "Crystal renderer returned an incomplete result"
    }
    set md {}; set atoms {}
    foreach line [lrange $lines 1 end-1] {
        set f [split $line "\t"]
        if {[lindex $f 0] eq "M" && [llength $f] == 3} {
            dict set md [_decode [lindex $f 1]] [_decode [lindex $f 2]]
        } elseif {[lindex $f 0] eq "A" && [llength $f] == 4} {
            set index [lindex $f 1]; set key [_decode [lindex $f 2]]
            while {[llength $atoms] <= $index} {lappend atoms {}}
            set atom [lindex $atoms $index]
            dict set atom $key [_decode [lindex $f 3]]
            lset atoms $index $atom
        }
    }
    return [dict create metadata $md atoms $atoms]
}
proc ::GX::CrystalViewer::_synchronizeResult {{verifyPayloads 0}} {
    variable renderedBinding; variable atoms; variable summary; variable message
    if {$renderedBinding eq {}} {return 0}
    if {![catch {_binding $verifyPayloads} selected] && $selected eq $renderedBinding} {return 1}
    set renderedBinding {}
    set atoms {}
    set summary {}
    set message {Open or update the 3D scene to inspect the selected sources.}
    return 0
}

proc ::GX::CrystalViewer::_selectStructure {id} {
    variable dataset; variable field
    set source [_source $id]
    set dataset $id
    set field [expr {[dict get $source format] eq {cube} ? $id : {}}]
    _workspaceMode sources
    _sourceSelectionChanged
    return $id
}

proc ::GX::CrystalViewer::_sourceSelectionChanged {} {
    variable message; variable dataset
    set message [expr {$dataset eq {} ? {Choose a crystal or molecule.} :
        {Choose View → Open/Update 3D Structure to display this source.}}]
    _refresh
}

proc ::GX::CrystalViewer::openDataset {id} {
    _session
    return [_selectStructure $id]
}

proc ::GX::CrystalViewer::setFieldDataset {id} {
    variable field
    if {$id ne {} && [dict get [_source $id] format] ne {cube}} {
        error {Electron-density overlay requires a Gaussian CUBE source.}
    }
    set field $id
    _sourceSelectionChanged
    return $field
}

proc ::GX::CrystalViewer::_workspaceMode {mode} {
    variable window; variable work
    dict set work mode $mode
    if {$mode eq {scene}} {
        ::GX::viewerGuiDesignComponentVisible $window sources 0
        ::GX::viewerGuiDesignComponentVisible $window structure_3d 1
    } else {
        ::GX::viewerGuiDesignComponentVisible $window structure_3d 0
        ::GX::viewerGuiDesignComponentVisible $window sources 1
    }
    if {$mode eq {scene}} {focus $window.body.canvas.structure_3d.canvas}
    ::GX::viewerGuiActionsRefresh $window
}

proc ::GX::CrystalViewer::_displayOptions {source overlay} {
    variable window; variable latticeExtra; variable isovalues; variable opacity
    variable sliceAxis; variable sliceFraction; variable contourLevel
    set cells {1 1 1}
    if {[dict get $source format] eq {cif}} {
        set cells {}
        foreach axis {a b c} {
            set extra [string trim $latticeExtra($window,$axis)]
            if {![regexp {^[0-9]+$} $extra] || [scan $extra %lld] > 999999} {
                error {Extra cells must be nonnegative whole numbers within the display range.}
            }
            lappend cells [expr {1+[scan $extra %lld]}]
        }
    }
    set options [dict create cells $cells budget [dict get [::GX::native3dGraphicsPolicy] display_triangle_budget]]
    if {$overlay eq {}} {return $options}
    set iso [lmap number [split $isovalues {;}] {string trim $number}]
    if {[llength $iso] > 32} {error {Choose 1 to 32 isovalues.}}
    foreach value [concat $iso [list $opacity $sliceFraction $contourLevel]] {
        if {![string is double -strict $value] || [catch {expr {abs(double($value)) < Inf}} finite] || !$finite} {
            error {Density settings must use finite numbers. Separate isovalues with semicolons.}
        }
    }
    if {$opacity < 0 || $opacity > 1 || $sliceFraction < 0 || $sliceFraction > 1 || $sliceAxis ni {x y z}} {
        error {Density opacity and slice position must be within 0–1, with an X, Y, or Z plane.}
    }
    return [dict merge $options [dict create iso [join $iso {;}] opacity $opacity axis $sliceAxis fraction $sliceFraction contour $contourLevel]]
}

proc ::GX::CrystalViewer::showScene {} {
    variable window; variable dataset; variable field; variable work; variable message
    if {$dataset eq {}} {error {Choose a CIF crystal or a molecule with a Gaussian CUBE source.}}
    set source [_source $dataset]
    set overlay [expr {$field eq {} ? {} : ($field eq $dataset ? $source : [_source $field])}]
    set key [list [_binding] [_displayOptions $source $overlay]]
    # Reuse the loaded scene and camera on Back / Open with the same settings.
    if {[dict get $work active] eq $key &&
        [dict get [::GX::native3DViewportInspect [dict get $work viewport]] status] in {loading ready rendered}} {
        _workspaceMode scene
        return
    }
    if {[dict get $work pending] ne {}} {
        error {A 3D structure is already being prepared.}
    }
    if {[dict exists $work cache $key]} {
        _presentWorkspaceScene $key [dict get $work cache $key]
        return
    }
    set allocation [::GX::resourceManagementAllocate crystal_chemistry_scene {kind directory lifetime viewer retention_seconds 0}]
    set folder [dict get $allocation path]
    set options [lindex $key 1]
    set command [list [::GX::runtimeToolRequired python] -B [file join [_plugin] runtime crystal_data.py] \
        prepare-workspace [dict get $source path] --out $folder --cells {*}[dict get $options cells] \
        --triangle-budget [dict get $options budget]]
    if {$overlay ne {}} {
        lappend command --field [dict get $overlay path] --slice-axis [dict get $options axis] \
            --slice-fraction [dict get $options fraction] --contour [dict get $options contour]
    }
    try {
        set request [::GX::scriptJobAsync $command {} [list ::GX::CrystalViewer::_workspacePrepared $allocation $key $source $overlay] \
            {max_bytes 32768 process_group 1 ui_lifetime 1 separate_stderr 1 label {Prepare crystal chemistry scene}}]
    } on error {reason options} {
        _latticeRelease $allocation
        return -options $options $reason
    }
    dict set work pending [dict create request $request allocation $allocation]
    _workspaceMode sources
    set message {Preparing the 3D structure…}
}

proc ::GX::CrystalViewer::_workspacePrepared {allocation key structure density reply} {
    variable work; variable message; variable window
    if {![dict exists $work pending allocation id] || [dict get $work pending allocation id] ne [dict get $allocation id]} {
        _latticeRelease $allocation
        return
    }
    dict set work pending {}
    if {![::GX::viewerGuiDesignGuard $window]} {
        _latticeRelease $allocation
        return
    }
    try {
        if {![dict get $reply ok]} {
            set reason [::GX::datasetPublicationV2DictDefault $reply diagnostic_tail {}]
            if {$reason ne {}} {error [lindex [split [string trim $reason] "\n"] end]}
            error [dict get $reply error]
        }
        set folder [dict get $allocation path]
        set stream [::open [file join $folder sites.tcldata] r]
        fconfigure $stream -encoding utf-8
        try {set result [_decodeResult [read $stream]]} finally {close $stream}
        set metadata [dict get $result metadata]
        if {[dict get $structure sha256] ne [dict get $metadata source_sha256] ||
            ($density ne {} && [dict get $density sha256] ne [dict get $metadata density_source_sha256])} {
            error {The selected source changed during 3D preparation.}
        }
        # Changing a source during preparation must never display its predecessor.
        if {[_binding 1] ne [lindex $key 0]} {
            _latticeRelease $allocation
            set message {The selection changed. Choose Open/Update 3D Structure for the current source.}
            return
        }
        set options [lindex $key 1]
        set layers {}
        foreach {id filename fields} {
            atoms structure/atoms.vtp {kind points radius_array radius_A scalar_array atomic_number scalar_coloring 1 layer_order 10}
            bonds structure/bonds.vtp {kind trajectory tube_radius 0.065 layer_order 20}
            cell structure/cell.vtp {kind trajectory tube_radius 0.028 layer_order 30}
            axes structure/axes.vtp {kind trajectory tube_radius 0.045 layer_order 31}
            density field/density.vti {kind isosurface scalar_array electron_density base_color {0.62;0.85;0.95} layer_order 40}
            slice field/slice.vtp {kind surface scalar_array electron_density scalar_coloring 1 colormap cool_warm opacity 0.36 layer_order 50}
            contour field/contour.vtp {kind trajectory tube_radius 0.024 base_color {0.94;0.94;1} layer_order 60}
        } {
            set path [file join $folder $filename]
            if {![file isfile $path]} continue
            if {$id eq {density}} {
                dict set fields opacity [dict get $options opacity]
                dict set fields isovalues [dict get $options iso]
            }
            set origin [expr {[string match field/* $filename] ? $density : $structure}]
            dict set layers $id [dict create path $path sha256 [::GX::sha256File $path] \
                format [string range [file extension $path] 1 end] source_identity [dict get $origin identity] layer $fields]
        }
        set scene [dict create kind managed_layers module viewer.native_3d provider native_3d \
            allocation_id [dict get $allocation id] caption [dict get $structure label] layers $layers]
        if {[dict get $structure origin] eq {session} || ($density ne {} && [dict get $density origin] eq {session})} {
            dict set scene session_token [::GX::interactiveDocumentSessionToken]
        }
        set cached [dict merge $result [dict create allocation $allocation scene $scene]]
        _presentWorkspaceScene $key $cached
        dict set work cache $key $cached
    } on error {reason} {
        _latticeRelease $allocation
        set message $reason
        _workspaceMode sources
    } finally {::GX::viewerGuiActionsRefresh $window}
}

proc ::GX::CrystalViewer::_presentWorkspaceScene {key cached} {
    variable window; variable work; variable atoms; variable summary; variable renderedBinding; variable message
    _workspaceMode scene
    update idletasks
    if {![::GX::viewerGuiDesignGuard $window]} {error {The workspace changed during 3D preparation.}}
    ::GX::viewerGuiDesignNative3DSet $window structure_3d [dict get $cached scene]
    dict set work active $key
    dict set work fit 1
    set atoms [dict get $cached atoms]
    set summary [dict get $cached metadata]
    set renderedBinding [lindex $key 0]
    set message "Displayed [llength $atoms] atom sites."
    _refresh
    if {[dict exists $cached scene session_token] && [catch {saveState} reason]} {
        append message "\nSettings could not be saved: $reason"
    }
}

proc ::GX::CrystalViewer::_workspaceNativeEvent {handle event detail} {
    variable window; variable work; variable message
    if {![::GX::viewerGuiDesignGuard $window]} return
    if {$event eq {error}} {
        set message [dict get $detail message]
        dict set work active {}
        _workspaceMode sources
    } elseif {[dict get $work fit]} {
        dict set work fit 0
        ::GX::native3DViewportCommand $handle preset fit_scene
    }
    ::GX::viewerGuiActionsRefresh $window
}

proc ::GX::CrystalViewer::_workspaceClosed {w actual} {
    variable work
    if {$w ne $actual} return
    trace remove variable ::GX::currentSession {write unset} ::GX::CrystalViewer::_workspaceSessionChanged
    if {[dict get $work pending] ne {}} {
        ::GX::scriptJobRequestCancel [dict get $work pending request] closed
    }
    if {[dict exists $work importing operation] && [dict get $work importing operation] ne {}} {
        ::GX::acquisitionHandlerCancelAsync [dict get $work importing operation] {Crystal Chemistry closed}
    }
    dict for {key cached} [dict get $work cache] {_latticeRelease [dict get $cached allocation]}
    set work {}
}

proc ::GX::CrystalViewer::_workspaceSessionChanged {args} {
    after cancel ::GX::CrystalViewer::_reopenWorkspace
    after idle ::GX::CrystalViewer::_reopenWorkspace
}

proc ::GX::CrystalViewer::_reopenWorkspace {} {
    variable window; variable work; variable dataset; variable field
    if {![winfo exists $window] || [::GX::viewerGuiDesignGuard $window]} return
    set sources [dict get $work local]
    set previous [list $dataset $field]
    set geometry [wm geometry $window]
    _openWorkspace {} $sources
    wm geometry $window $geometry
    lassign $previous structure density
    if {[dict exists $sources $structure]} {
        set dataset $structure
        if {[dict exists $sources $density]} {set field $density} else {set field {}}
        _sourceSelectionChanged
    }
}
proc ::GX::CrystalViewer::_xyz {atom} {
    set text [dict get $atom cartesian]
    return [regexp -all -inline -- {-?[0-9]+(?:[.][0-9]+)?(?:[eE][+-]?[0-9]+)?} $text]
}
proc ::GX::CrystalViewer::_sub {a b} {
    set result {}
    foreach x $a y $b {lappend result [expr {double($x)-double($y)}]}
    return $result
}
proc ::GX::CrystalViewer::_dot {a b} {
    set result 0.
    foreach x $a y $b {set result [expr {$result+$x*$y}]}
    return $result
}
proc ::GX::CrystalViewer::_cross {a b} {
    lassign $a ax ay az; lassign $b bx by bz
    return [list [expr {$ay*$bz-$az*$by}] [expr {$az*$bx-$ax*$bz}] [expr {$ax*$by-$ay*$bx}]]
}
proc ::GX::CrystalViewer::measure {indices} {
    variable atoms
    if {[llength $indices] ni {2 3 4}} {error "Select 2, 3 or 4 sites for distance, angle or dihedral"}
    if {![_synchronizeResult 1]} {
        _refresh
        error {Update the 3D scene before measuring sites.}
    }
    set pts {}
    foreach index $indices {
        if {![string is integer -strict $index] || $index < 0 || $index >= [llength $atoms]} {error "Invalid site selection"}
        lappend pts [_xyz [lindex $atoms $index]]
    }
    if {[llength $pts] == 2} {
        set v [_sub [lindex $pts 0] [lindex $pts 1]]
        return [dict create kind distance value [expr {sqrt([_dot $v $v])}] unit Å]
    }
    set a [_sub [lindex $pts 0] [lindex $pts 1]]
    set b [_sub [lindex $pts 2] [lindex $pts 1]]
    set da [expr {sqrt([_dot $a $a])}]; set db [expr {sqrt([_dot $b $b])}]
    if {$da == 0 || $db == 0} {
        return -code error -errorcode {GX CRYSTAL UNDEFINED_GEOMETRY} "Coincident sites cannot define an angle"
    }
    if {[llength $pts] == 3} {
        set cos [expr {max(-1.,min(1.,[_dot $a $b]/($da*$db)))}]
        return [dict create kind angle value [expr {acos($cos)*180./acos(-1.)}] unit deg]
    }
    set c [_sub [lindex $pts 3] [lindex $pts 2]]
    set n1 [_cross $a $b]; set n2 [_cross $b $c]
    set n1n [expr {sqrt([_dot $n1 $n1])}]; set n2n [expr {sqrt([_dot $n2 $n2])}]
    if {$n1n == 0 || $n2n == 0} {
        return -code error -errorcode {GX CRYSTAL UNDEFINED_GEOMETRY} "Collinear sites cannot define a dihedral"
    }
    set bh [lmap x $b {expr {$x/$db}}]
    set y [_dot [_cross $n1 $n2] $bh]
    set x [_dot $n1 $n2]
    return [dict create kind dihedral value [expr {atan2($y,$x)*180./acos(-1.)}] unit deg]
}
proc ::GX::CrystalViewer::_selectedIndices {} {
    variable window
    set ids [$window.right.views.siteBox.sites selection]
    return [lmap id $ids {expr {int($id)}}]
}
proc ::GX::CrystalViewer::_selection {} {
    variable window; variable atoms; variable message; variable field
    set indices [_selectedIndices]
    if {![llength $indices]} {
        variable renderedBinding
        if {$renderedBinding ne {}} {set message {Select 1 site to inspect; 2, 3 or 4 sites to measure.}}
        return
    }
    if {![_synchronizeResult [expr {[llength $indices] == 1}]]} {_refresh; return}
    if {[llength $indices] == 1} {
        set a [lindex $atoms [lindex $indices 0]]
        set message "Site [dict get $a label] · [dict get $a element] · occupancy [dict get $a occupancy] · fractional [dict get $a fractional] · Cartesian [dict get $a cartesian] Å · symmetry op [dict get $a operator]"
        if {$field ne ""} {
            if {![catch {set sampled [dict get [_helper sample [_sourcePath $field] "" [_xyz $a]] metadata]}]} {
                if {[dict get $sampled inside] eq "True"} {
                    append message " · field value [format %.5g [dict get $sampled value]] [dict get $sampled field_unit]"
                } else {append message " · outside density grid"}
            }
        }
    } elseif {[llength $indices] in {2 3 4}} {
        try {
            set measurement [measure $indices]
        } trap {GX CRYSTAL UNDEFINED_GEOMETRY} {reason} {
            set message "Undefined measurement. ${reason}."
            return
        } on error {reason options} {
            set message "Measurement unavailable. $reason"
            return -options $options $reason
        }
        set message "[string totitle [dict get $measurement kind]]: [format %.4f [dict get $measurement value]] [dict get $measurement unit]"
    } else {
        set message "Select 1 site to inspect; 2, 3 or 4 sites to measure."
    }
}
proc ::GX::CrystalViewer::_filterLibrary {} {
    variable window; variable catalog; variable librarySearch
    if {![winfo exists $window.left.libraryBox.list]} {return}
    set tree $window.left.libraryBox.list
    $tree delete [$tree children {}]
    set q [string tolower [string trim $librarySearch]]
    foreach id [dict keys $catalog] {
        set item [dict get $catalog $id]
        if {$q ne "" && [string first $q [string tolower "[dict get $item title] $id [dict get $item kind] [dict get $item citation]"]] < 0} continue
        $tree insert {} end -id $id -values [list [string toupper [dict get $item kind]] \
            [dict get $item title] [dict get $item rights]]
    }
}
proc ::GX::CrystalViewer::_guard {script} {
    if {[catch {uplevel #0 $script} problem]} {
        set ::GX::CrystalViewer::message $problem
        return 0
    }
    return 1
}
proc ::GX::CrystalViewer::_siteTable {table {selectMode extended}} {
    ttk::treeview $table -columns {site element occupancy fractional cartesian} -show headings -height 18 -selectmode $selectMode
    foreach {key title width} {site Site 85 element Element 75 occupancy Occupancy 85 fractional Fractional 175 cartesian {Cartesian [Å]} 180} {
        $table heading $key -text $title
        $table column $key -width $width
    }
}
proc ::GX::CrystalViewer::_populateSites {table sites} {
    $table delete [$table children {}]
    set i 0
    foreach site $sites {
        set xyz [_xyz $site]
        $table insert {} end -id $i -values [list [dict get $site label] [dict get $site element] \
            [dict get $site occupancy] [dict get $site fractional] \
            [join [lmap x $xyz {format %.3f $x}] {, }]]
        incr i
    }
}
proc ::GX::CrystalViewer::_latticeMount {w views {source {}} {viewport {}}} {
    variable lattices
    variable latticeVisible
    variable latticeExtra
    set latticeVisible($w) 0
    set panel $views.lattice
    dict set lattices $w [dict create panel $panel input $source \
        cells {1 1 1} desired {} bound {} viewport $viewport allocation {} request {} cache {}]
    grid columnconfigure $views 0 -weight 1
    grid rowconfigure $views 0 -weight 1
    menu $w.crystalMenu -tearoff 0
    menu $w.crystalMenu.view -tearoff 0
    $w.crystalMenu add cascade -label View -menu $w.crystalMenu.view
    $w.crystalMenu.view add checkbutton -label {Lattice repetitions} -variable [namespace current]::latticeVisible($w) \
        -command [list ::GX::CrystalViewer::_latticeToggle $w]
    $w configure -menu $w.crystalMenu
    ttk::frame $panel -padding {0 6 0 0}
    ttk::frame $panel.controls
    ttk::label $panel.controls.heading -text {Extra cells}
    pack $panel.controls.heading -side left -padx {0 8}
    foreach axis {a b c} {
        set latticeExtra($w,$axis) 0
        ttk::label $panel.controls.label$axis -text $axis
        ttk::entry $panel.controls.$axis -width 4 -textvariable [namespace current]::latticeExtra($w,$axis)
        pack $panel.controls.label$axis $panel.controls.$axis -side left -padx {0 5}
        bind $panel.controls.$axis <Return> [list ::GX::CrystalViewer::_latticeRefresh $w 1]
    }
    ttk::button $panel.controls.apply -text Update -command [list ::GX::CrystalViewer::_latticeRefresh $w 1]
    pack $panel.controls.apply -side left -padx {5 0}
    $panel.controls.apply state disabled
    ttk::label $panel.status -text {Updates the main 3D view. Zero extra cells along each axis displays one unit cell.} -wraplength 420 -justify left
    pack $panel.controls -side top -fill x
    pack $panel.status -side bottom -fill x
    bind $w <Destroy> +[list ::GX::CrystalViewer::_latticeClose $w %W]
}
proc ::GX::CrystalViewer::_latticeToggle {w} {
    variable lattices
    variable latticeVisible
    set panel [dict get $lattices $w panel]
    if {$latticeVisible($w)} {
        grid $panel -row 1 -column 0 -sticky ew
    } else {
        grid remove $panel
    }
}
proc ::GX::CrystalViewer::_latticeSource {state} {
    set source [dict get $state input]
    if {[dict exists $source session_token] && [dict get $source session_token] ne [::GX::interactiveDocumentSessionToken]} {
        error {The Session changed. Use File → Open… to select a CIF Dataset from the current Session.}
    }
    return $source
}
proc ::GX::CrystalViewer::_latticeRefresh {w {apply 0}} {
    variable lattices
    variable latticeExtra
    variable latticeSerial
    if {![dict exists $lattices $w]} return
    set state [dict get $lattices $w]
    set panel [dict get $state panel]
    if {$apply && [$panel.controls.apply instate disabled]} return
    try {
        if {$apply} {
            set cells {}
            foreach axis {a b c} {
                set extra [string trim $latticeExtra($w,$axis)]
                if {![regexp {^[0-9]+$} $extra]} {error "Extra cells along $axis must be a nonnegative whole number."}
                lappend cells [expr {1+[scan $extra %lld]}]
            }
            dict set lattices $w cells $cells
        } else {
            set cells [dict get $state cells]
        }
        set source [_latticeSource $state]
        set identity [::GX::datasetPublicationV2DictDefault $source identity {}]
        if {$identity eq {}} {
            dict set lattices $w desired {}
            $panel.status configure -text {Choose a local CIF structure to display its lattice.}
            return
        }
        if {!$apply && [lindex [dict get $state desired] 0] ne $identity} {
            $panel.status configure -text {Select Update to apply repetitions to this CIF.}
            return
        }
        set budget [dict get [::GX::native3dGraphicsPolicy] display_triangle_budget]
        set key [list $identity $cells $budget]
        dict set lattices $w desired $key
        if {$key eq [dict get $lattices $w bound]} {
            if {$apply} {_latticePresent $w $key}
            return
        }
        if {[dict exists $lattices $w cache $key]} {
            _latticePresent $w $key
            return
        }
        $panel.status configure -text "Preparing [join $cells { × }] cells…"
        # Only one decoder runs per pane. Completion revisits the latest input.
        if {[dict get $state request] ne {}} return
        set allocation [dict get $state allocation]
        if {$allocation eq {}} {
            set allocation [::GX::resourceManagementAllocate crystal_lattice [dict create kind directory lifetime viewer retention_seconds 0]]
            dict set lattices $w allocation $allocation
        }
        set output [file join [dict get $allocation path] "lattice-[incr latticeSerial].vtp"]
        set command [list [::GX::runtimeToolRequired python] -B [file join [_plugin] runtime crystal_data.py] \
            render-library-cif [dict get $source path] --out $output --cells {*}$cells --triangle-budget $budget --tcl]
        set request [::GX::scriptJobAsync $command {} [list ::GX::CrystalViewer::_latticeDecoded $w $allocation $key $output] \
            {max_bytes 32768 process_group 1 ui_lifetime 1 separate_stderr 1 label {Crystal lattice geometry}}]
        dict set lattices $w request $request
    } on error {reason} {
        $panel.status configure -text $reason
    }
}
proc ::GX::CrystalViewer::_latticeDecoded {w allocation key output reply} {
    variable lattices
    if {![dict exists $lattices $w allocation id] || [dict get $lattices $w allocation id] ne [dict get $allocation id]} {
        _latticeRelease $allocation
        return
    }
    dict set lattices $w request {}
    if {[catch {
        if {![dict get $reply ok]} {
            set diagnostics [::GX::datasetPublicationV2DictDefault $reply diagnostic_tail {}]
            if {$diagnostics ne {}} {error [lindex [split [string trim $diagnostics] "\n"] end]}
            error [dict get $reply error]
        }
        if {[dict get $reply sha256] ne [dict get [lindex $key 0] sha256]} {error {The pinned CIF bytes changed during decoding.}}
        dict set lattices $w cache $key [dict create path $output sha256 [::GX::sha256File $output] sites [dict get $reply sites] allocation_id [dict get $allocation id]]
    } reason]} {
        catch {file delete -- $output}
        if {$key eq [dict get $lattices $w desired]} {
            [dict get $lattices $w panel].status configure -text $reason
            return
        }
    }
    _latticeRefresh $w
}
proc ::GX::CrystalViewer::_latticePresent {w key} {
    variable lattices
    set state [dict get $lattices $w]
    set mesh [dict get $state cache $key]
    lassign $key identity cells budget
    if {$key ne [dict get $state bound]} {
        set viewport [dict get $state viewport]
        set binding [dict create kind managed_artifact module viewer.native_3d provider native_3d \
            allocation_id [dict get $mesh allocation_id] path [dict get $mesh path] sha256 [dict get $mesh sha256] \
            format vtp source_identity $identity layer {color_array site_color}]
        ::GX::native3DViewportBind $viewport $binding
        ::GX::native3DViewportCommand $viewport preset fit_scene
        dict set lattices $w bound $key
    }
    [dict get $state panel].status configure -text "Main view: [join $cells { × }] cells · [dict get $mesh sites] atom sites"
}
proc ::GX::CrystalViewer::_latticeRelease {allocation} {
    set id [dict get $allocation id]
    catch {::GX::resourceManagementRelease $id}
    catch {::GX::resourceManagementCleanup [list $id]}
}
proc ::GX::CrystalViewer::_latticeClose {w actual} {
    variable lattices
    variable latticeVisible
    variable latticeExtra
    if {$w ne $actual || ![dict exists $lattices $w]} return
    set state [dict get $lattices $w]
    dict unset lattices $w
    unset -nocomplain latticeVisible($w)
    foreach axis {a b c} {unset -nocomplain latticeExtra($w,$axis)}
    set request [dict get $state request]
    if {$request ne {}} {
        # The terminal callback releases the allocation after cancellation drains.
        ::GX::scriptJobRequestCancel $request closed
    } elseif {[dict get $state allocation] ne {}} {
        _latticeRelease [dict get $state allocation]
    }
}
proc ::GX::CrystalViewer::_compactDatasetDialog {w} {
    if {$::GX::currentSession eq {}} {
        $w.status configure -text {Open a Session to choose a CIF Dataset.}
        return
    }
    set session [_session]
    set ids [::GX::sessionInspectionDatasetIds $session {cif}]
    if {[llength $ids] == 0} {
        $w.status configure -text {This Session has no CIF Datasets. Import a CIF through Crystal and Electron Density Import.}
        return
    }
    if {[dict get $::GX::CrystalViewer::lattices $w bound] eq {}} {$w.status configure -text {}}
    set token [::GX::interactiveDocumentSessionToken]
    set d $w.openDataset
    catch {destroy $d}
    toplevel $d
    wm title $d {Open Crystal Dataset}
    wm transient $d $w
    ttk::label $d.label -text {CIF Dataset in the current Session}
    ttk::combobox $d.dataset -state readonly -width 48 -values $ids
    lassign [::GX::datasetInspectionParseChoice $::GX::variableDatasetChoice] mode active
    $d.dataset current [expr {$mode eq {imported} && $active in $ids ? [lsearch -exact $ids $active] : 0}]
    ttk::frame $d.actions
    ttk::button $d.actions.open -text Open -command [list ::GX::CrystalViewer::_compactDatasetCommit $w $d $token]
    ttk::button $d.actions.cancel -text Cancel -command [list destroy $d]
    ttk::label $d.status -wraplength 450 -justify left
    pack $d.label $d.dataset $d.status -anchor w -fill x -padx 10 -pady 4
    pack $d.actions.open $d.actions.cancel -side left -padx 4
    pack $d.actions -anchor e -padx 10 -pady 6
    bind $d <Return> [list $d.actions.open invoke]
    bind $d <Escape> [list destroy $d]
    focus $d.dataset
}
proc ::GX::CrystalViewer::_compactDatasetCommit {w d token} {
    if {[catch {::GX::interactiveDocumentSessionToken} current] || $current ne $token} {
        destroy $d
        $w.status configure -text {The Session changed. Choose File → Open… to select a Dataset.}
        return
    }
    set context [dict create dataset_id [$d.dataset get]]
    if {[catch {::GX::viewerOpen viewer.crystal_structure crystal_structure_inspector $context} reason]} {
        if {[winfo exists $d.status]} {$d.status configure -text $reason}
    }
}
proc ::GX::CrystalViewer::openCompact {kind {selection {}}} {
    # Library and Session CIFs use the same read-only canvas and atom table.
    set w .crystal_library_viewer
    if {$kind eq {library} && $selection eq {}} {error {Choose a CIF from a Library record.}}
    if {$selection eq {} && [winfo exists $w]} {raise $w;return $w}
    set allocation {}
    set source {}
    set label {Crystal Structure Viewer}
    set description {Crystal structure}
    try {
        if {$selection ne {}} {
            set allocation [::GX::resourceManagementAllocate crystal_structure_preview [dict create kind directory lifetime viewer retention_seconds 0]]
            set folder [dict get $allocation path]
            if {$kind eq {library}} {
                set original [file join $folder original]
                file mkdir $original
                set staged [::GX::LibraryEntryAcquisitionDispatchAPIv1::_stage $selection [dict replace $allocation path $original]]
                if {[dict get $staged content_contract] ne {structure.crystal} || [dict get $staged media_type] ne {chemical/x-cif}} {
                    error {The selected Library file is not a CIF crystal structure}
                }
                set label [::GX::datasetPublicationV2DictDefault $selection record_label {Library source}]
                set attribution "[dict get $staged library_id] / [dict get $staged entry_id]"
                set identity [dict create api_id SCIENTIFIC_LIBRARY_MANAGER_API_v1 reference $attribution \
                    sha256 [dict get $staged sha256] revision [dict get $staged revision]]
                set source [dict create path [dict get $staged source_path] identity $identity]
                set description "$label · read-only CIF\n$attribution · revision [dict get $staged revision]"
            } else {
                set session [_session]
                set token [::GX::interactiveDocumentSessionToken]
                set payload [::GX::sessionInspectionDatasetPayload $selection $session]
                if {[string tolower [dict get $payload format]] ne {cif} || [dict get $payload path] eq {}} {
                    error {Choose a readable, local CIF Dataset from the current Session.}
                }
                set label $selection
                set identity [dict create api_id SESSION_INSPECTION_API_v1 reference $selection sha256 [dict get $payload sha256]]
                set source [dict create path [dict get $payload path] identity $identity session_token $token]
                set description "$label · read-only CIF\nSession: [file tail $session]"
            }
        }
        catch {destroy $w}
        toplevel $w
        set created 1
        bind $w <Destroy> [list ::GX::CrystalViewer::_compactClosed $w %W $allocation]
        wm title $w [expr {$source eq {} ? $label : "Crystal Structure Viewer — $label"}]
        wm geometry $w 1240x740
        ttk::label $w.status -text [expr {$source eq {}
            ? {Choose File → Open… to select a CIF Dataset from the current Session.}
            : {Preparing the crystal structure…}}] -padding 10 -wraplength 1040
        ttk::panedwindow $w.panes -orient horizontal
        ttk::frame $w.panes.scene
        ttk::frame $w.panes.sites -padding 6
        set side $w.panes.sites
        ttk::label $side.metadata -text $description -wraplength 420 -justify left
        ttk::frame $side.views
        set list $side.views.list
        ttk::frame $list
        _siteTable $list.table browse
        foreach {column width} {site 65 element 65 occupancy 77 fractional 119 cartesian 153} {
            $list.table column $column -width $width -minwidth 50
        }
        ttk::scrollbar $list.vertical -orient vertical -command [list $list.table yview]
        ttk::scrollbar $list.horizontal -orient horizontal -command [list $list.table xview]
        $list.table configure -yscrollcommand [list $list.vertical set] -xscrollcommand [list $list.horizontal set]
        grid $list.table -row 0 -column 0 -sticky nsew
        grid $list.vertical -row 0 -column 1 -sticky ns
        grid $list.horizontal -row 1 -column 0 -sticky ew
        grid rowconfigure $list 0 -weight 1
        grid columnconfigure $list 0 -weight 1
        pack $side.metadata -anchor w -pady {0 6}
        grid $list -row 0 -column 0 -sticky nsew
        pack $side.views -fill both -expand 1
        set viewport [::GX::native3DViewportCreate $w.panes.scene.viewport {width 510}]
        _latticeMount $w $side.views $source $viewport
        set menu [$w cget -menu]
        menu $menu.file -tearoff 0
        $menu.file add command -label {Open…} -accelerator Ctrl+O -command [list ::GX::CrystalViewer::_compactDatasetDialog $w]
        $menu insert 0 cascade -label File -menu $menu.file
        bind $w <Control-o> [list ::GX::CrystalViewer::_compactDatasetDialog $w]
        pack $w.panes.scene.viewport -fill both -expand 1
        $w.panes add $w.panes.scene -weight 1
        $w.panes add $side -weight 1
        pack $w.status -side bottom -fill x
        pack $w.panes -fill both -expand 1
        if {$source ne {}} {
            # Decode outside the GUI event handler; the managed viewport only
            # receives the derived geometry after the source hash is checked.
            set output [file join $folder crystal.vtp]
            set cmd [list [::GX::runtimeToolRequired python] -B [file join [_plugin] runtime crystal_data.py] \
                render-library-cif [dict get $source path] --tcl --out $output]
            set log [file join $folder decoder.log]
            set channel [::open [concat [list |] $cmd [list 2>$log]] r]
            variable libraryChannel $channel
            variable libraryResult {}
            fconfigure $channel -blocking 0 -encoding utf-8
            fileevent $channel readable [list ::GX::CrystalViewer::_compactDecoded $w $viewport $allocation $source $output $log $channel]
        }
    } on error {message options} {
        if {[info exists created] && [winfo exists $w]} {
            destroy $w
        } elseif {$allocation ne {}} {
            catch {::GX::resourceManagementRelease [dict get $allocation id]}
            catch {::GX::resourceManagementCleanup [list [dict get $allocation id]]}
        }
        return -options $options $message
    }
    return $w
}
proc ::GX::CrystalViewer::_compactDecoded {w viewport allocation source output log channel} {
    variable libraryChannel
    variable libraryResult
    append libraryResult [read $channel]
    if {![eof $channel]} return
    fileevent $channel readable {}
    set libraryChannel {}
    if {[catch {
        fconfigure $channel -blocking 1
        close $channel
        set result [_decodeResult $libraryResult]
        set metadata [dict get $result metadata]
        set sites [dict get $result atoms]
        if {[dict exists $source session_token] && [dict get $source session_token] ne [::GX::interactiveDocumentSessionToken]} {
            error {The Session changed while opening the CIF. Choose File → Open… to select another Dataset.}
        }
        set identity [dict get $source identity]
        if {[dict get $metadata source_sha256] ne [dict get $identity sha256]} {error {The pinned CIF bytes changed during decoding}}
        set binding [dict create kind managed_artifact module viewer.native_3d provider native_3d \
            allocation_id [dict get $allocation id] path $output sha256 [::GX::sha256File $output] format vtp \
            source_identity $identity layer {color_array site_color}]
        ::GX::native3DViewportBind $viewport $binding
        _populateSites $w.panes.sites.views.list.table $sites
        _compactLatticeReady $w $binding [llength $sites]
        set cell [string trim [dict get $metadata cell] {[]}]
        set info $w.panes.sites.metadata
        $info configure -text "[$info cget -text]\n\n[dict get $metadata formula] · [dict get $metadata space_group]\nUnit cell (a, b, c, α, β, γ)\n$cell"
        $w.status configure -text "[llength $sites] symmetry-expanded sites · CIF SHA-256 [dict get $identity sha256]"
    } problem]} {
        if {[file isfile $log] && [file size $log] > 0} {
            set stream [::open $log r]
            set diagnostics [split [string trim [read $stream 8192]] "\n"]
            close $stream
            append problem "\n" [lindex $diagnostics end]
        }
        $w.status configure -text $problem
    }
    set libraryResult {}
}
proc ::GX::CrystalViewer::_compactLatticeReady {w binding sites} {
    variable lattices
    set state [dict get $lattices $w]
    set budget [dict get [::GX::native3dGraphicsPolicy] display_triangle_budget]
    set key [list [dict get $state input identity] {1 1 1} $budget]
    dict set lattices $w cache $key [dict merge [dict remove $binding kind module provider format source_identity layer] [dict create sites $sites]]
    dict set lattices $w bound $key
    [dict get $state panel].controls.apply state !disabled
}
proc ::GX::CrystalViewer::_compactClosed {w actual allocation} {
    if {$w ne $actual} return
    _latticeClose $w $actual
    variable libraryChannel
    variable libraryResult {}
    if {[info exists libraryChannel] && $libraryChannel ne {}} {
        fileevent $libraryChannel readable {}
        catch {close $libraryChannel}
        set libraryChannel {}
    }
    if {$allocation ne {}} {_latticeRelease $allocation}
}
proc ::GX::CrystalViewer::open {context} {
    package require Tk
    if {[dict exists $context open_context library_source]} {
        return [openCompact library [dict get $context open_context library_source]]
    }
    set source [::GX::datasetPublicationV2DictDefault [dict get $context open_context] dataset_id {}]
    if {[dict get $context provider viewer_id] eq {crystal_structure_inspector}} {
        return [openCompact session $source]
    }
    return [_openWorkspace $source]
}

proc ::GX::CrystalViewer::_openWorkspace {source {local {}}} {
    variable window; variable dataset; variable field; variable supercell; variable isovalues
    variable opacity; variable sliceAxis; variable sliceFraction; variable contourLevel
    variable work; variable message; variable atoms; variable summary; variable renderedBinding
    if {[winfo exists $window] && [::GX::viewerGuiDesignGuard $window]} {
        if {$source ne {}} {openDataset $source}
        raise $window
        return $window
    }
    if {[winfo exists $window]} {destroy $window}
    _catalog
    set saved {}
    set dataset {};set field {};set supercell 1;set isovalues 0.05;set opacity 0.48
    set sliceAxis z;set sliceFraction 0.5;set contourLevel 0.05
    set atoms {};set summary {};set renderedBinding {}
    set message {Select a library entry or open a CIF or Gaussian CUBE file.}
    set work [dict create mode sources active {} fit 0 pending {} cache {} local $local viewport {} importing {} structure_format {}]
    if {$::GX::currentSession ne {}} {
        set saved [loadState]
        foreach key {dataset field supercell isovalues opacity sliceAxis sliceFraction contourLevel} {
            if {[dict exists $saved $key] && [dict get $saved $key] ne {}} {set $key [dict get $saved $key]}
        }
    }
    set design [::GX::viewerGuiDesignRead [file join [_plugin] gui crystal_workspace.gxtxt-viewer]]
    set handlers {}
    foreach action [dict keys [dict get $design handlers]] {
        dict set handlers $action [dict create command ::GX::CrystalViewer::_workspaceAction enabled ::GX::CrystalViewer::_workspaceActionEnabled]
    }
    set slots [::GX::viewerGuiDesignCompose $design $window viewer.crystal_structure crystal_structure runtime $handlers]
    set viewport [dict get $::GX::ViewerGui::instances $window native3d structure_3d]
    dict set work viewport $viewport
    foreach event {ready error} {::GX::native3DViewportSubscribe $viewport $event ::GX::CrystalViewer::_workspaceNativeEvent}
    bind $window <Destroy> +[list ::GX::CrystalViewer::_workspaceClosed $window %W]
    trace add variable ::GX::currentSession {write unset} ::GX::CrystalViewer::_workspaceSessionChanged
    set workspace [dict get $slots canvas].sources
    _workspaceMode sources
    ttk::panedwindow $window.panes -orient horizontal
    ttk::frame $window.left -padding 10
    ttk::frame $window.right -padding 10
    $window.panes add $window.left -weight 2
    $window.panes add $window.right -weight 3
    ttk::label $window.status -textvariable ::GX::CrystalViewer::message -anchor w -padding 8 -wraplength 725
    pack $window.status -in $workspace -side bottom -fill x
    pack $window.panes -in $workspace -fill both -expand 1
    ttk::label $window.left.libraryTitle -text {Installed example library} -font {TkDefaultFont 11 bold}
    ttk::label $window.left.searchLabel -text {Search by name, COD ID or source type}
    ttk::entry $window.left.search -textvariable ::GX::CrystalViewer::librarySearch
    ttk::frame $window.left.libraryBox
    ttk::treeview $window.left.libraryBox.list -columns {type title rights} -show headings -height 6 -selectmode browse \
        -yscrollcommand [list $window.left.libraryBox.scroll set]
    ttk::scrollbar $window.left.libraryBox.scroll -orient vertical -command [list $window.left.libraryBox.list yview]
    foreach {key title width} {type Type 65 title Structure 210 rights Rights 80} {
        $window.left.libraryBox.list heading $key -text $title
        $window.left.libraryBox.list column $key -width $width
    }
    pack $window.left.libraryBox.scroll -side right -fill y
    pack $window.left.libraryBox.list -side left -fill both -expand 1
    _filterLibrary
    ttk::label $window.left.sourceLabel -text {Structure source}
    ttk::combobox $window.left.source -textvariable ::GX::CrystalViewer::dataset -state readonly -width 42
    ttk::label $window.left.fieldLabel -text {Electron-density source (CUBE)}
    ttk::combobox $window.left.field -textvariable ::GX::CrystalViewer::field -state readonly -width 42
    ttk::label $window.left.isoLabel -text {Isovalues (semicolon-separated; signed values allowed)}
    ttk::entry $window.left.iso -textvariable ::GX::CrystalViewer::isovalues
    ttk::label $window.left.opacityLabel -text {Density opacity}
    ttk::scale $window.left.opacity -from 0.05 -to 1.0 -variable ::GX::CrystalViewer::opacity
    ttk::label $window.left.sliceLabel -text {Slice plane and relative position}
    ttk::combobox $window.left.axis -textvariable ::GX::CrystalViewer::sliceAxis -values {x y z} -state readonly -width 5
    ttk::scale $window.left.fraction -from 0.02 -to 0.98 -variable ::GX::CrystalViewer::sliceFraction
    ttk::label $window.left.contourLabel -text {Contour value on slice}
    ttk::entry $window.left.contour -textvariable ::GX::CrystalViewer::contourLevel
    foreach widget {libraryTitle} {pack $window.left.$widget -anchor w -pady {0 6}}
    pack $window.left.searchLabel -anchor w -pady {0 2}
    pack $window.left.search -fill x -pady {0 4}
    pack $window.left.libraryBox -fill both -expand 1
    pack $window.left.sourceLabel -anchor w -pady {7 2}
    pack $window.left.source -fill x
    pack $window.left.fieldLabel -anchor w -pady {7 2}
    pack $window.left.field -fill x
    pack $window.left.isoLabel $window.left.iso \
        $window.left.opacityLabel $window.left.opacity $window.left.sliceLabel \
        $window.left.axis $window.left.fraction $window.left.contourLabel \
        $window.left.contour -anchor w -fill x -pady 2
    ttk::label $window.right.siteTitle -text {Symmetry-expanded sites and measurements} -font {TkDefaultFont 11 bold}
    ttk::label $window.right.siteHint -text {Select one site to inspect, or 2–4 sites to measure distance, angle or dihedral.}
    ttk::frame $window.right.views
    set box $window.right.views.siteBox
    ttk::frame $box
    _siteTable $box.sites
    ttk::scrollbar $box.scroll -orient vertical -command [list $box.sites yview]
    $box.sites configure -yscrollcommand [list $box.scroll set]
    pack $box.scroll -side right -fill y
    pack $box.sites -fill both -expand 1
    grid $box -row 0 -column 0 -sticky nsew
    ttk::label $window.right.detailTitle -text {Source and scientific metadata} -font {TkDefaultFont 10 bold}
    ttk::frame $window.right.detailBox
    text $window.right.detailBox.details -height 9 -wrap word -font TkDefaultFont \
        -relief solid -borderwidth 1 -background white -yscrollcommand [list $window.right.detailBox.scroll set]
    ttk::scrollbar $window.right.detailBox.scroll -orient vertical -command [list $window.right.detailBox.details yview]
    pack $window.right.detailBox.scroll -side right -fill y
    pack $window.right.detailBox.details -side left -fill both -expand 1
    set repetition $window.right.views.lattice
    ttk::frame $repetition -padding {0 6 0 0}
    ttk::label $repetition.label -text {Extra cells}
    pack $repetition.label -side left -padx {0 8}
    variable latticeExtra
    foreach axis {a b c} {
        set stored [::GX::datasetPublicationV2DictDefault $saved lattice_$axis {}]
        if {![regexp {^[0-9]+$} $stored]} {set stored [expr {$supercell in {1 2 3} ? $supercell-1 : 0}]}
        set latticeExtra($window,$axis) $stored
        ttk::label $repetition.label$axis -text $axis
        ttk::entry $repetition.$axis -width 4 -textvariable [namespace current]::latticeExtra($window,$axis)
        pack $repetition.label$axis $repetition.$axis -side left -padx {0 5}
        bind $repetition.$axis <Return> [list ::GX::viewerGuiDesignAction $window open_structure]
    }
    ttk::button $repetition.done -text Done -command [list grid remove $repetition]
    pack $repetition.done -side right
    grid rowconfigure $window.right.views 0 -weight 1
    grid columnconfigure $window.right.views 0 -weight 1
    pack $window.right.siteTitle $window.right.siteHint -anchor w -pady 3
    pack $window.right.detailBox -side bottom -fill both -pady 3
    pack $window.right.detailTitle -side bottom -anchor w -pady {4 2}
    pack $window.right.views -fill both -expand 1
    bind $window.left.source <<ComboboxSelected>> {::GX::CrystalViewer::_guard {::GX::CrystalViewer::_selectStructure $::GX::CrystalViewer::dataset}}
    bind $window.left.field <<ComboboxSelected>> {::GX::CrystalViewer::_guard ::GX::CrystalViewer::_sourceSelectionChanged}
    bind $box.sites <<TreeviewSelect>> {::GX::CrystalViewer::_selection}
    bind $window.left.libraryBox.list <<TreeviewSelect>> {::GX::CrystalViewer::_guard ::GX::CrystalViewer::_selectLibrary}
    bind $window.left.search <KeyRelease> {::GX::CrystalViewer::_filterLibrary}
    if {$source ne {}} {openDataset $source} else {_refresh}
    return $window
}
proc ::GX::CrystalViewer::viewerDispatch {action scene} {
    if {$action ni {open rerender}} {error "Crystal viewer action must be open or rerender"}
    return [open $scene]
}
::GX::viewerBackendRegister crystal_chemistry_tk ::GX::CrystalViewer::viewerDispatch
