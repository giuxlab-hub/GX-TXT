# SPDX-License-Identifier: GPL-3.0-or-later
# Presentation keeps the original editor, Plot and scientific command owners.
namespace eval ::GX::MathematicsPresentation {variable views; array set views {}}
source [file join [file dirname [info script]] mathematics_algebra_tk.tcl]

proc ::GX::MathematicsPresentation::graphSections {w} {
    if {[winfo exists $w.left.scroll.body]} {set body $w.left.scroll.body} else {set body $w.left}
    return [dict create functions $body.functions parameters $body.parameters domain [list $body.domain $body.units]]
}

proc ::GX::MathematicsPresentation::graphEditPending {w {entry {}}} {
    variable views
    upvar #0 ::GX::MathematicsExplorer::ui ui
    if {$entry eq {}} {set entry [focus]}
    if {$entry eq {} || ![winfo exists $entry] || [winfo toplevel $entry] ne $w} {return 0}
    if {[info exists ui($w,entry_focus,$entry)]} {
        if {[$entry get] ne $ui($w,entry_focus,$entry)} {return 1}
    } elseif {[info exists views($w,entry,$entry)]} {
        # KeyRelease-owned legacy expressions/labels/title retain their real
        # pending calculation. Only its actual adopted source can finish the
        # edit; view navigation never cancels that authored work.
        lassign [graphAdoptedEntry $w $entry] available accepted
        if {$available} {return [expr {[$entry get] ne $accepted}]}
        if {[$entry get] ne $views($w,entry,$entry)} {return 1}
    } else {return 0}
    # A refused explicit Return can remember invalid text. Consult actual
    # editor values without invoking an edit callback, calculation or Job.
    if {[info exists ui($w,exact_widget)] && $entry eq $ui($w,exact_widget)} {
        set selected [lindex [$ui($w,parameters_tree) selection] 0]
        if {![dict exists $ui($w,parameter_rows) $selected]} {return 0}
        return [expr {[$entry get] ne [dict get $ui($w,parameter_rows) $selected value]}]
    }
    if {[regexp {[.]domain[.](xmin|xmax|samples)[.](value)$} $entry]} {
        if {[catch {
            set lo [::GX::MathematicsExplorer::finiteNumber $ui($w,xmin) {X minimum}]
            set hi [::GX::MathematicsExplorer::finiteNumber $ui($w,xmax) {X maximum}]
        }] || $lo >= $hi} {return 1}
        set count $ui($w,samples)
        return [expr {![string is integer -strict $count] || $count<2 || $count>20000}]
    }
    if {[regexp {[.]parameters[.]control[.][abc][.]entry$} $entry]} {
        return [catch {::GX::MathematicsExplorer::finiteNumber [$entry get] {Parameter value}}]
    }
    if {[regexp {[.]units[.](x_unit[.]value|[xabcy][.]entry)$} $entry]} {
        return [catch {::GX::unitRegistryArithmeticPlan + [$entry get] [$entry get]}]
    }
    return 0
}

proc ::GX::MathematicsPresentation::graphAdoptedEntry {w entry} {
    upvar #0 ::GX::MathematicsExplorer::ui ui
    set state {}
    if {[info exists ui($w,computed_state)] && $ui($w,computed_state) ne {}} {
        set state $ui($w,computed_state)
    } elseif {[info exists ui($w,saved_state)]} {set state $ui($w,saved_state)}
    if {$state eq {}} {return {0 {}}}
    if {$entry eq "$w.right.title.entry"} {return [list 1 [dict get $state title]]}
    if {[dict get $state schema]!=1} {return {0 {}}}
    if {[regexp {[.]functions[.]f([123])[.](label|expr)$} $entry -> number field]} {
        set field [expr {$field eq {expr}?{expression}:{label}}]
        return [list 1 [dict get [lindex [dict get $state functions] [expr {$number-1}]] $field]]
    }
    if {[regexp {[.]units[.]([xabcy])[.]entry$} $entry -> key]} {
        if {$key eq {y}} {return [list 1 [dict get $state output_unit]]}
        return [list 1 [dict get $state symbol_units $key]]
    }
    return {0 {}}
}

proc ::GX::MathematicsPresentation::graphEntryFocus {w entry} {
    variable views
    if {[winfo exists $entry] && [winfo class $entry] in {TEntry Entry}} {
        set views($w,entry,$entry) [$entry get]
    }
}

