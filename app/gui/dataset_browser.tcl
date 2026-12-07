# SPDX-License-Identifier: GPL-3.0-or-later
# Browser projection of the canonical catalog. Tree selection is only a visual
# highlight; explicit glyph or keyboard activation changes the inspection choice.
proc ::GX::datasetPresentationDeferWhenBusy {callback} {
    variable currentSession;variable ui
    if {$currentSession eq {} || ![llength [info commands ::GX::acquisitionHandlerAuthorityBusy]] || ![acquisitionHandlerAuthorityBusy $currentSession]} {return 0}
    dict set ui(datasetAuthorityDeferred) [list $currentSession $callback] 1
    if {![info exists ui(datasetAuthorityDeferredAfter)]} {set ui(datasetAuthorityDeferredAfter) [after 200 ::GX::datasetPresentationDrain]}
    return 1
}
proc ::GX::datasetPresentationDrain {} {
    variable currentSession;variable ui
    unset -nocomplain ui(datasetAuthorityDeferredAfter)
    if {![info exists ui(datasetAuthorityDeferred)]} return
    set queued $ui(datasetAuthorityDeferred);unset ui(datasetAuthorityDeferred)
    if {![winfo exists .top.nb.channels]} return
    dict for {key ignored} $queued {
        lassign $key session callback
        if {$session ne $currentSession} continue
        if {[datasetPresentationDeferWhenBusy $callback]} continue
        uplevel #0 [list {*}$callback]
    }
}
proc ::GX::datasetBrowserNode {kind value} {return $kind:[binary encode hex [encoding convertto utf-8 $value]]}
proc ::GX::datasetBrowserValue {node} {return [encoding convertfrom utf-8 [binary decode hex [string range $node [expr {[string first : $node]+1}] end]]]}
proc ::GX::datasetBrowserLockGlyph {state} {
    set icon [expr {$state eq {unlocked} ? {padlock_open} : {padlock_closed}}]
    return [native2DViewportGlyph $icon 17 [dict get {locked #175bb2 unlocked #000000 unavailable #9ca4ae} $state]]
}
proc ::GX::datasetBrowserRowGlyph {state} {
    set photo gxDatasetRow_$state
    if {$photo ni [image names]} {
        image create photo $photo -width 36 -height 18
        $photo copy [datasetBrowserLockGlyph $state] -to 0 0
        $photo copy [native2DViewportGlyph select 18] -to 18 0
    }
    return $photo
}
proc ::GX::datasetBrowserLockTip {state} {
    return [dict get {locked {Dataset locked. Click to unlock.} unlocked {Click to lock this Dataset.} unavailable {Lock is available for imported Session-owned Datasets.}} $state]
}
proc ::GX::datasetBrowserRowLockState {id} {
    set node [datasetBrowserNode dataset $id]
    if {[info exists ::GX::ui(datasetBrowserRows)] && [dict exists $::GX::ui(datasetBrowserRows) $node]} {
        return [lindex [dict get $::GX::ui(datasetBrowserRows) $node] 4]
    }
    return unavailable
}
proc ::GX::datasetBrowserActiveLockState {} {
    if {$::GX::currentSession eq {} || ![info exists ::GX::variableDatasetChoice]} {return unavailable}
    lassign [datasetInspectionParseChoice $::GX::variableDatasetChoice] mode active
    if {$mode eq {imported}} {return [datasetBrowserRowLockState $active]}
    return unavailable
}
proc ::GX::datasetBrowserLockHit {tree x y} {
    if {$x<0 || [$tree identify element $x $y] ne {image}} {return 0}
    set left $x
    while {$left>0 && $x-$left<18 && [$tree identify element [expr {$left-1}] $y] eq {image}} {incr left -1}
    return [expr {$x-$left<18}]
}
proc ::GX::datasetBrowserLockHover {tree x y} {
    variable ui
    set node [$tree identify row $x $y]
    if {![string match dataset:* $node] || ![datasetBrowserLockHit $tree $x $y]} {
        if {[info exists ui(datasetLockTooltip)]} {unset ui(datasetLockTooltip);catch {destroy .gxViewportTip}}
        return
    }
    if {[info exists ui(datasetLockTooltip)] && $ui(datasetLockTooltip) eq $node} return
    set ui(datasetLockTooltip) $node
    native2DViewportTooltipShow $tree [datasetBrowserLockTip [datasetBrowserRowLockState [datasetBrowserValue $node]]]
}
proc ::GX::datasetBrowserActiveLock {} {
    set state [datasetBrowserActiveLockState]
    if {$state eq {unavailable}} return
    lassign [datasetInspectionParseChoice $::GX::variableDatasetChoice] mode id
    datasetBrowserToggleLock $::GX::currentSession $id [expr {$state eq {unlocked}}]
}
proc ::GX::datasetBrowserToggleLock {session id locked} {
    if {[catch {datasetLockSet $session $id $locked} message]} {
        tk_messageBox -parent .top -icon error -title {Dataset Lock} -message $message
        return
    }
    setStatus [expr {$locked ? "Locked $id" : "Unlocked $id"}]
}
proc ::GX::datasetBrowserVerifyLock {id} {
    if {[catch {datasetLockVerify $::GX::currentSession $id} message]} {
        tk_messageBox -parent .top -icon error -title {Verify Dataset Integrity} -message $message
    } else {
        tk_messageBox -parent .top -icon info -title {Verify Dataset Integrity} -message "Verified the locked files for '$id'."
    }
}
proc ::GX::datasetBrowserToolbarStyle {} {
    # These controls contain fixed 22px glyphs, not text. Keep native focus and
    # theme elements without a large text-font minimum hiding the last icons.
    set iconFont [dict replace [font actual TkDefaultFont] -size 10]
    foreach style {GXDatasetToolbar.TButton GXDatasetToolbar.TMenubutton} {
        ttk::style configure $style -font $iconFont -borderwidth 1 -padding 1
    }
    # An icon-only menu trigger needs the same box as its neighbors. Retain the
    # actual Menubutton class/menu bindings and the theme's native button focus,
    # instead of allocating an extra text-oriented dropdown indicator.
    ttk::style layout GXDatasetToolbar.TMenubutton [ttk::style layout TButton]
    ttk::style configure GXDatasetToolbar.TMenubutton -default disabled
}
proc ::GX::datasetBrowserBuild {} {
    if {[datasetPresentationDeferWhenBusy ::GX::datasetBrowserBuild]} return
    variable ui
    set f .top.nb.channels
    if {![winfo exists $f]} return
    if {![winfo exists $f.browser]} {
        ttk::labelframe $f.browser -text Datasets -width 420
        # Keep the navigator's nominal layout request independent of its
        # scrollable content extent; long identities must not widen the pane.
        pack propagate $f.browser 0
        ttk::frame $f.browser.tools
        pack $f.browser.tools -side top -fill x
        datasetBrowserToolbarStyle
        foreach {key icon command tip} {
            refresh refresh datasetBrowserForceRefresh {Force resynchronize Dataset catalog and Preview}
            save save datasetPageSaveSchema {Save canonical variable schema}
            open open datasetPreviewOpenCurrent {Open active Dataset}
            edit edit datasetPageContextEdit {Edit the selected Dataset section}
        } {
            ttk::button $f.browser.tools.$key -style GXDatasetToolbar.TButton -default disabled -padding 1 -image [native2DViewportGlyph $icon] -command [list ::GX::datasetPageAction $command]
            pack $f.browser.tools.$key -side left -padx {0 1}
            bind $f.browser.tools.$key <Enter> [list ::GX::native2DViewportTooltipShow %W $tip]
            bind $f.browser.tools.$key <Leave> {catch {destroy .gxViewportTip}}
        }
        pack forget $f.bar.refresh $f.bar.save
        ttk::menubutton $f.browser.tools.print -style GXDatasetToolbar.TMenubutton -padding 1 -image [native2DViewportGlyph print] -menu $f.browser.tools.print.menu
        menu $f.browser.tools.print.menu -tearoff 0 -postcommand ::GX::_datasetPageExportMenuRefresh
        foreach {format label} {print {Print current view…} text {Export current view as text…} pdf {Save current view as PDF…}} {
            $f.browser.tools.print.menu add command -label $label -command [list ::GX::datasetPageAction datasetPageExportCurrent $format]
        }
        pack $f.browser.tools.print -side left -padx {0 1}
        bind $f.browser.tools.print <Enter> {::GX::native2DViewportTooltipShow %W {Print / Export current Dataset view}}
        bind $f.browser.tools.print <Leave> {catch {destroy .gxViewportTip}}
        ttk::button $f.browser.manage -style GXDatasetToolbar.TButton -default disabled -padding 1 -image [native2DViewportGlyph namespace] -command ::GX::datasetNamespaceManagerOpen
        pack $f.browser.manage -in $f.browser.tools -side left -padx {0 1} -before $f.browser.tools.open
        bind $f.browser.manage <Enter> {::GX::native2DViewportTooltipShow %W {Manage Dataset namespaces}}
        bind $f.browser.manage <Leave> {catch {destroy .gxViewportTip}}
        ttk::button $f.browser.tools.actions -style GXDatasetToolbar.TButton -default disabled -padding 1 -image [native2DViewportGlyph panel] -command ::GX::datasetPageActionsPopup
        pack $f.browser.tools.actions -side left -padx {0 1}
        bind $f.browser.tools.actions <Enter> {::GX::native2DViewportTooltipShow %W {Dataset actions}}
        bind $f.browser.tools.actions <Leave> {catch {destroy .gxViewportTip}}
        ttk::button $f.browser.lock -style GXDatasetToolbar.TButton -default disabled -padding 1 -command ::GX::datasetBrowserActiveLock
        pack $f.browser.lock -in $f.browser.tools -side right -padx {1 0}
        bind $f.browser.lock <Enter> {::GX::native2DViewportTooltipShow %W [::GX::datasetBrowserLockTip [::GX::datasetBrowserActiveLockState]]}
        bind $f.browser.lock <Leave> {catch {destroy .gxViewportTip}}
        ttk::style configure GXDatasetCurrent.TLabel -wraplength 220 -justify left
        ttk::label $f.browser.current -text {Current: base} -width 1 -anchor w -style GXDatasetCurrent.TLabel
        pack $f.browser.current -side top -fill x -padx 3 -pady 3
        ttk::treeview $f.browser.tree -show tree -selectmode browse -height 20
        $f.browser.tree tag configure dataset_locked -foreground #175bb2
        bind $f.browser.tree <Motion> {::GX::datasetBrowserLockHover %W %x %y}
        bind $f.browser.tree <Leave> {::GX::datasetBrowserLockHover %W -1 -1}
        # Use the existing shared row metrics while the tree is empty, keeping
        # Dataset identity, glyph activation and declared column policy intact.
        uiFieldInspectionColumnsFit $f.browser.tree
        ttk::scrollbar $f.browser.scroll -command [list $f.browser.tree yview]
        ttk::scrollbar $f.browser.horizontal -orient horizontal -command [list $f.browser.tree xview]
        $f.browser.tree configure -yscrollcommand [list $f.browser.scroll set]
        $f.browser.tree configure -xscrollcommand [list $f.browser.horizontal set]
        $f.browser.tree column #0 -width 420 -minwidth 260 -stretch 0
        pack $f.browser.horizontal -side bottom -fill x
        pack $f.browser.scroll -side right -fill y
        pack $f.browser.tree -fill both -expand 1
        bind $f.browser.tree <Button-1> [list ::GX::datasetBrowserClick %x %y]
        bind $f.browser.tree <B1-Motion> [list ::GX::datasetBrowserGroupDragMotion %x %y]
        bind $f.browser.tree <ButtonRelease-1> [list ::GX::datasetBrowserGroupDragFinish %x %y]
        bind $f.browser.tree <Escape> +::GX::datasetBrowserGroupDragCancel
        bind $f.browser.tree <Unmap> +::GX::datasetBrowserGroupDragCancel
        bind $f.browser.tree <Destroy> +::GX::datasetBrowserGroupDragCancel
        bind $f.browser.tree <Button-3> [list ::GX::datasetBrowserContext %x %y %X %Y]
        foreach event {<Return> <KP_Enter> <space>} {
            bind $f.browser.tree $event {::GX::datasetBrowserKeyboard %W activate; break}
        }
        foreach event {<Shift-F10> <Menu>} {
            bind $f.browser.tree $event {::GX::datasetBrowserKeyboard %W context; break}
        }
        foreach event {<Map> <Configure> <<ThemeChanged>>} {bind $f.browser.tree $event +::GX::datasetBrowserLayout}
    }
    # The navigator stays beside the persistent content views on every update.
    datasetBrowserDividerBuild $f
    grid columnconfigure $f 0 -weight 1
    grid columnconfigure $f 2 -weight 0
    grid columnconfigure $f 3 -weight 0
    grid $f.browser -row 0 -column 3 -sticky nsew -padx {2 6} -pady 4
    if {[winfo exists $f.bar]} {grid remove $f.bar $f.summary}
    if {[winfo exists $f.summary]} {$f.summary configure -wraplength 850}
    if {![winfo exists $f.datasetStatus]} {
        # Reuse the existing application status, including original refusal
        # messages, on the page that initiated the Dataset operation. Long
        # messages stay bounded here and remain complete in the snapshot.
        ttk::frame $f.datasetStatus -height [expr {2*[font metrics TkDefaultFont -linespace]+10}]
        grid propagate $f.datasetStatus 0
        ttk::label $f.datasetStatus.message -textvariable ::GX::ui(status) -width 1 -anchor nw -justify left -wraplength 640
        ttk::button $f.datasetStatus.details -text {Details…} -command ::GX::_datasetBrowserStatusInspect
        foreach sequence {<Return> <KP_Enter>} {bind $f.datasetStatus.details $sequence "[list $f.datasetStatus.details invoke];break"}
        grid $f.datasetStatus.message -row 0 -column 0 -sticky new -padx {0 6}
        grid $f.datasetStatus.details -row 0 -column 1 -sticky ne
        grid columnconfigure $f.datasetStatus 0 -weight 1
        bind $f.datasetStatus.message <Configure> [list $f.datasetStatus.message configure -wraplength %w]
    }
    grid $f.datasetStatus -row 1 -column 0 -columnspan 4 -sticky ew -padx 8 -pady {0 4}
    # Use the catalog already read for this Build's projection.
    variable currentSession;variable variableDatasetChoice
    set session $currentSession;set choice $variableDatasetChoice
    set snapshot [datasetBrowserRefresh]
    if {$session ne $currentSession || $choice ne $variableDatasetChoice} return
    if {![dict exists $snapshot session_token]} {
        # Refresh may have deferred after Build's first busy check. Resume
        # the whole Build so it can also register the catalog subscription.
        datasetPresentationDeferWhenBusy ::GX::datasetBrowserBuild
        return
    }
    set token [dict get $snapshot session_token]
    if {![info exists ui(datasetBrowserCatalogToken)]||$ui(datasetBrowserCatalogToken) ne $token} {
        if {[info exists ui(datasetBrowserSubscription)]} {datasetCatalogUnsubscribe $ui(datasetBrowserSubscription)}
        set ui(datasetBrowserSubscription) [datasetCatalogSubscribe ::GX::datasetBrowserCatalogChanged]
        set ui(datasetBrowserCatalogToken) $token
    }
}
proc ::GX::datasetBrowserDividerBuild {page} {
    set divider $page.browserDivider
    if {![winfo exists $divider]} {
        ttk::separator $divider -orient vertical -cursor sb_h_double_arrow -takefocus 1
        ttk::label $divider.grip -text \u22ee -padding 0 -cursor sb_h_double_arrow -takefocus 0
        place $divider.grip -relx .5 -rely .5 -anchor center
        bindtags $divider.grip [linsert [bindtags $divider.grip] 1 $divider]
        ttk::separator $page.browserGuide -orient vertical
        bind $divider <ButtonPress-1> [list ::GX::datasetBrowserResizeStart $page %X]
        bind $divider <B1-Motion> [list ::GX::datasetBrowserResizeMotion $page %X]
        bind $divider <ButtonRelease-1> [list ::GX::datasetBrowserResizeFinish $page %X]
        foreach event {<Escape> <Unmap>} {
            bind $divider $event [list ::GX::datasetBrowserResizeCancel $page]
        }
        foreach {event delta} {<Left> 24 <Right> -24 <Shift-Left> 6 <Shift-Right> -6} {
            bind $divider $event "[list ::GX::datasetBrowserResizeBy $page $delta]; break"
        }
        set help {Resize Dataset Browser. Drag and release, or use Left and Right when focused.}
        foreach event {<Enter> <FocusIn>} {
            bind $divider $event [list ::GX::native2DViewportTooltipShow $divider $help]
        }
        foreach event {<Leave> <FocusOut>} {
            bind $divider $event [list ::GX::native2DViewportTooltipHide $divider]
        }
    }
    grid $divider -row 0 -column 2 -sticky ns -ipadx 4 -pady 4
}
proc ::GX::datasetBrowserWidth {page requested} {
    # Reserve room for the preview while keeping browser controls reachable.
    set maximum [expr {max(240, [winfo width $page] - 340)}]
    return [expr {min($maximum, max(240, $requested))}]
}
proc ::GX::datasetBrowserResizeStart {page pointer} {
    variable ui
    datasetBrowserResizeCancel $page
    set divider $page.browserDivider
    native2DViewportTooltipHide $divider
    focus $divider
    set ui(datasetBrowserResize) [list $page $pointer [winfo width $page.browser] [winfo x $divider]]
    datasetBrowserResizeMotion $page $pointer
}
proc ::GX::datasetBrowserResizeMotion {page pointer} {
    variable ui
    if {![info exists ui(datasetBrowserResize)]} return
    lassign $ui(datasetBrowserResize) owner origin width dividerX
    if {$owner ne $page} return
    set target [datasetBrowserWidth $page [expr {$width+$origin-$pointer}]]
    # Move only the guide during the gesture. The chart and browser keep their
    # current geometry until release.
    place $page.browserGuide -x [expr {$dividerX+$width-$target}] -y 4 \
        -width 3 -height [winfo height $page.browserDivider]
    raise $page.browserGuide
}
proc ::GX::datasetBrowserResizeFinish {page pointer} {
    variable ui
    if {![info exists ui(datasetBrowserResize)]} return
    lassign $ui(datasetBrowserResize) owner origin width
    if {$owner ne $page} return
    datasetBrowserResizeCancel $page
    datasetBrowserResizeApply $page [expr {$width+$origin-$pointer}]
}
proc ::GX::datasetBrowserResizeCancel {page} {
    variable ui
    if {[info exists ui(datasetBrowserResize)] && [lindex $ui(datasetBrowserResize) 0] eq $page} {
        unset ui(datasetBrowserResize)
        place forget $page.browserGuide
    }
    if {[info exists ui(datasetBrowserKeyResize,$page)]} {
        after cancel [lindex $ui(datasetBrowserKeyResize,$page) 1]
        unset ui(datasetBrowserKeyResize,$page)
    }
}
proc ::GX::datasetBrowserResizeBy {page delta} {
    variable ui
    set width [winfo width $page.browser]
    if {[info exists ui(datasetBrowserKeyResize,$page)]} {
        set width [lindex $ui(datasetBrowserKeyResize,$page) 0]
    }
    datasetBrowserResizeCancel $page
    set target [datasetBrowserWidth $page [expr {$width+$delta}]]
    # Key auto-repeat is one resize gesture until the keystrokes pause.
    set timer [after 150 [list ::GX::datasetBrowserKeyResizeFinish $page $target]]
    set ui(datasetBrowserKeyResize,$page) [list $target $timer]
}
proc ::GX::datasetBrowserKeyResizeFinish {page width} {
    unset -nocomplain ::GX::ui(datasetBrowserKeyResize,$page)
    if {[winfo exists $page.browser]} {datasetBrowserResizeApply $page $width}
}
proc ::GX::datasetBrowserResizeApply {page requested} {
    set browser $page.browser
    set width [datasetBrowserWidth $page $requested]
    if {[winfo width $browser] == $width} return
    datasetPreviewLiveBrowserResizing
    $browser configure -width $width
    after idle ::GX::datasetPreviewLiveNavigationRefresh
}
proc ::GX::_datasetBrowserStatusInspect {} {
    variable ui
    set owner .top.nb.channels.datasetStatus.details
    if {[catch {winfo exists $owner} exists] || !$exists || ![info exists ui(status)]} return
    set text $ui(status)
    set w .gxDatasetOperationStatus
    if {[winfo exists $w]} {uiFieldDialogClose $w}
    uiFieldDialogCreate $w $owner {Dataset status snapshot} 760x420
    ttk::frame $w.body
    ::text $w.body.text -wrap word -font TkTextFont -width 1 -height 1 -yscrollcommand [list $w.body.scroll set]
    ttk::scrollbar $w.body.scroll -orient vertical -command [list $w.body.text yview]
    grid $w.body.text -row 0 -column 0 -sticky nsew
    grid $w.body.scroll -row 0 -column 1 -sticky ns
    grid columnconfigure $w.body 0 -weight 1;grid rowconfigure $w.body 0 -weight 1
    $w.body.text insert 1.0 $text
    $w.body.text configure -state disabled
    bind $w.body.text <Control-a> "[list $w.body.text tag add sel 1.0 end-1c];break"
    ttk::button $w.close -text Close -command [list ::GX::uiFieldDialogClose $w]
    foreach sequence {<Return> <KP_Enter>} {bind $w.close $sequence "[list $w.close invoke];break"}
    bind $w.body.text <Tab> "[list focus $w.close];break"
    bind $w.body.text <Shift-Tab> "[list focus $w.close];break"
    pack $w.close -side bottom -anchor e -padx 8 -pady 6
    pack $w.body -fill both -expand 1 -padx 8 -pady 6
    bind $w <Escape> [list ::GX::uiFieldDialogClose $w]
    uiFieldDialogPresent $w $w.body.text
}
proc ::GX::datasetBrowserLayout {} {
    variable ui
    set tree .top.nb.channels.browser.tree
    if {![winfo exists $tree]} return
    set signature [list [font actual TkDefaultFont] [font actual TkHeadingFont] [ttk::style theme use] [winfo width $tree]]
    if {[info exists ui(datasetBrowserLayoutKey)] && $ui(datasetBrowserLayoutKey) eq $signature} return
    # InspectionColumns owns the bounded recursive text/indent measurement and
    # row style. A stable signature avoids ThemeChanged/style feedback loops.
    set ui(datasetBrowserLayoutKey) $signature
    datasetBrowserToolbarStyle
    uiFieldInspectionColumnsSchedule $tree {recursive 1}
    ttk::style configure GXDatasetCurrent.TLabel -wraplength [expr {max(100,[winfo width $tree]-20)}]
}
proc ::GX::datasetBrowserActiveRefresh {} {
    if {[datasetPresentationDeferWhenBusy ::GX::datasetBrowserActiveRefresh]} return
    variable currentSession
    if {![winfo exists .top.nb.channels.browser.current]} return
    set lockState [datasetBrowserActiveLockState]
    .top.nb.channels.browser.lock configure -image [datasetBrowserLockGlyph $lockState]
    .top.nb.channels.browser.lock state [expr {$lockState eq {unavailable} ? {disabled} : {!disabled}}]
    datasetPreviewUpdateOpenButton
    if {$currentSession eq {}} {
        .top.nb.channels.browser.manage state disabled
        .top.nb.channels.browser.current configure -text "No Session\nActive Dataset: None"
        return
    }
    .top.nb.channels.browser.manage state !disabled
    if {$currentSession ne {}} {
        .top.nb.channels.browser.current state !disabled
        lassign [datasetInspectionParseChoice $::GX::variableDatasetChoice] mode active
        set snapshot [datasetCatalogSnapshot]
        set qualification [expr {[dict get $snapshot projection_ready]?{}:"\nCatalog: [dict get $snapshot projection_status]"}]
        .top.nb.channels.browser.current configure -text "Current: [dict get $snapshot current_namespace]\nActive Dataset: [expr {$mode eq {imported} ? $active : {None}}]$qualification"
    }
 }
proc ::GX::datasetBrowserRefresh {} {
    if {[datasetPresentationDeferWhenBusy ::GX::datasetBrowserRefresh]} return
    variable ui;variable currentSession
    set tree .top.nb.channels.browser.tree
    if {![winfo exists $tree]} return
    set snapshot [datasetCatalogSnapshot]
    datasetBrowserActiveRefresh
    set pending {};foreach choice [datasetInspectionChoices] {if {[string match {Pending:*} $choice]} {lappend pending $choice}}
    set input [expr {[info exists ::GX::cfg(input_csv)]?$::GX::cfg(input_csv):{}}]
    set key [list [dict get $snapshot session_token] [dict get $snapshot revision] $pending $input]
    if {[info exists ui(datasetBrowserProjection)] && $ui(datasetBrowserProjection) eq $key} {return $snapshot}
    set ui(datasetBrowserProjection) $key
    set rows {};set grouped {};set roles {};set ordered {}
    if {[file isfile $input]} {
        set choice [datasetInspectionSingleChoice]
        dict set rows [datasetBrowserNode single $choice] [list {} $choice single]
    }
    if {$currentSession ne {}} {
        foreach namespace [datasetCatalogPresentationNamespaces $snapshot] {
            set parent {};set parts {}
            foreach part [split $namespace /] {
                lappend parts $part;set node [datasetBrowserNode namespace [join $parts /]]
                dict set rows $node [list $parent $part namespace];set parent $node
            }
        }
        set groups [dict get $snapshot dataset_groups]
        set groupSessionToken {}
        if {[llength $groups]} {catch {set groupSessionToken [interactiveDocumentSessionToken]}}
        foreach group $groups {
            set node [datasetBrowserNode group [dict get $group group_id]]
            set parent [datasetBrowserNode namespace [dict get $group namespace]]
            dict set rows $node [list $parent "[dict get $group display_name] ([llength [dict get $group members]])" group [dict get $group revision] $groupSessionToken]
            foreach member [dict get $group members] {
                set id [dict get $member dataset_id]
                dict set grouped $id $node;dict set roles $id [dict get $member role]
                lappend ordered $id
            }
        }
        set rowById {};foreach dataset [dict get $snapshot datasets] {dict set rowById [dict get $dataset dataset_id] $dataset}
        foreach id [concat $ordered [dict get $snapshot dataset_ids]] {
            if {![dict exists $rowById $id]} continue
            set dataset [dict get $rowById $id];dict unset rowById $id
            set parent [datasetBrowserNode namespace [dict get $dataset namespace]];set label $id
            if {[dict exists $grouped $id]} {set parent [dict get $grouped $id];set label "$id — [dict get $roles $id]"}
            dict set rows [datasetBrowserNode dataset $id] [list $parent $label dataset [datasetPublicationV2DictDefault $dataset lock_state unavailable]]
        }
        foreach choice $pending {dict set rows [datasetBrowserNode pending $choice] [list [datasetBrowserNode namespace pending] [string range $choice 9 end] pending]}
    }
    if {![info exists ui(datasetBrowserRows)]} {set ui(datasetBrowserRows) {}}
    set operations {};set positions {}
    dict for {node row} $rows {
        set parent [lindex $row 0]
        set position [expr {[dict exists $positions $parent]?[dict get $positions $parent]:0}]
        dict set positions $parent [expr {$position+1}]
        set row [linsert $row 3 $position]
        dict set rows $node $row
        if {![dict exists $ui(datasetBrowserRows) $node] || [dict get $ui(datasetBrowserRows) $node] ne $row || ![$tree exists $node]} {
            lappend operations [list put $node $row]
        }
    }
    # Move retained children before deleting obsolete parents. No full-tree
    # deletion occurs for ordinary row updates, rename, or Namespace moves.
    foreach node [lreverse [dict keys $ui(datasetBrowserRows)]] {
        if {![dict exists $rows $node]} {lappend operations [list delete $node {}]}
    }
    if {[info exists ui(datasetBrowserRenderAfter)]} {after cancel $ui(datasetBrowserRenderAfter);unset ui(datasetBrowserRenderAfter)}
    set ui(datasetBrowserOperations) $operations
    datasetBrowserApplyRows $key
    return $snapshot
}
proc ::GX::datasetBrowserApplyRows {key} {
    variable ui
    unset -nocomplain ui(datasetBrowserRenderAfter)
    set tree .top.nb.channels.browser.tree
    if {![winfo exists $tree] || ![info exists ui(datasetBrowserProjection)] || $key ne $ui(datasetBrowserProjection)} return
    if {[lindex $key 0] ne [dict get [datasetCatalogSnapshot] session_token]} return
    set operations $ui(datasetBrowserOperations)
    set ui(datasetBrowserOperations) [lrange $operations 32 end]
    foreach operation [lrange $operations 0 31] {
        lassign $operation action node row
        if {$action eq {delete}} {
            if {[$tree exists $node]} {$tree delete $node}
            dict unset ui(datasetBrowserRows) $node
            continue
        }
        lassign $row parent label kind position extra
        if {$parent ne {} && ![$tree exists $parent]} continue
        set tags [list $kind]
        set image {}
        if {$kind eq {dataset}} {
            set image [datasetBrowserRowGlyph $extra]
            if {$extra eq {locked}} {lappend tags dataset_locked}
        } elseif {$kind in {pending single}} {set image [native2DViewportGlyph select 18]}
        if {![$tree exists $node]} {
            $tree insert $parent $position -id $node -text $label -tags $tags -image $image -open [expr {$kind in {namespace group}}]
        } else {
            $tree item $node -text $label -tags $tags -image $image
            if {[$tree parent $node] ne $parent || [$tree index $node]!=$position} {$tree move $node $parent $position}
        }
        dict set ui(datasetBrowserRows) $node $row
    }
    if {[llength $ui(datasetBrowserOperations)]} {
        set ui(datasetBrowserRenderAfter) [after 0 [list ::GX::datasetBrowserApplyRows $key]]
    } else {unset -nocomplain ui(datasetBrowserLayoutKey);datasetBrowserLayout;datasetBrowserActiveRefresh}
}
proc ::GX::datasetBrowserForceRefresh {} {
    datasetCatalogResync
    datasetPageForceRefresh
}
proc ::GX::datasetBrowserRememberOpen {tree node resultName} {
    upvar 1 $resultName result
    dict set result $node [$tree item $node -open]
    foreach child [$tree children $node] {datasetBrowserRememberOpen $tree $child result}
}
proc ::GX::datasetBrowserActivate {id} {
    variable variableDatasetChoice;variable currentSession
    set choice [datasetInspectionImportedChoice $id]
    if {$choice eq $variableDatasetChoice} return
    if {![datasetPageCanSwitch $choice]} return
    set variableDatasetChoice $choice
    set session $currentSession
    # The Dataset page refreshes Preview itself. Retry only its caught
    # Preview failure while the original Session and choice still apply.
    set status [refreshNativeVariablesGui]
    if {$status eq "1" && $session eq $currentSession &&
        $choice eq $variableDatasetChoice} {catch {refreshCsvPreview}}
}
proc ::GX::datasetBrowserClick {x y} {
    set tree .top.nb.channels.browser.tree
    set node [$tree identify row $x $y]
    datasetBrowserGroupDragStart $x $y
    # The small pointer glyph is the pointer activation target. Ordinary
    # row clicks and expansion remain pure browsing operations.
    if {([string match pending:* $node] || [string match single:* $node])&&[$tree identify element $x $y] eq "image"} {
        set choice [datasetBrowserValue $node]
        if {[datasetPageCanSwitch $choice]} {set ::GX::variableDatasetChoice $choice;refreshNativeVariablesGui;refreshCsvPreview}
    }
    if {[string match dataset:* $node]&&[$tree identify element $x $y] eq "image"} {
        set id [datasetBrowserValue $node]
        if {[datasetBrowserLockHit $tree $x $y]} {
            set state [datasetBrowserRowLockState $id]
            if {$state ne {unavailable}} {datasetBrowserToggleLock $::GX::currentSession $id [expr {$state eq {unlocked}}]}
        } else {datasetBrowserActivate $id}
    }
}
proc ::GX::datasetBrowserKeyboard {tree action} {
    if {$tree ne {.top.nb.channels.browser.tree} || ![winfo exists $tree]} return
    set selected [$tree selection]
    if {[llength $selected]!=1} return
    set node [lindex $selected 0]
    if {![$tree exists $node]} return
    if {$action eq {activate}} {
        if {[string match dataset:* $node]} {
            datasetBrowserActivate [datasetBrowserValue $node]
        } elseif {[string match pending:* $node] || [string match single:* $node]} {
            # Retain the same existing editor/choice guard as pointer activation.
            set choice [datasetBrowserValue $node]
            if {[datasetPageCanSwitch $choice]} {
                set ::GX::variableDatasetChoice $choice
                refreshNativeVariablesGui;refreshCsvPreview
            }
        }
        return
    }
    if {$action ne {context}} return
    set widgetId [winfo id $tree]
    if {[catch {set sessionToken [interactiveDocumentSessionToken]}]} return
    $tree see $node
    update idletasks
    if {![winfo exists $tree] || [winfo id $tree] ne $widgetId ||
        ![$tree exists $node] || [$tree selection] ne $selected} return
    if {[catch {interactiveDocumentSessionToken} currentToken] || $currentToken ne $sessionToken} return
    set box [$tree bbox $node]
    if {[llength $box]!=4} return
    lassign $box x y width height
    if {$width<=0 || $height<=0} return
    set x [expr {$x+min(12,$width/2)}];set y [expr {$y+$height/2}]
    if {[$tree identify row $x $y] ne $node} return
    datasetBrowserContext $x $y [expr {[winfo rootx $tree]+$x}] [expr {[winfo rooty $tree]+$y}]
}
proc ::GX::datasetBrowserGroupDragCancel {} {
    variable ui
    if {![info exists ui(datasetBrowserGroupDrag)]} return
    set tree .top.nb.channels.browser.tree
    if {[winfo exists $tree]} {$tree configure -cursor [dict get $ui(datasetBrowserGroupDrag) cursor]}
    unset ui(datasetBrowserGroupDrag)
}
proc ::GX::datasetBrowserGroupDragStart {x y} {
    variable ui
    datasetBrowserGroupDragCancel
    set tree .top.nb.channels.browser.tree
    set node [$tree identify row $x $y]
    set element [$tree identify element $x $y]
    if {[string match *indicator* $element] || [$tree identify region $x $y] ni {tree cell}} return
    set isDataset [string match dataset:* $node]
    if {!$isDataset && ![string match group:* $node]} return
    if {$isDataset && $element eq {image}} return
    set session [sessionInspectionCurrentSession]
    if {$session eq {}} return
    if {$isDataset} {
        # Row clicks only select. Defer the scientific revision read until the
        # pointer has actually crossed the drag threshold.
        set ui(datasetBrowserGroupDrag) [dict create session $session token [interactiveDocumentSessionToken] \
            dataset [datasetBrowserValue $node] parent [$tree parent $node] x $x y $y cursor [$tree cget -cursor]]
        return
    }
    # Capture the revision of the displayed row. Pressing a Group selects
    # it even while a scientific read is releasing its authority. A real
    # drop still requires a fresh Group read and the original atomic move.
    if {![info exists ui(datasetBrowserRows)] || ![dict exists $ui(datasetBrowserRows) $node]} return
    lassign [dict get $ui(datasetBrowserRows) $node] parent label kind position revision rowToken
    if {$kind ne {group} || ![string is integer -strict $revision] || $revision < 1 ||
        $rowToken eq {} || [catch {interactiveDocumentSessionToken} token] || $token ne $rowToken} return
    set ui(datasetBrowserGroupDrag) [dict create session $session token $token \
        group_id [datasetBrowserValue $node] revision $revision \
        x $x y $y cursor [$tree cget -cursor]]
}
proc ::GX::datasetBrowserGroupDragMotion {x y} {
    variable ui
    if {![info exists ui(datasetBrowserGroupDrag)]} return
    set gesture $ui(datasetBrowserGroupDrag)
    if {[sessionInspectionCurrentSession] ne [dict get $gesture session] || \
        [catch {interactiveDocumentSessionToken} token] || $token ne [dict get $gesture token]} {
        datasetBrowserGroupDragCancel;return
    }
    if {abs($x-[dict get $gesture x])+abs($y-[dict get $gesture y])>=8} {
        if {[dict exists $gesture dataset] && ![dict exists $gesture revision]} {
            if {[catch {datasetRevisionToken [dict get $gesture dataset] [dict get $gesture session]} revision]} {
                datasetBrowserGroupDragCancel
                tk_messageBox -parent .top -icon error -title {Move Dataset} -message $revision
                return
            }
            if {![info exists ui(datasetBrowserGroupDrag)] || $ui(datasetBrowserGroupDrag) ne $gesture} return
            dict set ui(datasetBrowserGroupDrag) revision $revision
        }
        .top.nb.channels.browser.tree configure -cursor fleur
    }
}
# Called under Dataset Authority so the source revision and placement cannot
# change between validation and the namespace metadata transaction.
proc ::GX::datasetBrowserDropDataset {session gesture namespace} {
    set id [dict get $gesture dataset]
    if {[datasetRevisionToken $id $session] ne [dict get $gesture revision]} {
        error {The Dataset changed during the drag. Select it again.}
    }
    if {[datasetGroupForDataset $session $id] ne {} || [string match group:* [dict get $gesture parent]]} {
        error {To move all members together, drag the Group row. To move one member separately, detach it first.}
    }
    set source [datasetNamespaceGet $session $id]
    if {[datasetBrowserNode namespace $source] ne [dict get $gesture parent]} {
        error {The Dataset moved during the drag. Select it again.}
    }
    if {$source eq $namespace} return
    if {$namespace ni [datasetNamespaceList $session]} {error {The destination namespace changed. Select it again.}}
    datasetNamespaceSet $session $id $namespace
}
proc ::GX::datasetBrowserGroupDragFinish {x y} {
    variable ui
    if {![info exists ui(datasetBrowserGroupDrag)]} return
    set gesture $ui(datasetBrowserGroupDrag)
    datasetBrowserGroupDragCancel
    if {abs($x-[dict get $gesture x])+abs($y-[dict get $gesture y])<8} return
    set tree .top.nb.channels.browser.tree
    if {![winfo exists $tree] || $x < 0 || $x >= [winfo width $tree] ||
        $y < 0 || $y >= [winfo height $tree] || [$tree identify region $x $y] ni {tree cell}} return
    set node [$tree identify row $x $y]
    if {![string match namespace:* $node]} return
    set namespace [datasetBrowserValue $node]
    if {[dict exists $gesture dataset]} {
        if {![dict exists $gesture revision] || [lindex [split $namespace /] 0] eq {pending}} return
        set session [dict get $gesture session]
        if {[catch {
            if {$session ne [sessionInspectionCurrentSession] || [interactiveDocumentSessionToken] ne [dict get $gesture token]} {
                error {The Session changed during the drag. Select the Dataset again.}
            }
            datasetAuthorityTransaction $session ::GX::datasetBrowserDropDataset $session $gesture $namespace
            datasetBrowserRefresh
            datasetNamespaceManagerRefresh
        } message]} {tk_messageBox -parent .top -icon error -title {Move Dataset} -message $message}
        return
    }
    set code [catch {
        set session [dict get $gesture session]
        if {$session ne [sessionInspectionCurrentSession] || [interactiveDocumentSessionToken] ne [dict get $gesture token]} {error {Session changed during Group drag; select the Group again.}}
        set group [datasetGroupGet $session [dict get $gesture group_id]]
        if {[dict get $group revision] != [dict get $gesture revision]} {error {Dataset Group changed during drag; reload before moving it.}}
        if {$namespace ni [datasetNamespaceList]} {error {Destination namespace changed; select it again.}}
        if {$namespace eq [dict get $group namespace]} return
        if {[tk_messageBox -parent .top -title {Move whole Dataset Group} -type yesno -default no \
            -message "Move '[dict get $group display_name]' and all [llength [dict get $group members]] member Datasets to '$namespace'?\nDataset IDs and scientific data remain unchanged."] ne {yes}} return
        # The modal review may run other events. Recheck lifetime before using
        # the existing revision-checked, atomic Namespace/Group authority.
        if {$session ne [sessionInspectionCurrentSession] || [interactiveDocumentSessionToken] ne [dict get $gesture token]} {error {Session changed during Group review; select the Group again.}}
        if {$namespace ni [datasetNamespaceList]} {error {Destination namespace changed; select it again.}}
        datasetGroupMove $session [dict get $gesture group_id] $namespace [dict get $gesture revision]
        datasetBrowserRefresh;datasetNamespaceManagerRefresh
    } message options]
    if {$code == 2} return
    if {$code} {
        tk_messageBox -parent .top -icon error -title {Dataset Group move} -message $message
    }
}
proc ::GX::datasetBrowserCatalogChanged {receipt} {
    variable ui
    lappend ui(datasetBrowserReceipts) $receipt
    if {![info exists ui(datasetBrowserAfter)]} {set ui(datasetBrowserAfter) [after idle ::GX::datasetBrowserCatalogDrain]}
}
proc ::GX::datasetBrowserCatalogRefresh {receipt} {
    variable ui;variable variableDatasetChoice
    unset -nocomplain ui(datasetBrowserAfter)
    if {[catch {winfo exists .top.nb.channels.browser.tree} live] || !$live} return
    if {[dict get $receipt session_token] ne [dict get [datasetCatalogSnapshot] session_token]} return
    lassign [datasetInspectionParseChoice $variableDatasetChoice] mode selected
    set renamed 0
    foreach pair [dict get $receipt renames] {
        lassign $pair before after
        if {$mode eq "imported"&&$selected eq $before} {
            set token [dict get $receipt session_token]
            if {[info exists ui(previewCleared)] && $ui(previewCleared) eq [list $token $variableDatasetChoice]} {set ui(previewCleared) [list $token [datasetInspectionImportedChoice $after]]}
            if {[info exists ui(previewMap,id)] && $ui(previewMap,id) eq [list $token $before]} {set ui(previewMap,id) [list $token $after]}
            set variableDatasetChoice [datasetInspectionImportedChoice $after]
            set selected $after;set renamed 1
        }
    }
    if {$renamed} {refreshNativeVariablesGui;return}
    if {$mode eq "imported"&&$selected in [dict get $receipt deleted]} {refreshDatasetInspectionChoices;refreshNativeVariablesGui;return}
    if {$mode eq "imported" && ($selected in [dict get $receipt dataset_ids] || [dict get $receipt change_kind] eq "session")} {
        if {[dict get $receipt change_kind] ne {session} && [winfo exists .top.nb.channels.views] && \
            [.top.nb.channels.views select] in {.top.nb.channels.views.metadata .top.nb.channels.views.notes .top.nb.channels.views.technical .top.nb.channels.views.temporal .top.nb.channels.views.validation}} {
            # Refresh the affected consultation, retaining hidden variable
            # controls until their original tab owner requests a fresh binding.
            set ui(datasetPageDeferred) [list [interactiveDocumentSessionToken] $variableDatasetChoice]
            datasetPageRenderSections $mode $selected
            datasetBrowserRefresh
            return
        }
        refreshNativeVariablesGui
    } else {datasetBrowserRefresh}
}
proc ::GX::datasetBrowserContext {x y X Y} {
    set tree .top.nb.channels.browser.tree;set node [$tree identify row $x $y]
    if {$node eq {}} return
    $tree selection set $node
    set value [datasetBrowserValue $node]
    set menu .top.datasetBrowserMenu
    if {[winfo exists $menu]} {destroy $menu}
    menu $menu -tearoff 0
    if {[string match dataset:* $node]} {
        set lockState [datasetBrowserRowLockState $value]
        set locked [expr {$lockState eq {locked}}]
        set editable [expr {$locked ? {disabled} : {normal}}]
        $menu add command -label {Activate Dataset} -command [list ::GX::datasetBrowserActivate $value]
        $menu add command -label Preview -command [list ::GX::datasetInspectionPreviewFromVariables $value]
        $menu add command -label [expr {$locked ? {Unlock} : {Lock}}] \
            -state [expr {$lockState eq {unavailable} ? {disabled} : {normal}}] \
            -command [list ::GX::datasetBrowserToggleLock $::GX::currentSession $value [expr {!$locked}]]
        if {$locked} {$menu add command -label {Verify Integrity…} -command [list ::GX::datasetBrowserVerifyLock $value]}
        if {[datasetField $value contract [datasetField $value kind {}]] eq {molecular.structure}} {
            $menu add command -label {Open in Molecule Viewer} -state [expr {[_datasetViewerMoleculeAvailable $value]?{normal}:{disabled}}] -command [list ::GX::datasetPageAction datasetViewerOpenMolecule $value]
        }
        $menu add command -label {Metadata…} -state $editable -command [list ::GX::datasetMetadataEditorOpen $value]
        $menu add command -label {Notes…} -state $editable -command [list ::GX::datasetNotesOpen $value]
        $menu add separator
        $menu add command -label {Move to namespace…} -state $editable -command [list ::GX::datasetBrowserMoveDialog $value]
        $menu add command -label {Create namespace and move…} -state $editable -command [list ::GX::datasetBrowserMoveDialog $value 1]
        if {[string match group:* [$tree parent $node]]} {
            $menu add command -label {Detach this member from Group…} -state $editable -command [list ::GX::datasetBrowserGroupDetach $value]
        }
        $menu add separator
        $menu add command -label {Rename Dataset…} -state $editable -command [list ::GX::datasetRenameSelectedFromGui $value]
        $menu add command -label {Delete Dataset…} -state $editable -command [list ::GX::datasetDeleteSelectedFromGui $value]
        $menu add command -label {Export Dataset ZIP…} -command [list ::GX::portableResourceGuiExportDataset $value]
        datasetExportMenuAppend $menu $value
    } elseif {[string match group:* $node]} {
        $menu add command -label {Inspect Group…} -command [list ::GX::datasetBrowserGroupInspect $value]
        $menu add command -label {Move whole Group…} -command [list ::GX::datasetBrowserGroupMoveDialog $value]
        $menu add command -label {Export Group ZIP…} -command [list ::GX::portableResourceGuiExportGroup $value]
        $menu add separator
        $menu add command -label {Ungroup (keep Datasets)…} -command [list ::GX::datasetBrowserGroupUngroup $value]
    } elseif {[string match pending:* $node]} {
        $menu add command -label {Preview Pending source} -command [list ::GX::datasetPageActivatePending $value]
        $menu add command -label {Import required before move or rename} -state disabled
    } else {
        $menu add command -label {Set as current namespace} -command [list ::GX::datasetBrowserCurrentApply [dict create namespace $value]]
        $menu add command -label {Create namespace…} -command [list ::GX::datasetBrowserCreateDialog $value]
        $menu add command -label {Import Dataset Group ZIP…} -command [list ::GX::portableResourceGuiImport dataset_group]
        if {[string match namespace:* $node] && $value ne {pending} && ![string match {pending/*} $value]} {
            $menu add command -label {Export Namespace ZIP…} -command [list ::GX::datasetPageAction NamespaceGui::beginExport $value]
            $menu add command -label {Import Namespace ZIP…} -command [list ::GX::datasetPageAction NamespaceGui::beginImport]
        }
    }
    ::GX::uiMenuPopup $menu $X $Y
}
proc ::GX::datasetBrowserMoveDialog {id {create 0}} {
    variable currentSession
    set groupId [datasetGroupForDataset $currentSession $id]
    if {$groupId ne {}} {return [datasetBrowserGroupMoveDialog $groupId]}
    set title [expr {$create?"Create namespace and move Dataset $id":"Move Dataset $id — ID and references stay unchanged"}]
    ::GX::uiFieldFormCreate .datasetNamespaceMove $title {namespace {type string required 1 label Namespace}} [dict create namespace [datasetNamespaceGet $currentSession $id]] [list ::GX::datasetBrowserMoveApply $currentSession $id $create] .top
}
proc ::GX::datasetBrowserGroupMoveDialog {groupId} {
    set session [sessionInspectionCurrentSession]
    set group [datasetGroupGet $session $groupId]
    uiFieldFormCreate .datasetGroupMove "Move whole Group — [dict get $group display_name]" \
        {namespace {type string required 1 label Namespace}} [dict create namespace [dict get $group namespace]] \
        [list ::GX::datasetBrowserGroupMoveApply $session $groupId [dict get $group revision]] .top
}
proc ::GX::datasetBrowserGroupCreateDefaults {session} {
    # Suggestions are a projection of existing identities, never a reservation.
    set used [datasetRegistryIds]
    foreach group [datasetGroupList $session] {lappend used [dict get $group group_id]}
    set id dataset_group;set number 1
    while {$id in $used} {incr number;set id dataset_group_$number}
    return [dict create id $id name [expr {$number==1?{Dataset group}:"Dataset group $number"}]]
}
proc ::GX::datasetBrowserGroupCreateError {w message {field list}} {
    variable ui
    set ui(groupCreate,error) $message
    set target $w.list.tree
    switch $field {
        id - name - contract {set target $w.fields.$field}
        role {set target $w.roles.role}
        primary {set target $w.primary}
    }
    if {[winfo exists $target]} {
        if {[winfo class $target] eq {TEntry}} {$target state invalid;$target selection range 0 end}
        focus $target
    }
    return 0
}
proc ::GX::datasetBrowserGroupCreateDialog {} {
    variable ui
    set session [_datasetGroupRequireAdmin [sessionInspectionCurrentSession]]
    set w .datasetGroupCreate
    if {[winfo exists $w]} {raise $w;return}
    set token [interactiveDocumentSessionToken]
    set snapshots {};set records {}
    foreach id [datasetRegistryIds] {
        if {[datasetGroupForDataset $session $id] ne {}} continue
        dict set snapshots $id [datasetRevisionToken $id $session]
        lappend records [list $id [datasetField $id contract [datasetField $id kind {}]] [datasetNamespaceGet $session $id] [datasetField $id producer_module [datasetField $id source_module {}]]]
    }
    if {$records eq {}} {error {No ungrouped canonical Datasets are available in this Session}}
    set defaults [datasetBrowserGroupCreateDefaults $session]
    toplevel $w;wm title $w {Create Dataset Group};wm transient $w .top
    uiFieldWindowFit $w 980 680
    foreach {key value} {id {} name {} contract scientific.dataset_group primary {} role scientific.output required 1} {set ui(groupCreate,$key) $value}
    dict for {key value} $defaults {set ui(groupCreate,$key) $value}
    set ui(groupCreate,error) {};set ui(groupCreate,selection) {No members selected. Select 1–64 Datasets from one namespace.}
    ttk::label $w.info -text {Select 1–64 canonical Datasets from one namespace. Grouping keeps their IDs and scientific payloads.} -wraplength 900 -justify left
    grid $w.info -row 0 -column 0 -columnspan 2 -sticky ew -padx 12 -pady 8
    ttk::frame $w.fields
    set row 0
    foreach {key label} {id {Group ID} name {Display name} contract {Group contract}} {
        ttk::label $w.fields.l$key -text $label
        ttk::entry $w.fields.$key -textvariable ::GX::ui(groupCreate,$key)
        grid $w.fields.l$key -row $row -column 0 -sticky w -padx {0 8} -pady 3
        grid $w.fields.$key -row $row -column 1 -sticky ew -pady 3
        incr row
    }
    grid columnconfigure $w.fields 1 -weight 1
    grid $w.fields -row 1 -column 0 -columnspan 2 -sticky ew -padx 12
    ttk::frame $w.list
    ttk::treeview $w.list.tree -columns {contract namespace producer role required} -show {tree headings} -selectmode extended -height 7
    $w.list.tree heading #0 -text {Dataset ID};$w.list.tree column #0 -width 180 -stretch 0
    foreach {key label width} {contract Contract 180 namespace Namespace 180 producer Producer 200 role Role 180 required Required 90} {
        $w.list.tree heading $key -text $label;$w.list.tree column $key -width $width -stretch 0
    }
    ttk::scrollbar $w.list.v -orient vertical -command [list $w.list.tree yview]
    ttk::scrollbar $w.list.h -orient horizontal -command [list $w.list.tree xview]
    $w.list.tree configure -yscrollcommand [list $w.list.v set] -xscrollcommand [list $w.list.h set]
    grid $w.list.tree -row 0 -column 0 -sticky nsew;grid $w.list.v -row 0 -column 1 -sticky ns;grid $w.list.h -row 1 -column 0 -sticky ew
    grid rowconfigure $w.list 0 -weight 1;grid columnconfigure $w.list 0 -weight 1
    foreach record $records {lassign $record id contract namespace producer;$w.list.tree insert {} end -id $id -text $id -values [list $contract $namespace $producer scientific.output 1]}
    uiFieldInspectionColumnsFit $w.list.tree
    bind $w.list.tree <<TreeviewSelect>> [list ::GX::datasetBrowserGroupCreateSelection $w]
    grid $w.list -row 2 -column 0 -columnspan 2 -sticky nsew -padx 12 -pady 8
    ttk::frame $w.roles
    ttk::label $w.roles.label -text {Bulk member role}
    ttk::entry $w.roles.role -textvariable ::GX::ui(groupCreate,role)
    ttk::checkbutton $w.roles.required -text {Required (bulk value)} -variable ::GX::ui(groupCreate,required) -onvalue 1 -offvalue 0
    ttk::button $w.roles.apply -text {Apply to selected} -command [list ::GX::datasetPageAction datasetBrowserGroupCreateRoles $w]
    grid $w.roles.label -row 0 -column 0 -sticky w -padx {0 8};grid $w.roles.role -row 0 -column 1 -sticky ew
    grid $w.roles.required -row 1 -column 0 -sticky w;grid $w.roles.apply -row 1 -column 1 -sticky e -pady 4;grid columnconfigure $w.roles 1 -weight 1
    ttk::label $w.roles.help -text {Role and Required above are pending bulk values. Apply to selected updates the highlighted rows; the table shows the values used to create the Group.} -wraplength 740 -justify left
    grid $w.roles.help -row 2 -column 0 -columnspan 2 -sticky ew -pady 3
    ttk::label $w.roles.selection -textvariable ::GX::ui(groupCreate,selection) -wraplength 740 -justify left
    grid $w.roles.selection -row 3 -column 0 -columnspan 2 -sticky ew -pady 3
    grid $w.roles -row 3 -column 0 -columnspan 2 -sticky ew -padx 12
    ttk::label $w.primaryLabel -text {Primary Dataset}
    ttk::combobox $w.primary -state readonly -textvariable ::GX::ui(groupCreate,primary)
    grid $w.primaryLabel -row 4 -column 0 -sticky w -padx 12 -pady 4;grid $w.primary -row 4 -column 1 -sticky ew -padx 12 -pady 4
    ttk::frame $w.buttons
    ttk::button $w.buttons.cancel -text Cancel -command [list destroy $w]
    ttk::button $w.buttons.create -text {Review and create…} -command [list ::GX::datasetPageAction datasetBrowserGroupCreateApply $w $session $token $snapshots]
    pack $w.buttons.cancel $w.buttons.create -side left -padx 6 -pady 8
    ttk::label $w.error -textvariable ::GX::ui(groupCreate,error) -wraplength 740 -justify left
    grid $w.error -row 5 -column 0 -columnspan 2 -sticky ew -padx 12 -pady 3
    grid $w.buttons -row 6 -column 0 -columnspan 2 -sticky e -padx 6
    grid columnconfigure $w 1 -weight 1;grid rowconfigure $w 2 -weight 1
    bind $w <Escape> [list destroy $w]
    datasetBrowserGroupCreateSelection $w
    focus $w.fields.id
}
proc ::GX::datasetBrowserGroupCreateSelection {w} {
    variable ui
    set ids [$w.list.tree selection]
    $w.primary configure -values $ids
    if {$ui(groupCreate,primary) ni $ids} {set ui(groupCreate,primary) [lindex $ids 0]}
    set ui(groupCreate,selection) "[llength $ids] selected. Select 1–64 Datasets from one namespace."
    $w.roles.apply state [expr {[llength $ids]?{!disabled}:{disabled}}]
}
proc ::GX::datasetBrowserGroupCreateRoles {w} {
    variable ui
    if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,127}$} $ui(groupCreate,role)]} {return [datasetBrowserGroupCreateError $w {Member role must start with a letter and contain at most 128 letters, digits, '.', '_' or '-'. For example: scientific.output.} role]}
    set ui(groupCreate,error) {};$w.roles.role state !invalid
    foreach id [$w.list.tree selection] {$w.list.tree set $id role $ui(groupCreate,role);$w.list.tree set $id required $ui(groupCreate,required)}
}
proc ::GX::datasetBrowserGroupCreateValidate {w session token snapshots} {
    variable ui
    if {$session ne [sessionInspectionCurrentSession] || $token ne [interactiveDocumentSessionToken]} {error {Session changed; reopen Create Dataset Group}}
    set id $ui(groupCreate,id)
    if {[catch {acquisitionHandlerValidateDatasetId $id {Group ID}} valid] || $valid ne $id || [string length $id]>256} {
        return -code error -errorcode {GXTXT GROUP FIELD id} {Group ID must contain 1–256 letters, digits, '.', '_' or '-', without surrounding spaces, and cannot be '.' or '..'.}
    }
    foreach group [datasetGroupList $session] {
        if {[dict get $group group_id] eq $id} {return -code error -errorcode {GXTXT GROUP FIELD id} "Group ID '$id' already exists. Choose another Group ID."}
    }
    if {[string length $ui(groupCreate,name)]>512 || [regexp {[\x00\r\n]} $ui(groupCreate,name)]} {
        return -code error -errorcode {GXTXT GROUP FIELD name} {Display name may be blank or contain up to 512 characters, without NUL or line breaks.}
    }
    if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,127}$} $ui(groupCreate,contract)]} {
        return -code error -errorcode {GXTXT GROUP FIELD contract} {Group contract must be a qualified name of at most 128 characters, such as scientific.dataset_group.}
    }
    set ids [$w.list.tree selection]
    if {[llength $ids]<1 || [llength $ids]>64} {error {Select 1–64 canonical Datasets from one namespace before reviewing the Group.}}
    if {$ui(groupCreate,primary) ni $ids} {return -code error -errorcode {GXTXT GROUP FIELD primary} {Primary Dataset must be one of the selected members.}}
    set members {};set revisions {};set lines {}
    set namespaces {}
    foreach id $ids {
        if {[datasetGroupForDataset $session $id] ne {}} {error "Dataset '$id' already belongs to a Group. Reopen Create Dataset Group to refresh the available members."}
        lappend namespaces [datasetNamespaceGet $session $id]
        set role [$w.list.tree set $id role];set required [$w.list.tree set $id required]
        if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,127}$} $role] || ![string is boolean -strict $required]} {error "Dataset '$id' has an invalid member role or Required flag. Apply valid bulk values to that row."}
        lappend members [dict create dataset_id $id role $role required $required contract [$w.list.tree set $id contract]]
        dict set revisions $id [dict get $snapshots $id]
        lappend lines "$id — $role; required=$required\n[$w.list.tree set $id contract] · [$w.list.tree set $id namespace] · [$w.list.tree set $id producer]\nCanonical SHA256: [datasetField $id canonical_sha256 [datasetField $id sha256 {}]]\nSource: [datasetField $id source_module {}] · [datasetField $id source_raw {}]\nSource SHA256: [datasetField $id source_sha256 {}]"
    }
    if {[llength [lsort -unique $namespaces]]!=1} {error {Selected Datasets must share one namespace. Change the selection; no Group has been created.}}
    set definition [dict create group_id $ui(groupCreate,id) display_name $ui(groupCreate,name) group_contract $ui(groupCreate,contract) primary_dataset_id $ui(groupCreate,primary) members $members]
    set review [dict create schema gxtxt.dataset_group_review.v1 session_token $token producer_module {} dataset_revisions $revisions]
    # Keep the dialog-open revision guard, then obtain the public Host review.
    _datasetGroupReviewCheck $session $definition $review
    set currentReview [datasetGroupHostReviewV1 $session $ids]
    if {[dict get $currentReview session_token] ne $token} {error {Session changed during Group review; reopen Create Dataset Group.}}
    foreach id $ids {
        if {[dict get $currentReview dataset_revisions $id] ne [dict get $revisions $id]} {error "Dataset '$id' changed during Group review; reopen Create Dataset Group."}
    }
    # Public validation must not refresh the revisions captured by this dialog.
    return [dict create definition $definition review $review lines $lines]
}
proc ::GX::datasetBrowserGroupCreateApply {w session token snapshots} {
    variable ui
    set ui(groupCreate,error) {}
    foreach field {id name contract} {$w.fields.$field state !invalid}
    if {[catch {datasetBrowserGroupCreateValidate $w $session $token $snapshots} prepared options]} {
        set field list
        if {[lrange [dict get $options -errorcode] 0 2] eq {GXTXT GROUP FIELD}} {set field [lindex [dict get $options -errorcode] 3]}
        return [datasetBrowserGroupCreateError $w $prepared $field]
    }
    set definition [dict get $prepared definition];set review [dict get $prepared review];set lines [dict get $prepared lines]
    set text "Create '$ui(groupCreate,name)'?\nGroup ID: $ui(groupCreate,id)\nContract: $ui(groupCreate,contract)\nPrimary: $ui(groupCreate,primary)\n\nCreating this Group explicitly authorizes grouping the selected Datasets listed below. Their IDs and scientific payloads remain unchanged.\n\n[join $lines \n\n]"
    if {![datasetBrowserGroupReviewDialog $w $text]} return
    if {[catch {datasetGroupHostCreateV1 $session $definition $review} message options]} {
        set field list
        if {[dict get $options -errorcode] eq {NONE} && $message eq "Dataset Group '[dict get $definition group_id]' already exists"} {set field id}
        return [datasetBrowserGroupCreateError $w $message $field]
    }
    destroy $w
    datasetBrowserRefresh
    datasetNamespaceManagerRefresh
}
proc ::GX::datasetBrowserGroupReviewDialog {parent text {confirm 1}} {
    variable ui
    set w [expr {$confirm?{.datasetGroupReview}:{.datasetGroupInspect}}]
    if {[winfo exists $w]} {raise $w;return 0}
    set ui(groupReviewAccepted,$w) 0
    uiFieldDialogCreate $w $parent [expr {$confirm?{Review Dataset Group}:{Dataset Group}}] 900x540
    uiFieldWindowFit $w 900 540
    text $w.text -wrap word -font TkDefaultFont -width 64 -height 14 -padx 12 -pady 10 -yscrollcommand [list $w.scroll set]
    ttk::scrollbar $w.scroll -orient vertical -command [list $w.text yview]
    $w.text insert end $text;$w.text configure -state disabled
    grid $w.text -row 0 -column 0 -sticky nsew;grid $w.scroll -row 0 -column 1 -sticky ns
    ttk::frame $w.buttons
    ttk::button $w.buttons.cancel -text [expr {$confirm?{Cancel}:{Close}}] -command [list ::GX::uiFieldDialogClose $w]
    bind $w.buttons.cancel <Return> [list ::GX::uiFieldDialogClose $w]
    pack $w.buttons.cancel -side left -padx 6 -pady 8
    if {$confirm} {
        ttk::button $w.buttons.create -text {Create Group} -command [list ::GX::datasetBrowserGroupReviewAccept $w]
        bind $w.buttons.create <Return> [list ::GX::datasetBrowserGroupReviewAccept $w]
        pack $w.buttons.create -side left -padx 6 -pady 8
    }
    grid $w.buttons -row 1 -column 0 -columnspan 2 -sticky e -padx 6
    grid columnconfigure $w 0 -weight 1;grid rowconfigure $w 0 -weight 1
    uiFieldDialogPresent $w $w.buttons.cancel 1
    tkwait window $w
    set accepted $ui(groupReviewAccepted,$w)
    unset ui(groupReviewAccepted,$w)
    return $accepted
}
proc ::GX::datasetBrowserGroupReviewAccept {w} {
    set ::GX::ui(groupReviewAccepted,$w) 1
    uiFieldDialogClose $w
}
proc ::GX::datasetBrowserGroupMoveApply {session groupId revision values} {
    if {$session ne [sessionInspectionCurrentSession]} {error {Session changed; reopen the Group dialog}}
    datasetGroupMove $session $groupId [dict get $values namespace] $revision
    datasetBrowserRefresh
    datasetNamespaceManagerRefresh
}
proc ::GX::datasetBrowserGroupInspect {groupId} {
    set group [datasetGroupGet [sessionInspectionCurrentSession] $groupId]
    set text "[dict get $group display_name]\nID: $groupId\nContract: [dict get $group group_contract]\nNamespace: [dict get $group namespace]\nRevision: [dict get $group revision]\nStatus: [dict get $group status]\n"
    foreach member [dict get $group members] {append text "\n[dict get $member dataset_id] — [dict get $member role]\n[dict get $member contract]\nSHA256 [dict get $member canonical_sha256]\n"}
    if {[dict get $group issues] ne {}} {append text "\nIssues: [dict get $group issues]"}
    datasetBrowserGroupReviewDialog .top $text 0
}
proc ::GX::datasetBrowserGroupUngroup {groupId} {
    set session [sessionInspectionCurrentSession]
    set group [datasetGroupGet $session $groupId]
    if {[tk_messageBox -parent .top -title {Ungroup Datasets} -type yesno -default no \
        -message "Remove Group '[dict get $group display_name]'? Every scientific Dataset is kept."] ne {yes}} return
    if {$session ne [sessionInspectionCurrentSession]} {error {Session changed; reopen the Group action}}
    datasetGroupUngroup $session $groupId [dict get $group revision]
    datasetBrowserRefresh
    datasetNamespaceManagerRefresh
}
proc ::GX::datasetBrowserGroupDetach {datasetId} {
    set session [sessionInspectionCurrentSession]
    set groupId [datasetGroupForDataset $session $datasetId]
    if {$groupId eq {}} {error {Dataset no longer belongs to a Group}}
    set group [datasetGroupGet $session $groupId]
    if {[tk_messageBox -parent .top -title {Detach Dataset member} -type yesno -default no \
        -message "Detach '$datasetId' from '[dict get $group display_name]'? Its data and Namespace stay intact; it can then move independently."] ne {yes}} return
    if {$session ne [sessionInspectionCurrentSession]} {error {Session changed; reopen the Group action}}
    datasetGroupDetach $session $groupId $datasetId [dict get $group revision]
    datasetBrowserRefresh
    datasetNamespaceManagerRefresh
}
proc ::GX::datasetBrowserMoveApply {session id create values} {
    if {$session ne [sessionInspectionCurrentSession]} {error {Session changed; reopen the namespace dialog.}}
    if {$create} {datasetNamespaceCreate $session [dict get $values namespace]}
    datasetNamespaceSet $session $id [dict get $values namespace]
    datasetBrowserRefresh
    datasetNamespaceManagerRefresh
}
proc ::GX::datasetBrowserCreateDialog {{parent {}}} {
    if {$::GX::currentSession eq {}} {error {Open a Session first.}}
    set proposed [expr {$parent eq {}?{}:"$parent/new"}]
    ::GX::uiFieldFormCreate .datasetNamespaceCreate {Create Dataset namespace} {namespace {type string required 1 label Namespace}} [dict create namespace $proposed] ::GX::datasetBrowserCreateApply .top
}
proc ::GX::datasetBrowserCreateApply {values} {
    datasetNamespaceCreate [sessionInspectionCurrentSession] [dict get $values namespace]
    datasetBrowserRefresh
    datasetNamespaceManagerRefresh
}
proc ::GX::datasetBrowserCurrentDialog {} {
    if {$::GX::currentSession eq {}} {error {Open a Session first.}}
    ::GX::uiFieldFormCreate .datasetNamespaceCurrent {Current Dataset namespace} {namespace {type string required 1 label Namespace}} [dict create namespace [datasetNamespaceCurrentGet]] ::GX::datasetBrowserCurrentApply .top
}
proc ::GX::datasetBrowserCurrentApply {values} {
    datasetNamespaceCurrentSet [sessionInspectionCurrentSession] [dict get $values namespace]
    datasetBrowserRefresh
    datasetNamespaceManagerRefresh
}
proc ::GX::datasetNamespaceManagerOpen {} {
    if {$::GX::currentSession eq {}} {error {Open a Session first.}}
    set w .datasetNamespaceManager
    if {[winfo exists $w]} {raise $w;focus $w.tree;return $w}
    toplevel $w;wm title $w {Dataset namespace manager};wm transient $w .top
    wm geometry $w 640x540
    ttk::frame $w.bar;pack $w.bar -side top -fill x -padx 8 -pady 8
    ttk::button $w.bar.create -text {Create namespace…} -command ::GX::datasetBrowserCreateDialog
    ttk::button $w.bar.current -text {Set current} -command ::GX::datasetNamespaceManagerCurrent
    ttk::button $w.bar.move -text {Move selection…} -state disabled -command ::GX::datasetNamespaceManagerMove
    ttk::button $w.bar.migrate -text {Migrate legacy…} -command ::GX::datasetNamespaceMigrationDialog
    bind $w.bar <Configure> [list ::GX::uiFieldControlsLayout $w.bar %w]
    uiFieldControlsLayout $w.bar 640
    ttk::treeview $w.tree -show tree -selectmode browse
    uiFieldInspectionColumnsFit $w.tree
    ttk::scrollbar $w.scroll -command [list $w.tree yview]
    $w.tree configure -yscrollcommand [list $w.scroll set]
    pack $w.scroll -side right -fill y
    pack $w.tree -side top -fill both -expand 1 -padx {8 0}
    ttk::label $w.status -text {Select a namespace, Group or Dataset. Move a whole Group with the Move action; individual grouped members must be detached before dragging.} -wraplength 610
    pack $w.status -side bottom -fill x -padx 8 -pady 7
    bind $w.tree <<TreeviewSelect>> ::GX::datasetNamespaceManagerInspect
    bind $w.tree <ButtonPress-1> [list ::GX::datasetNamespaceManagerDragStart %x %y]
    bind $w.tree <B1-Motion> [list ::GX::datasetNamespaceManagerDragMotion %x %y]
    bind $w.tree <ButtonRelease-1> [list ::GX::datasetNamespaceManagerDragFinish %x %y]
    datasetNamespaceManagerRefresh
    return $w
}
proc ::GX::datasetNamespaceManagerRefresh {} {
    set w .datasetNamespaceManager
    if {![winfo exists $w.tree]} return
    set tree $w.tree;set selected [lindex [$tree selection] 0]
    set opened {};foreach node [$tree children {}] {datasetBrowserRememberOpen $tree $node opened}
    $tree delete [$tree children {}]
    $w.bar.move configure -text {Move selection…} -state disabled
    # Project the same canonical Groups as the Browser. Pending/single-input
    # rows remain outside Namespace management; no Group state is stored here.
    if {$::GX::currentSession eq {}} {$w.status configure -text {Open a Session to manage Dataset namespaces.};return}
    set snapshot [datasetCatalogSnapshot]
    set current [dict get $snapshot current_namespace]
    foreach namespace [datasetCatalogPresentationNamespaces $snapshot] {
        set parent {};set parts {}
        foreach part [split $namespace /] {
            lappend parts $part;set id [datasetBrowserNode namespace [join $parts /]]
            if {![$tree exists $id]} {$tree insert $parent end -id $id -text $part -tags namespace -open 1}
            set parent $id
        }
    }
    set grouped {};set roles {}
    foreach group [dict get $snapshot dataset_groups] {
        set parent [datasetBrowserNode namespace [dict get $group namespace]]
        if {![$tree exists $parent]} continue
        set groupId [dict get $group group_id];set node [datasetBrowserNode group $groupId]
        set label [dict get $group display_name]
        if {$label eq {}} {set label $groupId}
        $tree insert $parent end -id $node -text "$label ([llength [dict get $group members]])" -tags group -open 1
        foreach member [dict get $group members] {dict set grouped [dict get $member dataset_id] $node;dict set roles [dict get $member dataset_id] [dict get $member role]}
    }
    foreach dataset [dict get $snapshot datasets] {
        set id [dict get $dataset dataset_id];set parent [datasetBrowserNode namespace [dict get $dataset namespace]]
        set label $id
        if {[dict exists $grouped $id]} {set parent [dict get $grouped $id];set label "$id — [dict get $roles $id]"}
        $tree insert $parent end -id [datasetBrowserNode dataset $id] -text $label -tags dataset
    }
    # Catalogue order need not match a Group's declared scientific member order.
    # Reorder registered children only; missing members never become ghost rows.
    foreach group [dict get $snapshot dataset_groups] {
        set parent [datasetBrowserNode group [dict get $group group_id]]
        if {![$tree exists $parent]} continue
        foreach member [dict get $group members] {
            set node [datasetBrowserNode dataset [dict get $member dataset_id]]
            if {[$tree exists $node] && [$tree parent $node] eq $parent} {$tree move $node $parent end}
        }
    }
    dict for {node open} $opened {if {[$tree exists $node]} {$tree item $node -open $open}}
    if {$selected ne {}&&[$tree exists $selected]} {$tree selection set $selected}
    $w.status configure -text "Current namespace: $current. Select a Group to move it as a whole. Dragging individual grouped members requires explicit detach."
    datasetNamespaceManagerInspect
}
proc ::GX::datasetNamespaceManagerSelected {} {
    set tree .datasetNamespaceManager.tree
    set node [lindex [$tree selection] 0]
    if {$node eq {}} {error {Select a namespace or Dataset first.}}
    return $node
}
proc ::GX::datasetNamespaceManagerNamespace {node} {
    set tree .datasetNamespaceManager.tree
    while {$node ne {} && [$tree exists $node]} {
        if {[string match namespace:* $node]} {return [datasetBrowserValue $node]}
        set node [$tree parent $node]
    }
    return {}
}
proc ::GX::datasetNamespaceManagerInspect {} {
    set w .datasetNamespaceManager;set node [lindex [$w.tree selection] 0]
    if {$node eq {}} {$w.bar.move configure -text {Move selection…} -state disabled;return}
    if {[string match namespace:* $node]} {
        $w.bar.move configure -text {Move selection…} -state disabled
        set namespace [datasetBrowserValue $node]
        set count [llength [$w.tree children $node]]
        $w.status configure -text "Namespace $namespace — $count direct child item(s). Current: [datasetNamespaceCurrentGet]."
    } elseif {[string match group:* $node]} {
        set id [datasetBrowserValue $node];set group [datasetGroupGet [sessionInspectionCurrentSession] $id]
        $w.bar.move configure -text {Move whole Group…} -state normal
        $w.status configure -text "Group $id — [llength [dict get $group members]] member Dataset(s). Namespace: [dict get $group namespace]. Primary: [dict get $group primary_dataset_id]. Status: [dict get $group status]. Move whole Group keeps every member Dataset."
    } else {
        set id [datasetBrowserValue $node]
        set groupId [datasetGroupForDataset [sessionInspectionCurrentSession] $id]
        $w.bar.move configure -text [expr {$groupId eq {}?{Move Dataset…}:{Move whole Group…}}] -state normal
        set action [expr {$groupId eq {}?{Drag it onto a namespace to move it; its ID stays unchanged.}:"It is a member of Group $groupId. Move acts on the whole Group; detach before dragging this member."}]
        $w.status configure -text "Dataset $id belongs to [datasetNamespaceGet [sessionInspectionCurrentSession] $id]. $action"
    }
}
proc ::GX::datasetNamespaceManagerCurrent {} {
    set node [datasetNamespaceManagerSelected]
    set namespace [datasetNamespaceManagerNamespace $node]
    if {$namespace eq {}} {error {Select a namespace, Group or Dataset with a valid Namespace placement.}}
    datasetNamespaceCurrentSet [sessionInspectionCurrentSession] $namespace
    datasetBrowserRefresh;datasetNamespaceManagerRefresh
}
proc ::GX::datasetNamespaceManagerMove {} {
    set node [datasetNamespaceManagerSelected]
    if {[string match group:* $node]} {return [datasetBrowserGroupMoveDialog [datasetBrowserValue $node]]}
    if {![string match dataset:* $node]} {error {Select a Group or Dataset to move.}}
    datasetBrowserMoveDialog [datasetBrowserValue $node]
}
proc ::GX::datasetNamespaceManagerDragStart {x y} {
    variable ui
    set tree .datasetNamespaceManager.tree;set node [$tree identify row $x $y]
    unset -nocomplain ui(datasetNamespaceDrag)
    if {[string match dataset:* $node]} {set ui(datasetNamespaceDrag) [list [sessionInspectionCurrentSession] [datasetBrowserValue $node] $x $y]}
}
proc ::GX::datasetNamespaceManagerDragMotion {x y} {
    variable ui
    if {![info exists ui(datasetNamespaceDrag)]} return
    set node [.datasetNamespaceManager.tree identify row $x $y]
    set namespace [datasetNamespaceManagerNamespace $node]
    if {$namespace ne {}} {.datasetNamespaceManager.status configure -text "Drop to move [lindex $ui(datasetNamespaceDrag) 1] into $namespace. Grouped members require detach first."}
}
proc ::GX::datasetNamespaceManagerDragFinish {x y} {
    variable ui
    if {![info exists ui(datasetNamespaceDrag)]} return
    lassign $ui(datasetNamespaceDrag) session id startX startY
    unset ui(datasetNamespaceDrag)
    if {abs($x-$startX)+abs($y-$startY)<8} return
    set tree .datasetNamespaceManager.tree;set node [$tree identify row $x $y]
    set namespace [datasetNamespaceManagerNamespace $node]
    if {$namespace eq {}} return
    if {[catch {
        if {$session ne [sessionInspectionCurrentSession]} {error {Session changed during drag.}}
        datasetNamespaceSet $session $id $namespace
        datasetBrowserRefresh;datasetNamespaceManagerRefresh
    } message]} {tk_messageBox -parent .datasetNamespaceManager -icon error -message $message}
}

proc ::GX::datasetPageActionsPopup {} {
    set w .top.nb.channels.browser.tools.actions
    set menu .top.nb.channels.bar.actionsMenu
    if {![winfo exists $w] || ![winfo exists $menu]} return
    uiMenuPopup $menu [winfo rootx $w] [expr {[winfo rooty $w]+[winfo height $w]}]
}
proc ::GX::datasetPageSaveSchema {} {
    .top.nb.channels.bar.save invoke
}
proc ::GX::datasetPageActivatePending {choice} {
    if {![datasetPageCanSwitch $choice]} return
    set ::GX::variableDatasetChoice $choice
    refreshNativeVariablesGui
    .top.nb select .top.nb.channels
    .top.nb.channels.views select .top.nb.channels.views.preview
    refreshCsvPreview
}
proc ::GX::datasetNamespaceMigrationDialog {} {
    set plan [datasetNamespaceMigrationPlan]
    if {![dict size [dict get $plan datasets]]&&![dict size [dict get $plan manifest_fields]]} {
        .datasetNamespaceManager.status configure -text {No legacy current namespace needs migration. Missing metadata already resolves to base without source writes.};return
    }
    set archive [tk_getSaveFile -parent .datasetNamespaceManager -title {Backup before migrating current to base} -defaultextension .gxtxt-session.zip]
    if {$archive eq {}} return
    if {[catch {set result [datasetNamespaceMigrate $::GX::currentSession $archive]} message]} {tk_messageBox -parent .datasetNamespaceManager -icon error -message $message;return}
    datasetNamespaceManagerRefresh;datasetBrowserRefresh
    .datasetNamespaceManager.status configure -text "Migration complete. Reversible Session backup: [dict get $result backup_archive]"
}
