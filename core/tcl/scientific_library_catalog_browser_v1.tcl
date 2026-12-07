# SPDX-License-Identifier: GPL-3.0-only
# The catalog is another presentation of the existing protected source request.
# Review and persistence remain owned by the Sources import workflow.

proc ::GX::LibraryBrowser::buildCatalog {w} {
    variable states
    set p [pageRoot $w catalog]
    dict set ::GX::LibraryBrowser::states $w catalog [dict create source {} revision {} category {} family {} \
        keyword {} rows {} families {} page -1 tokens {} next {} pending {}]
    ttk::frame $p.top
    ttk::label $p.top.label -text {Catalog source}
    ttk::combobox $p.top.source -state readonly -width 22
    ttk::button $p.top.credentials -text {Credentials…} -command [list ::GX::LibraryBrowser::catalogCredentials $w]
    ttk::button $p.top.load -text {Load catalog} -command [list ::GX::LibraryBrowser::catalogLoad $w]
    ttk::button $p.top.cancel -text Cancel -command [list ::GX::LibraryBrowser::cancel $w]
    pack $p.top.label $p.top.source $p.top.credentials $p.top.load $p.top.cancel -side left -padx 4
    grid $p.top -row 0 -column 0 -columnspan 2 -sticky ew -pady 4
    bind $p.top.source <<ComboboxSelected>> [list ::GX::LibraryBrowser::catalogChanged $w]

    ttk::panedwindow $p.body -orient horizontal
    ttk::frame $p.body.categories
    ttk::label $p.body.categories.label -text Categories
    ttk::treeview $p.body.categories.tree -show tree -selectmode browse -yscrollcommand [list $p.body.categories.scroll set]
    $p.body.categories.tree column #0 -width 235 -minwidth 140 -stretch 1
    ttk::scrollbar $p.body.categories.scroll -command [list $p.body.categories.tree yview]
    grid $p.body.categories.label -row 0 -column 0 -sticky w -pady 4
    grid $p.body.categories.tree -row 1 -column 0 -sticky nsew
    grid $p.body.categories.scroll -row 1 -column 1 -sticky ns
    grid columnconfigure $p.body.categories 0 -weight 1
    grid rowconfigure $p.body.categories 1 -weight 1
    $p.body add $p.body.categories -weight 0
    bind $p.body.categories.tree <<TreeviewSelect>> [list ::GX::LibraryBrowser::catalogCategory $w]

    ttk::frame $p.body.entries
    ttk::frame $p.body.entries.filter
    ttk::label $p.body.entries.filter.familyLabel -text Family
    ttk::combobox $p.body.entries.filter.family -state disabled -width 24
    ttk::label $p.body.entries.filter.queryLabel -text Search
    ttk::entry $p.body.entries.filter.query -width 18
    ttk::button $p.body.entries.filter.search -text Search -command [list ::GX::LibraryBrowser::catalogSearch $w]
    foreach {child row column} {familyLabel 0 0 family 0 1 queryLabel 1 0 query 1 1 search 1 2} {
        grid $p.body.entries.filter.$child -row $row -column $column -sticky ew -padx 3 -pady 2
    }
    grid columnconfigure $p.body.entries.filter 1 -weight 1
    pack $p.body.entries.filter -fill x -pady {0 5}
    bind $p.body.entries.filter.family <<ComboboxSelected>> [list ::GX::LibraryBrowser::catalogFamily $w]
    bind $p.body.entries.filter.query <Return> [list ::GX::LibraryBrowser::catalogSearch $w]
    table $p.body.entries.results {code component mpn stock}
    set results $p.body.entries.results.tree
    $results heading code -text {Inventory code}
    $results heading mpn -text MPN
    $results column stock -anchor e
    $results configure -selectmode browse
    pack $p.body.entries.results -fill both -expand 1
    bind $results <<TreeviewSelect>> [list ::GX::LibraryBrowser::catalogSelection $w]
    bind $results <Double-1> [list ::GX::LibraryBrowser::catalogPreview $w]
    bind $results <Return> [list ::GX::LibraryBrowser::catalogPreview $w]

    ttk::frame $p.body.entries.actions
    ttk::label $p.body.entries.detail -anchor w -padding 4
    wrapLabel $p.body.entries.detail
    ttk::button $p.body.entries.actions.previous -text Previous -command [list ::GX::LibraryBrowser::catalogNavigate $w -1]
    ttk::button $p.body.entries.actions.next -text Next -command [list ::GX::LibraryBrowser::catalogNavigate $w 1]
    ttk::label $p.body.entries.actions.count
    ttk::button $p.body.entries.actions.preview -text {Preview and import…} -command [list ::GX::LibraryBrowser::catalogPreview $w]
    pack $p.body.entries.actions.previous $p.body.entries.actions.next $p.body.entries.actions.count -side left -padx 3
    pack $p.body.entries.actions.preview -side right -padx 3
    pack $p.body.entries.actions -fill x -pady 6
    $p.body add $p.body.entries -weight 1
    grid $p.body -row 1 -column 0 -sticky nsew -padx 4

    ttk::label $p.message -text {Choose Load catalog to see available components.} -padding 4
    wrapLabel $p.message
    grid $p.message -row 2 -column 0 -columnspan 2 -sticky ew
    grid columnconfigure $p 0 -weight 1
    grid rowconfigure $p 1 -weight 1
    catalogSources $w [dict get $states $w scope_context]
    bind $p <Map> +[list ::GX::LibraryBrowser::catalogControls $w]
}