proc ::GX::MathematicsPresentation::graphEntryBindings {w parent} {
    set tag GXMathPresentation:$w
    foreach child [winfo children $parent] {
        if {[winfo class $child] in {TEntry Entry} && $tag ni [bindtags $child]} {
            bindtags $child [linsert [bindtags $child] 1 $tag]
        }
        graphEntryBindings $w $child
    }
}

proc ::GX::MathematicsPresentation::graphGuard {w {entry {}}} {
    variable views
    if {![winfo exists $w]} {return 0}
    if {[graphEditPending $w] || ($entry ne {} && [graphEditPending $w $entry])} {
        set views($w,notice) {Finish or undo the numeric edit before changing the view.}
        return 0
    }
    return 1
}

proc ::GX::MathematicsPresentation::graphPost {w} {
    variable views
    if {![graphGuard $w]} {return}
    set views($w,origin) [focus]
    graphMenu $w
    ::ttk::menubutton::Popdown $w.top.view
}

proc ::GX::MathematicsPresentation::menuFocus {w widget} {
    if {![winfo exists $widget] || [winfo toplevel $widget] ne $w} {return}
    set tag GXMathMenus:$w
    if {$tag ni [bindtags $widget]} {bindtags $widget [linsert [bindtags $widget] 0 $tag]}
}
proc ::GX::MathematicsPresentation::menuKey {w button} {
    if {$button eq {view}} {
        graphPost $w
    } elseif {[winfo exists $w.top.$button]} {
        ::ttk::menubutton::Popdown $w.top.$button
    }
}
proc ::GX::MathematicsPresentation::graphTraverse {w widget backwards} {
    if {$backwards} {set next [tk_focusPrev $widget]} else {set next [tk_focusNext $widget]}
    if {$next eq "$w.top.view" && ![graphGuard $w]} {return -code break}
}

# Study shares the original Inspector and the original managed calculation commands.
proc ::GX::MathematicsPresentation::studyAttach {w} {
    ttk::notebook $w.pages -takefocus 1
    $w.pane forget $w.right
    $w.pane add $w.pages -weight 3
    $w.pages add $w.right -text Graphs -underline 0 -sticky nsew
    # The retained graph is a sibling of the notebook, managed in its client area.
    raise $w.right $w.pages
    ::GX::MathematicsAlgebra::attach $w
    set page $w.pages.study
    ttk::frame $page -padding 12
    $w.pages add $page -text Study -underline 0 -sticky nsew
    ttk::frame $page.actions
    ttk::label $page.actions.label -text Method
    ttk::combobox $page.actions.method -state readonly -width 15 \
        -values {roots intersections extrema} -textvariable ::GX::MathematicsExplorer::ui($w,analysis_mode)
    ttk::button $page.actions.run -text Analyze -command [list ::GX::MathematicsExplorer::_uiAnalyze $w]
    ttk::button $page.actions.integral -text Integrate -command [list ::GX::MathematicsExplorer::_uiIntegral $w]
    pack $page.actions.label $page.actions.method $page.actions.run $page.actions.integral -side left -padx {0 8}
    pack $page.actions -anchor w -fill x
    ttk::labelframe $page.report -text {Last completed study} -padding 8
    text $page.report.text -wrap word -height 8 -width 34 -state disabled -takefocus 1
    ttk::scrollbar $page.report.scroll -orient vertical -command [list $page.report.text yview]
    $page.report.text configure -yscrollcommand [list $page.report.scroll set]
    pack $page.report.scroll -side right -fill y
    pack $page.report.text -fill both -expand 1
    pack $page.report -fill both -expand 1 -pady {12 0}
    studyReport $w {} {}
    bind $w.pages <ButtonPress-1> [format {if {![%s]} {break}} [list ::GX::MathematicsPresentation::graphGuard $w]]
    bind $w.pages <<NotebookTabChanged>> [list ::GX::MathematicsPresentation::pageSelected $w]
}

proc ::GX::MathematicsPresentation::studyReport {w title content} {
    set box $w.pages.study.report
    if {![winfo exists $box]} {return}
    if {$title eq {}} {
        $box configure -text {Last completed study}
        set content {Run a study for the selected function to see its results.}
    } else {
        $box configure -text "Last completed study — $title"
    }
    $box.text configure -state normal
    $box.text delete 1.0 end
    $box.text insert 1.0 $content
    $box.text configure -state disabled
    $box.text yview moveto 0
}

