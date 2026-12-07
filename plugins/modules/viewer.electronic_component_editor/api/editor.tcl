# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::ComponentEditor {
    variable serial 0
    variable root [file dirname [file dirname [info script]]]
}
proc ::GX::ComponentEditor::open {operation scene} {
    variable serial
    variable root
    set context [::GX::LibraryBrowser::literalValue $scene open_context]
    set window .gxComponentEditor[incr serial]
    set id electronic_component_editor
    set design [::GX::viewerGuiDesignRead [file join $root source design.gxtxt-viewer]]
    ::GX::viewerGuiDesignCompose $design $window viewer.$id $id runtime
    set icon [::GX::viewerCatalogIcon [dict get $scene provider]]
    if {$icon ne {}} {wm iconphoto $window $icon}
    set widgets [dict get $::GX::ViewerGui::instances $window widgets]
    set form [dict get $widgets component_form]
    set bar [dict get $widgets library_controls]
    set status [dict get $widgets editor_status]
    set w $form.editor
    ttk::frame $w
    pack $w -fill both -expand 1
    set domain [::GX::ScientificLibraryManagerAPIv1::describeScope {{"scope":{}}}]
    set state [::GX::LibraryBrowser::controllerState $window component_editor [dict create manual $form] \
        [list $status configure -text] $domain]
    dict set state pages manual $w
    dict set ::GX::LibraryBrowser::states $w $state
    bind $window <Destroy> +[list ::GX::LibraryBrowser::closed $w %W]
    wm protocol $window WM_DELETE_WINDOW [list ::GX::ComponentEditor::close $w $window]
    try {
        ::GX::LibraryBrowser::buildManual $w
        set p [::GX::LibraryBrowser::manualRoot $w]
        pack forget $p.suggestions
        grid remove $p.identity.typeLabel $p.identity.type
        $p.names.labelLabel configure -text {Component name}
        $p.names.entryLabel configure -text {Library entry ID}
        ttk::label $bar.label -text {Find a Library component}
        ttk::entry $bar.query -width 18
        ttk::button $bar.search -text Search -command [list ::GX::ComponentEditor::search $w $bar]
        ttk::combobox $bar.results -state readonly -width 34
        ttk::button $bar.load -text {Edit selected} -command [list ::GX::ComponentEditor::select $w $bar]
        ttk::button $bar.new -text {New component} -command [list ::GX::ComponentEditor::new $w $bar]
        pack $bar.label $bar.query $bar.search $bar.results $bar.load $bar.new -side left -padx 3 -pady 4
        ::GX::LibraryBrowser::flow $bar
        bind $bar.query <Return> [list ::GX::ComponentEditor::search $w $bar]
        bind $bar.results <Return> [list ::GX::ComponentEditor::select $w $bar]
        foreach {name text field} {pads {Footprint pads…} footprint pins {Terminals…} terminals
            models {Simulation models…} simulation_models files {Attachments…} files} {
            ttk::button $p.shortcuts.$name -text $text -command [list ::GX::ComponentEditor::section $w $field]
            pack $p.shortcuts.$name -side left -padx 3
        }
        initialize $w
        if {[dict exists $context dataset_reference]} {
            loadDataset $w [dict get $context dataset_reference]
        } elseif {[dict exists $context library_reference]} {
            load $w [dict get $context library_reference]
        } elseif {[dict exists $context assembly_draft]} {
            set draft [dict get $context assembly_draft]
            set fields [dict create description [dict get $draft description]]
            set variant [::GX::LibraryBrowser::literalValue $draft parameter_variant]
            if {$variant ne {}} {dict set fields variant $variant}
            ::GX::LibraryBrowser::fillManual $w [dict create record_type electronics.component \
                label [dict get $draft label] fields $fields provenance [dict create source_id manual]] {}
            ::GX::LibraryBrowser::status $w {New component draft from the selected PCB placement}
        }
    } on error {message options} {
        catch {destroy $window}
        return -options $options $message
    }
    return $window
}
proc ::GX::ComponentEditor::section {w key} {
    set p [::GX::LibraryBrowser::manualRoot $w]
    if {$key eq {files}} {
        set widget $p.files
    } else {
        set widget [dict get $::GX::LibraryBrowser::states $w manual_controls $key]
    }
    update idletasks
    ::GX::uiFieldScrollSee $w.viewport $p $widget
}
proc ::GX::ComponentEditor::initialize {w} {
    set p [::GX::LibraryBrowser::manualRoot $w]
    $p.names.library delete 0 end
    $p.names.entry delete 0 end
    $p.identity.source delete 0 end
    $p.identity.source insert 0 manual
    mode $w new
    dict set ::GX::LibraryBrowser::states $w draft_baseline [::GX::LibraryBrowser::draftSnapshot $w]
    ::GX::LibraryBrowser::status $w {New electronic component}
}
proc ::GX::ComponentEditor::unlockIdentity {w} {
    set p [::GX::LibraryBrowser::manualRoot $w]
    foreach field {identity.source names.library names.entry} {$p.$field configure -state normal}
}
proc ::GX::ComponentEditor::mode {w source} {
    set p [::GX::LibraryBrowser::manualRoot $w]
    if {$source eq {library}} {
        grid $p.names.libraryLabel $p.names.library $p.names.entryLabel $p.names.entry
        $p.names.library configure -state readonly
        $p.names.entry configure -state readonly
    } else {
        grid remove $p.names.libraryLabel $p.names.library $p.names.entryLabel $p.names.entry
    }
    if {$source eq {new}} {
        if {[winfo exists $w.actions.copy]} {destroy $w.actions.copy}
    } else {
        if {![winfo exists $w.actions.copy]} {
            ttk::button $w.actions.copy -command [list ::GX::ComponentEditor::chooseLibrary $w]
        }
        $w.actions.copy configure -text [expr {$source eq {dataset} ? {Add to Library…} : {Save as New Component…}}]
    }
    $w.actions.save state !disabled
    if {$source eq {dataset}} {
        $w.actions.save configure -text {Update Dataset} -command [list ::GX::ComponentEditor::updateDataset $w]
        set id [dict get $::GX::LibraryBrowser::states $w dataset reference dataset_id]
        $w.actions.preview configure -text {Preview saved Dataset} -command [list ::GX::datasetInspectionPreviewFromVariables $id]
        $w.actions.cancel configure -command [list ::GX::ComponentEditor::discardDatasetDraft $w]
        $p.identity.source configure -state readonly
    } else {
        if {$source eq {library}} {
            $w.actions.save configure -text {Update Library Record} -command [list ::GX::ComponentEditor::updateLibrary $w]
            $w.actions.cancel configure -command [list ::GX::ComponentEditor::discardLibraryDraft $w]
        } else {
            $w.actions.save configure -text {Save to Library…} -command [list ::GX::ComponentEditor::chooseLibrary $w]
            $w.actions.cancel configure -command [list ::GX::LibraryBrowser::manualCancel $w]
        }
        $w.actions.preview configure -text {Preview typed record} -command [list ::GX::LibraryBrowser::manualPreview $w]
        dict unset ::GX::LibraryBrowser::states $w dataset
    }
    if {[winfo exists $w.actions.copy]} {raise $w.actions.cancel $w.actions.copy}
    ::GX::LibraryBrowser::flow $w.actions
}
proc ::GX::ComponentEditor::new {w bar} {
    if {[::GX::LibraryBrowser::canClose $w {Discard the unsaved draft and create a new component?}]} {
        $bar.results set {}
        unlockIdentity $w
        ::GX::LibraryBrowser::manualCancel $w
        initialize $w
        $w.viewport yview moveto 0
    }
}
proc ::GX::ComponentEditor::search {w bar} {
    ::GX::LibraryBrowser::run $w {
        set query [::GX::LibraryBrowser::str [$bar.query get]]
        set result [::GX::LibraryBrowser::domain $w search [format {{"query":%s,"record_type":"electronics.component","limit":100}} $query]]
        set rows [dict get $result records]
        dict set ::GX::LibraryBrowser::states $w editor_results $rows
        set choices {};set counts {}
        foreach row $rows {dict incr counts [dict get $row label]}
        foreach row $rows {
            set label [dict get $row label]
            if {[dict get $counts $label]>1} {append label " · [dict get $row library_id] / [dict get $row entry_id]"}
            lappend choices $label
        }
        $bar.results configure -values $choices
        if {[llength $choices]} {$bar.results current 0} else {$bar.results set {}}
        ::GX::LibraryBrowser::status $w "Showing [llength $rows] of [dict get $result total] matching components"
    }
}
proc ::GX::ComponentEditor::select {w bar} {
    ::GX::LibraryBrowser::run $w {
        set index [$bar.results current]
        if {$index<0} {error {Search Scientific Libraries and choose a component.}}
        load $w [lindex [dict get $::GX::LibraryBrowser::states $w editor_results] $index]
    }
}
proc ::GX::ComponentEditor::load {w reference} {
    if {![::GX::LibraryBrowser::canClose $w {Discard the unsaved draft and edit this Library record?}]} {return}
    set entry [::GX::LibraryBrowser::domain $w detail \
        [format {{"reference":%s}} [::GX::LibraryBrowser::object [dict remove $reference label]]]]
    if {[dict get $entry record_type] ne {electronics.component}} {error {Choose an electronic component}}
    adoptLibrary $w $reference $entry
    ::GX::LibraryBrowser::status $w "Editing [dict get $entry label] · [dict get $reference library_id] · revision [dict get $entry revision]"
}
proc ::GX::ComponentEditor::adoptLibrary {w reference entry} {
    unlockIdentity $w
    dict set ::GX::LibraryBrowser::states $w selected_reference [dict remove $reference label]
    ::GX::LibraryBrowser::fillManual $w $entry [dict remove $reference label]
    mode $w library
}
proc ::GX::ComponentEditor::updateLibrary {w} {
    ::GX::LibraryBrowser::run $w {
        set reference [dict get $::GX::LibraryBrowser::states $w previous]
        if {$reference eq {}} {error {Open a saved Library record before updating it}}
        set saved [::GX::LibraryBrowser::manualCommit $w [::GX::LibraryBrowser::manualParameters $w 1] [dict get $reference library_id] {}]
        if {$saved eq {}} {return}
        set entry [dict get $saved entry]
        adoptLibrary $w [dict get $saved reference] $entry
        ::GX::LibraryBrowser::status $w "Updated [dict get $entry label] · [dict get $reference library_id] · revision [dict get $entry revision]"
    }
}
proc ::GX::ComponentEditor::discardLibraryDraft {w} {
    ::GX::LibraryBrowser::run $w {
        set reference [dict get $::GX::LibraryBrowser::states $w previous]
        load $w [dict remove $reference revision content_sha256]
    }
}
proc ::GX::ComponentEditor::chooseLibrary {w} {
    ::GX::LibraryBrowser::run $w {
        set form [::GX::LibraryBrowser::manualParameters $w 1]
        set state [dict get $::GX::LibraryBrowser::states $w]
        set intent [dict create form $form previous [dict get $state previous] dataset [::GX::LibraryBrowser::literalValue $state dataset]]
        set owner [dict get $state owner]
        set name [[::GX::LibraryBrowser::manualRoot $w].names.label get]
        set choices {}
        foreach library [::GX::ScientificLibraryManagerAPIv1::listRegisteredLibraries] {
            if {[dict get $library state] ne {installed} || [dict get $library mode] ne {managed}} continue
            set type [dict get $library library_type]
            set componentType [dict get $state manual_controls component_kind]
            if {$type ne {electronics.components} && ($type ne {electronics.heatsinks} || [$componentType get] ne {heatsink})} continue
            set id [dict get $library library_id]
            set title [dict get $library display_name]
            set label [expr {$title eq $id ? $id : "$title ($id)"}]
            dict set choices $label $id
        }
        if {![dict size $choices]} {
            newLibraryForm $w $intent $name
            return
        }
        set preferred [::GX::LibraryBrowser::literalValue [dict get $intent previous] library_id]
        set labels [lsort -dictionary [dict keys $choices]]
        set selected [lindex $labels 0]
        dict for {label id} $choices {if {$id eq $preferred} {set selected $label;break}}
        lappend labels {Create a new library…}
        set fields [dict create destination [dict create type choice label {Electronic Components Library} values $labels] \
            component_name {type string label {Component name} required 1}]
        set dialog $owner.libraryDestination
        ::GX::uiFieldFormCreate $dialog {Save Component to Library} $fields \
            [dict create destination $selected component_name $name] [list ::GX::ComponentEditor::chooseLibraryCommit $w $intent $choices $dialog] $owner
        $dialog.actions.apply configure -text {Save Component}
        wm geometry $dialog 500x255
    }
}
proc ::GX::ComponentEditor::chooseLibraryCommit {w intent choices dialog values} {
    set destination [dict get $values destination]
    if {$destination eq {Create a new library…}} {
        newLibraryForm $w $intent [dict get $values component_name]
        destroy $dialog
    } else {
        saveCopy $w $intent $dialog [dict get $values component_name] [dict get $choices $destination] {}
    }
}
proc ::GX::ComponentEditor::newLibraryForm {w intent name} {
    set owner [dict get $::GX::LibraryBrowser::states $w owner]
    set dialog $owner.newLibrary
    set fields [dict create display_name {type string label {New Library name} required 1} \
        component_name {type string label {Component name} required 1}]
    ::GX::uiFieldFormCreate $dialog {Create Electronic Components Library} $fields \
        [dict create component_name $name] [list ::GX::ComponentEditor::newLibraryCommit $w $intent $dialog] $owner
    $dialog.actions.apply configure -text {Create Library and Save}
    wm geometry $dialog 500x255
}
proc ::GX::ComponentEditor::newLibraryCommit {w intent dialog values} {
    saveCopy $w $intent $dialog [dict get $values component_name] {} [dict get $values display_name]
}
proc ::GX::ComponentEditor::saveCopy {w intent dialog name library displayName} {
    ::GX::LibraryBrowser::guard $w
    set state [dict get $::GX::LibraryBrowser::states $w]
    set dataset [dict get $intent dataset]
    set previous [dict get $intent previous]
    if {$previous ne [dict get $state previous] || $dataset ne [::GX::LibraryBrowser::literalValue $state dataset] ||
        [dict get $intent form] ne [::GX::LibraryBrowser::manualParameters $w 1]} {
        error {The draft changed. Reopen the Library destination chooser.}
    }
    set str ::GX::LibraryBrowser::str
    set json [format {"form":{%s},"component_name":%s,"library_id":%s,"display_name":%s} \
        [dict get $intent form] [$str $name] [$str $library] [$str $displayName]]
    if {$dataset ne {}} {
        set reference [dict get $dataset reference]
        set id [dict get $reference dataset_id]
        set session [dict get $reference session_id]
        if {$session ne [::GX::sessionInspectionCurrentSession] ||
            [dict get $dataset token] ne [::GX::datasetRevisionToken $id $session]} {
            error {The Dataset changed since the editor opened. Reopen it before adding it to a Library.}
        }
        append json [format {,"dataset":{"path":%s,"sha256":%s}} [$str [dict get $dataset source]] [$str [dict get $reference revision]]]
    } elseif {$previous ne {}} {
        append json [format {,"source_reference":%s} [::GX::LibraryBrowser::object $previous]]
    }
    set result [::GX::LibraryBrowser::domain $w component_library_copy \{$json\}]
    set library [dict get $result library_id]
    set id [dict get $result primary_entry_id]
    set message "Saved $name as a new component in $library."
    destroy $dialog
    if {$dataset eq {}} {
        set reference [dict create library_id $library entry_id $id]
        set entry [::GX::LibraryBrowser::domain $w detail [format {{"reference":%s}} [::GX::LibraryBrowser::object $reference]]]
        adoptLibrary $w $reference $entry
    }
    if {[llength [dict get $result unavailable_resources]]} {
        append message " Unavailable files: [join [dict get $result unavailable_resources] {, }]."
    }
    ::GX::LibraryBrowser::status $w $message
}
proc ::GX::ComponentEditor::loadDataset {w reference} {
    set reference [::GX::_datasetViewerReferenceValidate $reference]
    if {[dict get $reference contract] ni {electronics.component.record electronics.heatsink}} {error {Choose an electronic component Dataset}}
    set id [dict get $reference dataset_id]
    set session [dict get $reference session_id]
    set token [::GX::datasetRevisionToken $id $session]
    set payload [::GX::sessionInspectionDatasetPayload $id]
    set digest [dict get $reference revision]
    if {[dict get $payload sha256] ne $digest} {error {The component Dataset changed while opening}}
    set source [dict get $payload path]
    set entry [::GX::LibraryBrowser::domain $w component_dataset_edit \
        [format {{"path":%s,"sha256":%s}} [::GX::LibraryBrowser::str $source] [::GX::LibraryBrowser::str $digest]]]
    unlockIdentity $w
    ::GX::LibraryBrowser::fillManual $w $entry {}
    dict set ::GX::LibraryBrowser::states $w dataset [dict create reference $reference token $token source $source]
    mode $w dataset
    set info [::GX::datasetViewerDescribe $id]
    if {[dict get $info read_only]} {
        $w.actions.save state disabled
        ::GX::LibraryBrowser::status $w "Dataset $id is read-only."
    } else {
        $w.actions.save state !disabled
        ::GX::LibraryBrowser::status $w "Editing Session Dataset $id. Update Dataset keeps the same ID."
    }
}
proc ::GX::ComponentEditor::discardDatasetDraft {w} {
    ::GX::LibraryBrowser::run $w {
        if {[::GX::LibraryBrowser::canClose $w {Discard the unsaved Dataset edits?}]} {
            set id [dict get $::GX::LibraryBrowser::states $w dataset reference dataset_id]
            loadDataset $w [::GX::datasetViewerReference $id]
        }
    }
}
proc ::GX::ComponentEditor::updateDataset {w} {
    ::GX::LibraryBrowser::run $w {
        set state [dict get $::GX::LibraryBrowser::states $w dataset]
        set reference [dict get $state reference]
        set id [dict get $reference dataset_id]
        set session [dict get $reference session_id]
        set token [dict get $state token]
        if {$session ne [::GX::sessionInspectionCurrentSession] || $token ne [::GX::datasetRevisionToken $id $session]} {
            error {The Dataset changed since the editor opened. Reopen it before updating.}
        }
        # Stage a reviewed component, then let the existing Acquisition
        # transaction retain the target ID and archive the previous source.
        set allocation [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime operation session $session retention_seconds 0]]
        try {
            set form [::GX::LibraryBrowser::manualParameters $w 1]
            set request [format {{"path":%s,"sha256":%s,"form":{%s},"output_dir":%s}} \
                [::GX::LibraryBrowser::str [dict get $state source]] [::GX::LibraryBrowser::str [dict get $reference revision]] \
                $form [::GX::LibraryBrowser::str [dict get $allocation path]]]
            set result [::GX::LibraryBrowser::domain $w component_dataset_edit $request]
            set stagingId "component-update-[pid]-[clock clicks]"
            set options [dict create handler_options [dict create target_dataset $id target_revision $token]]
            set ids [::GX::acquisitionHandlerImportSourceToSession acq.electronics_component $session \
                [dict get $result source_path] $stagingId [dict get $reference contract] {} $options]
            if {$ids ne [list $id]} {error {Acquisition returned an unexpected Dataset identity}}
        } finally {
            ::GX::resourceManagementRelease [dict get $allocation id]
            ::GX::resourceManagementCleanup [list [dict get $allocation id]]
        }
        loadDataset $w [::GX::datasetViewerReference $id]
        ::GX::datasetBrowserRefresh
        ::GX::LibraryBrowser::status $w "Updated Session Dataset $id."
    }
}
proc ::GX::ComponentEditor::close {w window} {
    if {[::GX::LibraryBrowser::canClose $w]} {destroy $window}
}
::GX::viewerBackendRegister electronic_component_editor ::GX::ComponentEditor::open