proc ::GX::LibraryBrowser::catalogSources {w {context {}}} {
    variable states
    set p [pageRoot $w catalog]
    if {$context eq {}} {set context [scopeDescribe $w]}
    set available {}
    foreach source [dict get $context sources] {
        set connector [dict get $source connector_id]
        if {[dict exists $context connectors $connector operations] &&
            {catalog} in [dict get $context connectors $connector operations]} {
            lappend available [dict get $source library_id]
        }
    }
    $p.top.source configure -values $available
    set previous [dict get $states $w catalog source]
    if {$previous in $available} {
        $p.top.source set $previous
    } else {
        $p.top.source set [lindex $available 0]
        catalogChanged $w
    }
    if {![llength $available]} {
        $p.message configure -text {Register a source with catalog browsing in Sources.}
    }
    catalogControls $w
}

proc ::GX::LibraryBrowser::catalogChanged {w} {
    variable states
    set p [pageRoot $w catalog]
    set source [$p.top.source get]
    if {$source eq [dict get $states $w catalog source]} return
    dict set states $w catalog source $source
    $p.top.credentials configure -text [expr {[::GX::LibraryCredentialsGUI::warehouseSource $source]
        ? {Warehouse token…} : {Credentials…}}]
    dict set states $w catalog revision {}
    foreach key {category family rows families tokens next} {dict set states $w catalog $key {}}
    dict set states $w catalog page -1
    $p.body.categories.tree delete [$p.body.categories.tree children {}]
    $p.body.entries.results.tree delete [$p.body.entries.results.tree children {}]
    $p.body.entries.filter.family set {Select a category first}
    $p.body.entries.actions.count configure -text {}
    pack forget $p.body.entries.detail
    $p.message configure -text {Choose Load catalog to see available components.}
    catalogControls $w
}

proc ::GX::LibraryBrowser::catalogCredentials {w} {
    variable states
    run $w {
        set source [dict get $states $w catalog source]
        if {$source eq {}} return
        ::GX::_scientificLibraryCredentialsDialog [dict get $states $w owner] $source
    }
}

proc ::GX::LibraryBrowser::catalogControls {w} {
    variable states
    if {![dict exists $states $w catalog]} return
    set c [dict get $states $w catalog]
    set p [pageRoot $w catalog]
    set busy [expr {[dict get $states $w request] ne {}}]
    set ready [expr {!$busy && [dict get $c source] ne {}}]
    set loaded [expr {$ready && [dict get $c revision] ne {}}]
    set selection [$p.body.entries.results.tree selection]
    foreach {widget enabled} [list $p.top.load $ready $p.top.credentials $ready \
        $p.top.cancel [expr {$busy && [dict get $c pending] ne {}}] \
        $p.body.entries.filter.search $loaded $p.body.entries.actions.previous [expr {$loaded && [dict get $c page] > 0}] \
        $p.body.entries.actions.next [expr {$loaded && [dict get $c next] ne {}}] \
        $p.body.entries.actions.preview [expr {$loaded && [dict exists $c rows [lindex $selection 0]]}]] {
        $widget state [expr {$enabled ? {!disabled} : {disabled}}]
    }
    $p.top.source configure -state [expr {$ready ? {readonly} : {disabled}}]
    $p.body.entries.filter.family configure -state [expr {$loaded && [dict size [dict get $c families]] > 1 ? {readonly} : {disabled}}]
    $p.body.categories.tree configure -selectmode [expr {$busy ? {none} : {browse}}]
}

proc ::GX::LibraryBrowser::catalogLoad {w} {
    variable states
    run $w {
        if {[dict get $states $w request] ne {}} return
        set p [pageRoot $w catalog]
        set source [dict get $states $w catalog source]
        if {$source eq {}} return
        dict set states $w catalog source {}
        catalogChanged $w
        $p.message configure -text {Loading catalog categories…}
        catalogRequest $w categories {} 0 {}
    }
}