proc ::GX::MathematicsPresentation::pageSelected {w} {
    variable views
    if {![winfo exists $w.pages] || ![info exists views($w,value)]} {return}
    set selected [$w.pages select]
    if {$selected eq {}} {return}
    set page [expr {$selected eq "$w.right" ? "graphs" : [winfo name $selected]}]
    if {$page eq $views($w,displayed)} {return}
    set value $views($w,value)
    if {[graphGuard $w] && [dict get $value tabs $page]} {
        dict set value active $page
        if {[graphCommit $w $value]} {return}
    }
    $w.pages select [expr {$views($w,displayed) eq "graphs" ? "$w.right" : "$w.pages.$views($w,displayed)"}]
}

proc ::GX::MathematicsPresentation::workingLayout {w} {
    variable views
    if {$::GX::MathematicsExplorer::ui($w,doc_id) ne {}} {return $views($w,value)}
    return [get]
}

proc ::GX::MathematicsPresentation::pageToggle {w page} {
    variable views
    if {![graphGuard $w $views($w,origin)]} {graphMenu $w; return}
    set value [workingLayout $w]
    dict set value tabs $page $views($w,tab,$page)
    set enabled [dict keys [dict filter [dict get $value tabs] value 1]]
    if {![llength $enabled]} {graphMenu $w; return}
    if {[dict get $value active] ni $enabled} {
        dict set value active [lindex $enabled 0]
    }
    graphCommit $w $value
}

proc ::GX::MathematicsPresentation::pagesApply {w value} {
    variable views
    set visible {}
    foreach page {graphs algebra study} {
        set views($w,tab,$page) [dict get $value tabs $page]
        if {$views($w,tab,$page)} {lappend visible $page}
    }
    # A preference from a version with other pages must remain recoverable.
    if {![llength $visible]} {set visible {graphs}}
    set page [dict get $value active]
    if {$page ni $visible} {
        set page [lindex $visible 0]
        set views($w,notice) {The saved page is unavailable here. Its layout preference is retained.}
    }
    set views($w,displayed) $page
    foreach {name widget} [list graphs $w.right algebra $w.pages.algebra study $w.pages.study] {
        if {$name in $visible} {$w.pages add $widget} else {$w.pages hide $widget}
    }
    $w.pages select [expr {$page eq "graphs" ? "$w.right" : "$w.pages.$page"}]
}

proc ::GX::MathematicsPresentation::graphMenu {w} {
    variable views
    set menu $w.top.view.menu
    if {![winfo exists $menu]} {return}
    set origin [focus]
    if {$origin ne {} && [winfo exists $origin] && [winfo class $origin] ne {Menu}} {
        set views($w,origin) $origin
    }
    set allowed [graphGuard $w]
    set value [workingLayout $w]
    foreach key {inspector functions parameters domain formula palette details history} {
        set views($w,enabled,$key) [dict get $value panels $key]
    }
    set visibleTabs [dict keys [dict filter [dict get $value tabs] value 1]]
    foreach page {graphs algebra study} {set views($w,tab,$page) [dict get $value tabs $page]}
    foreach target [list $menu $menu.tabs $menu.panels] {
        for {set i 0} {$i <= [$target index end]} {incr i} {
            if {[$target type $i] eq {separator}} continue
            set label [$target entrycget $i -label]
            set enabled $allowed
            if {$views($w,displayed) eq {algebra} && $label in {Functions Parameters {Domain and Units}}} {set enabled 0}
            if {$views($w,displayed) eq {graphs} && $label in {{Operation palette} {Results and details}}} {set enabled 0}
            if {$label eq {Algebra formula canvas} && $views($w,displayed) ne {algebra}} {set enabled 0}
            if {$label in {{More space for Graph} {More space for Algebra}}} {
                set label [expr {$views($w,displayed) eq {algebra} ? {More space for Algebra} : {More space for Graph}}]
                $target entryconfigure $i -label $label
            }
            if {$label in {{More space for Inspector} {More space for Graph} {More space for Algebra}} && ![dict get $value panels inspector]} {
                set enabled 0
            }
            if {[llength $visibleTabs] == 1 && $label eq "[string totitle [lindex $visibleTabs 0]] tab"} {
                set enabled 0
            }
            $target entryconfigure $i -state [expr {$enabled ? {normal} : {disabled}}]
        }
    }
}

