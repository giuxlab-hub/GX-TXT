# SPDX-License-Identifier: GPL-3.0-only

proc ::GX::configurationPackageLibrariesBuild {parent row {kind package}} {
    set base ${kind}Libraries
    set panel $parent.$base
    set title [dict get {package {3D Packages} perfboard Perfboards heatsink Heatsinks mechanical {Mechanical Components}} $kind]
    if {$row eq {}} {
        ttk::frame $panel -padding 8
    } else {
        ttk::labelframe $panel -text $title -padding 8
        grid $panel -row $row -column 0 -columnspan 2 -sticky nsew -padx 8 -pady 7
        grid rowconfigure $parent $row -weight 1
    }
    grid rowconfigure $panel 2 -weight 1
    grid columnconfigure $panel 0 -weight 1
    ttk::frame $panel.builtins
    if {$kind eq {perfboard}} {
        ttk::label $panel.builtins.info -text {Browse bare boards and save a board Dataset in the current Session.}
        ttk::button $panel.builtins.open -text {Browse bare boards…} \
            -command [list ::GX::configurationEngineeringLibraryBrowse $panel gxtxt-perfboards]
    } elseif {$kind eq {heatsink}} {
        ttk::label $panel.builtins.info -text {Browse thermal components and import them into the current Session as Heatsink Datasets.}
        ttk::button $panel.builtins.open -text {Browse heatsinks…} \
            -command [list ::GX::configurationEngineeringLibraryBrowse $panel gxtxt-heatsinks]
    } elseif {$kind eq {mechanical}} {
        ttk::label $panel.builtins.info -text {Browse Cable Supports in Scientific Libraries or manage mechanical component ZIP libraries.}
        ttk::button $panel.builtins.open -text {Browse Cable Supports…} \
            -command [list ::GX::configurationEngineeringLibraryBrowse $panel gxtxt-cable-supports]
    } else {
        ttk::label $panel.builtins.info -text {Built-in and installed packages are available in the Component Editor.}
        ttk::button $panel.builtins.open -text {Browse 3D packages…} \
            -command [list ::GX::configurationPackageLibrariesBrowse $panel]
    }
    pack $panel.builtins.open -side right
    pack $panel.builtins.info -side left -fill x -expand 1 -padx {0 8}
    bind $panel.builtins <Configure> [list apply {{panel width} {
        $panel.builtins.info configure -wraplength [expr {max(100, $width - [winfo reqwidth $panel.builtins.open] - 8)}]
    }} $panel %w]
    grid $panel.builtins -row 0 -column 0 -sticky ew
    set collectionTitle [dict get {package {Optional package libraries} perfboard {Installed perfboard libraries} heatsink {Installed heatsink libraries} mechanical {Installed mechanical libraries}} $kind]
    ttk::label $panel.optional -text $collectionTitle
    grid $panel.optional -row 1 -column 0 -sticky w -pady {10 4}
    set tree [::GX::LibraryBrowser::table $panel.list {library library_id version definitions}]
    $tree heading definitions -text [dict get {package Packages perfboard Boards heatsink Heatsinks mechanical Components} $kind]
    $tree configure -selectmode browse -height 5
    $tree heading library_id -text {Library ID}
    foreach event {<Map> <Configure>} {
        bind $tree $event [list ::GX::uiFieldInspectionColumnsSchedule $tree {fill library}]
    }
    grid $panel.list -row 2 -column 0 -sticky nsew
    ttk::frame $panel.actions
    foreach {action title} {install {Import…} update {Update…} remove Remove} {
        ttk::button $panel.actions.$action -text $title -state disabled \
            -command [list ::GX::configurationPackageLibrariesApply $panel $action]
        pack $panel.actions.$action -side left -padx {0 6}
    }
    if {$kind in {heatsink perfboard mechanical}} {
        ttk::button $panel.actions.builtins -text {Install included catalog} -state disabled \
            -command [list ::GX::configurationPackageLibrariesApply $panel builtins]
        pack $panel.actions.builtins -side right
    }
    grid $panel.actions -row 3 -column 0 -sticky ew -pady {8 4}
    ttk::label $panel.status -justify left -wraplength 580
    grid $panel.status -row 4 -column 0 -sticky ew
    bind $tree <<TreeviewSelect>> [list ::GX::configurationPackageLibrariesSelection $panel]
    bind $panel <Map> [list ::GX::configurationPackageLibrariesRefresh $panel]
    return $panel
}

proc ::GX::configurationPackageLibrariesRequest {fields {panel {}}} {
    set op [configurationPackageLibrariesKind $panel]_library
    return [::GX::ScientificLibraryManagerAPIv1::domainRequest $op [::GX::LibraryBrowser::object $fields]]
}