proc ::GX::LibraryBrowser::catalogRequest {w kind continuation page gathered} {
    variable states
    set c [dict get $states $w catalog]
    set fields [list "\"catalog\":[str $kind]"]
    if {[dict get $c revision] ne {}} {lappend fields "\"revision\":[str [dict get $c revision]]"}
    foreach {field option kinds} {category category_id {families components} family family_id components} {
        set value [dict get $c $field]
        if {$kind in $kinds && [regexp {^[1-9][0-9]*$} $value]} {lappend fields "\"$option\":$value"}
    }
    if {$kind eq {components} && [dict get $c keyword] ne {}} {lappend fields "\"q\":[str [dict get $c keyword]]"}
    set limit [expr {$kind eq {components} ? 25 : 150}]
    set parameters [dict create query_json "\{[join $fields ,]\}" limit $limit]
    if {$continuation ne {}} {dict set parameters continuation $continuation}
    request $w content [list [dict get $c source] search_entries $parameters] catalog_page
    dict set states $w catalog pending [dict create kind $kind token $continuation page $page gathered $gathered]
    catalogControls $w
}

proc ::GX::LibraryBrowser::catalogReply {w response} {
    variable states
    set p [pageRoot $w catalog]
    set pending [dict get $states $w catalog pending]
    dict set states $w catalog pending {}
    catalogControls $w
    if {[dict get $states $w request_source] ne [dict get $states $w catalog source]} return
    if {![dict get $response ok]} {
        $p.message configure -text [dict get $response error]
        return
    }
    run $w {
        set result [dict get $response result]
        set rows [dict get $result records]
        set kind [dict get $pending kind]
        set next [::GX::datasetPublicationV2DictDefault $result continuation {}]
        if {[llength $rows] && [dict get $states $w catalog revision] eq {}} {
            dict set states $w catalog revision [dict get [lindex $rows 0] provenance warehouse_revision]
        }
        if {$kind in {categories families}} {
            set rows [concat [dict get $pending gathered] $rows]
            if {$next ne {}} {
                catalogRequest $w $kind $next 0 $rows
                return
            }
            if {$kind eq {categories}} {catalogTree $w $rows} else {catalogFamilies $w $rows}
            catalogSearch $w
        } else {
            catalogRows $w $rows [dict get $pending page] [dict get $pending token] $next [dict get $result total]
        }
    }
}

proc ::GX::LibraryBrowser::catalogTree {w rows} {
    set tree [pageRoot $w catalog].body.categories.tree
    $tree insert {} end -id all -text {All categories} -open 1
    # Insert parents before their children, preserving the provider order at each level.
    set pending $rows
    while {[llength $pending]} {
        set deferred {}
        foreach row $pending {
            set meta [dict get $row metadata]
            set id [dict get $row entry_id]
            set parent [dict get $meta parent_id]
            if {$parent in {{} null}} {set parent all}
            if {[$tree exists $parent]} {
                $tree insert $parent end -id $id -text [dict get $meta name]
            } else {lappend deferred $row}
        }
        if {[llength $deferred] == [llength $pending]} {
            foreach row $deferred {$tree insert all end -id [dict get $row entry_id] -text [dict get $row metadata name]}
            break
        }
        set pending $deferred
    }
    $tree selection set all
    catalogFamilies $w {}
}

proc ::GX::LibraryBrowser::catalogFamilies {w rows} {
    variable states
    set choices [dict create {All families} {}]
    foreach row $rows {
        set label [dict get $row metadata name]
        set id [dict get $row entry_id]
        if {[dict exists $choices $label]} {append label " ($id)"}
        dict set choices $label $id
    }
    set field [pageRoot $w catalog].body.entries.filter.family
    $field configure -values [dict keys $choices]
    if {[llength $rows]} {
        $field set {All families}
    } elseif {[dict get $states $w catalog category] eq {}} {
        $field set {Select a category first}
    } else {
        $field set {No families in this category}
    }
    dict set states $w catalog families $choices
}

proc ::GX::LibraryBrowser::catalogCategory {w} {
    variable states
    if {[dict get $states $w request] ne {}} return
    set p [pageRoot $w catalog]
    set id [lindex [$p.body.categories.tree selection] 0]
    if {$id eq {all}} {set id {}}
    if {$id eq [dict get $states $w catalog category]} return
    run $w {
        dict set states $w catalog category $id
        dict set states $w catalog family {}
        catalogFamilies $w {}
        catalogClearRows $w
        if {$id eq {}} {catalogSearch $w} else {
            $p.message configure -text {Loading families for the selected category…}
            catalogRequest $w families {} 0 {}
        }
    }
}

proc ::GX::LibraryBrowser::catalogFamily {w} {
    variable states
    if {[dict get $states $w request] ne {}} return
    set label [[pageRoot $w catalog].body.entries.filter.family get]
    if {![dict exists $states $w catalog families $label]} return
    dict set states $w catalog family [dict get $states $w catalog families $label]
    catalogSearch $w
}