proc ::GX::MathematicsPresentation::graphSplit {w direction} {
    variable views
    if {$direction ni {-1 1} || ![graphGuard $w $views($w,origin)]} {return}
    set value [workingLayout $w]
    if {![dict get $value panels inspector]} {return}
    dict set value sash [expr {max(0.1,min(0.9,[dict get $value sash]+0.05*$direction))}]
    graphCommit $w $value
}

proc ::GX::MathematicsPresentation::graphToggle {w key} {
    variable views
    if {![graphGuard $w $views($w,origin)]} {graphMenu $w; return}
    set value [workingLayout $w]
    dict set value panels $key $views($w,enabled,$key)
    graphCommit $w $value
}

proc ::GX::MathematicsPresentation::graphCommit {w value {reset 0}} {
    variable views
    if {![graphGuard $w $views($w,origin)]} {return 0}
    set views($w,saving) 1
    set failed [catch {
        if {$::GX::MathematicsExplorer::ui($w,doc_id) eq {}} {
            set saved [commit $value]
        } else {
            set saved [validate $value]
        }
    } reason]
    set views($w,saving) 0
    if {$failed} {
        set views($w,notice) "The graph layout was not saved: $reason"
        graphMenu $w
        return 0
    }
    if {$reset || $saved ne $views($w,value)} {set views($w,retain_unknown) 0}
    set views($w,notice) {}
    return [graphApply $w $saved]
}

proc ::GX::MathematicsPresentation::graphReset {w} {
    variable views
    if {![graphGuard $w $views($w,origin)]} {return}
    graphCommit $w [defaults] 1
}

proc ::GX::MathematicsPresentation::graphSection {widget enabled} {
    variable views
    if {![winfo exists $widget]} {return}
    if {!$enabled} {
        if {[winfo manager $widget] eq {pack}} {
            set views(pack,$widget) [pack info $widget]
            pack forget $widget
        }
        return
    }
    if {[winfo manager $widget] ne {} || ![info exists views(pack,$widget)]} {return}
    set next {}
    set following 0
    foreach sibling [winfo children [winfo parent $widget]] {
        if {$sibling eq $widget} {set following 1; continue}
        if {$following && [winfo manager $sibling] eq {pack}} {set next $sibling; break}
    }
    if {$next eq {}} {pack $widget {*}$views(pack,$widget)} else {
        pack $widget {*}$views(pack,$widget) -before $next
    }
}

proc ::GX::MathematicsPresentation::layoutStatus {w remember} {
    variable views
    if {![winfo exists $w.layout_changed] || ![info exists views($w,value)]} {return}
    if {$remember} {
        set views($w,saved_layout) $views($w,value)
        set views($w,saved_opaque) $views($w,retain_unknown)
    }
    set saved $views($w,saved_layout)
    set current $views($w,value)
    # Opposite split adjustments can leave a binary64 rounding difference.
    set moved [expr {abs([dict get $saved sash]-[dict get $current sash])>1e-12}]
    set changed [expr {$::GX::MathematicsExplorer::ui($w,doc_id) ne {} &&
        ($moved || [dict remove $saved sash] ne [dict remove $current sash] ||
         $views($w,saved_opaque) != $views($w,retain_unknown))}]
    if {$changed} {
        # Reserve the message row before the expanding pane takes the remaining height.
        pack $w.layout_changed -side bottom -fill x -before $w.pane
    } else {
        pack forget $w.layout_changed
    }
}

