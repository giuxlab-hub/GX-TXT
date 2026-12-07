# SPDX-License-Identifier: GPL-3.0-or-later
# Read-only logical inspection in the original Dataset Browser. The admitted
# public inspector and original Job/Resource owners retain scientific authority.
namespace eval ::GX::FunctionBrowser {
    variable panel .top.nb.channels.views.function
    variable view {};variable serial 0;variable settleAfter {}
    variable catalogSubscription {};variable catalogToken {};variable configurationSubscription {}
}
proc ::GX::FunctionBrowser::build {notebook} {
    variable panel;variable catalogSubscription;variable configurationSubscription
    if {$notebook ne {.top.nb.channels.views}} {error {Function inspection belongs to the original Dataset notebook}}
    if {[winfo exists $panel]} return
    ttk::frame $panel -padding 6
    $notebook add $panel -text Function
    $notebook hide $panel
    ttk::label $panel.title -text {Mathematical function — read only} -font TkHeadingFont -anchor w
    ttk::label $panel.source -text {} -anchor w -wraplength 760
    ttk::label $panel.context -text {} -anchor w -width 1 -font TkHeadingFont
    ttk::label $panel.breadcrumb -text {} -anchor w -width 1
    ttk::label $panel.status -text {Activate a mathematical Function Dataset, then select this tab.} -anchor w -wraplength 760
    pack $panel.title $panel.source $panel.context $panel.breadcrumb $panel.status -fill x -pady 2
    ttk::frame $panel.read
    foreach {key title action} {refresh {Read canonical Function} begin cancel {Cancel read} cancel} {
        ttk::button $panel.read.$key -text $title -command [list ::GX::FunctionBrowser::$action]
        pack $panel.read.$key -side left -padx {0 6}
    }
    pack $panel.read -fill x -pady 4
    ttk::frame $panel.navigation
    foreach {key title action} {root {Complete record} root up Up up previous Previous previous next Next next} {
        ttk::button $panel.navigation.$key -text $title -command [list ::GX::FunctionBrowser::$action] -state disabled
        pack $panel.navigation.$key -side left -padx {0 4}
    }
    ttk::label $panel.range -text {} -anchor w -wraplength 760
    pack $panel.navigation $panel.range -fill x -pady 2
    ttk::panedwindow $panel.panes -orient horizontal
    ttk::frame $panel.panes.fields
    ttk::frame $panel.panes.detail
    $panel.panes add $panel.panes.fields -weight 3
    $panel.panes add $panel.panes.detail -weight 2
    set tree $panel.panes.fields.tree
    ttk::treeview $tree -columns {kind value} -show {tree headings} -selectmode browse -height 12
    $tree heading #0 -text {Field / element}
    $tree heading kind -text Type
    $tree heading value -text {Value preview}
    $tree column #0 -width 280 -minwidth 100 -stretch 1
    $tree column kind -width 80 -minwidth 70 -stretch 0
    $tree column value -width 240 -minwidth 100 -stretch 1
    ttk::scrollbar $panel.panes.fields.y -command [list $tree yview]
    ttk::scrollbar $panel.panes.fields.x -orient horizontal -command [list $tree xview]
    $tree configure -yscrollcommand [list $panel.panes.fields.y set] -xscrollcommand [list $panel.panes.fields.x set]
    grid $tree -row 0 -column 0 -sticky nsew
    grid $panel.panes.fields.y -row 0 -column 1 -sticky ns
    grid $panel.panes.fields.x -row 1 -column 0 -sticky ew
    grid columnconfigure $panel.panes.fields 0 -weight 1;grid rowconfigure $panel.panes.fields 0 -weight 1
    ttk::frame $panel.panes.fields.actions
    ttk::button $panel.panes.fields.actions.open -text {Open field / value} -command ::GX::FunctionBrowser::openSelection -state disabled
    ttk::button $panel.panes.fields.actions.name -text {Read full field name} -command ::GX::FunctionBrowser::name -state disabled
    pack $panel.panes.fields.actions.open $panel.panes.fields.actions.name -side left -padx 3 -pady 4
    grid $panel.panes.fields.actions -row 2 -column 0 -columnspan 2 -sticky w
    ::text $panel.panes.detail.text -wrap word -font TkTextFont -state disabled -takefocus 1 -width 25 -padx 8 -pady 6 \
        -yscrollcommand [list $panel.panes.detail.y set]
    ttk::scrollbar $panel.panes.detail.y -command [list $panel.panes.detail.text yview]
    ttk::button $panel.panes.detail.copy -text {Copy range} -command ::GX::FunctionBrowser::copy -state disabled
    ttk::button $panel.panes.detail.context -text {Show context} -command ::GX::FunctionBrowser::toggleContext -state disabled
    if {[llength [info commands ::GX::native2DViewportTooltip]]} {
        ::GX::native2DViewportTooltip $panel.panes.detail.copy {Copy exactly the characters displayed in the current name or value range.}
        ::GX::native2DViewportTooltip $panel.panes.detail.context {Switch between the inspected field value and its original source record and complete ordinal path.}
    }
    pack $panel.panes.detail.copy $panel.panes.detail.context -side bottom -anchor w -padx 4 -pady 4
    pack $panel.panes.detail.y -side right -fill y
    pack $panel.panes.detail.text -fill both -expand 1
    pack $panel.panes -fill both -expand 1 -pady 4
    ttk::label $panel.help -text {Open a field to read its complete contents. Previous / Next show exact ranges. Previews are not complete values. No evaluation or scientific publication is performed.} -wraplength 760 -justify left
    pack $panel.help -fill x
    ::bind $tree <<TreeviewSelect>> ::GX::FunctionBrowser::selected
    ::bind $tree <Double-1> {::GX::FunctionBrowser::openSelection;break}
    ::bind $tree <Return> {::GX::FunctionBrowser::openSelection;break}
    ::bind $tree <BackSpace> {::GX::FunctionBrowser::up;break}
    ::bind $tree <Home> {::GX::FunctionBrowser::keyboardEdge first;break}
    ::bind $tree <End> {::GX::FunctionBrowser::keyboardEdge last;break}
    ::bind $panel <Destroy> +[list ::GX::FunctionBrowser::destroyed %W]
    ::bind $panel <Configure> +[list ::GX::FunctionBrowser::resize %w]
    rebindCatalog
    set configurationSubscription [::GX::configurationSubscribe ::GX::FunctionBrowser::configurationChanged]
}
proc ::GX::FunctionBrowser::resize {width} {
    variable panel
    if {![winfo exists $panel]} return
    foreach key {source status range help} {$panel.$key configure -wraplength [expr {max(240,$width-20)}]}
    if {$::GX::FunctionBrowser::view ne {} && [dict get $::GX::FunctionBrowser::view phase] eq {ready} &&
        [dict exists $::GX::FunctionBrowser::view full_context]} {
        caption context [dict get $::GX::FunctionBrowser::view full_context]
        caption breadcrumb [dict get $::GX::FunctionBrowser::view full_breadcrumb]
    }
}
proc ::GX::FunctionBrowser::visible {} {
    variable panel
    expr {[llength [info commands ::winfo]] && [winfo exists $panel] && [winfo exists .top.nb] &&
        [.top.nb select] eq {.top.nb.channels} && [.top.nb.channels.views select] eq $panel}
}
proc ::GX::FunctionBrowser::eligible {mode id} {
    expr {$mode eq {imported} && $id ne {} && $::GX::currentSession ne {} &&
        [::GX::datasetField $id contract {}] eq {mathematical.function}}
}
proc ::GX::FunctionBrowser::rebindCatalog {} {
    variable catalogSubscription;variable catalogToken
    set token [dict get [::GX::datasetCatalogSnapshot] session_token]
    if {$catalogSubscription ne {} && $catalogToken eq $token} return
    if {$catalogSubscription ne {}} {::GX::datasetCatalogUnsubscribe $catalogSubscription}
    set catalogSubscription [::GX::datasetCatalogSubscribe ::GX::FunctionBrowser::catalogChanged]
    set catalogToken $token
}
proc ::GX::FunctionBrowser::reconcile {mode id} {
    variable panel;variable view;variable serial
    if {![winfo exists $panel]} return
    rebindCatalog
    if {![eligible $mode $id]} {
        cancel {The active Dataset is not a mathematical Function}
        set view {}
        .top.nb.channels.views hide $panel
        return
    }
    .top.nb.channels.views add $panel -text Function
    if {$view eq {} || [dict get $view id] ne $id || [dict get $view session] ne $::GX::currentSession ||
        [dict get $view choice] ne $::GX::variableDatasetChoice} {
        cancel {The original active Dataset changed}
        set view [dict create id $id session $::GX::currentSession choice $::GX::variableDatasetChoice \
            panel_id [winfo id $panel] epoch [incr serial] phase idle records {}]
        clear
        $panel.source configure -text "Dataset: $id"
        $panel.status configure -text {Select this tab to read the canonical Function.}
    }
    tabChanged
}
proc ::GX::FunctionBrowser::captureIdentity {} {
    variable panel;variable view
    lassign [::GX::datasetInspectionParseChoice $::GX::variableDatasetChoice] mode id
    if {$view eq {} || ![visible] || ![eligible $mode $id] ||
        [dict get $view id] ne $id || [dict get $view session] ne $::GX::currentSession ||
        [dict get $view choice] ne $::GX::variableDatasetChoice || [dict get $view panel_id] ne [winfo id $panel]} {
        error {The original active Function Browser page changed or is hidden}
    }
    return [dict create id $id panel $panel panel_id [dict get $view panel_id] epoch [dict get $view epoch] choice [dict get $view choice]]
}
proc ::GX::FunctionBrowser::tabChanged {} {
    variable view
    if {$view eq {}} return
    if {![visible]} {
        if {[dict exists $view token]} {cancel {The Function tab is hidden};dict set view phase idle}
        return
    }
    if {[dict get $view phase] eq {idle}} {schedule}
}
proc ::GX::FunctionBrowser::schedule {} {
    variable settleAfter;variable panel
    if {$::GX::FunctionGUIRead::closePending || ![llength [info commands ::winfo]] || ![winfo exists $panel]} return
    if {$settleAfter eq {}} {set settleAfter [after idle ::GX::FunctionBrowser::settled]}
}
proc ::GX::FunctionBrowser::settled {} {
    variable settleAfter;variable view
    set settleAfter {}
    if {$::GX::FunctionGUIRead::closePending} return
    if {![winfo exists .top.nb.channels.views.function]} return
    lassign [::GX::datasetInspectionParseChoice $::GX::variableDatasetChoice] mode id
    reconcile $mode $id
    if {$view ne {} && [visible] && [dict get $view phase] eq {idle}} {begin}
}
proc ::GX::FunctionBrowser::changed {} {
    variable view
    # The existing dirty-draft guard may restore the previous active choice.
    # Reconcile only after that synchronous selection decision has settled.
    if {$view ne {}} {dict set view phase idle}
    schedule
}
proc ::GX::FunctionBrowser::clear {} {
    variable panel
    set tree $panel.panes.fields.tree
    $tree delete [$tree children {}]
    text {}
    $panel.context configure -text {}; $panel.breadcrumb configure -text {}
    $panel.range configure -text {}
    controls 0
}
proc ::GX::FunctionBrowser::text {value} {
    variable panel
    set widget $panel.panes.detail.text
    $widget configure -state normal;$widget delete 1.0 end;$widget insert 1.0 $value;$widget configure -state disabled
}
proc ::GX::FunctionBrowser::controls {enabled} {
    variable panel;variable view
    set state [expr {$enabled?{!disabled}:{disabled}}]
    foreach path {navigation.root navigation.up navigation.previous navigation.next panes.fields.actions.open panes.fields.actions.name panes.detail.copy panes.detail.context} {
        $panel.$path state $state
    }
    if {!$enabled} return
    set page [dict get $view page]
    if {[dict get $page path] eq {}} {$panel.navigation.up state disabled}
    if {[dict get $page offset]==0} {$panel.navigation.previous state disabled}
    if {[dict get $page complete]} {$panel.navigation.next state disabled}
    if {[dict get $page range_kind] ne {children} || ![llength [dict get $page records]]} {$panel.panes.fields.actions.open state disabled}
    if {[dict get $page range_kind] eq {children}} {$panel.panes.detail.copy state disabled}
}
proc ::GX::FunctionBrowser::begin {} {
    variable panel;variable view;variable serial
    if {$view eq {} || ![visible]} return
    if {$::GX::FunctionGUIRead::closePending} {
        $panel.status configure -text {GX-TXT is closing; no new Function read can start.}
        return
    }
    if {[catch {
        captureIdentity
        cancel {A new canonical Function read was requested}
        set view [dict create id [dict get $view id] session [dict get $view session] choice [dict get $view choice] \
            panel_id [dict get $view panel_id] epoch [incr serial] phase revision navigation_serial 0 page_offsets {} records {}]
        clear
        $panel.status configure -text {Reading the first canonical Dataset revision…}
        set token [::GX::FunctionGUIRead::captureBrowser [dict get $view id] $panel]
        dict set view token $token
        ::GX::FunctionGUIRead::readBrowserRevision $token ::GX::FunctionBrowser::firstRevision
    } reason]} {failed $reason}
}
proc ::GX::FunctionBrowser::same {token} {
    variable view
    expr {$view ne {} && [dict exists $view token] && [dict get $view token] eq $token}
}
proc ::GX::FunctionBrowser::firstRevision {token response} {
    variable panel;variable view
    if {![same $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set revision [dict get $response revision]
        ::GX::FunctionGUIRead::bind $token $panel $revision
        dict set view phase submitting
        $panel.status configure -text {Reading the admitted logical Function through its managed Job…}
        # Let the original revision callback unwind before managed readiness,
        # as the separate Function Viewer does. Keep the same bound intent.
        ::GX::FunctionGUIRead::deferBrowserStart $token $revision
    } reason]} {failed $reason}
}
proc ::GX::FunctionBrowser::start {token revision} {
    variable panel;variable view
    if {![same $token]} return
    if {[dict get $view phase] ne {submitting} || ![visible] || $::GX::FunctionGUIRead::closePending} {
        cancel {The original Function page retired before managed readiness}
        return
    }
    if {[catch {::GX::FunctionGUIRead::start $token $panel $revision ::GX::FunctionBrowser::completed} reason]} {failed $reason}
}
proc ::GX::FunctionBrowser::completed {token response} {
    variable view
    if {![same $token]} {::GX::FunctionGUIRead::finishPresentation $token;return}
    if {[catch {
        set entry [::GX::FunctionGUIRead::current $token]
        if {![dict get $response ok]} {error [dict get $response error]}
        set proof [dict get $response function_read_result]
        foreach {key value} [list schema gxtxt.mathematical-function-inspect.result.v1 request_id $token \
            dataset_id [dict get $entry id] dataset_revision [dict get $entry revision] \
            unit_context_sha256 [dict get $entry context unit fingerprint_sha256] logical_file function-logical.json \
            logical_schema gxtxt.function.logical_inspection.v1] {
            if {[dict get $proof $key] ne $value} {error {The admitted logical receipt differs from the original Browser request}}
        }
        dict set view proof $proof;dict set view job [dict get $response job_id]
        set request [::GX::ScientificRead::request revision [dict get $entry context session] [list [dict get $entry id]] \
            [list ::GX::FunctionGUIRead::booleanCurrent $token] [list ::GX::FunctionBrowser::revisionReady $token]]
        dict set view revision_request $request
        set reads [dict get $entry presentation_reads];lappend reads $request
        dict set ::GX::FunctionGUIRead::intents $token presentation_reads $reads
    } reason]} {failed $reason}
}
proc ::GX::FunctionBrowser::revisionReady {token request response} {
    variable view
    if {![same $token]} {::GX::FunctionGUIRead::finishPresentation $token;return}
    if {[catch {
        set entry [::GX::FunctionGUIRead::current $token]
        if {[dict get $view revision_request] ne $request || ![dict get $response ok] ||
            [dict get $response result] ne [dict get $entry revision]} {error {The first canonical Function revision is no longer current}}
        dict set view phase verified
        navigate {} 0 value
    } reason]} {failed $reason}
}
proc ::GX::FunctionBrowser::navigate {path offset facet} {
    variable panel;variable view
    if {$view eq {} || ![dict exists $view token]} return
    set token [dict get $view token]
    if {[catch {
        set entry [::GX::FunctionGUIRead::current $token]
        if {[dict get $view phase] ni {verified ready paging} || ![dict exists $entry terminal] ||
            [dict get $entry terminal state] ne {COMPLETED} || [dict get $entry terminal function_read_validation] ne {verified} ||
            [dict get $entry job] ne [dict get $view job] ||
            [dict get $entry terminal function_read_result] ne [dict get $view proof]} {error {Logical paging requires its actual verified terminal inspection and original revision}}
        set proof [dict get $view proof]
        if {[dict exists $view helper]} {::GX::scriptJobRequestCancel [dict get $view helper] cancelled}
        dict incr view navigation_serial
        set serial [dict get $view navigation_serial];set requestId $token-page-$serial
        set fields {}
        foreach {key value} [list schema gxtxt.function.logical_page.request.v1 request_id $requestId \
            session [dict get $entry context session] job_id [dict get $view job] logical_sha256 [dict get $proof logical_sha256] \
            dataset_id [dict get $entry id] dataset_revision [dict get $entry revision] unit_context_sha256 [dict get $proof unit_context_sha256] facet $facet] {
            dict set fields $key [list text $value]
        }
        dict set fields logical_byte_count [list int [dict get $proof logical_byte_count]]
        dict set fields offset [list int $offset]
        set segments {}
        foreach segment $path {lappend segments [list object [dict create kind [list text [dict get $segment kind]] ordinal [list int [dict get $segment ordinal]]]]}
        dict set fields path [list array $segments]
        set control [::GX::nativeWorkspaceJsonEncode [list object $fields]]
        if {[string bytelength $control]>65536} {error {Logical navigation exceeds the bounded control profile; no incomplete value is presented as complete}}
        set command [list [::GX::runtimeToolRequired python] -I -B [file join $::GX::scriptDir core python gxtxt_function_inspection_page_v1.py]]
        set helper [::GX::scriptJobAsync $command $control [list ::GX::FunctionBrowser::pageReady $token $serial $requestId $path $offset $facet] \
            {timeout_ms 60000 max_bytes 1048576 ui_lifetime 0 process_group 0 separate_stderr 1 label {Logical Function page}}]
        dict set view helper $helper;dict set view phase paging
        # Keep only actual live helper IDs, including superseded owned requests.
        set helpers {}
        foreach old [::GX::datasetPublicationV2DictDefault $entry presentation_helpers {}] {
            if {[dict exists $::GX::scriptJobRequests $old]} {lappend helpers $old}
        }
        lappend helpers $helper;dict set ::GX::FunctionGUIRead::intents $token presentation_helpers $helpers
        controls 0
        $panel.context configure -text {Reading source context…};$panel.breadcrumb configure -text {}
        $panel.status configure -text {Reading one authenticated logical range…}
    } reason]} {failed $reason}
}
proc ::GX::FunctionBrowser::pageReady {token serial requestId path offset facet response} {
    variable panel;variable view
    if {![same $token] || [dict get $view navigation_serial]!=$serial} {::GX::FunctionGUIRead::finishPresentation $token;return}
    if {[catch {
        ::GX::FunctionGUIRead::current $token
        if {![dict get $response ok]} {error [dict get $response error]}
        if {[dict get $response managed_close_code]!=0 || [string bytelength [dict get $response result_json]]>1048576} {error {The logical page helper did not complete within its original bounded transport}}
        set page [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [dict get $response result_json]]]
        foreach {key value} [list schema gxtxt.function.logical_page.v1 request_id $requestId job_id [dict get $view job] \
            logical_sha256 [dict get $view proof logical_sha256] logical_byte_count [dict get $view proof logical_byte_count] \
            path $path offset $offset facet $facet] {
            if {[dict get $page $key] ne $value} {error {The logical page is not bound to its original requested range}}
        }
        # Tcl 8.6 counts a supplementary Unicode character as two code units.
        # The worker's exact ranges count Unicode characters, with at most8192.
        if {[llength [dict get $page records]]>64 || [string length [dict get $page text]]>16384 ||
            [dict get $page next_offset]<[dict get $page offset] || [dict get $page next_offset]>[dict get $page total] ||
            (![dict get $page complete] && [dict get $page next_offset]==[dict get $page offset])} {error {The logical page has an invalid bounded continuation}}
        set context [dict get $page context]
        if {[dict get $context path_depth]!=[llength $path] || [llength [dict get $context breadcrumbs]]>12 ||
            [dict get $context omitted_ancestors]<0 ||
            [llength [dict get $context breadcrumbs]]+[dict get $context omitted_ancestors]!=[llength $path]+1} {error {The logical context differs from its requested ancestry}}
        dict set view page $page;dict set view records [dict get $page records];dict set view phase ready
        set key [list $path $facet]
        set history [::GX::datasetPublicationV2DictDefault [dict get $view page_offsets] $key {}]
        set previous [lsearch -exact $history $offset]
        if {$previous>=0} {set history [lrange $history 0 $previous]} else {lappend history $offset}
        dict set view page_offsets $key $history
        render
        ::GX::FunctionGUIRead::current $token
    } reason]} {failed $reason;return}
    # The original terminal receipt and exact artifact have now been adopted.
    # ACK does not replace source checks on subsequent bounded navigation.
    ::GX::FunctionGUIRead::finishPresentation $token
}
proc ::GX::FunctionBrowser::label {name {section literal}} {
    set labels {logical_source {Function definition} resolved_values {Current Parameters and Constants} source_binding {Canonical source and read binding} authority {Read authority} symbols {Symbols and coordinates} domains {Domains and observations} definition {Definition and binders} notation {Notation and correspondence} capability_status {Declared capabilities} scientific_status {Scientific status} convergence Convergence provenance Provenance}
    if {$section eq {root} && $name ni {logical_source resolved_values source_binding authority capability_status}} {return $name}
    if {$section in {root source} && [dict exists $labels $name]} {return [dict get $labels $name]}
    return $name
}
proc ::GX::FunctionBrowser::contextField {field} {
    if {[dict get $field status] ne {present}} {return {}}
    set text [dict get $field text]
    if {[string length $text]>512} {error {Source context text exceeds its bounded preview}}
    if {![dict get $field complete]} {append text {… [preview]}}
    return $text
}
proc ::GX::FunctionBrowser::caption {key value} {
    variable panel
    # Only the compact label escapes line/control separators. The source
    # context pane, name facet and copied value retain their original text.
    set original $value
    set value [string map [list "\n" {\n} "\r" {\r} "\t" {\t} "\u0085" {\u0085} "\u2028" {\u2028} "\u2029" {\u2029}] $value]
    if {$value ne $original} {append value { [escaped preview]}}
    set widget $panel.$key;set font [$widget cget -font]
    if {$font eq {}} {set font TkDefaultFont}
    set width [expr {max(120,[winfo width $panel]-20)}]
    if {[winfo width $panel]<=1} {set width 760}
    if {[font measure $font $value]>$width} {
        set suffix {… [see source context]};set lower 0;set upper [string length $value]
        while {$lower<$upper} {
            set middle [expr {($lower+$upper+1)/2}]
            if {[font measure $font "[string range $value 0 [expr {$middle-1}]]$suffix"]<=$width} {set lower $middle} else {set upper [expr {$middle-1}]}
        }
        set value [string range $value 0 [expr {$lower-1}]]
        if {$value ne {} && [scan [string index $value end] %c]>=0xD800 && [scan [string index $value end] %c]<=0xDBFF} {set value [string range $value 0 end-1]}
        append value $suffix
    }
    $widget configure -text $value
}
proc ::GX::FunctionBrowser::renderContext {page} {
    variable panel;variable view
    set context [dict get $page context];set crumbs {}
    set index [dict get $context omitted_ancestors];set originalRootField {}
    foreach row [dict get $context breadcrumbs] {
        set name [dict get $row name]
        if {[string length $name]>256} {error {Source breadcrumb exceeds its bounded preview}}
        set section literal
        if {$index==1} {set originalRootField $name;set section root}
        if {$index==2 && $originalRootField eq {logical_source}} {set section source}
        if {[dict get $row name_complete]} {set name [label $name $section]} else {append name {… [name preview]}}
        lappend crumbs $name
        incr index
    }
    set prefix {}
    if {[dict get $context omitted_ancestors]>0} {set prefix "… ([dict get $context omitted_ancestors] ancestors omitted) › "}
    dict set view full_breadcrumb "Location: $prefix[join $crumbs { › }]"
    caption breadcrumb [dict get $view full_breadcrumb]
    set owner [dict get $context resolved_record]
    if {$owner eq {}} {
        dict set view full_context {Complete logical record}
        caption context [dict get $view full_context]
        return
    }
    set role [contextField [dict get $owner owner_kind]]
    if {$role in {parameter constant}} {set role [string totitle $role]}
    set symbol [contextField [dict get $owner symbol_id]]
    set parts [list "Current record: $role $symbol"]
    if {[dict exists $owner component_id]} {
        set component [contextField [dict get $owner component_id]]
        if {$component ne {}} {lappend parts "Component: $component"}
    }
    set declared {}
    foreach field {declared_kind number_kind precision_intent} {
        set value [contextField [dict get $owner $field]]
        if {$value ne {}} {lappend declared $value}
    }
    if {$declared ne {}} {lappend parts "Declared type: [join $declared { / }]"}
    set unit [dict get $owner unit]
    switch -- [dict get $unit status] {
        present {lappend parts "Unit: [contextField $unit]"}
        absent {lappend parts {Unit: not declared}}
        unit_id_absent {lappend parts {Unit ID: not declared}}
        unit_record_unavailable {lappend parts {Unit record: unavailable}}
        default {error {Unknown source Unit context status}}
    }
    dict set view full_context [join $parts { · }]
    caption context [dict get $view full_context]
}
proc ::GX::FunctionBrowser::toggleContext {} {
    variable view;variable panel
    if {$view eq {} || [dict get $view phase] ne {ready}} return
    if {[catch {::GX::FunctionGUIRead::current [dict get $view token]} reason]} {failed $reason;return}
    if {[dict get $view detail_mode] eq {context}} {
        dict set view detail_mode value
        if {[dict get $view page range_kind] eq {characters}} {
            text [dict get $view page text];$panel.panes.detail.copy state !disabled
        } else {text {Select a field or open its value.};$panel.panes.detail.copy state disabled}
        $panel.panes.detail.context configure -text {Show context}
        return
    }
    set location {}
    foreach segment [dict get $view page path] {append location "[dict get $segment kind] [dict get $segment ordinal]\n"}
    if {$location eq {}} {set location "Root\n"}
    text "[dict get $view full_context]\n\n[dict get $view full_breadcrumb]\n\nExact original ordinal path (zero-based):\n$location\nContext names and fields may be previews as marked. Read full field name and ordinary parent navigation expose complete names. The selected field's value is separate from this record context."
    dict set view detail_mode context
    $panel.panes.detail.copy state disabled
    $panel.panes.detail.context configure -text {Show value}
}
proc ::GX::FunctionBrowser::render {} {
    variable panel;variable view
    set page [dict get $view page];set tree $panel.panes.fields.tree
    dict set view detail_mode value
    $panel.panes.detail.context configure -text {Show context}
    renderContext $page
    set section literal
    if {[llength [dict get $page path]]==0} {set section root}
    if {[llength [dict get $page path]]==1 && [dict get [lindex [dict get $page context breadcrumbs] end] name] eq {logical_source}} {set section source}
    $tree delete [$tree children {}]
    set index 0
    foreach row [dict get $page records] {
        set name [dict get $row name]
        if {![dict get $row name_complete]} {append name {… [name preview]}}
        set preview [dict get $row preview]
        if {![dict get $row preview_complete]} {append preview { [preview]}}
        $tree insert {} end -id row$index -text [label $name $section] -values [list [dict get $row value_kind] $preview]
        incr index
    }
    set first [expr {[dict get $page total]?[dict get $page offset]+1:0}]
    set noun [expr {[dict get $page range_kind] eq {children}?{fields / elements}:{characters}}]
    set scope [expr {[dict get $page facet] eq {name}?{Field name}:[label [dict get $page name]]}]
    $panel.range configure -text "$scope · $first–[dict get $page next_offset] of [dict get $page total] $noun · [dict get $page value_kind]"
    if {[dict get $page range_kind] eq {characters}} {text [dict get $page text]} else {
        text {Select a field to inspect its preview. Open field / value reads its complete contents in exact ranges. Read full field name also supports long names.}
    }
    $panel.status configure -text {Canonical logical Function · read only · complete record available through bounded navigation}
    controls 1
    # Native Treeview arrow navigation needs an item focus. Establish it on
    # each child page without moving keyboard focus away from another control.
    if {$index>0} {
        $tree focus row0
        $tree selection set row0
        $tree see row0
    }
}
proc ::GX::FunctionBrowser::keyboardEdge {edge} {
    variable panel;variable view
    if {$view eq {} || [dict get $view phase] ne {ready} || $edge ni {first last}} return
    set tree $panel.panes.fields.tree
    set rows [$tree children {}]
    if {$rows eq {}} return
    set row [lindex $rows [expr {$edge eq {first}?0:[llength $rows]-1}]]
    $tree focus $row
    $tree selection set $row
    $tree see $row
}
proc ::GX::FunctionBrowser::selectedRow {} {
    variable panel;variable view
    if {$view eq {} || [dict get $view phase] ne {ready}} {return {}}
    set selected [$panel.panes.fields.tree selection]
    if {[llength $selected]!=1 || ![regexp {^row([0-9]+)$} [lindex $selected 0] -> index]} {return {}}
    return [lindex [dict get $view records] $index]
}
proc ::GX::FunctionBrowser::selected {} {
    variable panel;variable view
    set row [selectedRow]
    if {$row eq {}} return
    text "[dict get $row name]\nType: [dict get $row value_kind]\n\n[dict get $row preview]\n\nPreview only. Open this field for its complete contents."
    dict set view detail_mode preview
    $panel.panes.detail.context configure -text {Show context}
    $panel.panes.detail.copy state disabled
}
proc ::GX::FunctionBrowser::openSelection {} {
    variable view
    set row [selectedRow]
    if {$row eq {}} return
    navigate [concat [dict get $view page path] [list [dict get $row segment]]] 0 value
}
proc ::GX::FunctionBrowser::name {} {
    variable view
    if {$view eq {} || [dict get $view phase] ne {ready}} return
    set row [selectedRow];set path [dict get $view page path]
    if {$row ne {}} {lappend path [dict get $row segment]}
    navigate $path 0 name
}
proc ::GX::FunctionBrowser::root {} {
    variable view
    if {$view ne {} && [dict get $view phase] eq {ready}} {navigate {} 0 value}
}
proc ::GX::FunctionBrowser::up {} {
    variable view
    if {$view eq {} || [dict get $view phase] ne {ready} || ![dict exists $view page]} return
    set path [dict get $view page path]
    if {[dict get $view page facet] eq {name}} {navigate $path 0 value} else {navigate [lrange $path 0 end-1] 0 value}
}
proc ::GX::FunctionBrowser::previous {} {
    variable view
    if {$view eq {} || [dict get $view phase] ne {ready} || ![dict exists $view page]} return
    set page [dict get $view page]
    set history [dict get $view page_offsets [list [dict get $page path] [dict get $page facet]]]
    if {[llength $history]<2} return
    navigate [dict get $page path] [lindex $history end-1] [dict get $page facet]
}
proc ::GX::FunctionBrowser::next {} {
    variable view
    if {$view eq {} || [dict get $view phase] ne {ready} || ![dict exists $view page] || [dict get $view page complete]} return
    navigate [dict get $view page path] [dict get $view page next_offset] [dict get $view page facet]
}
proc ::GX::FunctionBrowser::copy {} {
    variable panel;variable view
    if {$view eq {} || ![dict exists $view page] || [dict get $view phase] ne {ready} ||
        [dict get $view page range_kind] ne {characters} || [dict get $view detail_mode] ne {value}} return
    if {[catch {::GX::FunctionGUIRead::current [dict get $view token]} reason]} {failed $reason;return}
    clipboard clear -displayof $panel;clipboard append -displayof $panel [dict get $view page text]
}
proc ::GX::FunctionBrowser::failed {reason} {
    variable view;variable panel
    if {$view eq {}} return
    if {[dict exists $view token]} {
        set token [dict get $view token]
        ::GX::FunctionGUIRead::retire $token $reason
        ::GX::FunctionGUIRead::finishPresentation $token
    }
    dict set view phase refused
    if {[winfo exists $panel]} {controls 0;$panel.context configure -text {};$panel.breadcrumb configure -text {};$panel.status configure -text "Function inspection stopped. $reason"}
}
proc ::GX::FunctionBrowser::retired {token reason} {
    variable view;variable panel
    if {![same $token]} return
    dict set view phase retired
    foreach field {revision_request} {if {[dict exists $view $field]} {::GX::ScientificRead::cancel [dict get $view $field]}}
    if {[dict exists $view helper]} {::GX::scriptJobRequestCancel [dict get $view helper] closed}
    if {[winfo exists $panel]} {controls 0;$panel.context configure -text {};$panel.breadcrumb configure -text {};$panel.status configure -text "Displayed source is no longer current. $reason"}
}
proc ::GX::FunctionBrowser::cancel {{reason {The Function read was cancelled}}} {
    variable view
    if {$view eq {} || ![dict exists $view token]} return
    set token [dict get $view token]
    ::GX::FunctionGUIRead::retire $token $reason
    ::GX::FunctionGUIRead::finishPresentation $token
}
proc ::GX::FunctionBrowser::catalogChanged {receipt} {
    variable view
    if {$view eq {} || ![dict exists $view token]} return
    if {[dict get $receipt change_kind] in {session resync} || [dict get $view id] in [concat [dict get $receipt dataset_ids] [dict get $receipt deleted]]} {
        if {[catch {::GX::FunctionGUIRead::current [dict get $view token]} reason]} {cancel $reason}
    }
}
proc ::GX::FunctionBrowser::configurationChanged {id} {
    variable view
    if {$view ne {} && [dict exists $view token] && [catch {::GX::FunctionGUIRead::current [dict get $view token]} reason]} {cancel $reason}
}
proc ::GX::FunctionBrowser::destroyed {actual} {
    variable panel;variable view;variable settleAfter;variable catalogSubscription;variable catalogToken;variable configurationSubscription
    if {$actual ne $panel} return
    cancel {The original Function Browser page closed}
    if {$settleAfter ne {}} {after cancel $settleAfter;set settleAfter {}}
    if {$catalogSubscription ne {}} {::GX::datasetCatalogUnsubscribe $catalogSubscription;set catalogSubscription {}}
    set catalogToken {}
    if {$configurationSubscription ne {}} {::GX::configurationUnsubscribe $configurationSubscription;set configurationSubscription {}}
    set view {}
}