proc ::GX::LibraryBrowser::catalogClearRows {w} {
    variable states
    set p [pageRoot $w catalog]
    foreach key {rows tokens next} {dict set states $w catalog $key {}}
    dict set states $w catalog page -1
    $p.body.entries.results.tree delete [$p.body.entries.results.tree children {}]
    $p.body.entries.actions.count configure -text {}
    pack forget $p.body.entries.detail
    catalogControls $w
}

proc ::GX::LibraryBrowser::catalogSearch {w} {
    variable states
    run $w {
        if {[dict get $states $w request] ne {}} return
        set p [pageRoot $w catalog]
        set filter [string trim [$p.body.entries.filter.query get]]
        if {[string length $filter]>200} {error {Catalog search is limited to 200 characters}}
        dict set states $w catalog keyword $filter
        catalogClearRows $w
        $p.message configure -text {Loading components…}
        catalogRequest $w components {} 0 {}
    }
}

proc ::GX::LibraryBrowser::catalogNavigate {w direction} {
    variable states
    run $w {
        if {[dict get $states $w request] ne {}} return
        set c [dict get $states $w catalog]
        set page [expr {[dict get $c page]+$direction}]
        if {$page<0 || ($direction>0 && [dict get $c next] eq {})} return
        set token [expr {$direction>0 ? [dict get $c next] : [lindex [dict get $c tokens] $page]}]
        catalogRequest $w components $token $page {}
    }
}

proc ::GX::LibraryBrowser::catalogRows {w rows page token next total} {
    variable states
    set p [pageRoot $w catalog]
    set tree $p.body.entries.results.tree
    $tree delete [$tree children {}]
    set indexed {}
    foreach row $rows {
        set id [dict get $row entry_id]
        set meta [dict get $row metadata]
        $tree insert {} end -id $id -values [lmap key {inventory_code name part_number quantity} {dict get $meta $key}]
        dict set indexed $id $row
    }
    ::GX::uiFieldInspectionColumnsFit $tree [dict create fill component]
    $tree column mpn -width [expr {min(145,[$tree column mpn -width])}]
    dict set states $w catalog rows $indexed
    set tokens [lrange [dict get $states $w catalog tokens] 0 [expr {$page-1}]]
    dict set states $w catalog tokens [linsert $tokens end $token]
    dict set states $w catalog page $page
    dict set states $w catalog next $next
    $p.body.entries.actions.count configure -text [expr {$total ? "[expr {$page*25+1}]–[expr {$page*25+[llength $rows]}] of $total" : {0 components}}]
    set message {Choose a component to preview and import its available files.}
    if {!$total} {set message {No components match this selection. Try another category, family or search term.}}
    $p.message configure -text $message
    status $w {Inventory catalog loaded.}
    catalogControls $w
}

proc ::GX::LibraryBrowser::catalogSelection {w} {
    variable states
    set p [pageRoot $w catalog]
    set id [lindex [$p.body.entries.results.tree selection] 0]
    if {[dict exists $states $w catalog rows $id]} {
        set meta [dict get $states $w catalog rows $id metadata]
        set context {}
        foreach key {category_name family_name} {
            if {[dict get $meta $key] ne {}} {lappend context [dict get $meta $key]}
        }
        set name [dict get $meta name]
        if {[llength $context]} {append name "\n[join $context { · }]"}
        $p.body.entries.detail configure -text $name
        pack $p.body.entries.detail -fill x -before $p.body.entries.actions
    } else {
        pack forget $p.body.entries.detail
    }
    catalogControls $w
}

proc ::GX::LibraryBrowser::catalogPreview {w} {
    variable states
    run $w {
        if {[dict get $states $w request] ne {}} return
        set c [dict get $states $w catalog]
        set id [lindex [[pageRoot $w catalog].body.entries.results.tree selection] 0]
        if {![dict exists $c rows $id]} return
        set p [pageRoot $w sources]
        set source [dict get $c source]
        $p.top.source set $source
        sourceChanged $w
        dict set states $w source_library $source
        dict set states $w primary_source_entry $id
        set row [dict get $c rows $id]
        set meta [dict get $row metadata]
        dict set states $w source_rows [list $row]
        $p.results.tree insert {} end -id 1 -values [list $id "[dict get $meta inventory_code] · [dict get $meta name]"]
        $p.results.tree selection set 1
        $p.preview state !disabled
        ::GX::uiFieldInspectionColumnsFit $p.results.tree [dict create fill metadata]
        pack $p.catalogBack -anchor w -before $p.top -pady 3
        focusPage $w sources
        request $w content [list $source read_entry [dict create entry_id $id]] preview
    }
}
