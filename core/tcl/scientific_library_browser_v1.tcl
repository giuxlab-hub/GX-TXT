# SPDX-License-Identifier: GPL-3.0-or-later
# Generic host Browser adjunct to the existing Scientific Libraries workspace.
# All semantics come from installed domain schemas; no vendor/domain switches.
namespace eval ::GX::LibraryBrowser {variable serial 0;variable states {};variable flowPending {}}
source [file join [file dirname [info script]] scientific_library_catalog_browser_v1.tcl]
proc ::GX::LibraryBrowser::str {value} {return [::GX::viewerDevelopmentJsonString $value]}
proc ::GX::LibraryBrowser::literalValue {dictionary key {default {}}} {
    if {[dict exists $dictionary $key]} {return [dict get $dictionary $key]}
    return $default
}
proc ::GX::LibraryBrowser::object {fields} {return [::GX::LibraryEntryAcquisitionDispatchAPIv1::_strings $fields]}
proc ::GX::LibraryBrowser::array {values} {set result {};foreach value $values {lappend result [str $value]};return \[[join $result ,]\]}
proc ::GX::LibraryBrowser::scopeJson {scope} {
    set result {};dict for {key values} $scope {lappend result "[str $key]:[array $values]"}
    return \{[join $result ,]\}
}
proc ::GX::LibraryBrowser::scopedJson {w json} {
    set scope [dict get $::GX::LibraryBrowser::states $w scope]
    if {$scope eq {}} {return $json}
    set body [string range [string trim $json] 1 end-1]
    if {[string trim $body] ne {}} {append body ,}
    return \{$body\"scope\":[scopeJson $scope]\}
}
proc ::GX::LibraryBrowser::domain {w operation json} {
    return [::GX::ScientificLibraryManagerAPIv1::domainRequest $operation [scopedJson $w $json]]
}
proc ::GX::LibraryBrowser::scopeDescribe {w} {
    return [::GX::ScientificLibraryManagerAPIv1::describeScope [scopedJson $w {{}}]]
}
proc ::GX::LibraryBrowser::status {w message} {
    variable states
    if {![dict exists $states $w]} return
    dict set states $w status $message
    # Host children can disappear before its parent Destroy callback. Status
    # is advisory; retain it in the controller without interrupting retirement.
    if {[catch {{*}[dict get $states $w status_command] $message} reason]} {
        dict set states $w status_delivery_error $reason
    }
}
proc ::GX::LibraryBrowser::providerSignature {} {
    # Cache invalidation only: reuse the same enabled descriptor admission as
    # the Manager. No provider execution, network, registry or credential read.
    set result {}
    foreach id [lsort $::GX::moduleOrder] {
        if {![info exists ::GX::moduleCatalog($id,dict)] || ![::GX::ScientificLibraryManagerAPIv1::_descriptorSupported $id]} continue
        set path [::GX::moduleField $id descriptor {}]
        set stamp missing
        if {[file isfile $path]} {set stamp [list [file mtime $path] [file size $path]]}
        lappend result [list $id [::GX::moduleField $id version {}] $path $stamp]
    }
    return $result
}
proc ::GX::LibraryBrowser::guard {w} {
    variable states
    if {![dict exists $states $w] || [dict get $states $w closing] || ![winfo exists [dict get $states $w owner]]} {error {Library Viewer is closing or unavailable}}
    if {![::GX::viewerGuiDesignGuard [dict get $states $w owner]]} {error {This Library Viewer belongs to a previous Session context; reopen it. The unsaved draft remains available until you choose to discard it.}}
    if {[providerSignature] ne [dict get $states $w provider_signature]} {
        error {Library provider availability changed; reopen this Viewer to load current domains, types and Source Connectors. Your unsaved draft is preserved: copy it or explicitly discard it when closing.}
    }
}
proc ::GX::LibraryBrowser::run {w script} {
    set code [catch {guard $w;uplevel 1 $script} message]
    if {$code ni {0 2}} {status $w $message;return {}}
    # Preserve explicit successful results and early-return branches. Callers
    # only advance navigation history after a pinned/scoped inspection succeeds.
    return $message
}
proc ::GX::LibraryBrowser::table {parent columns} {
    ttk::frame $parent
    ttk::treeview $parent.tree -columns $columns -show headings -selectmode extended -height 9
    foreach column $columns {$parent.tree heading $column -text [string totitle [string map {_ { }} $column]];$parent.tree column $column -width 180 -minwidth 80}
    ttk::scrollbar $parent.y -orient vertical -command [list $parent.tree yview]
    ttk::scrollbar $parent.x -orient horizontal -command [list $parent.tree xview]
    $parent.tree configure -yscrollcommand [list $parent.y set] -xscrollcommand [list $parent.x set]
    grid $parent.tree -row 0 -column 0 -sticky nsew;grid $parent.y -row 0 -column 1 -sticky ns;grid $parent.x -row 1 -column 0 -sticky ew
    grid rowconfigure $parent 0 -weight 1;grid columnconfigure $parent 0 -weight 1
    ::GX::uiFieldInspectionColumnsFit $parent.tree
    bind $parent.tree <Control-c> {::GX::uiFieldComponentTableCopy %W;break}
    bind $parent.tree <Control-C> {::GX::uiFieldComponentTableCopy %W;break}
    bind $parent.tree <Configure> [list ::GX::uiFieldInspectionColumnsSchedule $parent.tree]
    bind $parent.tree <Map> [list ::GX::uiFieldInspectionColumnsSchedule $parent.tree]
    return $parent.tree
}
# Trusted GUI Host bridge: the Builder declares three pages, while the same
# existing Library controller owns presentation state and existing public calls.
proc ::GX::LibraryBrowser::controllerState {window group pages statusCommand context} {
    return [dict create owner $window group $group page_hosts $pages pages {} status_command $statusCommand scope [dict get $context scope] scope_context $context schemas [dict get $context catalog] rows {} source_rows {} bundle {} request {} generation 0 record_request {} record_timer {} record_generation 0 record_operation {} record_allocation {} history {} forward_history {} attachments {} allocations {} pdf_views {} gallery_images {} gallery_allocations {} gallery_active 0 gallery_queue {} gallery_count 0 gallery_failures 0 inline_views {} view_stacks {} named_views {} resource_serial 0 closing 0 destroyed 0 preview {} provider_signature [providerSignature]]
}
proc ::GX::LibraryBrowser::mountPages {window group pages statusCommand {scope {}} {resizeLists {}} {recordViewActions {}}} {
    variable states
    if {[lsort [dict keys $pages]] ni {{manual records sources} {catalog manual records sources}}} {error {Library Browser requires Records, Sources and Manual entry, with an optional Catalog page}}
    foreach page [dict keys $pages] {
        set root [dict get $pages $page]
        if {![winfo exists $root] || [winfo toplevel $root] ne $window || [winfo children $root] ne {}} {error {Library pages must be empty native frames owned by this Viewer}}
    }
    set w [dict get $pages records]
    if {[dict exists $states $w]} {error {Library Browser group is already mounted}}
    set context [::GX::ScientificLibraryManagerAPIv1::domainRequest browser_context \
        [format {{"scope":%s,"install_included":%s}} [scopeJson $scope] \
        [expr {$group eq {scientific_libraries} ? {true} : {false}}]]]
    set scope [dict get $context scope]
    dict set states $w [controllerState $window $group $pages $statusCommand $context]
    dict set states $w included_catalog_warnings [dict get $context included_catalog_warnings]
    dict set states $w record_view_actions $recordViewActions
    try {
        foreach page [dict keys $pages] {
            set host [dict get $pages $page]
            ttk::frame $host.body -padding 6
            pack $host.body -fill both -expand 1
            if {$scope ne {}} {
                set dimensions {};dict for {axis ids} $scope {lappend dimensions "$axis: [llength $ids]"}
                ttk::label $host.body.scope -text "Filtered Library view • [join $dimensions { • }]\nFilters apply before paging; outside links retain their assertions." -padding 4
                pack $host.body.scope -fill x
                wrapLabel $host.body.scope
                ttk::button $host.body.scopeDetails -text {View exact scope and availability…} -command [list ::GX::LibraryBrowser::scopeView $w $page]
                pack $host.body.scopeDetails -anchor w -pady 2
            }
            dict set states $w pages $page $host.body
        }
        # Long forms use the existing shared canvas/focus scroll owner.
        foreach page {records sources} {
            set body [dict get $states $w pages $page]
            canvas $body.viewport -highlightthickness 0 -width 1 -height 1
            ttk::scrollbar $body.scroll -orient vertical -command [list $body.viewport yview]
            $body.viewport configure -yscrollcommand [list $body.scroll set]
            ttk::frame $body.viewport.content -padding 3
            $body.viewport create window 0 0 -anchor nw -window $body.viewport.content -tags content
            bind $body.viewport <Configure> [list $body.viewport itemconfigure content -width %w]
            bind $body.viewport.content <Configure> [list $body.viewport configure -scrollregion [list 0 0 %w %h]]
            pack $body.scroll -side right -fill y;pack $body.viewport -fill both -expand 1
            ::GX::uiFieldScrollAreaAttach $body.viewport $body.viewport.content
            dict set states $w pages $page $body.viewport.content
        }
        buildRecords $w;buildSources $w;buildManual $w
        dict for {page lists} $resizeLists {
            if {[llength $lists]} {mountListHeightGrips [pageRoot $w $page] $page $lists}
        }
        if {[dict exists $pages catalog]} {buildCatalog $w}
        bind $window <Destroy> +[list ::GX::LibraryBrowser::closed $w %W]
        dict set states $w draft_baseline [draftSnapshot $w]
        refresh $w
    } on error {message options} {
        closed $w $window
        return -options $options $message
    }
    return $w
}
proc ::GX::LibraryBrowser::mountListHeightGrips {pageRoot page lists} {
    set frames {
        records {records list properties detail.properties.values relations detail.related.values resources detail.resources.values}
        sources {results results selected_records selection suggestions suggestions}
    }
    foreach name $lists {
        set frame $pageRoot.[dict get $frames $page $name]
        ::GX::uiFieldTreeviewHeightGrip $frame.tree
        # A notebook can allocate extra height from a different tab. An
        # opted-in list still uses the size chosen by the user on its own tab.
        if {[winfo manager $frame] eq {pack}} {pack configure $frame -fill x -expand 0}
    }
}
proc ::GX::LibraryBrowser::pageRoot {w page} {return [dict get $::GX::LibraryBrowser::states $w pages $page]}
proc ::GX::LibraryBrowser::scopeView {w page} {
    run $w {
        set context [scopeDescribe $w]
        set view [inlineView $w scope_$page $page {Exact literal Library view scope}]
        text $view.text -wrap word -height 12 -width 1 -yscrollcommand [list $view.scroll set]
        ttk::scrollbar $view.scroll -orient vertical -command [list $view.text yview]
        pack $view.scroll -side right -fill y;pack $view.text -fill both -expand 1
        $view.text insert end "Scope (literal IDs; OR within each dimension, AND across dimensions):\n[scopeJson [dict get $context scope]]\n\nAvailability diagnostics:\n"
        foreach row [dict get $context diagnostics] {$view.text insert end "[dict get $row axis] / [dict get $row id]: [dict get $row reason]\n"}
        $view.text configure -state disabled
    }
}
proc ::GX::LibraryBrowser::focusPage {w page} {
    variable states
    if {![dict exists $states $w page_hosts $page] || [dict get $states $w closing]} {error {Library page is unavailable}}
    guard $w
    set root [dict get $states $w page_hosts $page]
    set child $root
    while {$child ne [dict get $states $w owner]} {
        set parent [winfo parent $child]
        if {[winfo class $parent] eq {TNotebook} && $child in [$parent tabs]} {$parent select $child}
        set child $parent
    }
    switch -- $page {
        records {set target [pageRoot $w records].search.query}
        sources {set target [pageRoot $w sources].lookup.query}
        catalog {set target [pageRoot $w catalog].body.entries.filter.query}
        manual {set target [manualRoot $w].identity.type}
    }
    if {[winfo exists $target]} {::GX::uiFieldFocusWhenMapped $root $target 0}
    return $page
}
# Historical internal callers receive the same original Viewer, never a second
# Library workspace. A legacy installed design must be upgraded explicitly.
proc ::GX::LibraryBrowser::open {{parent .}} {
    variable states
    dict for {controller state} $states {
        if {[dict get $state owner] eq $parent} {focusPage $controller records;return $parent}
    }
    set window [::GX::viewerOpen viewer.scientific_library_workspace scientific_library_workspace {}]
    if {![llength [info commands ::GX::viewerGuiDesignLibraryPage]]} {error {Update Scientific Libraries to the compatible unified Viewer; embedded pages are unavailable}}
    after idle [list ::GX::LibraryBrowser::redirectFocus $window scientific_libraries 0]
    return $window
}
proc ::GX::LibraryBrowser::redirectFocus {window group attempt} {
    variable states
    if {![winfo exists $window]} return
    dict for {controller state} $states {
        if {[dict get $state owner] eq $window && [dict get $state group] eq $group} {
            ::GX::viewerGuiDesignLibraryPage $window $group records
            return
        }
    }
    if {[dict exists $::GX::ViewerGui::instances $window design]} {
        set supported 0
        foreach component [dict get $::GX::ViewerGui::instances $window design components] {
            if {[dict get $component type] eq {library_browser} && [dict get $component properties group] eq $group} {set supported 1;break}
        }
        if {!$supported} {tk_messageBox -parent $window -icon info -title {Scientific Libraries update required} -message {This installed Viewer has no integrated Library pages. Update the Scientific Libraries module to a compatible unified design.};return}
    }
    if {$attempt>=600} {return}
    after 50 [list ::GX::LibraryBrowser::redirectFocus $window $group [expr {$attempt+1}]]
}
proc ::GX::LibraryBrowser::draftSnapshot {w} {
    if {[catch {
        set p [manualRoot $w]
        set snapshot [list [manualParameters $w 1] [$p.suggestions.paste get 1.0 end-1c] $::GX::LibraryBrowser::manualInclude($w)]
        foreach key {relation source kind evidence} {lappend snapshot [$p.suggestions.claim.$key get]}
        lappend snapshot [dict get $::GX::LibraryBrowser::states $w manual_selected]
        lappend snapshot [::GX::datasetPublicationV2DictDefault [dict get $::GX::LibraryBrowser::states $w] table_rows {}]
        lappend snapshot [expr {[winfo exists $p.fields.content.template]?[$p.fields.content.template get]:{}}]
    }]} {return changed-unreviewed-candidate-paste}
    return $snapshot
}
proc ::GX::LibraryBrowser::canClose {w {message {Close and discard the unsaved manual draft?}}} {
    variable states
    if {![dict exists $states $w]} {return 1}
    if {[draftSnapshot $w] eq [dict get $states $w draft_baseline]} {return 1}
    set answer [tk_messageBox -parent [dict get $states $w owner] -type yesno -icon question -title {Unsaved Library draft} -message $message -detail {Choose No to keep the draft.}]
    return [expr {$answer eq {yes}}]
}
proc ::GX::LibraryBrowser::inlineView {w key page title} {
    variable states
    focusPage $w $page
    set host [dict get $states $w page_hosts $page]
    set view $host.view[incr ::GX::LibraryBrowser::serial]
    ttk::frame $view -padding 6
    ttk::frame $view.navigation
    ttk::label $view.navigation.title -text $title -width 1 -anchor w
    ttk::button $view.navigation.back -text {Back to page} -command [list ::GX::LibraryBrowser::inlineClose $w $view]
    pack $view.navigation.back -side right -padx 4
    pack $view.navigation.title -side left -fill x -expand 1
    pack $view.navigation -fill x -pady 4
    bind $view.navigation <Configure> [list ::GX::LibraryBrowser::inlineLayout $view %w]
    set stack [::GX::datasetPublicationV2DictDefault [dict get $states $w view_stacks] $page {}]
    foreach child [winfo children $host] {pack forget $child}
    pack $view -fill both -expand 1
    lappend stack $view
    dict set states $w view_stacks $page $stack
    dict set states $w inline_views $view [dict create page $page key $key]
    dict set states $w named_views $key $view
    bind $view <Destroy> [list ::GX::LibraryBrowser::inlineDestroyed $w $view %W]
    return $view
}
proc ::GX::LibraryBrowser::inlineLayout {view width} {
    if {[winfo exists $view.navigation.title]} {$view.navigation.title configure -wraplength [expr {max(120,$width-[winfo reqwidth $view.navigation.back]-24)}]}
}
proc ::GX::LibraryBrowser::viewFor {w key} {return [dict get $::GX::LibraryBrowser::states $w named_views $key]}
proc ::GX::LibraryBrowser::inlineClose {w view} {
    if {[dict exists $::GX::LibraryBrowser::states $w pdf_views $view]} {pdfClose $w $view} else {catch {destroy $view}}
}
proc ::GX::LibraryBrowser::inlineDestroyed {w view actual} {
    variable states
    if {$view ne $actual || ![dict exists $states $w inline_views $view]} return
    set info [dict get $states $w inline_views $view];set page [dict get $info page]
    dict unset states $w inline_views $view
    set key [dict get $info key]
    if {[dict exists $states $w named_views $key] && [dict get $states $w named_views $key] eq $view} {dict unset states $w named_views $key}
    if {[dict exists $info allocation_id] && ![dict exists $states $w pdf_views $view]} {catch {releaseAllocation $w [dict get $info allocation_id]}}
    set keep {};foreach item [dict get $states $w view_stacks $page] {if {$item ne $view && [winfo exists $item]} {lappend keep $item}}
    dict set states $w view_stacks $page $keep
    if {[dict get $states $w destroyed]} return
    set host [dict get $states $w page_hosts $page]
    if {![winfo exists $host]} return
    catch {
        foreach child [winfo children $host] {pack forget $child}
        if {[llength $keep]} {pack [lindex $keep end] -fill both -expand 1} else {pack $host.body -fill both -expand 1}
    }
}
proc ::GX::LibraryBrowser::closed {w actual} {
    variable states
    if {![dict exists $states $w] || $actual ne [dict get $states $w owner]} return
    dict set states $w destroyed 1
    recordCancel $w
    catch {galleryClear $w}
    set state [dict get $states $w]
    if {[dict get $state request] ne {}} {catch {::GX::scriptJobRequestCancel [dict get $state request]}}
    set held {}
    dict for {view media} [dict get $state pdf_views] {
        lappend held [dict get $media allocation_id]
        catch {pdfClose $w $view}
    }
    foreach allocation [dict get $state allocations] {
        if {[dict get $allocation id] in $held} continue
        catch {::GX::resourceManagementRelease [dict get $allocation id]};catch {::GX::resourceManagementCleanup [list [dict get $allocation id]]}
    }
    dict unset states $w
    unset -nocomplain ::GX::LibraryBrowser::manualInclude($w)
}
proc ::GX::LibraryBrowser::close {w} {
    # The owning GUI Host closes its own window. This only retires this
    # embedded controller and never destroys or repurposes the Viewer shell.
    if {![dict exists $::GX::LibraryBrowser::states $w]} return
    closed $w [dict get $::GX::LibraryBrowser::states $w owner]
}
proc ::GX::LibraryBrowser::releaseAllocation {w id} {
    variable states
    ::GX::resourceManagementRelease $id
    ::GX::resourceManagementCleanup [list $id]
    if {[dict exists $states $w]} {
        set keep {};foreach allocation [dict get $states $w allocations] {if {[dict get $allocation id] ne $id} {lappend keep $allocation}}
        dict set states $w allocations $keep
    }
}
proc ::GX::LibraryBrowser::pdfOpen {w view allocation source title} {
    variable states
    if {![llength [info commands ::GX::datasetMediaViewerOpenArtifact]]} {error {This CORE has no managed Library PDF reader; install the compatible framework revision.}}
    if {[dict get $states $w closing]} {error {Library Browser is closing its readers}}
    if {![winfo exists $view]} {error {PDF consultation requires an existing embedded Library view}}
    if {[winfo exists $view.identity]} {wrapLabel $view.identity}
    frame $view.pdf -container 1 -width 1 -height 1 -highlightthickness 0
    pack $view.pdf -fill both -expand 1
    ttk::frame $view.actions
    ttk::button $view.actions.external -text {Open original copy externally…} -command [list ::GX::LibraryBrowser::externalOpen [dict get $source path]]
    ttk::button $view.actions.close -text Close -command [list ::GX::LibraryBrowser::pdfRequestClose $w $view]
    flow $view.actions
    pack $view.actions -side bottom -fill x -before $view.pdf
    update idletasks
    if {[catch {::GX::datasetMediaViewerOpenArtifact $source $view.pdf $title} owner options]} {
        catch {destroy $view};return -options $options $owner
    }
    dict set states $w pdf_views $view [dict create owner $owner allocation_id [dict get $allocation id] allocation $allocation source $source closing 0]
    bind $view <Destroy> +[list ::GX::LibraryBrowser::pdfDestroyed $w $view %W]
    status $w {Read-only PDF consultation; original source unchanged.}
    return $owner
}
proc ::GX::LibraryBrowser::pdfRequestClose {w view} {run $w {pdfClose $w $view}}
proc ::GX::LibraryBrowser::pdfDestroyed {w view actual} {
    if {$view ne $actual || ![dict exists $::GX::LibraryBrowser::states $w pdf_views $view]} return
    if {[catch {pdfClose $w $view} reason]} {status $w "PDF cleanup pending: $reason"}
}
proc ::GX::LibraryBrowser::pdfClose {w view} {
    variable states
    if {![dict exists $states $w pdf_views $view]} {catch {destroy $view};return}
    set media [dict get $states $w pdf_views $view]
    if {[dict get $media closing]} return
    dict set states $w pdf_views $view closing 1
    # The existing owner may retire asynchronously. Its callback is the only
    # authority to release bytes, and captures the allocation beyond UI lifetime.
    set callback [list ::GX::LibraryBrowser::pdfRetired $w $view [dict get $media allocation]]
    if {[catch {::GX::datasetViewerClose [dict get $media owner] $callback} message options]} {
        if {[dict exists $states $w pdf_views $view]} {dict set states $w pdf_views $view closing 0}
        return -options $options $message
    }
    if {[winfo exists $view.actions]} {foreach child [winfo children $view.actions] {catch {$child state disabled}}}
    status $w {Closing PDF reader before releasing its managed source…}
}
proc ::GX::LibraryBrowser::pdfRetired {w view allocation} {
    variable states
    if {[dict exists $states $w pdf_views $view]} {dict unset states $w pdf_views $view}
    if {[catch {releaseAllocation $w [dict get $allocation id]} reason]} {status $w "PDF reader closed; Resource cleanup pending: $reason"}
    catch {destroy $view}
}
proc ::GX::LibraryBrowser::wrapLabel {widget} {
    $widget configure -width 1
    bind $widget <Configure> [list ::GX::LibraryBrowser::wrapLabelWidth $widget %w]
}
proc ::GX::LibraryBrowser::wrapLabelWidth {widget width} {
    if {![winfo exists $widget]} return
    set padding [$widget cget -padding]
    set left [lindex $padding 0];if {$left eq {}} {set left 0}
    set right [expr {[llength $padding]>=3?[lindex $padding 2]:$left}]
    set wrap [expr {max(80,$width-max(8,$left+$right))}]
    if {[$widget cget -wraplength]!=$wrap} {$widget configure -wraplength $wrap}
}
proc ::GX::LibraryBrowser::flow {frame} {
    $frame configure -width 1
    grid propagate $frame 0
    bind $frame <Configure> [list ::GX::LibraryBrowser::flowLayout $frame %w]
    foreach child [winfo children $frame] {
        set callback [list ::GX::LibraryBrowser::flowSchedule $frame]
        if {$callback ni [split [bind $child <Configure>] \n]} {bind $child <Configure> +$callback}
    }
    bind $frame <Destroy> [list ::GX::LibraryBrowser::flowDestroyed $frame %W]
    flowLayout $frame [expr {max(120,[winfo width $frame])}]
}
proc ::GX::LibraryBrowser::flowSchedule {frame} {
    variable flowPending
    if {![winfo exists $frame] || [dict exists $flowPending $frame]} return
    dict set flowPending $frame [after idle [list ::GX::LibraryBrowser::flowApply $frame]]
}
proc ::GX::LibraryBrowser::flowApply {frame} {
    variable flowPending
    if {[dict exists $flowPending $frame]} {dict unset flowPending $frame}
    if {[winfo exists $frame]} {flowLayout $frame [winfo width $frame]}
}
proc ::GX::LibraryBrowser::flowDestroyed {frame actual} {
    variable flowPending
    if {$actual eq $frame && [dict exists $flowPending $frame]} {after cancel [dict get $flowPending $frame];dict unset flowPending $frame}
}
proc ::GX::LibraryBrowser::flowLayout {frame width} {
    if {![winfo exists $frame]} return
    set result [::GX::uiFieldControlsLayout $frame $width]
    set height [dict get $result height]
    if {[$frame cget -height]!=$height} {$frame configure -height $height}
}
proc ::GX::LibraryBrowser::galleryClear {w} {
    variable states
    if {![dict exists $states $w]} return
    if {[dict get $states $w gallery_active]} {
        catch {::GX::scriptJobRequestCancel [dict get $states $w request]}
        dict set states $w request {};dict set states $w generation [expr {[dict get $states $w generation]+1}]
    }
    foreach allocation [dict get $states $w gallery_allocations] {catch {releaseAllocation $w $allocation}}
    dict set states $w gallery_allocations {}
    set strip [pageRoot $w records].detail.resources.gallery
    if {[winfo exists $strip]} {foreach child [winfo children $strip] {destroy $child}}
    foreach image [dict get $states $w gallery_images] {catch {image delete $image}}
    dict set states $w gallery_images {};dict set states $w gallery_active 0;dict set states $w gallery_queue {}
    set button [pageRoot $w records].detail.resources.loadGallery
    if {[winfo exists $button]} {$button configure -text {Show local image thumbnails}}
}
proc ::GX::LibraryBrowser::galleryLoad {w} {
    variable states
    run $w {
        if {[dict get $states $w gallery_active]} {galleryClear $w;status $w {Thumbnail request cancelled. Original Library resources are unchanged.};return}
        if {[dict get $states $w request] ne {} && ![dict get $states $w gallery_active]} {error {Wait for the current request or cancel it before loading thumbnails}}
        set reference [dict get $states $w selected_reference]
        set resources [dict get $states $w displayed_resources]
        galleryClear $w
        set queue {};set id 0
        foreach row $resources {
            incr id
            set resource [dict get $row resource]
            if {[dict get $resource availability] ne {local} || ![string match image/* [::GX::datasetPublicationV2DictDefault $resource media_type {}]]} continue
            lappend queue [list $id $row]
            if {[llength $queue]==4} break
        }
        dict set states $w gallery_queue $queue
        dict set states $w gallery_count 0;dict set states $w gallery_failures 0
        dict set states $w gallery_active 1
        [pageRoot $w records].detail.resources.loadGallery configure -text {Cancel thumbnails}
        galleryNext $w
    }
}
proc ::GX::LibraryBrowser::galleryNext {w} {
    variable states
    set queue [dict get $states $w gallery_queue]
    if {$queue eq {}} {
        dict set states $w gallery_active 0
        [pageRoot $w records].detail.resources.loadGallery configure -text {Show local image thumbnails}
        status $w "[dict get $states $w gallery_count] local image thumbnails • [dict get $states $w gallery_failures] unavailable previews • exact source SHA retained; no network or Session changes"
        return
    }
    lassign [lindex $queue 0] id row
    set resource [dict get $row resource]
    dict set states $w gallery_queue [lrange $queue 1 end]
    set allocation [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime viewer retention_seconds 0]]
    set allocationId [dict get $allocation id]
    dict set states $w gallery_allocations [list $allocationId]
    set state [dict get $states $w];dict lappend state allocations $allocation;dict set states $w $state
    if {[catch {
        set reference [dict get $states $w selected_reference]
        set generation [dict get $states $w generation]
        set parameters [::GX::LibraryEntryAcquisitionDispatchAPIv1::_stageParameters \
            [dict create reference [dict get $row reference] resource_index [dict get $row index]] $allocation]
        set callback [list ::GX::LibraryBrowser::galleryStaged $w $generation $reference $id [dict get $resource role] $allocationId]
        dict set states $w request [::GX::ScientificLibraryManagerAPIv1::libraryRequest domain \
            [list stage [scopedJson $w $parameters]] $callback]
        status $w {Reading the original Library image…}
    } reason]} {
        catch {releaseAllocation $w $allocationId}
        dict set states $w gallery_allocations {}
        dict set states $w gallery_failures [expr {[dict get $states $w gallery_failures]+1}]
        galleryNext $w
    }
}
proc ::GX::LibraryBrowser::galleryStaged {w generation reference id role allocationId response} {
    variable states
    if {![dict exists $states $w] || [dict get $states $w generation]!=$generation || ![dict get $states $w gallery_active]} return
    dict set states $w request {}
    if {[catch {guard $w}]} {galleryClear $w;return}
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set staged [dict get $response result]
        ::GX::LibraryEntryAcquisitionDispatchAPIv1::_verifyContext $staged
        set maximum [::GX::previewSetting image_max_source_bytes]
        set stream [::open [dict get $staged source_path] rb]
        try {set bytes [read $stream [expr {$maximum+1}]]} finally {::close $stream}
        if {[string length $bytes]>$maximum} {error {Image exceeds configured preview byte limit}}
        # The shared conversion consumes only the bounded in-memory bytes; it
        # does not retain a path/lease and needs no disk-derived thumbnail.
        releaseAllocation $w $allocationId
        dict set states $w gallery_allocations {}
        set callback [list ::GX::LibraryBrowser::galleryReply $w $generation $reference $id $role [dict get $staged sha256]]
        dict set states $w request [::GX::datasetPreviewImageMemory $bytes $callback]
        status $w {Preparing bounded local image thumbnail with the shared media owner…}
    } reason]} {
        catch {releaseAllocation $w $allocationId}
        dict set states $w gallery_allocations {}
        dict set states $w gallery_failures [expr {[dict get $states $w gallery_failures]+1}]
        galleryNext $w
    }
}
proc ::GX::LibraryBrowser::galleryReply {w generation reference id role expected response} {
    variable states
    if {![dict exists $states $w] || [dict get $states $w generation]!=$generation || ![dict get $states $w gallery_active] || [dict get $states $w selected_reference] ne $reference} return
    dict set states $w request {}
    if {[catch {guard $w}]} {galleryClear $w;return}
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set result [dict get $response result]
        if {[dict get $result original_sha256] ne $expected} {error {Image source identity changed}}
        set original [image create photo -data [binary decode base64 [dict get $result data_base64]]]
        set factor [expr {max(1,int(ceil(max([image width $original]/120.0,[image height $original]/90.0))))}]
        set thumbnail [image create photo];$thumbnail copy $original -subsample $factor $factor;image delete $original;unset original
        set state [dict get $states $w];dict lappend state gallery_images $thumbnail;dict set states $w $state
        set strip [pageRoot $w records].detail.resources.gallery
        set count [dict get $states $w gallery_count]
        ttk::button $strip.item$count -image $thumbnail -compound top -text $role -command [list ::GX::LibraryBrowser::galleryOpen $w $reference $id]
        dict set states $w gallery_count [expr {$count+1}]
        flow $strip
    } reason]} {
        if {[info exists original]} {catch {image delete $original}}
        dict set states $w gallery_failures [expr {[dict get $states $w gallery_failures]+1}]
    }
    galleryNext $w
}
proc ::GX::LibraryBrowser::galleryOpen {w reference id} {
    variable states
    run $w {
        if {[dict get $states $w selected_reference] ne $reference} {error {Image selection belongs to an earlier Library revision}}
        set tree [pageRoot $w records].detail.resources.values.tree
        if {![$tree exists $id]} {resourceFilter $w image}
        $tree selection set $id
        openResource $w
    }
}
proc ::GX::LibraryBrowser::imageDisplay {view original} {
    ttk::frame $view.picture
    canvas $view.picture.canvas -highlightthickness 0 -width 1 -height 1
    ttk::scrollbar $view.picture.x -orient horizontal -command [list $view.picture.canvas xview]
    ttk::scrollbar $view.picture.y -orient vertical -command [list $view.picture.canvas yview]
    $view.picture.canvas configure -xscrollcommand [list $view.picture.x set] -yscrollcommand [list $view.picture.y set]
    grid $view.picture.canvas -row 0 -column 0 -sticky nsew
    grid $view.picture.y -row 0 -column 1 -sticky ns
    grid $view.picture.x -row 1 -column 0 -sticky ew
    grid rowconfigure $view.picture 0 -weight 1;grid columnconfigure $view.picture 0 -weight 1
    pack $view.picture -fill both -expand 1
    set shown [image create photo]
    $view.picture.canvas create image 0 0 -anchor nw -image $shown
    ttk::frame $view.imageActions
    ttk::button $view.imageActions.fit -text {Fit image} -command [list ::GX::LibraryBrowser::imageScale $view $original $shown fit]
    ttk::button $view.imageActions.original -text {Original pixels} -command [list ::GX::LibraryBrowser::imageScale $view $original $shown original]
    pack $view.imageActions.fit $view.imageActions.original -side left -padx 4;pack $view.imageActions -fill x
    bind $view.picture.canvas <Configure> [list ::GX::LibraryBrowser::imageScale $view $original $shown fit]
    bind $view <Destroy> +[list ::GX::LibraryBrowser::imageClosed $view %W $original]
    bind $view <Destroy> +[list ::GX::LibraryBrowser::imageClosed $view %W $shown]
    imageScale $view $original $shown original
}
proc ::GX::LibraryBrowser::imageScale {view original shown mode} {
    if {![winfo exists $view.picture.canvas]} return
    set factor 1
    if {$mode eq {fit}} {
        set x [expr {double([image width $original])/max(1,[winfo width $view.picture.canvas])}]
        set y [expr {double([image height $original])/max(1,[winfo height $view.picture.canvas])}]
        set factor [expr {max(1,int(ceil(max($x,$y))))}]
    }
    $shown blank;$shown copy $original -subsample $factor $factor
    $view.picture.canvas configure -scrollregion [list 0 0 [image width $shown] [image height $shown]]
}
proc ::GX::LibraryBrowser::buildRecords {w} {
    set p [pageRoot $w records]
    ttk::frame $p.search
    ttk::label $p.search.label -text Search
    ttk::entry $p.search.query -width 24
    ttk::label $p.search.libraryLabel -text Library
    ttk::combobox $p.search.library -state readonly -width 24 -postcommand [list ::GX::LibraryBrowser::recordLibraries $w]
    $p.search.library set {All libraries}
    bind $p.search.library <<ComboboxSelected>> [list ::GX::LibraryBrowser::refresh $w]
    recordLibraries $w [dict get $::GX::LibraryBrowser::states $w scope_context]
    ttk::combobox $p.search.type -values [linsert [dict keys [dict get $::GX::LibraryBrowser::states $w schemas record_types]] 0 {All record types}] -state readonly -width 20
    $p.search.type set {All record types}
    ttk::button $p.search.go -text Search -command [list ::GX::LibraryBrowser::refresh $w]
    ttk::frame $p.search.pages
    ttk::button $p.search.pages.previous -text Previous -command [list ::GX::LibraryBrowser::page $w -100]
    ttk::button $p.search.pages.next -text Next -command [list ::GX::LibraryBrowser::page $w 100]
    pack $p.search.pages.previous $p.search.pages.next -side left -padx {0 3}
    pack $p.search.label $p.search.query $p.search.libraryLabel $p.search.library $p.search.type $p.search.go $p.search.pages -side left -padx 3
    pack $p.search -fill x
    flow $p.search
    bind $p.search.query <Return> [list ::GX::LibraryBrowser::refresh $w]
    table $p.list {library_id entry_id record_type label};pack $p.list -fill both -expand 1 -pady 5
    $p.list.tree configure -displaycolumns {label library_id record_type entry_id}
    bind $p.list.tree <<TreeviewSelect>> [list ::GX::LibraryBrowser::inspectSelection $w]
    menu $p.list.menu -tearoff 0
    $p.list.menu add command -label {Import to Session…} -command [list ::GX::LibraryBrowser::acquire $w]
    $p.list.menu add command -label {Edit manual entry…} -command [list ::GX::LibraryBrowser::recordAction $w edit]
    bind $p.list.tree <Button-3> [list ::GX::LibraryBrowser::recordsMenu $w %x %y %X %Y]
    bind $p.list.tree <Shift-F10> [list ::GX::LibraryBrowser::recordsMenu $w -1 -1 %X %Y]
    ::GX::uiFieldComponentCreate $p.detail tabs {} {} {};pack $p.detail -fill both -expand 1
    foreach {tab label} {properties {Typed properties and provenance} related {Incoming / outgoing relations} resources {Images and documents}} {ttk::frame $p.detail.$tab;$p.detail add $p.detail.$tab -text $label}
    table $p.detail.properties.values {field value};pack $p.detail.properties.values -fill both -expand 1
    set properties $p.detail.properties.values.tree
    bind $properties <Double-1> [list ::GX::LibraryBrowser::showPropertyValue $w]
    bind $properties <Return> [list ::GX::LibraryBrowser::showPropertyValue $w]
    ttk::frame $p.detail.related.actions
    ttk::button $p.detail.related.actions.open -text {Open selected related entry} -command [list ::GX::LibraryBrowser::follow $w]
    ttk::button $p.detail.related.actions.acquire -text {Import selected related entries…} -command [list ::GX::LibraryBrowser::acquireRelated $w]
    ttk::button $p.detail.related.actions.back -text Back -command [list ::GX::LibraryBrowser::back $w]
    ttk::button $p.detail.related.actions.forward -text Forward -command [list ::GX::LibraryBrowser::forward $w]
    pack $p.detail.related.actions.open $p.detail.related.actions.back $p.detail.related.actions.forward $p.detail.related.actions.acquire -side left -padx 3;pack $p.detail.related.actions -fill x
    flow $p.detail.related.actions
    ttk::frame $p.detail.related.filters
    ttk::combobox $p.detail.related.filters.direction -values {both outgoing incoming} -state readonly -width 10;$p.detail.related.filters.direction set both
    ttk::combobox $p.detail.related.filters.type -values [linsert [dict keys [dict get $::GX::LibraryBrowser::states $w schemas relations]] 0 {All relation types}] -state readonly -width 25;$p.detail.related.filters.type set {All relation types}
    ttk::entry $p.detail.related.filters.source -width 16
    ttk::button $p.detail.related.filters.query -text Filter -command [list ::GX::LibraryBrowser::relatedRefresh $w 0]
    ttk::button $p.detail.related.filters.previous -text Previous -command [list ::GX::LibraryBrowser::relatedPage $w -100]
    ttk::button $p.detail.related.filters.next -text Next -command [list ::GX::LibraryBrowser::relatedPage $w 100]
    ttk::label $p.detail.related.filters.sourceLabel -text Source
    grid $p.detail.related.filters.direction -row 0 -column 0 -sticky ew -padx 2 -pady 2
    grid $p.detail.related.filters.type -row 0 -column 1 -columnspan 4 -sticky ew -padx 2 -pady 2
    grid $p.detail.related.filters.sourceLabel -row 1 -column 0 -sticky w -padx 2
    foreach {control column} {source 1 query 2 previous 3 next 4} {grid $p.detail.related.filters.$control -row 1 -column $column -sticky ew -padx 2 -pady 2}
    grid columnconfigure $p.detail.related.filters 1 -weight 1
    pack $p.detail.related.filters -fill x
    table $p.detail.related.values {relation_type direction target_kind target_container target_id revision target_sha256 source_id resolution scope evidence};pack $p.detail.related.values -fill both -expand 1
    ttk::frame $p.detail.resources.filters
    foreach {key label} {all All image Images document Documents} {
        ttk::button $p.detail.resources.filters.$key -text $label -command [list ::GX::LibraryBrowser::resourceFilter $w $key]
        pack $p.detail.resources.filters.$key -side left -padx 3
    }
    ttk::label $p.detail.resources.filters.count -padding 4
    pack $p.detail.resources.filters.count -side left
    pack $p.detail.resources.filters -fill x
    ttk::button $p.detail.resources.loadGallery -text {Show local image thumbnails} -command [list ::GX::LibraryBrowser::galleryLoad $w]
    pack $p.detail.resources.loadGallery -anchor w -pady 3
    ttk::frame $p.detail.resources.gallery
    pack $p.detail.resources.gallery -fill x
    table $p.detail.resources.values {name role availability media_type};pack $p.detail.resources.values -fill both -expand 1
    bind $p.detail.resources.values.tree <Double-1> [list ::GX::LibraryBrowser::openResource $w]
    ttk::button $p.detail.resources.open -text {Open selected file} -command [list ::GX::LibraryBrowser::openResource $w]
    pack $p.detail.resources.open -anchor w -pady 3
    ttk::frame $p.actions
    ttk::button $p.actions.acquire -text {Import to Session…} -command [list ::GX::LibraryBrowser::acquire $w]
    ttk::button $p.actions.displayed -text {Import displayed record…} -command [list ::GX::LibraryBrowser::acquireDisplayed $w]
    ttk::button $p.actions.edit -text {Edit manual entry…} -command [list ::GX::LibraryBrowser::edit $w]
    ttk::button $p.actions.receipt -text {Last receipt} -command [list ::GX::LibraryBrowser::showReceipt $w]
    pack $p.actions.acquire $p.actions.displayed $p.actions.edit $p.actions.receipt -side left -padx 3;pack $p.actions -fill x
    flow $p.actions
    pack configure $p.actions -after $p.search
    ttk::label $p.displayed -text {Displayed record: none} -padding 4
    pack $p.displayed -fill x -before $p.detail
    wrapLabel $p.displayed
    foreach tree [list $p.list.tree $p.detail.properties.values.tree $p.detail.related.values.tree $p.detail.resources.values.tree] {$tree configure -height 5}
}
proc ::GX::LibraryBrowser::recordLibraries {w {context {}}} {
    variable states
    set field [pageRoot $w records].search.library
    if {$context eq {}} {set context [scopeDescribe $w]}
    set labels [dict create {All libraries} {}]
    foreach row [dict get $context record_libraries] {
        set id [dict get $row library_id]
        set label [dict get $row label]
        if {[dict exists $labels $label]} {append label " ($id)"}
        dict set labels $label $id
    }
    dict set states $w record_libraries $labels
    $field configure -values [dict keys $labels]
    if {![dict exists $labels [$field get]]} {$field set {All libraries}}
    return $labels
}
proc ::GX::LibraryBrowser::showRecordLibrary {w id} {
    set p [pageRoot $w records]
    dict for {label libraryId} [recordLibraries $w] {
        if {$libraryId ne $id} continue
        $p.search.library set $label
        $p.search.type set {All record types}
        $p.search.query delete 0 end
        return [refresh $w]
    }
    error {The requested catalog is unavailable. Use Configuration → Libraries to install or enable it.}
}
proc ::GX::LibraryBrowser::refresh {w {offset 0}} {
    variable states
    run $w {
        set p [pageRoot $w records];set type [$p.search.type get];if {$type eq {All record types}} {set type {}}
        set library [dict get $states $w record_libraries [$p.search.library get]]
        set views [expr {[literalValue [dict get $states $w] record_view_actions] ne {} ? {true} : {false}}]
        set parameters [format {{"query":%s,"record_type":%s,"library_id":%s,"offset":%d,"limit":100,"structure_views":%s}} [str [$p.search.query get]] [str $type] [str $library] $offset $views]
        recordRequest $w search $parameters {Loading Library records…} [list ::GX::LibraryBrowser::showSearch $w $offset $library]
    }
}
proc ::GX::LibraryBrowser::showSearch {w offset library result} {
    variable states
    set p [pageRoot $w records]
    $p.list.tree configure -displaycolumns [expr {$library eq {} ?
        {label library_id record_type entry_id} : {label record_type entry_id}}]
    dict set states $w rows [dict get $result records];dict set states $w offset $offset
    $p.list.tree delete [$p.list.tree children {}]
    set index 0;foreach row [dict get $result records] {$p.list.tree insert {} end -id [incr index] -values [list [dict get $row library_id] [dict get $row entry_id] [dict get $row record_type] [dict get $row label]]}
    set unavailable [literalValue $result unavailable_libraries]
    dict set states $w unavailable_libraries $unavailable
    set message "[llength [dict get $result records]] / [dict get $result total] persistent records • [llength $unavailable] unavailable Libraries • offset $offset"
    if {$::GX::currentSession eq {}} {append message { • Open a Session to import records}}
    foreach warning [dict get $states $w included_catalog_warnings] {append message "\n$warning"}
    status $w $message
}
proc ::GX::LibraryBrowser::showPropertyValue {w} {
    run $w {
        set tree [pageRoot $w records].detail.properties.values.tree
        set item [lindex [$tree selection] 0]
        if {$item eq {}} return
        lassign [$tree item $item -values] label value
        set view [inlineView $w record_value records $label]
        text $view.value -wrap word -width 1 -yscrollcommand [list $view.scroll set]
        ttk::scrollbar $view.scroll -orient vertical -command [list $view.value yview]
        pack $view.scroll -side right -fill y
        pack $view.value -fill both -expand 1
        $view.value insert end $value
        $view.value configure -state disabled
    }
}
proc ::GX::LibraryBrowser::page {w delta} {
    set offset [literalValue [dict get $::GX::LibraryBrowser::states $w] offset 0]
    refresh $w [expr {max(0,$offset+$delta)}]
}
proc ::GX::LibraryBrowser::selectedRecordRow {w} {
    set ids [[pageRoot $w records].list.tree selection]
    if {[llength $ids]!=1} {error {Select exactly one record to inspect}}
    return [lindex [dict get $::GX::LibraryBrowser::states $w rows] [expr {[lindex $ids 0]-1}]]
}
proc ::GX::LibraryBrowser::reference {w} {
    return [dict remove [selectedRecordRow $w] label structure_views content_contract]
}
proc ::GX::LibraryBrowser::inspectSelection {w} {
    variable states
    set p [pageRoot $w records]
    if {[dict get $states $w record_operation] eq {search} || ![llength [$p.list.tree selection]]} return
    recordCancel $w
    if {[llength [$p.list.tree selection]]==1} {
        # Arrow keys can change several rows before the user stops.
        dict set states $w record_timer [after 55 [list ::GX::LibraryBrowser::inspect $w [reference $w]]]
    }
    recordControls $w
}
proc ::GX::LibraryBrowser::recordCancel {w} {
    variable states
    variable serial
    set timer [dict get $states $w record_timer]
    set request [dict get $states $w record_request]
    set allocation [dict get $states $w record_allocation]
    dict set states $w record_generation [incr serial]
    dict set states $w record_timer {}
    dict set states $w record_request {}
    dict set states $w record_operation {}
    dict set states $w record_allocation {}
    if {$timer ne {}} {after cancel $timer}
    if {$request ne {}} {::GX::scriptJobRequestCancel $request}
    if {$allocation ne {}} {catch {releaseAllocation $w $allocation}}
}
proc ::GX::LibraryBrowser::recordControls {w} {
    variable states
    set p [pageRoot $w records]
    set entry [literalValue [dict get $states $w] selected_entry]
    set busy [expr {[dict get $states $w record_operation] ne {} || [dict get $states $w record_timer] ne {}}]
    set ready [expr {$entry ne {} && !$busy}]
    $p.actions.edit configure -state [expr {$ready && ![literalValue $entry read_only 0] ? {normal} : {disabled}}]
    $p.detail.related.actions.open configure -state [expr {$ready ? {normal} : {disabled}}]
    $p.detail.resources.open configure -state [expr {$ready ? {normal} : {disabled}}]
    $p.actions.acquire configure -state [expr {$::GX::currentSession ne {} && !$busy ? {normal} : {disabled}}]
    foreach control [list $p.actions.displayed $p.detail.related.actions.acquire] {
        $control configure -state [expr {$ready && $::GX::currentSession ne {} ? {normal} : {disabled}}]
    }
}
proc ::GX::LibraryBrowser::recordRequest {w operation parameters message callback {allocation {}}} {
    variable states
    recordCancel $w
    set generation [dict get $states $w record_generation]
    dict set states $w record_operation $operation
    dict set states $w record_allocation $allocation
    recordControls $w
    status $w $message
    try {
        set worker [::GX::ScientificLibraryManagerAPIv1::libraryRequest domain \
            [list $operation [scopedJson $w $parameters]] [list ::GX::LibraryBrowser::recordReply $w $generation $callback]]
        dict set states $w record_request $worker
    } on error {reason options} {
        recordCancel $w
        recordControls $w
        return -options $options $reason
    }
}
proc ::GX::LibraryBrowser::recordReply {w generation callback response} {
    variable states
    # Replies can outlive a selection, the viewer, or its Session context.
    if {![dict exists $states $w] || $generation != [dict get $states $w record_generation]} return
    set allocation [dict get $states $w record_allocation]
    dict set states $w record_request {}
    dict set states $w record_operation {}
    dict set states $w record_allocation {}
    if {[catch {
        guard $w
        recordControls $w
        if {![dict get $response ok]} {error [dict get $response error]}
        {*}$callback [dict get $response result]
    } reason]} {
        if {$allocation ne {}} {catch {releaseAllocation $w $allocation}}
        status $w $reason
    }
}
proc ::GX::LibraryBrowser::recordsMenu {w x y rootX rootY} {
    set p [pageRoot $w records]
    set tree $p.list.tree
    if {$y>=0} {
        set id [$tree identify row $x $y]
        if {$id eq {} || [$tree identify region $x $y] ni {cell tree}} return
        if {$id ni [$tree selection]} {$tree selection set $id}
        $tree focus $id
        focus $tree
    } elseif {[llength [$tree selection]]} {
        set id [lindex [$tree selection] 0]
        $tree see $id
        set box [$tree bbox $id]
        set rootX [expr {[winfo rootx $tree]+20}]
        set rootY [expr {[winfo rooty $tree]+([llength $box] ? [lindex $box 1] : 20)}]
    }
    set ids [$tree selection]
    if {![llength $ids]} return
    set type [expr {[llength $ids]==1 ? [dict get [reference $w] record_type] : {}}]
    set writable [expr {$type ne {} && [literalValue [dict get $::GX::LibraryBrowser::states $w schemas record_types $type] manual_entry 1]}]
    set state [expr {$writable ? {normal} : {disabled}}]
    $p.list.menu entryconfigure 1 -state $state
    $p.list.menu delete 2 end
    set contract [expr {[llength $ids]==1 ? [literalValue [selectedRecordRow $w] content_contract] : {}}]
    if {$type eq {electronics.component} && $contract ne {electronics.heatsink}} {
        $p.list.menu add separator
        $p.list.menu add command -label {Open in Component Editor…} -command [list ::GX::LibraryBrowser::recordAction $w openEditor]
        $p.list.menu add command -label {Preview component…} -command [list ::GX::LibraryBrowser::recordAction $w componentPreview]
    }
    if {[llength $ids] == 1} {
        appendRecordPreviewMenu $w $p.list.menu $contract
        appendStructureMenu $w $p.list.menu
        appendRecordEditorMenu $w $p.list.menu
    }
    $p.list.menu entryconfigure 0 -state [expr {$::GX::currentSession eq {} ? {disabled} : {normal}}]
    tk_popup $p.list.menu $rootX $rootY
}
proc ::GX::LibraryBrowser::appendRecordPreviewMenu {w menu contract} {
    if {$contract eq {}} return
    foreach module $::GX::moduleOrder {
        if {[::GX::moduleField $module kind {}] ne {preview}} continue
        set label [::GX::_datasetPreviewGuiLibraryLabel $module $contract]
        if {$label eq {}} continue
        $menu add separator
        $menu add command -label $label -command [list ::GX::LibraryBrowser::openRecordPreview $w $module $contract [reference $w]]
    }
}
proc ::GX::LibraryBrowser::openRecordPreview {w module contract pin} {
    run $w {
        if {[reference $w] ne $pin} {error {The Library selection changed. Open its context menu again.}}
        set allocation [::GX::resourceManagementAllocate scientific_library {kind directory lifetime operation retention_seconds 0}]
        set id [dict get $allocation id]
        try {
            set parameters [::GX::LibraryEntryAcquisitionDispatchAPIv1::_stageParameters \
                [dict create reference $pin resource_index -1] $allocation]
            recordRequest $w stage $parameters {Preparing Library preview…} \
                [list ::GX::LibraryBrowser::showRecordPreview $w $module $contract $pin $id] $id
        } on error {message options} {
            catch {releaseAllocation $w $id}
            return -options $options $message
        }
    }
}
proc ::GX::LibraryBrowser::showRecordPreview {w module contract pin allocation artifact} {
    try {
        if {[reference $w] ne $pin || [dict get $artifact content_contract] ne $contract} {
            error {The selected Library record changed. Open its context menu again.}
        }
        ::GX::LibraryEntryAcquisitionDispatchAPIv1::_verifyContext $artifact
        ::GX::_datasetPreviewGuiOpenLibraryRecord $module [dict get $::GX::LibraryBrowser::states $w owner] $artifact
        status $w {Opened read-only Library preview.}
    } finally {releaseAllocation $w $allocation}
}
proc ::GX::LibraryBrowser::appendRecordEditorMenu {w menu} {
    set pin [reference $w]
    set spec [dict get $::GX::LibraryBrowser::states $w schemas record_types [dict get $pin record_type]]
    set owner [literalValue $spec provider_id]
    set path [::GX::moduleField $owner descriptor {}]
    if {$path eq {} || ![file isfile $path]} return
    set manifest [::GX::parseIni $path]
    set section library_entry_editor
    set selectedContract [literalValue [selectedRecordRow $w] content_contract]
    if {$selectedContract ne {} && [::GX::descriptorValue $manifest $section.$selectedContract api_version {}] eq {1}} {
        append section .$selectedContract
    }
    if {[::GX::descriptorValue $manifest $section api_version {}] ne {1}} return
    if {[::GX::descriptorValue $manifest $section record_type {}] ne [dict get $pin record_type]} return
    set contract [::GX::descriptorValue $manifest $section content_contract {}]
    set module [::GX::descriptorValue $manifest $section viewer_module {}]
    set viewer [::GX::descriptorValue $manifest $section viewer_id {}]
    set title [::GX::descriptorValue $manifest $section label {}]
    if {($selectedContract ne {} && $contract ne $selectedContract) ||
        ($selectedContract eq {} && $contract ne [literalValue $spec content_contract]) ||
        $contract eq {} || $title eq {} ||
        [catch {::GX::viewerProviderEnabled $module $viewer} enabled] || !$enabled} return
    $menu add separator
    $menu add command -label $title -command [list ::GX::LibraryBrowser::openRecordEditor $w $module $viewer $contract $pin]
}
proc ::GX::LibraryBrowser::openRecordEditor {w module viewer contract pin} {
    run $w {
        if {[reference $w] ne $pin} {error {The Library selection changed. Open its context menu again.}}
        set spec [dict get $::GX::LibraryBrowser::states $w schemas record_types [dict get $pin record_type]]
        set declared [literalValue [selectedRecordRow $w] content_contract [literalValue $spec content_contract]]
        if {$declared ne $contract} {error {The record does not match the editor contract.}}
        ::GX::viewerOpen $module $viewer [dict create library_reference $pin library_content_contract $contract]
    }
}
proc ::GX::LibraryBrowser::appendStructureMenu {w menu} {
    variable states
    set row [selectedRecordRow $w]
    set views [literalValue $row structure_views]
    set actions [literalValue [dict get $states $w] record_view_actions]
    set parent [winfo toplevel $w]
    set pin [dict remove $row label structure_views content_contract]
    set separator 0
    dict for {kind action} $actions {
        catch {destroy $menu.$kind}
        set choices [literalValue $views $kind]
        if {![llength $choices]} continue
        if {!$separator} {$menu add separator;set separator 1}
        set module [dict get $::GX::ViewerCommands::windows $parent module]
        set label [dict get [::GX::viewerCommandCatalog $module] $action label]
        if {[llength $choices] == 1} {
            $menu add command -label $label -command [list ::GX::LibraryBrowser::recordStructureCommand $w $kind $action $pin [lindex $choices 0]]
        } else {
            menu $menu.$kind -tearoff 0
            foreach choice $choices {
                $menu.$kind add command -label [dict get $choice label] -command [list ::GX::LibraryBrowser::recordStructureCommand $w $kind $action $pin $choice]
            }
            $menu add cascade -label $label -menu $menu.$kind
        }
    }
}
proc ::GX::LibraryBrowser::recordStructureCommand {w kind action pin choice} {
    variable states
    run $w {
        if {[dict exists $states $w pending_structure]} {error {A structure is already opening}}
        if {[reference $w] ne $pin} {error {The Library selection changed. Open its context menu again.}}
        dict set states $w pending_structure [dict create kind $kind pin $pin choice $choice]
        try {
            set result [::GX::viewerGuiDesignAction [winfo toplevel $w] $action]
            if {[dict get $result status] ne {completed}} {error [literalValue $result message {The structure viewer could not be opened}]}
        } finally {
            if {[dict exists $states $w]} {dict unset states $w pending_structure}
        }
    }
}
proc ::GX::LibraryBrowser::structurePending {w kind} {
    variable states
    if {![dict exists $states $w pending_structure] || [catch {reference $w} pin]} {return 0}
    set selection [dict get $states $w pending_structure]
    return [expr {[dict get $selection kind] eq $kind && [dict get $selection pin] eq $pin}]
}
proc ::GX::LibraryBrowser::openRecordStructure {w kind} {
    variable states
    guard $w
    if {![structurePending $w $kind]} {error {Choose a structure from the selected Library record’s context menu}}
    set choice [dict get $states $w pending_structure choice]
    set selection [dict remove $choice label]
    dict set selection record_label [dict get [selectedRecordRow $w] label]
    set target [dict get {molecule {viewer.molecule_3d molecule_3d} crystal {viewer.crystal_structure crystal_structure_inspector}} $kind]
    return [::GX::viewerOpen {*}$target [dict create library_source $selection]]
}
proc ::GX::LibraryBrowser::recordAction {w action} {
    run $w {
        inspect $w [reference $w] [list $action $w]
    }
}
proc ::GX::LibraryBrowser::inspect {w {reference {}} {callback {}}} {
    run $w {
        if {$reference eq {}} {set reference [reference $w]}
        recordRequest $w inspect_record [format {{"reference":%s}} [object $reference]] \
            {Loading record details…} [list ::GX::LibraryBrowser::showInspection $w $reference $callback]
    }
}
proc ::GX::LibraryBrowser::showInspection {w reference callback result} {
    variable states
    set entry [dict get $result entry]
    if {[dict exists $entry canonical_library_id]} {
        dict set reference library_id [dict get $entry canonical_library_id]
    }
    galleryClear $w
    dict set states $w selected_reference $reference;dict set states $w selected_entry $entry
    recordControls $w
    [pageRoot $w records].displayed configure -text "Displayed: [dict get $entry label] • revision [dict get $entry revision]"
    set p [pageRoot $w records].detail
    set tree $p.properties.values.tree
    $tree delete [$tree children {}]
    set fields [dict get $states $w schemas record_types [dict get $entry record_type] fields]
    dict for {key value} [dict get $entry fields] {
        set definition [literalValue $fields $key]
        if {![literalValue $definition display 1]} continue
        if {$key eq {properties} && [dict get $entry record_type] eq {electronics.component}} {
            foreach property $value {
                set title [dict get $property source_name]
                set shown [literalValue $property source_value [literalValue $property value]]
                if {$shown eq {} && [dict exists $property minimum] && [dict exists $property maximum]} {
                    set shown "[dict get $property minimum] to [dict get $property maximum]"
                }
                if {[literalValue $property unit] ne {} && ![dict exists $property source_value]} {
                    append shown " [dict get $property unit]"
                }
                if {$shown eq {} && [dict exists $property dataset_id]} {set shown [dict get $property dataset_id]}
                $tree insert {} end -values [list $title $shown]
            }
        } else {
            $tree insert {} end -values [list [literalValue $definition label $key] $value]
        }
    }
    dict for {key value} [dict get $entry provenance] {$tree insert {} end -values [list provenance.$key $value]}
    ::GX::uiFieldInspectionColumnsSchedule $tree
    set related [dict get $result related]
    showRelations $w $reference 0 $related
    set rows {}
    if {[dict exists $entry component_resources]} {
        set rows [dict get $entry component_resources]
    } else {
        set index 0
        foreach resource [dict get $entry resources] {lappend rows [dict create reference $reference index $index resource $resource];incr index}
    }
    dict set states $w displayed_resources $rows
    resourceFilter $w [::GX::datasetPublicationV2DictDefault [dict get $states $w] resource_filter all]
    set message "[dict get $entry label] • [dict get $entry record_type] • revision [dict get $entry revision] • [dict get $related total] related assertions (first 100 shown)"
    if {$::GX::currentSession eq {}} {append message { • Open a Session to import records}}
    status $w $message
    if {$callback ne {}} {{*}$callback}
}
proc ::GX::LibraryBrowser::resourceFilter {w filter} {
    variable states
    dict set states $w resource_filter $filter
    set p [pageRoot $w records].detail.resources
    $p.values.tree delete [$p.values.tree children {}]
    set imageCount 0;set docCount 0;set n 0
    foreach row [::GX::datasetPublicationV2DictDefault [dict get $states $w] displayed_resources {}] {
        incr n
        set resource [dict get $row resource]
        set role [dict get $resource role]
        set mime [::GX::datasetPublicationV2DictDefault $resource media_type {}]
        set kind other
        if {$mime eq {application/pdf} || $role in {document datasheet compliance document_text footprint_file}} {
            set kind document
            incr docCount
        } elseif {[string match image/* $mime] || $role in {photo pinout drawing linked_media footprint_illustration symbol_illustration}} {
            set kind image
            incr imageCount
        }
        if {$filter ne {all} && $filter ne $kind} continue
        set name [::GX::datasetPublicationV2DictDefault $resource original_filename [::GX::datasetPublicationV2DictDefault $resource title $role]]
        $p.values.tree insert {} end -id $n -values [list $name $role [dict get $resource availability] $mime]
    }
    foreach choice {all image document} {$p.filters.$choice state [expr {$choice eq $filter ? {pressed} : {!pressed}}]}
    set images [expr {$imageCount==1 ? {image} : {images}}]
    set documents [expr {$docCount==1 ? {document} : {documents}}]
    $p.filters.count configure -text "$imageCount $images · $docCount $documents"
}
proc ::GX::LibraryBrowser::componentPreview {w} {
    variable states
    run $w {
        set reference [dict get $states $w selected_reference]
        set entry [dict get $states $w selected_entry]
        if {[dict get $entry record_type] ne {electronics.component}} {error {Select an electronic component}}
        foreach key {entry_id revision content_sha256} {dict set reference $key [dict get $entry $key]}
        ::GX::modulePublicApiActivate preview.electronics_component PREVIEW_COMPONENT_GUI_API_v1
        set parameters [format {{"reference":%s,"component_recipe":true,"include_relations":false}} [object $reference]]
        recordRequest $w inspect_record $parameters {Preparing component preview…} \
            [list ::GX::ElectronicsPreview::openLibrary [dict get $states $w owner] $reference]
    }
}
proc ::GX::LibraryBrowser::openEditor {w} {
    run $w {
        if {[dict get $::GX::LibraryBrowser::states $w selected_entry record_type] ne {electronics.component}} {error {Select an electronic component}}
        set reference [dict get $::GX::LibraryBrowser::states $w selected_reference]
        ::GX::viewerOpen viewer.electronic_component_editor electronic_component_editor [dict create library_reference $reference]
    }
}
proc ::GX::LibraryBrowser::relatedTarget {w edge} {
    set reference [dict get $::GX::LibraryBrowser::states $w selected_reference]
    set from [dict get $edge from_reference]
    if {[dict get $from library_id] eq [dict get $reference library_id] && [dict get $from entry_id] eq [dict get $reference entry_id]} {return [dict get $edge target]}
    return $from
}
proc ::GX::LibraryBrowser::relationCells {w edge direction} {
    set target [relatedTarget $w $edge];set kind [dict get $target kind]
    set values [list [dict get $edge relation_type] $direction $kind]
    switch $kind {
        library_entry {set container library_id;set identity entry_id;set hash content_sha256}
        canonical_dataset {set container session_id;set identity dataset_id;set hash sha256}
        external_source_entity {set container source_id;set identity external_id;set hash sha256}
        default {set container {};set identity {};set hash {}}
    }
    foreach key [list $container $identity revision $hash] {lappend values [::GX::datasetPublicationV2DictDefault $target $key {}]}
    lappend values [dict get $edge source_id] [dict get $edge resolution_status] [::GX::datasetPublicationV2DictDefault $edge scope_status unfiltered] [dict get $edge evidence]
    return $values
}
proc ::GX::LibraryBrowser::follow {w} {
    variable states
    run $w {
        set selected [[pageRoot $w records].detail.related.values.tree selection]
        if {[llength $selected]!=1} {error {Select one relation}}
        set edge [lindex [dict get $states $w relations] [expr {[lindex $selected 0]-1}]]
        set reference [dict get $states $w selected_reference]
        set target [relatedTarget $w $edge]
        if {[dict get $target kind] eq {external_source_entity}} {
            set parameters [dict create source_id [dict get $target source_id] external_id [dict get $target external_id] record_type [dict get $target record_type]]
            set candidates [domain $w resolve_external_id [object $parameters]]
            if {![llength [dict get $candidates records]]} {error {No exact local candidate for this external source identity. Its evidence remains unresolved; no implicit remote fetch or import.}}
            set labels {};set mapping {};foreach candidate [dict get $candidates records] {set label "[dict get $candidate library_id]/[dict get $candidate entry_id] revision [dict get $candidate revision]";lappend labels $label;dict set mapping $label $candidate}
            dict set states $w external_candidates $mapping
            ::GX::uiFieldFormCreate $w.externalCandidate {Review exact external identity candidate} [dict create candidate [dict create type choice values $labels label {Pinned local candidate}]] [dict create candidate [lindex $labels 0]] [list ::GX::LibraryBrowser::externalCandidate $w] [dict get $::GX::LibraryBrowser::states $w owner]
            return
        }
        if {[::GX::datasetPublicationV2DictDefault $edge scope_status {}] eq {outside_scope}} {error [dict get $edge scope_reason]}
        if {[dict get $target kind] eq {canonical_dataset}} {
            ::GX::datasetViewerOpenReference $target
            status $w {Opened the exact current-Session Dataset through its existing read-only Viewer. The Library assertion is unchanged.}
            return
        }
        if {[dict get $target kind] ne {library_entry}} {error {Unsupported relation anchor; the original assertion is retained}}
        inspect $w $target [list ::GX::LibraryBrowser::navigationComplete $w follow $reference]
    }
}
proc ::GX::LibraryBrowser::back {w} {
    variable states
    set history [dict get $states $w history]
    if {$history eq {}} return
    set old [dict get $states $w selected_reference]
    inspect $w [lindex $history end] [list ::GX::LibraryBrowser::navigationComplete $w back $old]
}
proc ::GX::LibraryBrowser::navigationComplete {w direction old} {
    variable states
    set state [dict get $states $w]
    switch -- $direction {
        follow {dict lappend state history $old;dict set state forward_history {}}
        back {
            dict lappend state forward_history $old
            dict set state history [lrange [dict get $state history] 0 end-1]
        }
        forward {
            dict lappend state history $old
            dict set state forward_history [lrange [dict get $state forward_history] 0 end-1]
        }
    }
    dict set states $w $state
}
proc ::GX::LibraryBrowser::buildSources {w} {
    variable states
    set p [pageRoot $w sources]
    ttk::button $p.catalogBack -text {Back to Catalog} -command [list ::GX::LibraryBrowser::focusPage $w catalog]
    ttk::frame $p.top
    ttk::label $p.top.label -text {Registered source}
    ttk::combobox $p.top.source -state readonly -width 22
    bind $p.top.source <<ComboboxSelected>> [list ::GX::LibraryBrowser::sourceChanged $w]
    ttk::button $p.top.reload -text Refresh -command [list ::GX::LibraryBrowser::sourceList $w]
    ttk::button $p.top.register -text {Register installed connector…} -command [list ::GX::LibraryBrowser::register $w]
    ttk::button $p.top.credentials -text {Credentials…} -command [list ::GX::LibraryBrowser::credentials $w]
    pack $p.top.label $p.top.source $p.top.reload $p.top.register $p.top.credentials -side left -padx 3;pack $p.top -fill x
    ttk::frame $p.lookup
    ttk::label $p.lookup.label -text {Query / exact source identity}
    ttk::entry $p.lookup.query -width 28
    ttk::button $p.lookup.search -text {Look up (read only)} -command [list ::GX::LibraryBrowser::lookup $w]
    ttk::button $p.lookup.cancel -text {Cancel request} -command [list ::GX::LibraryBrowser::cancel $w]
    pack $p.lookup.label $p.lookup.query $p.lookup.search $p.lookup.cancel -side left -padx 3;pack $p.lookup -fill x -pady 4
    bind $p.lookup.query <Return> [list ::GX::LibraryBrowser::lookup $w]
    table $p.results {entry_id metadata}
    $p.results.tree heading entry_id -text {Source ID}
    $p.results.tree heading metadata -text {Search result}
    pack $p.results -fill both -expand 1
    ttk::label $p.summary -text {} -wraplength 900 -padding 4
    pack $p.summary -fill x
    wrapLabel $p.summary
    ttk::button $p.preview -text {Preview selected exact record} -command [list ::GX::LibraryBrowser::sourcePreview $w]
    pack $p.preview -anchor w -pady 3
    table $p.selection {label record_type resources entry_id}
    foreach {column title width} {label {Source record} 235 record_type Type 170 resources Files 56 entry_id {Record ID} 220} {
        $p.selection.tree heading $column -text $title
        $p.selection.tree column $column -width $width -stretch [expr {$column eq {label}}]
    }
    pack $p.selection -fill both -expand 1
    bind $p.selection.tree <Double-1> [list ::GX::LibraryBrowser::sourceInspect $w]
    ttk::button $p.inspect -text {Inspect source record…} -command [list ::GX::LibraryBrowser::sourceInspect $w]
    pack $p.inspect -anchor w -pady 3
    ttk::label $p.hint -text {Select any subset above. Source lookup and preview do not save Library entries or create Datasets.} -wraplength 1000
    pack $p.hint -fill x;wrapLabel $p.hint
    ttk::frame $p.options
    ttk::label $p.options.label -text {Destination Library ID or prefix}
    ttk::entry $p.options.prefix -width 24;$p.options.prefix insert 0 personal
    ttk::checkbutton $p.options.files -text {Download selected linked files} -variable ::GX::LibraryBrowser::download($w)
    set ::GX::LibraryBrowser::download($w) 1
    ttk::checkbutton $p.suggestionsToggle -text {Include reviewed source suggestions} -variable ::GX::LibraryBrowser::alternatives($w)
    set ::GX::LibraryBrowser::alternatives($w) 0
    pack $p.options.label $p.options.prefix $p.options.files -side left -padx 3;pack $p.options -fill x -pady 3
    table $p.suggestions {sku native_class evidence}
    ttk::button $p.suggestionPreview -text {Review selected suggestion…} -command [list ::GX::LibraryBrowser::suggestionPreview $w]
    ttk::button $p.commit -text {Import selected into persistent Libraries} -command [list ::GX::LibraryBrowser::sourceImport $w]
    ttk::button $p.receipt -text {View import receipt} -state disabled -command [list ::GX::LibraryBrowser::showReceipt $w sources]
    pack $p.commit $p.receipt -anchor w -pady 3
    foreach row [list $p.top $p.lookup $p.options] {flow $row}
    foreach table [list $p.results.tree $p.selection.tree $p.suggestions.tree] {$table configure -height 5}
    sourceList $w [dict get $states $w scope_context]
}
proc ::GX::LibraryBrowser::clearSourceProjection {w} {
    variable states
    if {![dict exists $states $w]} return
    foreach key {source_rows bundle alternative_skus primary_source_entry pending_alternative} {
        dict set states $w $key {}
    }
    set p [pageRoot $w sources]
    foreach table {results selection suggestions} {
        if {[winfo exists $p.$table.tree]} {$p.$table.tree delete [$p.$table.tree children {}]}
    }
    sourceSuggestionsVisible $p 0
    foreach action {preview inspect suggestionPreview commit} {
        if {[winfo exists $p.$action]} {$p.$action state disabled}
    }
}
proc ::GX::LibraryBrowser::sourceSuggestionsVisible {p visible} {
    if {$visible} {
        pack $p.suggestionsToggle -anchor w -before $p.commit
        if {[winfo exists $p.suggestions.height_grip]} {
            pack $p.suggestions -fill x -before $p.commit
        } else {
            pack $p.suggestions -fill both -expand 1 -before $p.commit
        }
        pack $p.suggestionPreview -anchor w -before $p.commit
    } else {
        pack forget $p.suggestionsToggle $p.suggestions $p.suggestionPreview
    }
}
proc ::GX::LibraryBrowser::sourceChanged {w} {
    variable states
    if {![dict exists $states $w]} return
    clearSourceProjection $w
    pack forget [pageRoot $w sources].catalogBack
    [pageRoot $w sources].summary configure -text {}
    set epoch [::GX::datasetPublicationV2DictDefault [dict get $states $w] source_epoch 0]
    dict set states $w source_epoch [expr {$epoch+1}]
    dict set states $w source_library [[pageRoot $w sources].top.source get]
    status $w {Source selection changed. Look up the current source to obtain new results.}
}
proc ::GX::LibraryBrowser::sourceList {w {context {}}} {
    set previous [[pageRoot $w sources].top.source get]
    set ids {}
    if {$context ne {}} {
        set ids [literalValue $context registered_remote_ids [lmap row [dict get $context sources] {dict get $row library_id}]]
    } elseif {[dict get $::GX::LibraryBrowser::states $w scope] eq {}} {
        foreach record [::GX::ScientificLibraryManagerAPIv1::listRegisteredLibraries] {if {[dict get $record mode] eq {remote}} {lappend ids [dict get $record library_id]}}
    } else {foreach record [dict get [scopeDescribe $w] sources] {lappend ids [dict get $record library_id]}}
    [pageRoot $w sources].top.source configure -values $ids
    if {[llength $ids] && [[pageRoot $w sources].top.source get] ni $ids} {[pageRoot $w sources].top.source set [lindex $ids 0]}
    if {![llength $ids]} {[pageRoot $w sources].top.source set {}}
    if {[[pageRoot $w sources].top.source get] ne $previous} {sourceChanged $w}
    if {[dict exists $::GX::LibraryBrowser::states $w catalog]} {catalogSources $w $context}
}
proc ::GX::LibraryBrowser::register {w} {
    run $w {
        set choices [dict keys [dict get [scopeDescribe $w] connectors]]
        if {$choices eq {}} {
            if {[dict get $::GX::LibraryBrowser::states $w scope] ne {}} {error {No installed Source Connector matches this Library view scope. View its exact scope and availability, or explicitly use an eligible view.}}
            error {Install a Library Source Connector with the existing Plugin Manager}
        }
        ::GX::uiFieldFormCreate $w.register {Register Library Source Connector} [dict create connector [dict create type choice values $choices label Connector] library_id {type string label {Stable source registration ID}} display_name {type string label {Source display name}}] [dict create connector [lindex $choices 0]] [list ::GX::LibraryBrowser::registerCommit $w] [dict get $::GX::LibraryBrowser::states $w owner]
    }
}
proc ::GX::LibraryBrowser::registerCommit {w values} {
    run $w {
        set scope [dict get $::GX::LibraryBrowser::states $w scope]
        if {[dict exists $scope library_ids] && [dict get $values library_id] ni [dict get $scope library_ids]} {error {Choose a source registration ID within this Library view scope}}
        set info [dict get [scopeDescribe $w] connectors [dict get $values connector]]
        set type [lindex [dict get $info library_types] 0]
        ::GX::ScientificLibraryManagerAPIv1::registerLibrary [dict create library_id [dict get $values library_id] library_type $type mode remote display_name [dict get $values display_name] config.connector [dict get $values connector]]
        sourceList $w
        status $w {Source registered. Connection has not been probed. Use Look up for an on-demand source check.}
    }
}
proc ::GX::LibraryBrowser::credentials {w} {
    run $w {
        set source [[pageRoot $w sources].top.source get]
        if {$source eq {}} {error {Choose a registered source}}
        ::GX::_scientificLibraryCredentialsDialog [dict get $::GX::LibraryBrowser::states $w owner] $source
    }
}
proc ::GX::LibraryBrowser::cancel {w} {
    variable states
    if {[dict get $states $w gallery_active]} {galleryClear $w;status $w {Thumbnail request cancelled. Original Library resources are unchanged.};return}
    if {[dict get $states $w request] ne {}} {::GX::scriptJobRequestCancel [dict get $states $w request];status $w {Cancellation requested. A committed Library batch remains saved; wait for its receipt.}}
}
proc ::GX::LibraryBrowser::request {w operation arguments stage} {
    variable states
    if {[dict get $states $w request] ne {}} {error {Wait for the current source request or cancel it}}
    if {[dict get $states $w scope] ne {}} {
        if {$operation eq {content}} {
            lassign $arguments source action parameters
            set eligible {};foreach row [dict get [scopeDescribe $w] sources] {lappend eligible [dict get $row library_id]}
            if {$source ni $eligible} {error {Source registration is outside or unavailable in this Library view scope}}
            set options [::GX::datasetPublicationV2DictDefault $parameters options_json {{}}]
            dict set parameters options_json [scopedJson $w $options]
            set arguments [list $source $action $parameters]
        } elseif {$operation eq {source_import}} {lassign $arguments source json;set arguments [list $source [scopedJson $w $json]]}
    }
    # Retain actual transport custody, while binding its source presentation.
    if {$operation in {content source_import}} {
        dict set states $w request_source [lindex $arguments 0]
        dict set states $w request_source_epoch [::GX::datasetPublicationV2DictDefault [dict get $states $w] source_epoch 0]
    }
    set generation [expr {[dict get $states $w generation]+1}];dict set states $w generation $generation
    set token [::GX::ScientificLibraryManagerAPIv1::libraryRequest $operation $arguments [list ::GX::LibraryBrowser::reply $w $generation $stage]]
    dict set states $w request $token
    status $w {Source request in progress…}
}
proc ::GX::LibraryBrowser::lookup {w} {
    variable states
    run $w {
        sourceChanged $w
        set source [[pageRoot $w sources].top.source get];if {$source eq {}} {error {Register and select a source first}}
        dict set states $w source_library $source
        request $w content [list $source search_entries [dict create query_json [str [[pageRoot $w sources].lookup.query get]] limit 50]] search
    }
}
proc ::GX::LibraryBrowser::sourcePreview {w} {
    variable states
    run $w {
        set ids [[pageRoot $w sources].results.tree selection]
        if {[llength $ids]!=1} {error {Select one exact source result; ambiguity must be resolved before import}}
        set row [lindex [dict get $states $w source_rows] [expr {[lindex $ids 0]-1}]]
        dict set states $w primary_source_entry [dict get $row entry_id]
        request $w content [list [dict get $states $w source_library] read_entry [dict create entry_id [dict get $row entry_id]]] preview
    }
}
proc ::GX::LibraryBrowser::suggestionPreview {w} {
    variable states
    run $w {
        if {!$::GX::LibraryBrowser::alternatives($w)} {error {Enable Include reviewed source suggestions to inspect an optional candidate}}
        set ids [[pageRoot $w sources].suggestions.tree selection]
        if {[llength $ids]!=1} {error {Choose one actual supplier suggestion}}
        set suggestion [lindex [dict get $states $w bundle suggestions] [expr {[lindex $ids 0]-1}]]
        set sku [dict get $suggestion sku]
        dict set states $w pending_alternative $sku
        request $w content [list [dict get $states $w source_library] read_entry [dict create entry_id $sku]] alternative
    }
}
proc ::GX::LibraryBrowser::reply {w generation stage response} {
    variable states
    if {![dict exists $states $w] || [dict get $states $w generation]!=$generation || ![winfo exists $w]} return
    dict set states $w request {}
    if {$stage eq {catalog_page}} {catalogReply $w $response;return}
    if {$stage in {search preview alternative} &&
        ([::GX::datasetPublicationV2DictDefault [dict get $states $w] request_source {}] ne [[pageRoot $w sources].top.source get] ||
         [::GX::datasetPublicationV2DictDefault [dict get $states $w] request_source_epoch -1] ne [::GX::datasetPublicationV2DictDefault [dict get $states $w] source_epoch 0])} {
        clearSourceProjection $w
        status $w {The previous source request finished after the source selection changed. Look up the current source again.}
        return
    }
    run $w {
        if {![dict get $response ok]} {error [dict get $response error]}
        set result [dict get $response result];set p [pageRoot $w sources]
        switch $stage {
            search {
                dict set states $w source_rows [dict get $result records]
                $p.results.tree delete [$p.results.tree children {}]
                set n 0
                foreach row [dict get $result records] {
                    set metadata [dict get $row metadata]
                    set description [::GX::datasetPublicationV2DictDefault $metadata display_summary $metadata]
                    $p.results.tree insert {} end -id [incr n] -values [list [dict get $row entry_id] $description]
                }
                ::GX::uiFieldInspectionColumnsFit $p.results.tree [dict create fill metadata]
                $p.preview state [expr {[llength [dict get $result records]]?{!disabled}:{disabled}}]
                status $w {Lookup completed without saving Library entries. Select an exact result and preview.}
            }
            preview - alternative {
                set bundle [dict get $result payload]
                if {$stage eq {alternative}} {
                    set old [dict get $states $w bundle]
                    dict set old entries [concat [dict get $old entries] [dict get $bundle entries]]
                    set bundle $old
                    set skus [::GX::datasetPublicationV2DictDefault [dict get $states $w] alternative_skus {}]
                    lappend skus [dict get $states $w pending_alternative]
                    dict set states $w alternative_skus [lsort -unique $skus]
                }
                dict set states $w bundle $bundle
                if {[dict exists $bundle source_id] && [dict get $bundle source_id] eq {source.lcsc_web}} {
                    set top [dict get [lindex [dict get $bundle entries] 0] entry fields]
                    set photos 0;set pdfs 0;set models 0
                    foreach row [dict get $bundle entries] {
                        foreach asset [dict get $row entry resources] {
                            switch -- [dict get $asset role] {photo {incr photos} datasheet {incr pdfs} step_model {incr models}}
                        }
                    }
                    set counts "$photos photos · $pdfs datasheets · $models linked STEP models"
                    set nominal [::GX::datasetPublicationV2DictDefault $bundle parametric_package {}]
                    if {$nominal ne {}} {append counts " · Nominal geometry $nominal"}
                    $p.summary configure -text "[dict get $top lcsc_part_number] · [dict get $top manufacturer] · [dict get $top mpn] · [dict get $top variant]\n[dict get $top description] · [llength [dict get $top properties]] properties\n$counts"
                } else {$p.summary configure -text [::GX::datasetPublicationV2DictDefault $bundle preview_summary {}]}
                $p.inspect state [expr {[llength [dict get $bundle entries]]?{!disabled}:{disabled}}]
                $p.suggestionPreview state [expr {[llength [dict get $bundle suggestions]]?{!disabled}:{disabled}}]
                $p.commit state [expr {[::GX::datasetPublicationV2DictDefault $bundle persistent_import_available 1]?{!disabled}:{disabled}}]
                $p.selection.tree delete [$p.selection.tree children {}]
                set n 0;foreach row [dict get $bundle entries] {
                    set entry [dict get $row entry]
                    $p.selection.tree insert {} end -id [incr n] -values [list [dict get $entry label] [dict get $entry record_type] [llength [dict get $entry resources]] [dict get $entry entry_id]]
                }
                ::GX::uiFieldInspectionColumnsFit $p.selection.tree [dict create fill label]
                $p.suggestions.tree delete [$p.suggestions.tree children {}]
                set n 0;foreach suggestion [dict get $bundle suggestions] {$p.suggestions.tree insert {} end -id [incr n] -values [list [dict get $suggestion sku] [dict get $suggestion native_class] [dict get $suggestion evidence]]}
                set hasSuggestions [expr {[llength [dict get $bundle suggestions]] > 0}]
                sourceSuggestionsVisible $p $hasSuggestions
                if {$hasSuggestions} {::GX::uiFieldInspectionColumnsFit $p.suggestions.tree [dict create fill evidence]}
                if {![::GX::datasetPublicationV2DictDefault $bundle persistent_import_available 1]} {
                    status $w [dict get $bundle persistence_reason]
                } elseif {$hasSuggestions} {
                    status $w {Preview ready. Suggestions are unverified source claims. Select the records and resources to save.}
                } else {status $w {Preview ready. Select the records and resources to save.}}
            }
            image {sourceImageReply $w $result}
            imported {
                dict set states $w last_receipt $result
                $p.receipt state !disabled
                refresh $w
                status $w "Library source import: [dict get $result status]."
            }
        }
    }
}
proc ::GX::LibraryBrowser::sourceImport {w} {
    variable states
    run $w {
        set p [pageRoot $w sources];set chosen [$p.selection.tree selection]
        if {$chosen eq {}} {error {Select the records to preserve in Libraries}}
        set bundle [dict get $states $w bundle];set ids {};set destinations {}
        set prefix [string trim [$p.options.prefix get]]
        set libraries [::GX::ScientificLibraryManagerAPIv1::listRegisteredLibraries]
        set existing {}
        foreach record $libraries {
            if {[dict get $record library_id] eq $prefix && [dict get $record mode] eq {managed}} {
                set existing $prefix
                break
            }
        }
        foreach id $chosen {
            set row [lindex [dict get $bundle entries] [expr {$id-1}]]
            lappend ids [dict get $row entry entry_id]
            set type [dict get $row library_type]
            dict set destinations $type [expr {$existing eq {} ? "$prefix-$type" : $existing}]
        }
        set alternativeSkus {};if {$::GX::LibraryBrowser::alternatives($w)} {set alternativeSkus [::GX::datasetPublicationV2DictDefault [dict get $states $w] alternative_skus {}]}
        set primary [dict get [lindex [dict get $bundle entries] 0] entry]
        set expected [::GX::datasetPublicationV2DictDefault $bundle source_record_sha256 [::GX::datasetPublicationV2DictDefault [dict get $primary provenance] original_record_sha256 {}]]
        set parameters [format {"entry_id":%s,"selected_ids":%s,"expected_source_sha256":%s,"download_assets":%s,"selected_alternatives":%s} [str [dict get $states $w primary_source_entry]] [array $ids] [str $expected] [expr {$::GX::LibraryBrowser::download($w)?{true}:{false}}] [array $alternativeSkus]]
        set scope [dict get $states $w scope]
        if {[dict exists $scope library_ids]} {
            set fields {};set initial {}
            foreach type [dict keys $destinations] {
                set choices {};foreach record $libraries {
                    if {[dict get $record library_id] in [dict get $scope library_ids] && [dict get $record library_type] eq $type && [dict get $record mode] eq {managed} && [dict get $record state] eq {installed}} {lappend choices [dict get $record library_id]}
                }
                if {$choices eq {}} {error "No installed persistent Library destination for $type matches this view's Library IDs. Choose a view scope containing both the source registration and the intended destination Library."}
                dict set fields $type [dict create type choice values $choices label "Destination Library for $type"]
                dict set initial $type [lindex $choices 0]
            }
            ::GX::uiFieldFormCreate $w.sourceDestinations {Review scoped persistent Library destinations} $fields $initial [list ::GX::LibraryBrowser::sourceImportDestinations $w [dict get $states $w source_library] $parameters] [dict get $states $w owner]
            reviewSummary $w.sourceDestinations {Exact selected source records} "Registered source: [dict get $states $w source_library]\nSource identity: [dict get $states $w primary_source_entry]\nSelected entry IDs: [join $ids {, }]\nOriginal source record SHA256: $expected\nOnly the explicitly selected records enter the chosen persistent Libraries; no Session Dataset is created."
            return
        }
        set parameters \{$parameters,\"destinations\":[object $destinations]\}
        request $w source_import [list [dict get $states $w source_library] $parameters] imported
    }
}
proc ::GX::LibraryBrowser::sourceImportDestinations {w source parameters destinations} {
    run $w {
        set parameters \{$parameters,\"destinations\":[object $destinations]\}
        request $w source_import [list $source $parameters] imported
        catch {destroy $w.sourceDestinations}
    }
}
proc ::GX::LibraryBrowser::manualRoot {w} {return [pageRoot $w manual].viewport.content}
proc ::GX::LibraryBrowser::buildManual {w} {
    set tab [pageRoot $w manual]
    canvas $tab.viewport -highlightthickness 0
    ttk::scrollbar $tab.scroll -orient vertical -command [list $tab.viewport yview]
    $tab.viewport configure -yscrollcommand [list $tab.scroll set]
    ttk::frame $tab.viewport.content -padding 6
    $tab.viewport create window 0 0 -anchor nw -window $tab.viewport.content -tags content
    bind $tab.viewport <Configure> [list $tab.viewport itemconfigure content -width %w]
    bind $tab.viewport.content <Configure> [list $tab.viewport configure -scrollregion [list 0 0 %w %h]]
    set p $tab.viewport.content
    ttk::frame $p.identity
    ttk::label $p.identity.typeLabel -text {Record schema}
    set writableTypes {}
    dict for {type definition} [dict get $::GX::LibraryBrowser::states $w schemas record_types] {
        if {![dict exists $definition normalized_projection] && [literalValue $definition manual_entry 1]} {lappend writableTypes $type}
    }
    if {[dict get $::GX::LibraryBrowser::states $w group] eq {component_editor}} {set writableTypes {electronics.component}}
    ttk::combobox $p.identity.type -state readonly -values $writableTypes -width 32
    ttk::label $p.identity.sourceLabel -text {Source / attribution}
    ttk::entry $p.identity.source -width 36
    grid $p.identity.typeLabel -row 0 -column 0 -sticky w -padx 4 -pady 4
    grid $p.identity.type -row 0 -column 1 -sticky ew -padx 4 -pady 4
    grid $p.identity.sourceLabel -row 1 -column 0 -sticky w -padx 4 -pady 4
    grid $p.identity.source -row 1 -column 1 -sticky ew -padx 4 -pady 4
    grid columnconfigure $p.identity 1 -weight 1
    pack $p.identity -fill x
    ttk::frame $p.names
    foreach {key label default} {library {Library ID} personal label {Entry label} {} entry {Stable entry ID (blank creates new)} {}} {
        ttk::label $p.names.${key}Label -text $label -wraplength 180;ttk::entry $p.names.$key -width 26;$p.names.$key insert 0 $default
        set row [expr {$key eq {library}?0:($key eq {label}?1:2)}]
        grid $p.names.${key}Label -row $row -column 0 -sticky w -padx 4 -pady 3
        grid $p.names.$key -row $row -column 1 -sticky ew -padx 4 -pady 3
    }
    grid columnconfigure $p.names 1 -weight 1
    pack $p.names -fill x -pady 4
    ttk::frame $p.shortcuts
    ttk::button $p.shortcuts.property -text {Add property…} -command [list ::GX::LibraryBrowser::tableEdit $w properties add]
    ttk::button $p.shortcuts.package -text {Choose 3D package…} -command [list ::GX::LibraryBrowser::showPackageEditor $w]
    pack $p.shortcuts.property $p.shortcuts.package -side left -padx 3
    pack $p.shortcuts -fill x -pady 4
    ttk::frame $p.fields
    ttk::frame $p.fields.content
    pack $p.fields.content -fill x
    pack $p.fields -fill x
    ttk::label $p.pasteLabel -text {Paste original specifications (name TAB value or name: value; parsed according to schema)}
    pack $p.pasteLabel -fill x;wrapLabel $p.pasteLabel
    text $p.paste -height 5 -wrap none -undo 1;pack $p.paste -fill x
    ttk::labelframe $p.suggestions -text {Optional pasted suggestions — engineering compatibility unverified} -padding 6
    set s $p.suggestions
    set ::GX::LibraryBrowser::manualInclude($w) 0
    ttk::checkbutton $s.include -text {Include individually checked candidates (off by default)} -variable ::GX::LibraryBrowser::manualInclude($w)
    pack $s.include -anchor w
    ttk::label $s.help -text {Paste TSV with a candidate_id header and declared field names. Candidate keys identify source records; they do not assert equivalent parts. Parse, review, then check only the desired rows.} -wraplength 680
    pack $s.help -fill x;wrapLabel $s.help
    text $s.paste -height 4 -wrap none -undo 1;pack $s.paste -fill x
    ttk::frame $s.filter
    ttk::label $s.filter.label -text {Filter reviewed rows}
    ttk::entry $s.filter.query
    pack $s.filter.label -side left;pack $s.filter.query -side left -fill x -expand 1
    bind $s.filter.query <KeyRelease> [list ::GX::LibraryBrowser::manualCandidatesRender $w]
    pack $s.filter -fill x -pady 3
    ttk::frame $s.actions
    foreach {key title command} {parse {Parse candidates} manualCandidates all {Check all} manualCandidatesAll none {Uncheck all} manualCandidatesNone header {Copy schema TSV header} manualCandidateHeader} {
        ttk::button $s.actions.$key -text $title -command [list ::GX::LibraryBrowser::$command $w]
        pack $s.actions.$key -side left -padx 3
    }
    pack $s.actions -fill x
    table $s.rows {checked candidate label fields source};$s.rows.tree configure -height 4
    pack $s.rows -fill x
    ttk::label $s.count -text {No candidates parsed};pack $s.count -anchor w
    ttk::button $s.inspect -text {Inspect selected candidate…} -command [list ::GX::LibraryBrowser::manualCandidateInspect $w]
    pack $s.inspect -anchor w
    bind $s.rows.tree <Double-1> [list ::GX::LibraryBrowser::manualCandidateToggle $w]
    bind $s.rows.tree <space> "[list ::GX::LibraryBrowser::manualCandidateToggle $w]\nbreak"
    bind $s.rows.tree <Return> "[list ::GX::LibraryBrowser::manualCandidateInspect $w]\nbreak"
    ttk::frame $s.claim
    foreach {key title} {relation {Declared relation} source {Suggestion source / attribution} kind {Assertion by} evidence {Original suggestion / differences}} {
        ttk::label $s.claim.${key}label -text $title -wraplength 180
        if {$key in {relation kind}} {ttk::combobox $s.claim.$key -state readonly} else {ttk::entry $s.claim.$key}
        set n [expr {$key eq {relation}?0:($key eq {source}?1:($key eq {kind}?2:3))}]
        grid $s.claim.${key}label -row $n -column 0 -sticky w -padx 3 -pady 3
        grid $s.claim.$key -row $n -column 1 -sticky ew -padx 3 -pady 3
    }
    $s.claim.kind configure -values {user source};$s.claim.kind set user
    grid columnconfigure $s.claim 1 -weight 1;pack $s.claim -fill x
    pack $s -fill x -pady 6
    ttk::frame $p.files
    ttk::label $p.files.label -text {Local file role}
    ttk::combobox $p.files.role -values {photo datasheet drawing pinout footprint_illustration document} -width 22;$p.files.role set document
    ttk::button $p.files.add -text {Add downloaded PDF / image…} -command [list ::GX::LibraryBrowser::attach $w]
    ttk::button $p.files.clear -text {Clear selected files} -command [list ::GX::LibraryBrowser::clearAttachments $w]
    grid $p.files.label -row 0 -column 0 -sticky w -padx 3
    grid $p.files.role -row 0 -column 1 -sticky ew -padx 3
    grid $p.files.add -row 1 -column 0 -columnspan 2 -sticky w -pady 3
    grid $p.files.clear -row 1 -column 2 -sticky w -pady 3
    pack $p.files -fill x -pady 3
    ttk::label $p.fileSummary -text {No local attachments} -wraplength 700;pack $p.fileSummary -fill x;wrapLabel $p.fileSummary
    table $p.attachments {role filename sha256}
    $p.attachments.tree configure -height 3
    pack $p.attachments -fill x
    ttk::frame $p.fileActions
    ttk::button $p.fileActions.remove -text {Remove selected resource} -command [list ::GX::LibraryBrowser::manualFileAction $w remove]
    ttk::button $p.fileActions.primary -text {Set primary image} -command [list ::GX::LibraryBrowser::manualFileAction $w primary]
    pack $p.fileActions.remove $p.fileActions.primary -side left -padx 3
    pack $p.fileActions -anchor w
    bind $p.attachments.tree <Double-1> [list ::GX::LibraryBrowser::manualOpenAttachment $w]
    ttk::button $p.openAttachment -text {Preview selected original file} -command [list ::GX::LibraryBrowser::manualOpenAttachment $w]
    pack $p.openAttachment -anchor w
    ttk::frame $tab.actions
    ttk::button $tab.actions.preview -text {Preview typed record} -command [list ::GX::LibraryBrowser::manualPreview $w]
    ttk::button $tab.actions.save -text {Save to Library} -command [list ::GX::LibraryBrowser::manualSave $w]
    ttk::button $tab.actions.cancel -text {Cancel draft} -command [list ::GX::LibraryBrowser::manualCancel $w]
    pack $tab.actions.preview $tab.actions.save $tab.actions.cancel -side left -padx 3
    pack $tab.actions -side bottom -fill x -pady 4
    pack $tab.scroll -side right -fill y
    pack $tab.viewport -fill both -expand 1
    bind $p.identity.type <<ComboboxSelected>> [list ::GX::LibraryBrowser::manualFields $w]
    set types [$p.identity.type cget -values]
    if {[llength $types]} {
        set initial [lindex $types 0]
        foreach type $types {
            if {[dict exists $::GX::LibraryBrowser::states $w schemas record_types $type manual_templates]} {set initial $type;break}
        }
        $p.identity.type set $initial;manualFields $w
    } else {
        dict set ::GX::LibraryBrowser::states $w manual_controls {}
        dict set ::GX::LibraryBrowser::states $w manual_editors {}
        dict set ::GX::LibraryBrowser::states $w previous {}
        dict set ::GX::LibraryBrowser::states $w manual_candidates {}
        dict set ::GX::LibraryBrowser::states $w manual_selected {}
        $tab.actions.preview state disabled;$tab.actions.save state disabled
        $s.help configure -text {No writable record schema matches this Library view scope. Managed provider metadata is read-only; no unrestricted template is substituted.}
        foreach control {include actions.parse actions.all actions.header} {$s.$control configure -state disabled}
    }
    foreach row [list $p.shortcuts $s.actions $tab.actions] {flow $row}
    ::GX::uiFieldScrollAreaAttach $tab.viewport $tab.viewport.content
}
proc ::GX::LibraryBrowser::manualSelectorsRestore {w} {
    if {![dict exists $::GX::LibraryBrowser::states $w pages manual]} return
    set state [dict get $::GX::LibraryBrowser::states $w]
    if {[::GX::datasetPublicationV2DictDefault $state closing 0] || [::GX::datasetPublicationV2DictDefault $state destroyed 0]} return
    set p [manualRoot $w]
    if {![winfo exists $p]} return
    if {[winfo exists $p.identity.type] && [dict exists $state manual_record_type]} {$p.identity.type set [dict get $state manual_record_type]}
    if {[winfo exists $p.fields.content.template] && [dict exists $state manual_template]} {$p.fields.content.template set [dict get $state manual_template]}
}
proc ::GX::LibraryBrowser::manualContextReady {w} {
    if {[catch {guard $w} message]} {
        manualSelectorsRestore $w
        status $w $message
        return 0
    }
    return 1
}
proc ::GX::LibraryBrowser::manualFields {w {reset 0}} {
    variable states
    # Native selectors change their own value before this callback. Refuse and
    # restore that selector BEFORE touching the existing draft's widgets.
    # reset=1 is reserved for deliberate internal Edit/Cancel initialization.
    if {!$reset && ![manualContextReady $w]} {return 0}
    set p [manualRoot $w];set type [$p.identity.type get]
    if {!$reset && [dict exists $states $w manual_record_type] && $type eq [dict get $states $w manual_record_type]} {return 1}
    if {$type ne {} && ![dict exists $states $w schemas record_types $type]} {manualSelectorsRestore $w;status $w {This schema is unavailable; reopen the Viewer for current providers.};return 0}
    foreach child [winfo children $p.fields.content] {destroy $child}
    foreach button {property package} {$p.shortcuts.$button state [expr {$type eq {electronics.component} ? {!disabled} : {disabled}}]}
    foreach key {saved_resources removed_resources primary_resource} {dict set states $w $key {}}
    dict set states $w manual_record_type $type;dict set states $w manual_template {}
    if {![dict exists $states $w schemas record_types $type]} {
        dict set states $w manual_controls {};dict set states $w manual_editors {};dict set states $w previous {}
        dict set states $w manual_candidates {};dict set states $w manual_selected {}
        return
    }
    set definition [dict get $states $w schemas record_types $type]
    set roles [::GX::datasetPublicationV2DictDefault $definition manual_resource_roles {}]
    set normalRoles {photo datasheet drawing pinout footprint_illustration document}
    $p.files.role configure -values [lsort -unique [concat [dict keys $roles] $normalRoles]]
    if {$type eq {electronics.component}} {
        set labels [dict create {Image or photograph} photo {PDF datasheet} datasheet {Technical drawing} drawing \
            {Pinout image} pinout {Footprint illustration} footprint_illustration {KiCad footprint file} footprint_file \
            {STEP model} step_model {SPICE model or subcircuit} spice_model {PDF documentation} document \
            {Text documentation} document_text]
        set allowed [concat [dict keys $roles] $normalRoles]
        set choices {}
        dict for {label role} $labels {if {$role in $allowed} {lappend choices $label}}
        $p.files.role configure -values $choices -state readonly
        $p.files.role set {Image or photograph}
        dict set states $w attachment_roles $labels
        $p.files.add configure -text {Add local resource…}
    } elseif {[dict size $roles]} {
        $p.files.role configure -state normal
        dict set states $w attachment_roles {}
        $p.files.role set [lindex [dict keys $roles] 0]
        $p.files.add configure -text {Add structure, PDF or image…}
    } else {
        $p.files.role configure -state normal
        dict set states $w attachment_roles {}
        $p.files.role set document
        $p.files.add configure -text {Add downloaded PDF / image…}
    }
    set controls {};set editors {};set n 0
    if {[dict exists $definition manual_templates]} {
        ttk::label $p.fields.content.templateLabel -text {Field template}
        ttk::combobox $p.fields.content.template -state readonly -values [dict keys [dict get $definition manual_templates]]
        $p.fields.content.template set [lindex [dict keys [dict get $definition manual_templates]] 0]
        grid $p.fields.content.templateLabel -row $n -column 0 -sticky w -padx 6 -pady 8
        grid $p.fields.content.template -row $n -column 1 -sticky ew -padx 6 -pady 8
        bind $p.fields.content.template <<ComboboxSelected>> [list ::GX::LibraryBrowser::manualTemplate $w]
    }
    dict for {key fieldDefinition} [dict get $definition fields] {
        if {[dict exists $fieldDefinition generated]} continue
        set field $p.fields.content.f[incr n]
        set label [::GX::datasetPublicationV2DictDefault $fieldDefinition label $key]
        set editor [::GX::datasetPublicationV2DictDefault $fieldDefinition editor entry]
        ttk::label ${field}label -wraplength 190 -text "$label[expr {[::GX::datasetPublicationV2DictDefault $fieldDefinition required 0]?{ *}:{}}]"
        if {$editor eq {table}} {
            table $field [dict keys [dict get $fieldDefinition columns]]
            $field.tree configure -height 5
            dict for {column columnDefinition} [dict get $fieldDefinition columns] {
                $field.tree heading $column -text [::GX::datasetPublicationV2DictDefault $columnDefinition label $column]
                $field.tree column $column -width 155
            }
            ttk::frame $field.actions
            set actions {add Add… edit Edit… remove Remove}
            if {$key eq {properties}} {set actions {add {Add property…} edit {Edit property…} remove {Remove property}}}
            foreach {action title} $actions {
                ttk::button $field.actions.$action -text $title -command [list ::GX::LibraryBrowser::tableEdit $w $key $action]
                pack $field.actions.$action -side left -padx 3
            }
            grid $field.actions -row 2 -column 0 -sticky ew -pady 3
            flow $field.actions
            dict set states $w table_rows $key {}
            bind $field.tree <Double-1> [list ::GX::LibraryBrowser::tableEdit $w $key edit]
            bind $field.tree <Delete> [list ::GX::LibraryBrowser::tableEdit $w $key remove]
        } elseif {$editor eq {multiline}} {
            set lines [::GX::datasetPublicationV2DictDefault $fieldDefinition lines 3]
            text $field -height $lines -wrap word -undo 1
        } elseif {$editor eq {choice}} {
            set choices [dict get $fieldDefinition choices]
            ttk::combobox $field -values $choices -state readonly
            if {$key eq {package_definition}} {
                $field configure -postcommand [list ::GX::LibraryBrowser::refreshPackageChoices $w $field]
                refreshPackageChoices $w $field
            }
        } else {ttk::entry $field -width 28}
        grid ${field}label -row $n -column 0 -sticky nw -padx 6 -pady 5
        grid $field -row $n -column 1 -sticky ew -padx 6 -pady 5
        dict set controls $key $field
        dict set editors $key $editor
    }
    grid columnconfigure $p.fields.content 1 -weight 1
    dict set states $w manual_controls $controls;dict set states $w manual_editors $editors;dict set states $w previous {}
    if {[dict exists $definition manual_templates]} {manualTemplate $w 1}
    manualSuggestionsReset $w
    manualDestination $w $definition
}
proc ::GX::LibraryBrowser::showPackageChoice {w field identity} {
    variable states
    dict for {label id} [dict get $states $w package_choices] {
        if {$identity eq $id} {$field set $label;return}
    }
    set label "Saved package ($identity)"
    dict set states $w package_choices $label $identity
    $field configure -values [dict keys [dict get $states $w package_choices]]
    $field set $label
}
proc ::GX::LibraryBrowser::refreshPackageChoices {w field} {
    variable states
    set byLabel [dict create Automatic {}]
    set previous [dict get $states $w]
    set current [$field get]
    set identity $current
    if {[dict exists $previous package_choices $current]} {
        set identity [dict get $previous package_choices $current]
    }
    if {[catch {domain $w package_catalog {{}}} catalog]} {
        status $w $catalog
        if {[dict exists $previous package_choices]} {set byLabel [dict get $previous package_choices]}
    } else {
        foreach row [dict get $catalog packages] {
            set id [dict get $row id]
            set label "[dict get $row family] · [dict get $row name]"
            if {[dict exists $row library]} {
                append label " — [dict get $row library] [dict get $row version]"
            }
            if {[dict exists $byLabel $label]} {append label " ($id)"}
            dict set byLabel $label $id
        }
        if {[dict get $catalog warnings] ne {}} {status $w [join [dict get $catalog warnings] \n]}
    }
    dict set states $w package_choices $byLabel
    $field configure -values [dict keys $byLabel]
    showPackageChoice $w $field $identity
}
proc ::GX::LibraryBrowser::showPackageEditor {w} {
    variable states
    run $w {
        set field [dict get $states $w manual_controls package_definition]
        set viewport [pageRoot $w manual].viewport
        update idletasks
        ::GX::uiFieldScrollSee $viewport [manualRoot $w] $field
        focus $field
    }
}
proc ::GX::LibraryBrowser::manualDestination {w definition} {
    set scope [dict get $::GX::LibraryBrowser::states $w scope]
    if {![dict exists $scope library_ids]} return
    set p [manualRoot $w];set choices {}
    foreach record [::GX::ScientificLibraryManagerAPIv1::listRegisteredLibraries] {
        if {[dict get $record library_id] in [dict get $scope library_ids] && [dict get $record mode] eq {managed} && [dict get $record library_type] eq [dict get $definition library_type] && [dict get $record state] eq {installed}} {lappend choices [dict get $record library_id]}
    }
    if {[$p.names.library get] ni $choices} {$p.names.library delete 0 end;$p.names.library insert 0 [lindex $choices 0]}
    foreach action {preview save} {$p.actions.$action state [expr {[llength $choices]?{!disabled}:{disabled}}]}
    if {$choices eq {}} {$p.suggestions.help configure -text {No installed persistent Library destination for this schema matches the declared Library IDs. Remote source registrations cannot store a manual record. Use an eligible view/destination; no unrestricted Library is substituted.}}
}
proc ::GX::LibraryBrowser::manualSuggestionsReset {w} {
    variable states
    set s [manualRoot $w].suggestions
    set type [[manualRoot $w].identity.type get];set relations {}
    set columns [dict keys [dict get $states $w schemas record_types $type fields]]
    $s.help configure -text "Paste TSV with distinct candidate_id keys and actual typed values. Available schema columns: [join $columns {, }]. Optional metadata: label, source_id. Parse, inspect and check only the desired rows; these are attributed suggestions, not verified compatible parts."
    dict for {name schema} [dict get $states $w schemas relations] {
        if {[::GX::datasetPublicationV2DictDefault $schema manual_suggestion 0] && $type in [dict get $schema from_types] && $type in [dict get $schema to_types]} {lappend relations $name}
    }
    $s.claim.relation configure -values $relations;$s.claim.relation set [lindex $relations 0]
    $s.include configure -state [expr {[llength $relations]?{normal}:{disabled}}]
    set ::GX::LibraryBrowser::manualInclude($w) 0
    dict set states $w manual_candidates {};dict set states $w manual_selected {}
    $s.rows.tree delete [$s.rows.tree children {}]
    $s.filter.query delete 0 end;$s.count configure -text {No candidates parsed}
}
proc ::GX::LibraryBrowser::manualCandidateHeader {w} {
    variable states
    set type [[manualRoot $w].identity.type get]
    set columns [linsert [dict keys [dict get $states $w schemas record_types $type fields]] 0 candidate_id]
    clipboard clear;clipboard append [join $columns \t]
    status $w {Current provider schema header copied. Paste into a local table or candidate box and add your own actual source values.}
}
proc ::GX::LibraryBrowser::manualCandidates {w} {
    variable states
    run $w {
        set s [manualRoot $w].suggestions
        set result [domain $w manual_candidates [format {{"record_type":%s,"text":%s,"library_id":%s,"source_id":%s}} [str [[manualRoot $w].identity.type get]] [str [$s.paste get 1.0 end-1c]] [str [[manualRoot $w].names.library get]] [str [[manualRoot $w].identity.source get]]]]
        dict set states $w manual_candidates [dict get $result candidates]
        dict set states $w manual_candidates_text [$s.paste get 1.0 end-1c]
        dict set states $w manual_selected {}
        manualCandidatesRender $w
        status $w {Candidates parsed offline. No row is checked and nothing is saved. Review exact fields and attribution before including suggestions.}
    }
}
proc ::GX::LibraryBrowser::manualCandidatesRender {w} {
    variable states
    set tree [manualRoot $w].suggestions.rows.tree
    set selection [$tree selection];set focused [$tree focus];set position [$tree yview]
    $tree delete [$tree children {}]
    set s [manualRoot $w].suggestions;set filter [string tolower [$s.filter.query get]]
    set n 0;set shown 0
    foreach candidate [dict get $states $w manual_candidates] {
        incr n
        if {$filter ne {} && [string first $filter [string tolower $candidate]]<0} continue
        incr shown
        set key [dict get $candidate candidate_id]
        $tree insert {} end -id $n -values [list [expr {$key in [dict get $states $w manual_selected]?{[x]}:{[ ]}}] $key [dict get $candidate label] [dict get $candidate fields] [dict get $candidate source_id]]
    }
    foreach id $selection {if {[$tree exists $id]} {$tree selection add $id}}
    if {$focused ne {} && [$tree exists $focused]} {$tree focus $focused}
    if {[llength $position]} {$tree yview moveto [lindex $position 0]}
    $s.count configure -text "$n candidates; [llength [dict get $states $w manual_selected]] checked; $shown shown. No compatibility verification."
}
proc ::GX::LibraryBrowser::manualCandidateInspect {w} {
    variable states
    run $w {
        set tree [manualRoot $w].suggestions.rows.tree
        if {[llength [$tree selection]]!=1} {error {Select one reviewed candidate row}}
        set candidate [lindex [dict get $states $w manual_candidates] [expr {[lindex [$tree selection] 0]-1}]]
        set review [inlineView $w manual_candidate manual {User-pasted candidate — independent identity, compatibility unverified}]
        ttk::label $review.title -text [dict get $candidate candidate_id] -padding 8;pack $review.title -fill x
        table $review.fields {field original_value};pack $review.fields -fill both -expand 1
        dict for {key value} [dict get $candidate fields] {$review.fields.tree insert {} end -values [list $key $value]}
        text $review.original -height 3 -wrap word;$review.original insert 1.0 [dict get $candidate original_text];$review.original configure -state disabled;pack $review.original -fill x
        ttk::button $review.close -text Close -command [list destroy $review];pack $review.close -anchor e -padx 8 -pady 8
    }
}
proc ::GX::LibraryBrowser::manualCandidateToggle {w} {
    variable states
    set tree [manualRoot $w].suggestions.rows.tree
    if {[llength [$tree selection]]!=1} return
    set key [dict get [lindex [dict get $states $w manual_candidates] [expr {[lindex [$tree selection] 0]-1}]] candidate_id]
    set selected [dict get $states $w manual_selected];set index [lsearch -exact $selected $key]
    if {$index<0} {lappend selected $key} else {set selected [lreplace $selected $index $index]}
    dict set states $w manual_selected $selected;manualCandidatesRender $w
}
proc ::GX::LibraryBrowser::manualCandidatesAll {w} {
    set selected {};foreach row [dict get $::GX::LibraryBrowser::states $w manual_candidates] {lappend selected [dict get $row candidate_id]}
    dict set ::GX::LibraryBrowser::states $w manual_selected $selected;manualCandidatesRender $w
}
proc ::GX::LibraryBrowser::manualCandidatesNone {w} {dict set ::GX::LibraryBrowser::states $w manual_selected {};manualCandidatesRender $w}
proc ::GX::LibraryBrowser::manualTemplate {w {reset 0}} {
    variable states
    if {!$reset && ![manualContextReady $w]} {return 0}
    set p [manualRoot $w]
    set definition [dict get $states $w schemas record_types [$p.identity.type get]]
    set selected [$p.fields.content.template get]
    if {!$reset && [dict exists $states $w manual_template] && $selected eq [dict get $states $w manual_template]} {return 1}
    set template [dict get $definition manual_templates $selected]
    dict for {key value} [dict get $template fields] {
        set control [dict get $states $w manual_controls $key]
        switch [dict get $states $w manual_editors $key] {
            multiline {
                if {[$control get 1.0 end-1c] eq {}} {$control insert 1.0 $value}
            }
            choice {
                if {[$control get] eq {}} {$control set $value}
            }
            default {
                if {[$control get] eq {}} {$control insert 0 $value}
            }
        }
    }
    dict for {key rows} [dict get $template tables] {
        # Template rows are empty prompts. Preserve already-entered properties.
        set old [dict get $states $w table_rows $key]
        set keep {}
        foreach row $old {
            # Only discard empty template prompts. Typed properties can have
            # a numerical value or Dataset reference without source text.
            if {[dict exists $row property_id] || [literalValue $row source_value] ne {} ||
                [literalValue $row value] ne {} || [literalValue $row data_type] ne {}} {lappend keep $row}
        }
        dict set states $w table_rows $key [concat $keep $rows]
        tableRender $w $key
    }
    dict set states $w manual_template $selected
}
proc ::GX::LibraryBrowser::tableRender {w key} {
    variable states
    set control [dict get $states $w manual_controls $key]
    set schema [dict get $states $w schemas record_types [[manualRoot $w].identity.type get] fields $key]
    $control.tree delete [$control.tree children {}]
    set n 0;foreach row [dict get $states $w table_rows $key] {
        set values {};foreach column [dict keys [dict get $schema columns]] {lappend values [literalValue $row $column]}
        $control.tree insert {} end -id [incr n] -values $values
    }
}
proc ::GX::LibraryBrowser::tableEdit {w key action} {
    variable states
    run $w {
        set control [dict get $states $w manual_controls $key]
        set rows [dict get $states $w table_rows $key]
        set index -1;set initial {}
        if {$action ne {add}} {
            set selected [$control.tree selection]
            if {[llength $selected]!=1} {error {Select one specification row}}
            set index [expr {[lindex $selected 0]-1}];set initial [lindex $rows $index]
        }
        if {$action eq {remove}} {dict set states $w table_rows $key [lreplace $rows $index $index];tableRender $w $key;return}
        set schema [dict get $states $w schemas record_types [[manualRoot $w].identity.type get] fields $key]
        set limit [::GX::datasetPublicationV2DictDefault $schema max_rows 100]
        if {[llength $rows]>=$limit && $action eq {add}} {error "This table has reached its $limit-row limit"}
        set columns [dict get $schema columns]
        set fields {}
        dict for {column definition} $columns {
            set field [dict create type string label [::GX::datasetPublicationV2DictDefault $definition label $column]]
            if {[dict exists $definition choices]} {dict set field type choice;dict set field values [dict get $definition choices]}
            dict set fields $column $field
        }
        set sections {}
        set title {Edit table row}
        if {$key eq {properties}} {
            set title [expr {$action eq {add} ? {Add component property} : {Edit component property}}]
            set sections [dict create property Property detail {Limits and conditions} source Provenance reference {Dataset reference}]
            dict for {column field} $fields {
                switch -glob -- $column {
                    source_name - source_value - value - unit - data_type - category {set section property}
                    dataset_* {set section reference}
                    origin - property_id - source_* {set section source}
                    default {set section detail}
                }
                dict set fields $column section $section
            }
        }
        ::GX::uiFieldFormCreate $w.specificationRow $title $fields $initial [list ::GX::LibraryBrowser::tableCommit $w $key $index] [dict get $states $w owner] $sections
        # Source text is literal, including values such as package code 0603.
        dict for {column field} $fields {
            if {[dict get $field type] eq {string} && [dict exists $initial $column]} {
                ::GX::uiFieldFormValue $w.specificationRow $column [dict get $initial $column]
            }
        }
        $w.specificationRow.actions.apply configure -text [expr {$action eq {add} ? {Add} : {Apply}}]
    }
}
proc ::GX::LibraryBrowser::tableCommit {w key index values} {
    variable states
    # The existing UIField form catches this refusal and retains its edits.
    guard $w
    if {$key eq {properties}} {
        if {[string trim [dict get $values source_name]] eq {}} {error {Enter a property name.}}
        if {[dict get $values data_type] eq {number} && ![string is double -strict [dict get $values value]]} {
            error {Enter the numeric value in the Numeric value field. Use Original value for source text.}
        }
    }
    set rows [dict get $states $w table_rows $key]
    if {$index<0} {lappend rows $values} else {set rows [lreplace $rows $index $index $values]}
    dict set states $w table_rows $key $rows
    tableRender $w $key
    destroy $w.specificationRow
    if {$key eq {properties}} {
        set viewport [pageRoot $w manual].viewport
        ::GX::uiFieldScrollSee $viewport [manualRoot $w] [dict get $states $w manual_controls $key]
    }
}
proc ::GX::LibraryBrowser::tableJson {w key} {
    variable states
    set schema [dict get $states $w schemas record_types [[manualRoot $w].identity.type get] fields $key]
    set result {}
    foreach row [dict get $states $w table_rows $key] {
        set skip [::GX::datasetPublicationV2DictDefault $schema skip_empty_field {}]
        if {$skip ne {} && [::GX::datasetPublicationV2DictDefault $row $skip {}] eq {}} continue
        set fields {}
        dict for {column definition} [dict get $schema columns] {
            set value [literalValue $row $column]
            if {$value eq {}} continue
            set encoded [str $value]
            if {[dict get $definition type] in {number integer}} {
                if {![regexp {^-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?$} $value]} {error "Enter a valid numeric value in $column, or leave it blank"}
                set encoded $value
            }
            lappend fields "[str $column]:$encoded"
        }
        lappend result \{[join $fields ,]\}
    }
    return \[[join $result ,]\]
}
proc ::GX::LibraryBrowser::attach {w} {
    variable states
    run $w {
        set types {{{PDF and images} {.pdf .png .jpg .jpeg .gif .webp}} {{All files} *}}
        set p [manualRoot $w]
        set type [$p.identity.type get]
        set role [$p.files.role get]
        set role [literalValue [literalValue [dict get $states $w] attachment_roles] $role $role]
        if {[dict exists $states $w schemas record_types $type manual_resource_roles $role] &&
            [dict get $states $w schemas record_types $type manual_resource_roles $role] eq {chemical/x-mdl-sdfile}} {
            set types [linsert $types 0 {{Molecular structure (SDF)} {.sdf .SDF}}]
        }
        if {$role eq {step_model}} {set types {{{STEP models} {.step .stp .STEP .STP}} {{All files} *}}}
        if {$role eq {spice_model}} {set types {{{SPICE models} {.lib .sub .mod .cir .sp .txt}} {{All files} *}}}
        if {$role eq {footprint_file}} {set types {{{KiCad footprint} {.kicad_mod}} {{All files} *}}}
        if {$role eq {document_text}} {set types {{{Text documentation} {.txt .md .csv .rst .log}} {{All files} *}}}
        set paths [tk_getOpenFile -parent [dict get $states $w owner] -multiple 1 -title {Select local file} -filetypes $types]
        set attachments [dict get $states $w attachments]
        foreach path $paths {lappend attachments [dict create path $path role $role expected_sha256 [::GX::sha256File $path]]}
        if {[llength $attachments]>32} {error {Select at most 32 local attachments}}
        dict set states $w attachments $attachments
        manualAttachments $w
    }
}
proc ::GX::LibraryBrowser::clearAttachments {w} {dict set ::GX::LibraryBrowser::states $w attachments {};manualAttachments $w}
proc ::GX::LibraryBrowser::manualParameters {w {withFiles 0}} {
    variable states
    set p [manualRoot $w];set fields {}
    dict for {key control} [dict get $states $w manual_controls] {
        switch [dict get $states $w manual_editors $key] {
            table {dict set fields $key [tableJson $w $key]}
            multiline {dict set fields $key [$control get 1.0 end-1c]}
            default {
                set value [$control get]
                if {$key eq {package_definition}} {set value [literalValue [dict get $states $w package_choices] $value $value]}
                dict set fields $key $value
            }
        }
    }
    set attachments {}
    if {$withFiles} {foreach item [dict get $states $w attachments] {lappend attachments [object $item]}}
    set parameters [format {"record_type":%s,"fields":%s,"raw_fields":true,"source_id":%s,"label":%s,"entry_id":%s,"pasted_text":%s,"attachments":[%s]} [str [$p.identity.type get]] [object $fields] [str [$p.identity.source get]] [str [$p.names.label get]] [str [$p.names.entry get]] [str [$p.paste get 1.0 end-1c]] [join $attachments ,]]
    if {$withFiles} {
        set removed [::GX::datasetPublicationV2DictDefault [dict get $states $w] removed_resources {}]
        if {[llength $removed]} {append parameters ",\"remove_resource_indices\":\[[join $removed ,]\]"}
        set selected [::GX::datasetPublicationV2DictDefault [dict get $states $w] primary_resource {}]
        if {$selected ne {}} {
            set retained [manualFileIds $w]
            set index [lsearch -exact $retained $selected]
            if {$index>=0} {append parameters ",\"primary_resource_index\":$index"}
        }
    }
    if {[dict get $states $w previous] ne {}} {append parameters ,\"previous\": [object [dict get $states $w previous]]}
    append parameters ,\"library_id\": [str [$p.names.library get]]
    if {$::GX::LibraryBrowser::manualInclude($w)} {
        if {![dict exists $states $w manual_candidates_text] || [dict get $states $w manual_candidates_text] ne [$p.suggestions.paste get 1.0 end-1c]} {error {Parse and review the changed candidate paste before saving}}
        append parameters [format {,"suggestions":{"include":true,"text":%s,"selected_ids":%s,"relation_type":%s,"source_id":%s,"assertion_kind":%s,"evidence":%s}} [str [$p.suggestions.paste get 1.0 end-1c]] [array [dict get $states $w manual_selected]] [str [$p.suggestions.claim.relation get]] [str [$p.suggestions.claim.source get]] [str [$p.suggestions.claim.kind get]] [str [$p.suggestions.claim.evidence get]]]
    }
    return $parameters
}
proc ::GX::LibraryBrowser::manualPreview {w} {
    variable states
    run $w {
        set previewOnly [expr {[dict get $states $w group] eq {component_editor}}]
        set parameters [manualParameters $w 1]
        set result [domain $w manual_prepare [format {{%s,"resource_summary":true}} $parameters]]
        if {!$previewOnly && [[manualRoot $w].names.entry get] eq {}} {
            [manualRoot $w].names.entry insert 0 [dict get $result entry entry_id]
            set parameters [manualParameters $w 1]
        }
        if {[dict exists $result expected_version]} {append parameters ,\"expected_version\": [str [dict get $result expected_version]]}
        set review [inlineView $w manual_review manual {Review manual Library entry — no network or Session changes}]
        set content [::GX::uiFieldScrollableCreate $review.viewport 1]
        pack $review.viewport -fill both -expand 1
        ttk::label $content.title -text "[dict get $result entry label] • [dict get $result entry record_type]" -padding 10
        pack $content.title -fill x;wrapLabel $content.title
        if {!$previewOnly} {
            ttk::label $content.suggestions -text "Selected suggestions: [llength [::GX::datasetPublicationV2DictDefault $result selected_suggestions {}]]. Independent entries with attributed directed links; compatibility unverified." -wraplength 850 -padding 6
            pack $content.suggestions -fill x;wrapLabel $content.suggestions
        }
        ::GX::uiFieldComponentCreate $content.tabs tabs {} {} {};pack $content.tabs -fill both -expand 1
        if {[llength [::GX::datasetPublicationV2DictDefault $result selected_suggestions {}]]} {
            ttk::frame $content.tabs.suggestions;$content.tabs add $content.tabs.suggestions -text {Selected independent suggestions}
            table $content.tabs.suggestions.values {candidate entry revision status};$content.tabs.suggestions.values.tree configure -height 4
            pack $content.tabs.suggestions.values -fill x
            table $content.tabs.suggestions.details {field original_value};pack $content.tabs.suggestions.details -fill both -expand 1
            ttk::label $content.tabs.suggestions.claim -text {User/source assertion only; engineering compatibility remains unverified.} -wraplength 850
            pack $content.tabs.suggestions.claim -fill x -pady 5;wrapLabel $content.tabs.suggestions.claim
            set n 0
            foreach row [dict get $result selected_suggestions] {
                set candidate [dict get $row entry]
                $content.tabs.suggestions.values.tree insert {} end -id [incr n] -values [list [dict get $row candidate_id] [dict get $candidate entry_id] [dict get $candidate revision] [dict get $row status]]
            }
            bind $content.tabs.suggestions.values.tree <<TreeviewSelect>> [list ::GX::LibraryBrowser::manualReviewCandidate $content [dict get $result selected_suggestions]]
            $content.tabs.suggestions.values.tree selection set 1
            manualReviewCandidate $content [dict get $result selected_suggestions]
        }
        ttk::frame $content.tabs.identity;$content.tabs add $content.tabs.identity -text {Identity and source}
        table $content.tabs.identity.values {field value};pack $content.tabs.identity.values -fill both -expand 1
        dict for {key value} [dict get $result entry fields] {
            if {[dict get $states $w manual_editors $key] eq {table}} continue
            $content.tabs.identity.values.tree insert {} end -values [list $key $value]
        }
        $content.tabs.identity.values.tree insert {} end -values [list source_id [dict get $result entry provenance source_id]]
        dict for {key editor} [dict get $states $w manual_editors] {
            if {$editor ne {table}} continue
            set columns [dict keys [dict get $states $w schemas record_types [[manualRoot $w].identity.type get] fields $key columns]]
            ttk::frame $content.tabs.$key;$content.tabs add $content.tabs.$key -text [string totitle [string map {_ { }} $key]]
            table $content.tabs.$key.values $columns;pack $content.tabs.$key.values -fill both -expand 1
            foreach row [::GX::datasetPublicationV2DictDefault [dict get $result entry fields] $key {}] {
                set values {};foreach column $columns {lappend values [::GX::datasetPublicationV2DictDefault $row $column {}]}
                $content.tabs.$key.values.tree insert {} end -values $values
            }
        }
        ttk::frame $content.tabs.files;$content.tabs add $content.tabs.files -text {Original local files}
        table $content.tabs.files.values {role filename sha256};pack $content.tabs.files.values -fill both -expand 1
        foreach resource [dict get $result entry resources] {
            if {[dict get $resource availability] ne "local"} continue
            $content.tabs.files.values.tree insert {} end -values [list [dict get $resource role] \
                [::GX::datasetPublicationV2DictDefault $resource original_filename {}] [dict get $resource sha256]]
        }
        ttk::frame $review.actions
        if {!$previewOnly} {ttk::button $review.actions.save -text {Save reviewed entries} -command [list ::GX::LibraryBrowser::manualCommit $w $parameters [[manualRoot $w].names.library get] $review]}
        ttk::button $review.actions.cancel -text {Back to editing} -command [list destroy $review]
        flow $review.actions
        pack $review.actions -side bottom -fill x -before $review.viewport
        status $w {Review ready; nothing saved.}
    }
}
proc ::GX::LibraryBrowser::manualReviewCandidate {review candidates} {
    if {![winfo exists $review.tabs.suggestions.values.tree]} return
    set selected [$review.tabs.suggestions.values.tree selection]
    if {[llength $selected]!=1} return
    set entry [dict get [lindex $candidates [expr {[lindex $selected 0]-1}]] entry]
    set tree $review.tabs.suggestions.details.tree;$tree delete [$tree children {}]
    foreach key {entry_id revision content_sha256} {$tree insert {} end -values [list $key [dict get $entry $key]]}
    dict for {key value} [dict get $entry fields] {$tree insert {} end -values [list $key $value]}
    $tree insert {} end -values [list attribution [dict get $entry provenance source_id]]
}
proc ::GX::LibraryBrowser::manualSave {w} {run $w {manualCommit $w [manualParameters $w 1] [[manualRoot $w].names.library get] {}}}
proc ::GX::LibraryBrowser::manualCommit {w parameters library review} {
    variable states
    run $w {
        set result [domain $w manual_import \{$parameters\}]
        dict set states $w last_receipt $result
        set saved {};foreach row [dict get $result entries] {if {[dict get $row entry_id] eq [dict get $result primary_entry_id]} {set saved $row;break}}
        set reference [dict create library_id [dict get $result library_id] entry_id [dict get $saved entry_id]]
        set actual [domain $w detail [format {{"reference":%s}} [object $reference]]]
        dict set reference revision [dict get $actual revision];dict set reference content_sha256 [dict get $actual content_sha256]
        dict set states $w previous $reference
        dict set states $w saved_resources [dict get $actual resources]
        dict set states $w removed_resources {}
        dict set states $w primary_resource {}
        clearAttachments $w
        [manualRoot $w].names.entry delete 0 end;[manualRoot $w].names.entry insert 0 [dict get $saved entry_id]
        if {[dict exists $states $w named_views manual_review]} {destroy [viewFor $w manual_review]}
        dict set states $w draft_baseline [draftSnapshot $w]
        if {[dict exists $states $w pages records]} {refresh $w}
        if {[dict get $states $w group] eq {component_editor}} {
            status $w "Saved [dict get $actual label] · [dict get $result library_id] · revision [dict get $actual revision]"
        } else {
            status $w "Saved primary record and [llength [dict get $result selected_suggestions]] selected suggestions in Library [dict get $result library_id], version [dict get $result version]. Zero Session Datasets created."
        }
        return [dict create reference $reference entry $actual]
    }
}
proc ::GX::LibraryBrowser::manualCancel {w} {
    set p [manualRoot $w]
    manualFields $w 1;clearAttachments $w
    $p.paste delete 1.0 end
    $p.suggestions.paste delete 1.0 end
    foreach field [list $p.names.label $p.names.entry] {$field delete 0 end}
    dict set ::GX::LibraryBrowser::states $w draft_baseline [draftSnapshot $w]
    status $w {Manual draft cancelled. Persistent Libraries and Sessions are unchanged.}
}
proc ::GX::LibraryBrowser::manualFileIds {w} {
    variable states
    set info [dict get $states $w]
    set ids {}
    set removed [::GX::datasetPublicationV2DictDefault $info removed_resources {}]
    for {set i 0} {$i<[llength [::GX::datasetPublicationV2DictDefault $info saved_resources {}]]} {incr i} {
        if {$i ni $removed} {lappend ids saved$i}
    }
    for {set i 0} {$i<[llength [dict get $info attachments]]} {incr i} {lappend ids new$i}
    return $ids
}
proc ::GX::LibraryBrowser::manualAttachments {w} {
    variable states
    set p [manualRoot $w]
    set table $p.attachments.tree
    $table delete [$table children {}]
    set info [dict get $states $w]
    set selected [::GX::datasetPublicationV2DictDefault $info primary_resource {}]
    set ids [manualFileIds $w]
    foreach id $ids {
        if {[string match saved* $id]} {
            set resource [lindex [dict get $info saved_resources] [string range $id 5 end]]
            set name [::GX::datasetPublicationV2DictDefault $resource original_filename [dict get $resource role]]
            set sha [::GX::datasetPublicationV2DictDefault $resource sha256 {}]
        } else {
            set resource [lindex [dict get $info attachments] [string range $id 3 end]]
            set name [file tail [dict get $resource path]]
            set sha [dict get $resource expected_sha256]
        }
        if {$id eq $selected || ($selected eq {} && [::GX::datasetPublicationV2DictDefault $resource primary 0])} {
            append name { · primary}
        }
        $table insert {} end -id $id -values [list [dict get $resource role] $name $sha]
    }
    $p.fileSummary configure -text "[llength $ids] resources · edits are applied when saving the revision"
}
proc ::GX::LibraryBrowser::manualFileAction {w action} {
    variable states
    run $w {
        set id [lindex [[manualRoot $w].attachments.tree selection] 0]
        if {$id eq {}} {error {Select one resource}}
        if {$action eq {primary}} {
            dict set states $w primary_resource $id
        } elseif {[string match saved* $id]} {
            set info [dict get $states $w]
            dict lappend info removed_resources [string range $id 5 end]
            dict set states $w $info
            if {[dict get $states $w primary_resource] eq $id} {dict set states $w primary_resource {}}
        } else {
            set i [string range $id 3 end]
            dict set states $w attachments [lreplace [dict get $states $w attachments] $i $i]
            dict set states $w primary_resource {}
        }
        manualAttachments $w
    }
}
proc ::GX::LibraryBrowser::manualOpenAttachment {w} {
    variable states
    run $w {
        set ids [[manualRoot $w].attachments.tree selection]
        if {[llength $ids]!=1} {error {Select one local file}}
        set id [lindex $ids 0]
        if {[string match saved* $id]} {error {Inspect saved resources in the displayed component preview}}
        set file [lindex [dict get $states $w attachments] [string range $id 3 end]]
        set path [dict get $file path]
        set stream [::open $path rb];try {set magic [read $stream 5]} finally {::close $stream}
        set isPdf [expr {$magic eq {%PDF-} || [string tolower [file extension $path]] eq {.pdf}}]
        if {$isPdf} {
            file stat $path info
            if {$info(type) ne {file} || $info(size)>33554432} {error {Local PDF is absent or exceeds 32 MiB}}
        }
        if {[::GX::sha256File $path] ne [dict get $file expected_sha256]} {error {The selected local file changed; select it again}}
        if {$isPdf} {
            manualPdf $w $file
        } elseif {[string tolower [file extension $path]] in {.png .jpg .jpeg .gif}} {
            set view [inlineView $w local_image manual "Local original — [file tail $path]"]
            set image [localImage $w $path]
            imageDisplay $view $image
            ttk::label $view.source -text "[dict get $file role] • original SHA256 [dict get $file expected_sha256]" -width 1 -wraplength 600 -padding 8;pack $view.source -fill x
            status $w {Selected original image opened read-only. Original source bytes and Library/Session data are unchanged.}
        } else {externalOpen $path}
    }
}
proc ::GX::LibraryBrowser::manualPdf {w file} {
    variable states
    if {![llength [info commands ::GX::datasetMediaViewerOpenArtifact]]} {error {This CORE has no managed Library PDF reader; install the compatible framework revision.}}
    set path [dict get $file path];file stat $path before
    if {$before(type) ne {file} || $before(size)>33554432} {error {Local PDF is absent or exceeds 32 MiB}}
    set allocation [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime viewer retention_seconds 0]]
    set state [dict get $states $w];dict lappend state allocations $allocation;dict set states $w $state
    try {
        set staged [file join [dict get $allocation path] original.pdf]
        set input [::open $path rb]
        try {
            set output [::open $staged {WRONLY CREAT EXCL}];fconfigure $output -translation binary
            try {set copied [fcopy $input $output -size 33554433]} finally {::close $output}
        } finally {::close $input}
        file stat $path after
        if {$copied>33554432 || $copied!=$before(size) || $before(dev)!=$after(dev) || $before(ino)!=$after(ino) || $before(size)!=$after(size)} {error {Local PDF changed while preparing its read-only view}}
        set expected [dict get $file expected_sha256]
        if {[::GX::sha256File $staged] ne $expected || [::GX::sha256File $path] ne $expected} {error {Local PDF bytes changed after selection}}
        set stream [::open $staged rb];try {set magic [read $stream 5]} finally {::close $stream}
        if {$magic ne {%PDF-}} {error {Selected local file is not a PDF}}
        set identity [dict create api_id SCIENTIFIC_LIBRARY_MANAGER_API_v1 reference draft-file-sha256:$expected sha256 $expected]
        set source [dict create allocation_id [dict get $allocation id] path $staged sha256 $expected source_identity $identity]
        set view [inlineView $w local_pdf manual "Local PDF — [file tail $path]"]
        ttk::label $view.identity -text "Draft local PDF • [file tail $path]\nOriginal SHA256: $expected • nothing saved to Library or Session" -wraplength 900 -padding 8
        pack $view.identity -fill x
        pdfOpen $w $view $allocation $source "Local PDF — [file tail $path]"
    } on error {message options} {
        if {[info exists view]} {catch {destroy $view}}
        catch {releaseAllocation $w [dict get $allocation id]}
        return -options $options $message
    }
}
proc ::GX::LibraryBrowser::edit {w} {
    variable states
    run $w {
        if {![dict exists $states $w selected_reference]} {error {Display one Library entry before editing}}
        set reference [dict get $states $w selected_reference]
        recordRequest $w detail [format {{"reference":%s}} [object $reference]] \
            {Preparing record for editing…} [list ::GX::LibraryBrowser::editRecord $w $reference]
    }
}
proc ::GX::LibraryBrowser::editRecord {w reference entry} {
    if {[literalValue $entry read_only 0]} {error {This entry is a read-only view of managed provider metadata. Use the normal Library package lifecycle to update its source.}}
    if {![canClose $w {Discard the unsaved draft and edit this record?}]} return
    fillManual $w $entry $reference
    status $w {Editing the Library record. Save to Library creates a new revision.}
}
proc ::GX::LibraryBrowser::fillManual {w entry reference {typed {}}} {
    variable states
    set p [manualRoot $w]
    if {$reference ne {}} {
        foreach key {entry_id revision content_sha256} {dict set reference $key [dict get $entry $key]}
    }
    $p.identity.type set [dict get $entry record_type];manualFields $w 1
    dict for {key value} [dict get $entry fields] {
        if {![dict exists $states $w manual_controls $key]} continue
        set control [dict get $states $w manual_controls $key]
        set kind [dict get $states $w schemas record_types [dict get $entry record_type] fields $key type]
        set editor [dict get $states $w manual_editors $key]
        if {$editor eq {table}} {dict set states $w table_rows $key $value;tableRender $w $key;continue}
        if {$editor eq {choice}} {
            if {$key eq {package_definition}} {
                showPackageChoice $w $control $value
                continue
            }
            $control set $value
            continue
        }
        if {$kind ne {string}} {
            # Preserve the type of structured values when opening the form.
            if {$typed eq {}} {set typed [::GX::nativeWorkspaceJsonDecode [dict get $entry result_json]]}
            set fieldTyped [dict get [lindex [dict get [lindex $typed 1] fields] 1] $key]
            set value [::GX::nativeWorkspaceJsonEncode $fieldTyped]
        }
        if {$editor eq {multiline}} {$control insert 1.0 $value} else {$control insert 0 $value}
    }
    foreach {control value} [list $p.names.library [literalValue $reference library_id] $p.names.entry [literalValue $entry entry_id] $p.names.label [dict get $entry label] $p.identity.source [dict get $entry provenance source_id]] {$control delete 0 end;$control insert 0 $value}
    dict set states $w previous $reference
    dict set states $w saved_resources [literalValue $entry resources]
    clearAttachments $w
    $p.paste delete 1.0 end
    $p.paste insert 1.0 [::GX::datasetPublicationV2DictDefault [dict get $entry provenance] original_text {}]
    set ::GX::LibraryBrowser::manualInclude($w) 0
    $p.suggestions.paste delete 1.0 end
    focusPage $w manual
    [pageRoot $w manual].viewport yview moveto 0
    dict set states $w draft_baseline [draftSnapshot $w]
}

proc ::GX::LibraryBrowser::openResource {w} {
    variable states
    run $w {
        set selected [[pageRoot $w records].detail.resources.values.tree selection]
        if {[llength $selected]!=1} {error {Select one local image or document}}
        set row [lindex [dict get $states $w displayed_resources] [expr {[lindex $selected 0]-1}]]
        set resource [dict get $row resource]
        if {[dict get $resource availability] ne {local}} {
            set url [::GX::datasetPublicationV2DictDefault $resource url {}]
            if {[string match https://* $url]} {
                externalOpen $url
                status $w {Opened the original source link.}
                return
            }
            error {The linked file is unavailable in this Library.}
        }
        set index [dict get $row index]
        set reference [dict get $row reference]
        set allocation [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime viewer retention_seconds 0]]
        set state [dict get $states $w];dict lappend state allocations $allocation;dict set states $w $state
        set parameters [::GX::LibraryEntryAcquisitionDispatchAPIv1::_stageParameters \
            [dict create reference $reference resource_index $index] $allocation]
        recordRequest $w stage $parameters {Opening the original Library file…} \
            [list ::GX::LibraryBrowser::showResource $w $resource $reference $index $allocation] [dict get $allocation id]
    }
}
proc ::GX::LibraryBrowser::showResource {w resource reference index allocation staged} {
    variable states
    ::GX::LibraryEntryAcquisitionDispatchAPIv1::_verifyContext $staged
    try {
        set view [inlineView $w library_resource records "Original Library resource — [dict get $resource role]"]
        dict set states $w inline_views $view allocation_id [dict get $allocation id]
        ttk::label $view.identity -text "[dict get $staged media_type]\nSHA256: [dict get $staged sha256]" -wraplength 800 -padding 8;pack $view.identity -fill x
        if {[string match image/* [dict get $staged media_type]]} {
            set image [localImage $w [dict get $staged source_path]]
            imageDisplay $view $image
        } elseif {[dict get $staged media_type] eq {application/pdf}} {
            set identity [dict create api_id SCIENTIFIC_LIBRARY_MANAGER_API_v1 reference "[dict get $staged library_id]/[dict get $staged entry_id]/resource/$index" sha256 [dict get $staged sha256] revision [dict get $staged revision]]
            set source [dict create allocation_id [dict get $allocation id] path [dict get $staged source_path] sha256 [dict get $staged sha256] source_identity $identity]
            if {[catch {pdfOpen $w $view $allocation $source "Library PDF — [dict get $resource role]"} message options]} {
                catch {destroy $view};catch {releaseAllocation $w [dict get $allocation id]};return -options $options $message
            }
        } elseif {[dict get $staged media_type] eq {chemical/x-mdl-sdfile}} {
            ::GX::viewerOpen viewer.molecule_3d molecule_3d [dict create library_source [dict merge $staged [dict create reference $reference resource_index $index]]]
        } else {
            ttk::label $view.path -text "Original bytes staged read-only for viewing:\n[dict get $staged source_path]\nUse Open original in your configured document application, or explicitly import it to a Session with its installed Acquisition Handler." -wraplength 800 -padding 12;pack $view.path -fill both -expand 1
            ttk::button $view.open -text {Open original document} -command [list ::GX::LibraryBrowser::externalOpen [dict get $staged source_path]];pack $view.open -pady 8
        }
        status $w {Viewing the original Library resource.}
    } on error {reason options} {
        if {[info exists view]} {catch {destroy $view}}
        return -options $options $reason
    }
}
proc ::GX::LibraryBrowser::imageClosed {view actual image} {if {$view eq $actual} {catch {image delete $image}}}
proc ::GX::LibraryBrowser::externalOpen {path} {
    if {$::tcl_platform(platform) eq {windows}} {exec {*}[auto_execok start] {} $path &} else {exec xdg-open $path &}
}
proc ::GX::LibraryBrowser::acquire {w} {
    variable states
    run $w {
        set ids [[pageRoot $w records].list.tree selection]
        if {$ids eq {}} {error {Select one or more rows in Library records; use Import displayed record for the detail currently shown}}
        set references {};foreach id $ids {lappend references [dict remove [lindex [dict get $states $w rows] [expr {$id-1}]] structure_views content_contract]}
        if {[llength $references]==1 && [dict get [lindex $references 0] record_type] in {electronics.component electronics.perfboard.board}} {
            acquireComponent $w [dict remove [lindex $references 0] label]
            return
        }
        acquireReferences $w $references {Selected Library records}
    }
}
proc ::GX::LibraryBrowser::acquireComponent {w reference} {
    variable states
    set session $::GX::currentSession
    if {$session eq {}} {error {Open a Session before importing Library records.}}
    set selection [dict create reference $reference resource_index -1]
    set inspected [::GX::LibraryEntryAcquisitionDispatchAPIv1::inspectSelection $selection]
    set handlers [dict get $inspected compatible_handlers]
    if {[llength $handlers]!=1} {
        acquireReferences $w [list $reference] {Selected Library record}
        return
    }
    dict set selection handler_id [lindex $handlers 0]
    dict set selection expected_sha256 [dict get $inspected sha256]
    set window $w.acquireComponent
    set fields [dict create dataset_id {type string label {Dataset ID}} namespace {type string label {Destination namespace (optional)}}]
    set id [dict get $reference entry_id]
    if {[::GX::datasetField $id id {}] ne {}} {set id {}}
    ::GX::uiFieldFormCreate $window {Import record to current Session} $fields [dict create dataset_id $id namespace {}] \
        [list ::GX::LibraryBrowser::acquireComponentCommit $w $session $selection] [dict get $states $w owner]
    $window.actions.apply configure -text {Import to Session}
    reviewSummary $window {Record and destination} "Dataset contract: [dict get $inspected content_contract]\nSession: [file tail $session]\n[pinSummary $reference]"
}
proc ::GX::LibraryBrowser::acquireComponentCommit {w session selection values} {
    variable states
    guard $w
    if {[string trim [dict get $values dataset_id]] eq {}} {error {Enter a unique Dataset ID.}}
    dict set selection dataset_id [dict get $values dataset_id]
    set receipt [::GX::LibraryEntryAcquisitionDispatchAPIv1::importSelected $session [list $selection] [dict get $values namespace]]
    dict set states $w last_receipt $receipt
    set result [lindex [dict get $receipt receipts] 0]
    if {[dict get $result status] ne {completed}} {error [dict get $result error]}
    destroy $w.acquireComponent
    ::GX::datasetBrowserRefresh
    status $w "Imported [join [dict get $result dataset_ids] {, }] into the current Session."
}
proc ::GX::LibraryBrowser::acquireDisplayed {w} {
    variable states
    run $w {
        if {![dict exists $states $w selected_reference]} {error {Display a Library entry before importing it}}
        set reference [dict get $states $w selected_reference]
        if {[dict get $states $w selected_entry record_type] in {electronics.component electronics.perfboard.board}} {
            acquireComponent $w $reference
        } else {
            acquireReferences $w [list $reference] {Displayed Library entry}
        }
    }
}
proc ::GX::LibraryBrowser::acquireRelated {w} {
    variable states
    run $w {
        set ids [[pageRoot $w records].detail.related.values.tree selection]
        if {$ids eq {} || [llength $ids]>100} {error {Select between 1 and 100 related rows for explicit review}}
        set references {};set seen {}
        foreach id $ids {
            set edge [lindex [dict get $states $w relations] [expr {$id-1}]]
            set reference [relatedTarget $w $edge]
            if {[::GX::datasetPublicationV2DictDefault $edge scope_status {}] eq {outside_scope}} {error [dict get $edge scope_reason]}
            if {[dict get $reference kind] ne {library_entry} || [dict get $edge resolution_status] ne {resolved}} {error {Select resolved, current Library-entry relations only. External, missing, stale and Dataset references are not implicitly imported; explicitly resolve/open a Library entry first.}}
            set key [list [dict get $reference library_id] [dict get $reference entry_id] [dict get $reference revision] [dict get $reference content_sha256]]
            if {$key in $seen} continue
            lappend seen $key;lappend references $reference
        }
        acquireReferences $w $references {Selected related Library entries}
    }
}
proc ::GX::LibraryBrowser::acquireReferences {w references scope} {
    variable states
    if {[llength $references]<1 || [llength $references]>100} {error {Explicitly select between 1 and 100 Library entries}}
    if {$::GX::currentSession eq {}} {error {Open a Session before importing Library records.}}
    set queue {}
    foreach reference $references {
        domain $w detail [format {{"reference":%s}} [object $reference]]
        foreach key {library_id entry_id revision content_sha256} {if {![dict exists $reference $key] || [dict get $reference $key] eq {}} {error "Selection must pin exact Library entry $key"}}
        lappend queue [dict remove $reference label structure_views content_contract]
    }
    foreach form {acquireRepresentation acquireHandler acquireDestination} {catch {destroy $w.$form}}
    dict set states $w acquisition_scope $scope
    dict set states $w acquisition_queue $queue;dict set states $w acquisition_selections {};dict set states $w acquisition_reviews {}
    acquireNext $w
}
proc ::GX::LibraryBrowser::pinSummary {reference} {
    return "Library: [dict get $reference library_id]\nEntry: [dict get $reference entry_id]\nRevision: [dict get $reference revision]\nEntry content SHA256: [dict get $reference content_sha256]"
}
proc ::GX::LibraryBrowser::reviewSummary {window title value} {
    if {[string length $value]>262144} {error {Selection review exceeds its bounded display budget; review fewer entries}}
    ttk::labelframe $window.review -text $title -padding 4
    text $window.review.text -height 7 -width 1 -wrap word -yscrollcommand [list $window.review.scroll set]
    ttk::scrollbar $window.review.scroll -orient vertical -command [list $window.review.text yview]
    pack $window.review.scroll -side right -fill y;pack $window.review.text -fill both -expand 1
    $window.review.text insert 1.0 $value;$window.review.text configure -state disabled
    pack $window.review -side top -fill x -padx 8 -pady 4 -before $window.scroll
}
proc ::GX::LibraryBrowser::acquireNext {w} {
    variable states
    run $w {
        set queue [dict get $states $w acquisition_queue]
        if {$queue eq {}} {
            set fields [dict create session_path {type string label {Existing target Session path}} namespace {type string label {Destination Namespace (blank = root)}}]
            set session {};if {[info exists ::GX::currentSession]} {set session $::GX::currentSession}
            ::GX::uiFieldFormCreate $w.acquireDestination {Import reviewed selection to Session} $fields [dict create session_path $session namespace {}] [list ::GX::LibraryBrowser::acquireCommit $w] [dict get $::GX::LibraryBrowser::states $w owner]
            set summaries {};foreach review [dict get $states $w acquisition_reviews] {lappend summaries $review}
            reviewSummary $w.acquireDestination {Exact reviewed selection — destination below} "[join $summaries \n\n]\n\nBatch semantics: each explicitly reviewed Library entry uses its selected existing Acquisition Handler transaction. Outcomes are reported per entry; arbitrary related entries do not imply a Dataset Group. The Session path and Namespace below are the final publication destination."
            return
        }
        set reference [dict remove [lindex $queue 0] label]
        set detail [domain $w detail [format {{"reference":%s}} [object $reference]]]
        set choices {}
        if {[::GX::datasetPublicationV2DictDefault $detail content_contract {}] ne {}} {lappend choices {-1: structured record}}
        set n -1;foreach resource [dict get $detail resources] {incr n;if {[dict get $resource availability] eq {local}} {lappend choices "$n: [dict get $resource role]"}}
        if {$choices eq {}} {error {This selected entry has no locally available acquisition representation; select an actual linked record or file}}
        dict set states $w acquisition_reference $reference
        ::GX::uiFieldFormCreate $w.acquireRepresentation "[dict get $states $w acquisition_scope]: [dict get $reference library_id]/[dict get $reference entry_id]" [dict create representation [dict create type choice values $choices label Representation] dataset_id {type string label {Proposed Dataset ID}}] [dict create representation [lindex $choices 0] dataset_id [dict get $reference entry_id]] [list ::GX::LibraryBrowser::acquireRepresentation $w] [dict get $::GX::LibraryBrowser::states $w owner]
        set summary "[pinSummary $reference]\nRecord type: [dict get $detail record_type]\nStructured content contract: [::GX::datasetPublicationV2DictDefault $detail content_contract unavailable]"
        set n -1;foreach resource [dict get $detail resources] {incr n;append summary "\nResource $n: [dict get $resource role] • [dict get $resource availability] • [::GX::datasetPublicationV2DictDefault $resource media_type {}]\nResource original SHA256: [::GX::datasetPublicationV2DictDefault $resource sha256 unavailable]"}
        reviewSummary $w.acquireRepresentation {Pinned entry and original resources} $summary
    }
}
proc ::GX::LibraryBrowser::acquireRepresentation {w values} {
    variable states
    run $w {
        set index [lindex [split [dict get $values representation] :] 0]
        set selection [dict create reference [dict get $states $w acquisition_reference] resource_index $index dataset_id [dict get $values dataset_id]]
        set inspected [::GX::LibraryEntryAcquisitionDispatchAPIv1::inspectSelection $selection]
        set handlers [dict get $inspected compatible_handlers]
        if {$handlers eq {}} {error {No enabled compatible Acquisition Handler/Contract for the selected representation}}
        dict set selection expected_sha256 [dict get $inspected sha256]
        dict set states $w acquisition_current $selection
        set summary "[pinSummary [dict get $selection reference]]\nRepresentation: [dict get $values representation]\nProposed Dataset ID: [dict get $values dataset_id]\nSelected representation bytes SHA256: [dict get $inspected sha256]\nActual content contract: [dict get $inspected content_contract]\nMedia type: [dict get $inspected media_type]"
        dict set states $w acquisition_current_review $summary
        catch {destroy $w.acquireRepresentation}
        ::GX::uiFieldFormCreate $w.acquireHandler {Review Acquisition Handler} [dict create handler_id [dict create type choice values $handlers label {Installed compatible handler}]] [dict create handler_id [lindex $handlers 0]] [list ::GX::LibraryBrowser::acquireHandler $w] [dict get $::GX::LibraryBrowser::states $w owner]
        reviewSummary $w.acquireHandler {Exact representation — choose its handler below} "$summary\nRecognized compatible handlers: [join $handlers {, }]"
    }
}
proc ::GX::LibraryBrowser::acquireHandler {w values} {
    variable states
    run $w {
        set state [dict get $states $w]
        dict lappend state acquisition_selections [dict merge [dict get $state acquisition_current] $values]
        dict lappend state acquisition_reviews "[dict get $state acquisition_current_review]\nChosen Acquisition Handler: [dict get $values handler_id]"
        dict set state acquisition_queue [lrange [dict get $state acquisition_queue] 1 end]
        dict set states $w $state
        catch {destroy $w.acquireHandler}
        acquireNext $w
    }
}
proc ::GX::LibraryBrowser::acquireCommit {w values} {
    run $w {
        set selections [dict get $::GX::LibraryBrowser::states $w acquisition_selections]
        set receipt [::GX::LibraryEntryAcquisitionDispatchAPIv1::importSelected [dict get $values session_path] $selections [dict get $values namespace]]
        dict set ::GX::LibraryBrowser::states $w last_receipt $receipt
        ::GX::datasetBrowserRefresh
        catch {destroy $w.acquireDestination}
        status $w {Selected Acquisition finished. View last operation receipt for actual per-entry outcomes.}
    }
}

proc ::GX::LibraryBrowser::showReceipt {w {page records}} {
    run $w {
        if {![dict exists $::GX::LibraryBrowser::states $w last_receipt]} {error {No completed operation receipt in this Browser lifetime}}
        set view [inlineView $w receipt $page {Actual Library operation receipt}]
        text $view.text -wrap word -width 1 -height 4 -yscrollcommand [list $view.y set]
        ttk::scrollbar $view.y -orient vertical -command [list $view.text yview]
        pack $view.y -side right -fill y;pack $view.text -fill both -expand 1
        $view.text insert end [dict get $::GX::LibraryBrowser::states $w last_receipt]
        $view.text configure -state disabled
        status $w {Read-only operation receipt opened.}
    }
}

proc ::GX::LibraryBrowser::sourceInspect {w} {
    variable states
    run $w {
        set chosen [[pageRoot $w sources].selection.tree selection]
        if {[llength $chosen]!=1} {error {Select one actual source record to inspect}}
        set row [lindex [dict get $states $w bundle entries] [expr {[lindex $chosen 0]-1}]]
        set entry [dict get $row entry]
        dict set states $w inspected_source_entry $entry
        set view [inlineView $w source_detail sources {Source record — read-through consultation}]
        ttk::label $view.title -text "[dict get $entry label] • [dict get $entry record_type]" -padding 10;pack $view.title -fill x
        ::GX::uiFieldComponentCreate $view.tabs tabs {} {} {};pack $view.tabs -fill both -expand 1
        ttk::frame $view.tabs.identity;$view.tabs add $view.tabs.identity -text {Fields and source}
        table $view.tabs.identity.values {field value};pack $view.tabs.identity.values -fill both -expand 1
        set definitions [dict get $states $w schemas record_types [dict get $entry record_type] fields]
        set n 0
        dict for {key value} [dict get $entry fields] {
            set definition [::GX::datasetPublicationV2DictDefault $definitions $key {}]
            if {[::GX::datasetPublicationV2DictDefault $definition editor {}] eq {table}} {
                set tab $view.tabs.typed[incr n];ttk::frame $tab;$view.tabs add $tab -text [::GX::datasetPublicationV2DictDefault $definition label $key]
                set columns [dict keys [dict get $definition columns]]
                table $tab.values $columns;pack $tab.values -fill both -expand 1
                foreach record $value {set cells {};foreach column $columns {lappend cells [::GX::datasetPublicationV2DictDefault $record $column {}]};$tab.values.tree insert {} end -values $cells}
            } else {$view.tabs.identity.values.tree insert {} end -values [list $key $value]}
        }
        dict for {key value} [dict get $entry provenance] {$view.tabs.identity.values.tree insert {} end -values [list provenance.$key $value]}
        ttk::frame $view.tabs.resources;$view.tabs add $view.tabs.resources -text {Actual source images and documents}
        table $view.tabs.resources.values {role availability url sha256};pack $view.tabs.resources.values -fill both -expand 1
        set n 0;foreach resource [dict get $entry resources] {$view.tabs.resources.values.tree insert {} end -id [incr n] -values [list [dict get $resource role] [dict get $resource availability] [::GX::datasetPublicationV2DictDefault $resource url {}] [::GX::datasetPublicationV2DictDefault $resource sha256 {}]]}
        ttk::frame $view.actions
        ttk::button $view.actions.image -text {View source image (memory only)} -command [list ::GX::LibraryBrowser::sourceImage $w]
        ttk::button $view.actions.document -text {Open original source document link} -command [list ::GX::LibraryBrowser::sourceDocument $w]
        ttk::button $view.actions.close -text Close -command [list destroy $view]
        pack $view.actions.image $view.actions.document $view.actions.close -side left -padx 6 -pady 6;pack $view.actions -fill x
    }
}
proc ::GX::LibraryBrowser::sourceImage {w} {
    variable states
    run $w {
        set entry [dict get $states $w inspected_source_entry]
        set options [format {{"transient_asset_entry_id":%s}} [str [dict get $entry entry_id]]]
        request $w content [list [dict get $states $w source_library] read_entry [dict create entry_id [dict get $states $w primary_source_entry] options_json $options]] image
    }
}
proc ::GX::LibraryBrowser::sourceDocument {w} {
    variable states
    run $w {
        set selected [[viewFor $w source_detail].tabs.resources.values.tree selection]
        if {[llength $selected]!=1} {error {Select one actual source document link}}
        set resource [lindex [dict get $states $w inspected_source_entry resources] [expr {[lindex $selected 0]-1}]]
        if {![dict exists $resource url] || ![string match https://* [dict get $resource url]]} {error {This resource has no HTTPS source document link}}
        externalOpen [dict get $resource url]
        status $w {Sent source document link to external handler.}
    }
}
proc ::GX::LibraryBrowser::localImage {w path} {
    variable states
    if {![catch {image create photo -file $path} image]} {return $image}
    set allocation [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime viewer retention_seconds 0]]
    set state [dict get $states $w];dict lappend state allocations $allocation;dict set states $w $state
    set artifact [::GX::datasetPreviewImageArtifact $path [dict get $allocation path] 1]
    if {![dict exists $artifact path]} {error {Configured image preview cannot display this local format}}
    return [image create photo -file [dict get $artifact path]]
}
proc ::GX::LibraryBrowser::sourceImageReply {w result} {
    variable states
    run $w {
        set images [::GX::datasetPublicationV2DictDefault [dict get $result payload] preview_assets {}]
        if {$images eq {}} {error {This source did not return a supported image preview}}
        set asset [lindex $images 0]
        set generation [dict get $states $w generation]
        set callback [list ::GX::LibraryBrowser::sourceImageConverted $w $generation [dict get $asset role] [dict get $asset sha256]]
        set request [::GX::datasetPreviewImageMemory [binary decode base64 [dict get $asset data_base64]] $callback]
        dict set states $w request $request
        status $w {Preparing bounded image preview in memory…}
    }
}
proc ::GX::LibraryBrowser::sourceImageConverted {w generation role originalSHA response} {
    variable states
    if {![dict exists $states $w] || [dict get $states $w generation]!=$generation} return
    dict set states $w request {}
    run $w {
        if {![dict get $response ok]} {error [dict get $response error]}
        set result [dict get $response result]
        if {[dict get $result original_sha256] ne $originalSHA} {error {Source image identity changed before display}}
        set view [inlineView $w source_image sources {Source image — transient memory, not saved}]
        set image [image create photo -data [binary decode base64 [dict get $result data_base64]]]
        imageDisplay $view $image
        ttk::label $view.source -text "$role • transient memory preview • original SHA256 $originalSHA" -wraplength 900 -padding 8;pack $view.source -fill x
        status $w {Source image displayed from memory. No API response, image or Library entry was saved.}
    }
}

proc ::GX::LibraryBrowser::forward {w} {
    variable states
    set state [dict get $states $w];set forward [dict get $state forward_history]
    if {$forward eq {}} return
    set old [dict get $state selected_reference]
    inspect $w [lindex $forward end] [list ::GX::LibraryBrowser::navigationComplete $w forward $old]
}
proc ::GX::LibraryBrowser::externalCandidate {w values} {
    variable states
    set state [dict get $states $w];set old [dict get $state selected_reference]
    inspect $w [dict remove [dict get $state external_candidates [dict get $values candidate]] label] \
        [list ::GX::LibraryBrowser::navigationComplete $w follow $old]
}
proc ::GX::LibraryBrowser::relatedPage {w delta} {
    set offset [::GX::datasetPublicationV2DictDefault [dict get $::GX::LibraryBrowser::states $w] related_offset 0]
    relatedRefresh $w [expr {max(0,$offset+$delta)}]
}
proc ::GX::LibraryBrowser::relatedRefresh {w {offset 0}} {
    variable states
    run $w {
        set p [pageRoot $w records].detail.related
        set reference [dict get $states $w selected_reference]
        set relationType [$p.filters.type get];if {$relationType eq {All relation types}} {set relationType {}}
        set parameters [format {{"reference":%s,"direction":%s,"relation_type":%s,"source_id":%s,"offset":%d,"limit":100}} [object $reference] [str [$p.filters.direction get]] [str $relationType] [str [$p.filters.source get]] $offset]
        recordRequest $w related $parameters {Loading related records…} \
            [list ::GX::LibraryBrowser::showRelations $w $reference $offset]
    }
}
proc ::GX::LibraryBrowser::showRelations {w reference offset result} {
    variable states
    set tree [pageRoot $w records].detail.related.values.tree
    dict set states $w relations [dict get $result records]
    dict set states $w related_offset $offset
    $tree delete [$tree children {}]
    set n 0
    foreach edge [dict get $result records] {
        set from [dict get $edge from_reference]
        set direction [expr {[dict get $from library_id] eq [dict get $reference library_id] && [dict get $from entry_id] eq [dict get $reference entry_id] ? {outgoing} : {incoming}}]
        $tree insert {} end -id [incr n] -values [relationCells $w $edge $direction]
    }
    status $w "[llength [dict get $result records]] / [dict get $result total] source-attributed relations • offset $offset"
}