proc ::GX::MathematicsPresentation::graphApply {w value {restoring 0}} {
    variable views
    if {![winfo exists $w.pane] || (!$restoring && ![graphGuard $w])} {return 0}
    set previousFocus [focus]
    set views($w,value) $value
    layoutStatus $w $restoring
    pagesApply $w $value
    set algebra [expr {$views($w,displayed) eq {algebra}}]
    set inspector [expr {$algebra ? "$w.algebraInspector" : "$w.left"}]
    set panes [$w.pane panes]
    foreach widget [list $w.left $w.algebraInspector] {
        if {$widget in $panes && ($widget ne $inspector || ![dict get $value panels inspector])} {$w.pane forget $widget}
    }
    if {[dict get $value panels inspector] && $inspector ni $panes} {$w.pane insert 0 $inspector -weight 2}
    set panels [dict get $value panels]
    graphSection $w.status [expr {!$algebra && [dict get $panels history]}]
    set page $w.pages.algebra
    foreach {key widget} [list palette $page.command details $page.output formula $page.formula history $page.history \
            palette $w.pages.study.actions details $w.pages.study.report] {
        graphSection $widget [dict get $panels $key]
    }
    ::GX::MathematicsAlgebra::historyStrip $w
    dict for {key widgets} [graphSections $w] {
        foreach widget $widgets {graphSection $widget [dict get $panels $key]}
    }
    foreach key {inspector functions parameters domain formula palette details history} {
        set views($w,enabled,$key) [dict get $value panels $key]
    }
    graphScheduleSash $w
    if {$previousFocus ne {} && [winfo exists $previousFocus] &&
        [winfo toplevel $previousFocus] eq $w && ![winfo viewable $previousFocus]} {
        focus $w.pages
    }
    return 1
}

proc ::GX::MathematicsPresentation::graphScheduleSash {w} {
    variable views
    if {[info exists views($w,sash_pending)] && $views($w,sash_pending) ne {}} {return}
    set views($w,sash_pending) [after idle [list ::GX::MathematicsPresentation::graphSash $w]]
}

proc ::GX::MathematicsPresentation::graphSash {w} {
    variable views
    set views($w,sash_pending) {}
    if {![winfo exists $w.pane] || [llength [$w.pane panes]]!=2 || ![winfo ismapped $w.pane]} {return}
    set width [winfo width $w.pane]
    set desired [expr {round($width*[dict get $views($w,value) sash])}]
    # A small current window does not overwrite the user's stored fraction.
    set minimum [expr {min(240,$width/3)}]
    set maximum [expr {max($minimum,$width-min(320,$width/3))}]
    set desired [expr {max($minimum,min($maximum,$desired))}]
    if {[$w.pane sashpos 0]!=$desired} {$w.pane sashpos 0 $desired}
}

proc ::GX::MathematicsPresentation::graphSashPress {w x y} {
    variable views
    set views($w,drag) 0
    if {[$w.pane identify $x $y] eq {}} {return 1}
    if {![graphGuard $w]} {return 0}
    set views($w,drag) 1
    return 1
}

proc ::GX::MathematicsPresentation::graphSashRelease {w} {
    variable views
    if {![info exists views($w,drag)] || !$views($w,drag)} {return}
    set views($w,drag) 0
    if {[llength [$w.pane panes]]!=2 || ![graphGuard $w]} {return}
    set fraction [expr {double([$w.pane sashpos 0])/max(1,[winfo width $w.pane])}]
    set value [workingLayout $w]
    dict set value sash [expr {max(0.1,min(0.9,$fraction))}]
    graphCommit $w $value
}

proc ::GX::MathematicsPresentation::graphConfigurationChanged {w id} {
    variable field
    variable views
    if {$id ne $field || ![winfo exists $w] || $views($w,saving)} {return}
    if {$::GX::MathematicsExplorer::ui($w,doc_id) ne {}} {return}
    # External defaults have on_reopen semantics. Do not hide a live editor
    # from a synchronous Configuration notification or overwrite its text.
    set views($w,notice) {Mathematics layout defaults changed. Reopen this window to apply them, or choose a View command.}
}

proc ::GX::MathematicsPresentation::graphDestroyed {w actual} {
    variable views
    if {$actual ne $w} {return}
    bind GXMathPresentation:$w <FocusIn> {}
    foreach event [bind GXMathMenus:$w] {bind GXMathMenus:$w $event {}}
    if {[info exists views($w,subscription)]} {::GX::configurationUnsubscribe $views($w,subscription)}
    if {[info exists views($w,sash_pending)] && $views($w,sash_pending) ne {}} {
        after cancel $views($w,sash_pending)
    }
    foreach key [array names views] {
        if {[string first "$w," $key]==0 || [string first "pack,$w." $key]==0} {unset views($key)}
    }
}

proc ::GX::MathematicsPresentation::graphRebuilt {w} {
    variable views
    if {![info exists views($w,value)]} {return}
    graphEntryBindings $w $w.left
    graphApply $w $views($w,value)
}

