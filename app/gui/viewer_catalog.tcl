# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::ViewerCatalog {variable images {};variable signature {};variable refreshing 0}
proc ::GX::viewerCatalogIconKey {provider} {
    set path [dict get $provider icon_path]
    if {$path eq {}} {set path [file join $::GX::scriptDir app icons viewer_fallback.png]}
    set desired [expr {max(64,min(192,int([tk scaling]*48)))}]
    return [list $path $desired [file size $path] [file mtime $path]]
}
proc ::GX::viewerCatalogPrimeIcons {providers} {
    variable ::GX::ViewerCatalog::images
    set pending {}
    foreach provider $providers {
        set key [viewerCatalogIconKey $provider]
        if {[dict exists $images $key] || [dict exists $pending $key]} continue
        lassign $key path size length
        if {$length>262144} continue
        set f [open $path rb]
        try {set pixels [read $f 262145]} finally {close $f}
        if {[string length $pixels]>262144 || [binary scan $pixels @16II width height]!=2} continue
        set edge [expr {max($width,$height)}]
        if {$edge<=0 || $edge%$size==0 || $size%$edge==0} continue
        dict set pending $key $pixels
    }
    set keys [dict keys $pending]
    for {set offset 0} {$offset<[llength $keys]} {incr offset 64} {
        set batch [lrange $keys $offset [expr {$offset+63}]]
        set inputs [lmap key $batch {dict get $pending $key}]
        set size [lindex [lindex $batch 0] 1]
        if {[catch {_viewerGuiCatalogPhotos $inputs $size} photos]} continue
        dict for {index pixels} $photos {
            set key [lindex $batch $index]
            if {![catch {image create photo -data $pixels -format png} photo]} {dict set images $key $photo}
        }
    }
}
proc ::GX::viewerCatalogIcon {provider} {
    variable ::GX::ViewerCatalog::images
    set key [viewerCatalogIconKey $provider]
    lassign $key path desired
    if {![dict exists $images $key]} {
        set master [image create photo -file $path]
        try {
            set sourceSize [expr {max([image width $master],[image height $master])}]
            if {$sourceSize%$desired==0} {
                set photo [image create photo];set factor [expr {$sourceSize/$desired}]
                $photo copy $master -subsample $factor $factor
            } elseif {$desired%$sourceSize==0} {
                set photo [image create photo];set factor [expr {$desired/$sourceSize}]
                $photo copy $master -zoom $factor $factor
            } else {
                # Fractional DPI resizing uses the existing shared icon service.
                try {
                    set photo [_viewerGuiIconPathPhoto $path $desired]
                } trap {GX VIEWER CATALOG_ICON_RESIZE_TIMEOUT} {message} {
                    # The viewer remains available while its optional thumbnail is unavailable.
                    catch {puts stderr "Viewer Catalog thumbnail unavailable: $message ($path)"}
                    return {}
                }
            }
            dict set images $key $photo
        } finally {image delete $master}
    }
    return [dict get $images $key]
}
proc ::GX::viewerGuiBuild {notebook} {
    variable ui
    set frame $notebook.viewers;ttk::frame $frame -padding 12
    $notebook add $frame -text Viewers
    ttk::frame $frame.tools;pack $frame.tools -fill x -pady {0 10}
    ttk::label $frame.tools.title -text {Scientific Viewers} -font TkHeadingFont
    ttk::label $frame.tools.searchLabel -text Search
    set ui(viewerQuery) {};ttk::entry $frame.tools.search -textvariable ::GX::ui(viewerQuery) -width 28
    ttk::button $frame.tools.refresh -text Refresh -command ::GX::viewerCatalogReload
    pack $frame.tools.title -side left -padx {0 24}
    pack $frame.tools.refresh $frame.tools.search $frame.tools.searchLabel -side right -padx 5
    canvas $frame.viewport -highlightthickness 0 -background #f5f7fa -yscrollincrement 30
    ttk::scrollbar $frame.scroll -command [list $frame.viewport yview]
    $frame.viewport configure -yscrollcommand [list $frame.scroll set]
    ttk::frame $frame.viewport.content -padding 10
    $frame.viewport create window 0 0 -anchor nw -window $frame.viewport.content -tags content
    pack $frame.scroll -side right -fill y;pack $frame.viewport -fill both -expand 1
    bind $frame.viewport <Configure> [list ::GX::viewerCatalogLayout $frame %w]
    bind $frame.viewport.content <Configure> [list ::GX::viewerCatalogScrollRegion $frame]
    bind $frame.tools.search <KeyRelease> ::GX::viewerGuiRefresh
    bind $notebook <<NotebookTabChanged>> +::GX::viewerGuiRefresh
    ::GX::uiFieldScrollAreaAttach $frame.viewport $frame.viewport.content
    set ::GX::ViewerCatalog::signature {}
    viewerGuiRefresh
}
proc ::GX::viewerCatalogLayout {frame width} {
    if {![winfo exists $frame.viewport.content]} return
    $frame.viewport itemconfigure content -width $width
    set tileWidth 182
    foreach group [winfo children $frame.viewport.content] {foreach tile [winfo children $group] {set tileWidth [expr {max($tileWidth,[winfo reqwidth $tile]+14)}]}}
    set columns [expr {max(1,int(($width-38)/$tileWidth))}]
    foreach group [winfo children $frame.viewport.content] {
        set index 0
        foreach tile [winfo children $group] {
            grid $tile -row [expr {$index/$columns}] -column [expr {$index%$columns}] -sticky nsew -padx 7 -pady 8
            incr index
        }
    }
}
proc ::GX::viewerCatalogScrollRegion {frame} {
    set viewport $frame.viewport
    if {![winfo exists $viewport.content]} return
    # A short filtered list must retain a top-left canvas origin. Tk can retain
    # a negative confined view when its scrollregion shrinks below the viewport.
    $viewport configure -scrollregion [list 0 0 [winfo width $viewport] [expr {max([winfo height $viewport],[winfo reqheight $viewport.content])}]]
}
proc ::GX::viewerCatalogQueryReveal {frame signature} {
    if {![winfo exists $frame.viewport] || $signature ne $::GX::ViewerCatalog::signature} return
    viewerCatalogScrollRegion $frame
    $frame.viewport yview moveto 0
    $frame.viewport xview moveto 0
}
proc ::GX::viewerCatalogReload {} {
    # Explicit refresh also discovers packages installed by another instance.
    if {[catch {
        loadModuleCatalog
        set ::GX::ViewerCatalog::signature {}
        viewerGuiRefresh
    } message]} {setStatus $message 0}
}
proc ::GX::viewerGuiRefresh {} {
    variable ui;variable ::GX::ViewerCatalog::signature;variable ::GX::ViewerCatalog::refreshing
    set f .top.nb.viewers
    if {$refreshing || ![winfo exists $f.viewport]} return
    set refreshing 1
    try {
        set providers [viewerProviderCatalog]
        set wanted [list $providers $ui(viewerQuery)]
        if {$wanted eq $signature} return
        set signature $wanted
        foreach child [winfo children $f.viewport.content] {destroy $child}
        set groups {};set ordinal 0
        viewerCatalogPrimeIcons $providers
        foreach provider $providers {
            if {![dict get $provider enabled]} continue
            set query [string tolower [string trim $ui(viewerQuery)]]
            if {$query ne {} && [string first $query [string tolower "[dict get $provider short_title] [dict get $provider name] [dict get $provider group_title] [dict get $provider module_id] [dict get $provider viewer_id]"]]<0} continue
            set group [dict get $provider semantic_group]
            if {![dict exists $groups $group]} {
                set panel $f.viewport.content.g[dict size $groups]
                ttk::labelframe $panel -text [dict get $provider group_title] -padding 6
                pack $panel -fill x -pady {0 14};dict set groups $group $panel
            }
            set tile [dict get $groups $group].tile[incr ordinal]
            set module [dict get $provider module_id];set viewer [dict get $provider viewer_id]
            set title [dict get $provider short_title]
            if {[dict get $provider deprecated]} {append title { (legacy)}}
            ttk::button $tile -text $title -image [viewerCatalogIcon $provider] -compound top -padding {10 10} -width -18 -command [list ::GX::viewerGuiDispatch open $module $viewer]
            bind $tile <Return> [list ::GX::viewerGuiDispatch open $module $viewer]
            bind $tile <FocusIn> [list ::GX::uiFieldScrollSee $f.viewport $f.viewport.content $tile]
            set description "[dict get $provider name]\n[dict get $provider group_title]\n$module / $viewer"
            if {[dict get $provider deprecated]} {append description "\nDeprecated; existing Workspaces remain supported.\nSuccessor: [dict get $provider replacement]"}
            native2DViewportTooltip $tile $description
        }
        viewerCatalogLayout $f [winfo width $f.viewport]
        after idle [list ::GX::viewerCatalogQueryReveal $f $signature]
    } finally {set refreshing 0}
}
proc ::GX::viewerGuiDispatch {action {module {}} {viewer {}}} {
    if {$module eq {} || $viewer eq {}} {return}
    if {[catch {if {$action eq "open"} {viewerOpen $module $viewer} else {viewerRerender $module $viewer}} message]} {setStatus $message 0}
}
proc ::GX::viewerManagerBuild {parent} {
    set ::GX::ui(viewerManagerQuery,$parent) {}
    set ::GX::ui(viewerManagerRecords,$parent) {}
    ttk::frame $parent.tools
    ttk::label $parent.tools.note -text {Presentation visibility is independent of Module ON/OFF. Enabled is a preference, not a launch test; opening uses the existing provider guards. Active Workspaces remain available.} -wraplength 950
    pack $parent.tools.note -fill x -pady 5
    ttk::frame $parent.tools.search
    ttk::label $parent.tools.search.label -text {Search viewers}
    ttk::entry $parent.tools.search.query -textvariable ::GX::ui(viewerManagerQuery,$parent) -width 24
    ttk::button $parent.tools.search.reset -text Reset -command [list ::GX::viewerManagerResetFilter $parent]
    pack $parent.tools.search.label -side left -padx {0 5}
    pack $parent.tools.search.reset -side right -padx {5 0}
    pack $parent.tools.search.query -side left -fill x -expand 1
    pack $parent.tools.search -fill x -pady 5
    bind $parent.tools.search.query <Escape> [list ::GX::viewerManagerResetFilter $parent]
    foreach {name label value} {enable Enable 1 disable Disable 0} {ttk::button $parent.tools.$name -text $label -command [list ::GX::viewerManagerSet $parent $value];pack $parent.tools.$name -side left -padx 5}
    ttk::button $parent.tools.refresh -text Refresh -command [list ::GX::viewerManagerRefresh $parent];pack $parent.tools.refresh -side left -padx 5
    bind $parent.tools <Configure> [list ::GX::viewerManagerResize $parent %w]
    pack $parent.tools -side top -fill x -padx 8 -pady 8
    ttk::style configure GXViewerManager.Treeview -rowheight 74
    ttk::treeview $parent.tree -style GXViewerManager.Treeview -columns {group module state} -show {tree headings} -selectmode browse
    $parent.tree heading #0 -text Viewer
    $parent.tree column #0 -minwidth 280 -width 280 -stretch 0
    foreach {id label width} {group Category 210 module Module 260 state Presentation 150} {
        $parent.tree heading $id -text $label
        $parent.tree column $id -width $width -stretch 0
    }
    ttk::label $parent.status -textvariable ::GX::ui(viewerManagerStatus,$parent)
    pack $parent.status -side bottom -fill x -padx 8 -pady {0 4}
    ttk::scrollbar $parent.horizontal -orient horizontal -command [list $parent.tree xview]
    $parent.tree configure -xscrollcommand [list $parent.horizontal set]
    pack $parent.horizontal -side bottom -fill x -padx 8
    ttk::scrollbar $parent.scroll -command [list $parent.tree yview];$parent.tree configure -yscrollcommand [list $parent.scroll set]
    pack $parent.scroll -side right -fill y;pack $parent.tree -fill both -expand 1 -padx 8 -pady 8
    bind $parent.tree <<TreeviewSelect>> [list ::GX::viewerManagerSelection $parent]
    trace add variable ::GX::ui(viewerManagerQuery,$parent) write [list ::GX::viewerManagerFilter $parent]
    bind $parent <Destroy> [list ::GX::viewerManagerDispose $parent %W]
    viewerManagerRefresh $parent
}
proc ::GX::viewerManagerResize {parent width} {
    $parent.tools.note configure -wraplength [expr {max(160,$width-16)}]
}
proc ::GX::viewerManagerResetFilter {parent} {
    set ::GX::ui(viewerManagerQuery,$parent) {}
}
proc ::GX::viewerManagerDispose {parent actual} {
    if {$parent ne $actual} return
    trace remove variable ::GX::ui(viewerManagerQuery,$parent) write [list ::GX::viewerManagerFilter $parent]
    foreach key {Query Records Status} {unset -nocomplain ::GX::ui(viewerManager$key,$parent)}
}
proc ::GX::viewerManagerRefresh {parent} {
    set ::GX::ui(viewerManagerRecords,$parent) [viewerProviderCatalog]
    viewerCatalogPrimeIcons $::GX::ui(viewerManagerRecords,$parent)
    viewerManagerFilter $parent
}
proc ::GX::viewerManagerFilter {parent args} {
    set tree $parent.tree
    if {![winfo exists $tree]} return
    set selected [$tree selection]
    set query [string tolower [string trim $::GX::ui(viewerManagerQuery,$parent)]]
    $tree delete [$tree children {}]
    set style [$tree cget -style]
    set titleFont [ttk::style lookup $style -font {} TkDefaultFont]
    set indent [ttk::style lookup $style -indent {} 20]
    # Allow room for the root item indicator, icon gap, margins and focus.
    set titlePadding [expr {[winfo pixels $tree $indent] + [winfo pixels $tree 12p]}]
    set titleMinimum 280
    set rowHeight 74;set count 0
    foreach provider $::GX::ui(viewerManagerRecords,$parent) {
        set module [dict get $provider module_id];set viewer [dict get $provider viewer_id]
        set title [dict get $provider short_title]
        set text [list $title $viewer $module [dict get $provider group_title]]
        if {$query ne {} && [string first $query [string tolower $text]]<0} continue
        set icon [viewerCatalogIcon $provider]
        set iconWidth 0
        if {$icon ne {}} {
            set rowHeight [expr {max($rowHeight,[image height $icon]+10)}]
            set iconWidth [image width $icon]
        }
        set titleWidth [expr {[font measure $titleFont -displayof $tree $title] + $iconWidth + $titlePadding}]
        set titleMinimum [expr {max($titleMinimum,$titleWidth)}]
        $tree insert {} end -id $module/$viewer -text $title -image $icon -values [list [dict get $provider group_title] "$module ([moduleOperationalState $module])" [expr {[dict get $provider enabled]?"Enabled":"Disabled"}]]
        incr count
    }
    # Keep wider user adjustments and let the existing scrollbar expose overflow.
    $tree column #0 -minwidth $titleMinimum -width [expr {max($titleMinimum,[$tree column #0 -width])}]
    if {[llength $selected]==1 && [$parent.tree exists [lindex $selected 0]]} {
        $parent.tree selection set $selected
        $parent.tree focus [lindex $selected 0]
    } else {$parent.tree selection set {}; $parent.tree focus {}}
    set ::GX::ui(viewerManagerStatus,$parent) [expr {$count ? "$count Viewer(s) displayed" : {No viewers match your search.}}]
    ttk::style configure GXViewerManager.Treeview -rowheight $rowHeight
    viewerManagerSelection $parent
}
proc ::GX::viewerManagerSelection {parent} {
    set selected [$parent.tree selection]
    set valid [expr {[llength $selected]==1 && [$parent.tree exists [lindex $selected 0]] && [lindex $selected 0] in [$parent.tree children {}]}]
    foreach name {enable disable} {$parent.tools.$name state [expr {$valid ? {!disabled} : {disabled}}]}
}
proc ::GX::viewerManagerSet {parent value} {
    set selected [$parent.tree selection]
    if {[llength $selected]!=1 || ![$parent.tree exists [lindex $selected 0]] || [lindex $selected 0] ni [$parent.tree children {}]} return
    lassign [split [lindex $selected 0] /] module viewer
    if {[catch {viewerProviderSetEnabled $module $viewer $value} message]} {$parent.tools.note configure -text $message;return}
    viewerManagerRefresh $parent
    if {[$parent.tree exists [lindex $selected 0]]} {$parent.tree selection set $selected;$parent.tree see [lindex $selected 0]}
    viewerManagerSelection $parent
}