proc ::GX::configurationPackageLibrariesKind {panel} {
    switch -glob -- $panel {
        *.perfboardLibraries {return perfboard}
        *.heatsinkLibraries {return heatsink}
        *.mechanicalLibraries {return mechanical}
        default {return package}
    }
}
proc ::GX::configurationPackageLibrariesKindLabel {panel} {
    return [dict get {perfboard Perfboard heatsink Heatsink mechanical {Mechanical Component} package {3D Package}} [configurationPackageLibrariesKind $panel]]
}
proc ::GX::configurationEngineeringLibraryBrowse {panel library} {
    if {[catch {::GX::viewerOpen viewer.scientific_library_workspace scientific_library_workspace} window]} {
        $panel.status configure -text $window
        return
    }
    after idle [list ::GX::configurationEngineeringLibraryBrowseReady $panel $window $library [expr {[clock milliseconds]+30000}]]
}
proc ::GX::configurationEngineeringLibraryBrowseReady {panel window library until} {
    if {![winfo exists $window] || ![winfo exists $panel]} return
    set group scientific_libraries
    if {![dict exists $::GX::ViewerGui::instances $window library_browsers $group controller]} {
        if {[clock milliseconds]<$until} {
            after 80 [list ::GX::configurationEngineeringLibraryBrowseReady $panel $window $library $until]
        } else {$panel.status configure -text {Scientific Libraries did not finish opening.}}
        return
    }
    set controller [dict get $::GX::ViewerGui::instances $window library_browsers $group controller]
    if {[catch {
        ::GX::viewerGuiDesignLibraryPage $window $group records
        ::GX::LibraryBrowser::showRecordLibrary $controller $library
        configurationPackageLibrariesRefresh $panel
    } message]} {$panel.status configure -text $message}
}

proc ::GX::configurationPackageLibrariesBrowse {panel} {
    if {[catch {::GX::viewerOpen viewer.package_catalog package_catalog} message]} {
        $panel.status configure -text $message
    }
}

proc ::GX::configurationPackageLibrariesSelection {panel} {
    set ready [expr {[$panel.actions.install instate !disabled] && [llength [$panel.list.tree selection]] == 1}]
    foreach action {update remove} {
        $panel.actions.$action state [expr {$ready ? {!disabled} : {disabled}}]
    }
}

proc ::GX::configurationPackageLibrariesRefresh {panel {message {}} {selected {}}} {
    set tree $panel.list.tree
    if {$selected eq {}} {set selected [lindex [$tree selection] 0]}
    $tree delete [$tree children {}]
    $panel.actions.install state disabled
    if {[winfo exists $panel.actions.builtins]} {$panel.actions.builtins state disabled}
    if {[catch {configurationPackageLibrariesRequest {action list} $panel} result]} {
        set message $result
    } else {
        foreach record [lsort -dictionary -index 0 [lmap item [dict get $result libraries] {
            list [dict get $item display_name] $item
        }]] {
            lassign $record name item
            set id [dict get $item library_id]
            $tree insert {} end -id $id -values [list $name $id [dict get $item version] [dict get $item entry_count]]
        }
        if {[dict get $result available]} {
            $panel.actions.install state !disabled
            set included [dict get {package {} perfboard gxtxt-perfboards heatsink gxtxt-heatsinks mechanical gxtxt-cable-supports} [configurationPackageLibrariesKind $panel]]
            if {[winfo exists $panel.actions.builtins] && ![$tree exists $included]} {
                $panel.actions.builtins state !disabled
            }
            if {$message eq {} && [$tree children {}] eq {}} {
                set message [expr {$included ne {} ?
                    {Install the included catalog or import a library ZIP.} :
                    {No optional libraries are installed.}}]
            }
        } else {
            set provider [configurationPackageLibrariesKindLabel $panel]
            set message "Enable the $provider Library Provider in Configuration → Modules."
        }
    }
    if {$selected ne {} && [$tree exists $selected]} {
        $tree selection set $selected
        $tree see $selected
    }
    configurationPackageLibrariesSelection $panel
    uiFieldInspectionColumnsFit $tree {fill library}
    $panel.status configure -text $message
}

proc ::GX::configurationPackageLibrariesApply {panel action} {
    set fields [dict create action $action]
    set kind [configurationPackageLibrariesKindLabel $panel]
    set parent [winfo toplevel $panel]
    if {$action ni {install builtins}} {
        set tree $panel.list.tree
        set id [lindex [$tree selection] 0]
        if {$id eq {}} return
        dict set fields library_id $id
        dict set fields version [$tree set $id version]
    }
    if {$action eq {remove}} {
        set name [$tree set $id library]
        if {[tk_messageBox -parent $parent -type okcancel -default cancel -icon question \
                -title "Remove $kind Library" -message "Remove $name from the chooser?\nSaved Datasets remain available."] ne {ok}} return
    } elseif {$action ne {builtins}} {
        set verb [expr {$action eq {install} ? {Import} : {Update}}]
        set file [tk_getOpenFile -parent $parent -title "$verb $kind Library" -filetypes {{{Scientific library ZIP} {.zip}}}]
        if {$file eq {}} return
        dict set fields path $file
    }
    if {[catch {configurationPackageLibrariesRequest $fields $panel} record]} {
        configurationPackageLibrariesRefresh $panel $record
        return
    }
    set verb [dict get {install Imported builtins Installed update Updated remove Removed} $action]
    set name [dict get $record display_name]
    set version [dict get $record version]
    configurationGuiLibraryRootStatus
    configurationPackageLibrariesRefresh $panel "$verb $name, version $version." [dict get $record library_id]
}