proc ::GX::MathematicsPresentation::graphAttach {w} {
    variable views
    variable notice
    set value [workspaceLayout $w $::GX::MathematicsExplorer::ui($w,doc_receipt)]
    set views($w,origin) {}
    set views($w,saving) 0
    set views($w,sash_pending) {}
    bind GXMathPresentation:$w <FocusIn> [list ::GX::MathematicsPresentation::graphEntryFocus $w %W]
    graphEntryBindings $w $w.left
    graphEntryBindings $w $w.right
    studyAttach $w
    ttk::menubutton $w.top.view -text Settings -underline 0 -menu $w.top.view.menu
    menu $w.top.view.menu -tearoff 0 -postcommand [list ::GX::MathematicsPresentation::graphMenu $w]
    set menu $w.top.view.menu
    menu $menu.tabs -tearoff 0
    menu $menu.panels -tearoff 0
    $menu add cascade -label Tabs -menu $menu.tabs -underline 0
    $menu add cascade -label Panels -menu $menu.panels -underline 0
    pack $w.top.view -side left -before $w.top.workspace -padx 3
    foreach {page label} {graphs {Graphs tab} algebra {Algebra tab} study {Study tab}} {
        $menu.tabs add checkbutton -label $label \
            -variable ::GX::MathematicsPresentation::views($w,tab,$page) \
            -command [list ::GX::MathematicsPresentation::pageToggle $w $page]
    }
    foreach {key label} {inspector Inspector functions Functions parameters Parameters domain {Domain and Units}
            formula {Algebra formula canvas} palette {Operation palette} details {Results and details} history {Description and History}} {
        $menu.panels add checkbutton -label $label \
            -variable ::GX::MathematicsPresentation::views($w,enabled,$key) \
            -command [list ::GX::MathematicsPresentation::graphToggle $w $key]
    }
    $w.top.view.menu add separator
    $w.top.view.menu add command -label {More space for Inspector} -command [list ::GX::MathematicsPresentation::graphSplit $w 1]
    $w.top.view.menu add command -label {More space for Graph} -command [list ::GX::MathematicsPresentation::graphSplit $w -1]
    $w.top.view.menu add separator
    $w.top.view.menu add command -label {Restore default layout} -command [list ::GX::MathematicsPresentation::graphReset $w]
    # Handle posting before the standard class can transfer entry focus.
    foreach event {<ButtonPress-1> <space> <Return> <<Invoke>>} {
        bind $w.top.view $event "[list ::GX::MathematicsPresentation::graphPost $w]; break"
    }
    # Handle menu mnemonics before Entry class bindings consume Alt+letter.
    foreach {key button} {f file o operations p publish s view v view w workspace h gxHelp} {
        bind GXMathMenus:$w <Alt-KeyPress-$key> "[list ::GX::MathematicsPresentation::menuKey $w $button]; break"
    }
    bind $w <FocusIn> +[list ::GX::MathematicsPresentation::menuFocus $w %W]
    set focused [focus]
    if {$focused ne {}} {menuFocus $w $focused}
    bind $w <Tab> +[list ::GX::MathematicsPresentation::graphTraverse $w %W 0]
    bind $w <Shift-Tab> +[list ::GX::MathematicsPresentation::graphTraverse $w %W 1]
    ttk::label $w.layout_changed -text {Workspace layout changed. Choose File → Save model to keep it.} \
        -anchor w -wraplength 650 -padding {8 0}
    ttk::label $w.presentation_notice -textvariable ::GX::MathematicsPresentation::views($w,notice) -wraplength 900 -anchor w -padding {8 0}
    pack $w.presentation_notice -before $w.status -fill x
    bind $w.pane <Configure> +[list ::GX::MathematicsPresentation::graphScheduleSash $w]
    bind $w.pane <ButtonPress-1> [format {if {![%s]} {break}} [list ::GX::MathematicsPresentation::graphSashPress $w %x %y]]
    bind $w.pane <ButtonRelease-1> +[list ::GX::MathematicsPresentation::graphSashRelease $w]
    bind $w <Destroy> +[list ::GX::MathematicsPresentation::graphDestroyed $w %W]
    set views($w,subscription) [::GX::configurationSubscribe [list ::GX::MathematicsPresentation::graphConfigurationChanged $w]]
    graphApply $w $value 1
}
