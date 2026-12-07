# SPDX-License-Identifier: GPL-3.0-or-later
# Workspace owns persistence. CORE Scientific Recipe owns the ordered patches,
# branch and cursor. Native Function carriers stay in the notebook only once.
namespace eval ::GX::MathematicsAlgebra {
    variable historyOwner viewer.mathematics_explorer
}

proc ::GX::MathematicsAlgebra::encodeHistory {record} {
    return [::GX::nativeWorkspaceHistoryEncode $record [list ::GX::nativeWorkspaceEncode {record {count int result text}}]]
}

proc ::GX::MathematicsAlgebra::activeResultCount {page} {
    set record [dict get $page history]
    if {$record eq {}} {return [llength [dict get $page steps]]}
    return [expr {[dict get $record base count] + [dict get $record cursor]}]
}

proc ::GX::MathematicsAlgebra::activeResults {page} {
    return [lrange [dict get $page steps] 0 [expr {[activeResultCount $page]-1}]]
}

proc ::GX::MathematicsAlgebra::operationOperandCount {provider operation} {
    # Match the public Algebra request roles. Earlier operations use ordered
    # left and right operands. Lexical substitution uses source and replacement.
    switch -- $operation {
        gxtxt.piecewise.scale.v1 {
            if {$provider ne {function.piecewise_real_v1}} {error {Invalid piecewise Scale History provider.}}
            return 1
        }
        gxtxt.finite-family.scale.v1 - gxtxt.finite-family.reindex.v1 {
            if {$provider ne {function.finite_sum_v1}} {error {Invalid finite Algebra History provider.}}
            return 1
        }
        gxtxt.ast.rename-symbol.v1 - gxtxt.ast.substitute-coordinate.v1 {
            if {$provider ni {function.scalar_real_ast_v1 function.finite_sum_v1}} {
                error {Invalid lexical Algebra History provider.}
            }
            if {$operation eq {gxtxt.ast.rename-symbol.v1}} {return 1}
        }
    }
    return 2
}

proc ::GX::MathematicsAlgebra::validateHistory {record} {
    variable historyOwner
    if {[lsort [dict keys $record]] ne {base cursor format plugin_versions required_apis retention sources steps workbench_id} ||
        [dict get $record workbench_id] ne $historyOwner || [dict get $record format] ne {gxtxt.scientific_recipe.v1} ||
        [dict get $record retention] ne {complete} || [dict get $record required_apis] ne {SCIENTIFIC_RECIPE_API_v1} ||
        [dict get $record plugin_versions] ne {} || [dict get $record sources] ne {}} {error {Invalid Algebra History header.}}
    set base [dict get $record base]
    if {[dict keys $base] ne {count} || ![string is integer -strict [dict get $base count]] || [dict get $base count]<0} {
        error {Invalid Algebra History base.}
    }
    set count [dict get $base count]
    set digest {^[0-9a-f]{64}$}
    set last {}
    foreach step [dict get $record steps] {
        set patch [dict get $step patch]
        set params [dict get $step parameters]
        if {[dict exists $patch result]} {set last [dict get $patch result]}

        if {[lsort [dict keys $step]] ne {api_id api_version description operation parameters patch result_ids targets timestamp working_unit} ||
            [dict get $step api_id] ne {SCIENTIFIC_RECIPE_API_v1} || [dict get $step api_version] ne {1} ||
            [lsort [dict keys $patch]] ni {{count result} count} || [dict get $patch count] ne [incr count] ||
            ![regexp $digest $last] || [dict get $step result_ids] ne [list $last] ||
            [lsort [dict keys $params]] ne {provider version} ||
            [dict get $params provider] eq {} || [dict get $params version] eq {} ||
            [dict get $step operation] eq {} || ![regexp $digest [dict get $step working_unit]] ||
            ![string is entier -strict [dict get $step timestamp]]} {error {Invalid scientific Algebra History step.}}
        set targets [dict get $step targets]
        if {[llength $targets] != [operationOperandCount [dict get $params provider] [dict get $step operation]]} {
            error {Invalid scientific Algebra History operand count.}
        }
        foreach id $targets {::GX::datasetPublicationV2ValidateId dataset $id}
    }
    return 1
}

proc ::GX::MathematicsAlgebra::captureHistory {w} {
    variable pages
    variable historyOwner
    set record [dict get $pages($w) history]
    if {$record eq {}} {
        return [::GX::scientificHistoryCreate $historyOwner [dict create count [llength [dict get $pages($w) steps]]]]
    }
    return $record
}

proc ::GX::MathematicsAlgebra::historyProjection {context record} {
    # Return the retained result identity. Calculation and publication require
    # their own explicit managed operations and canonical input admission.
    return [::GX::scientificHistoryState $record]
}

::GX::scientificRecipeHostRegister $::GX::MathematicsAlgebra::historyOwner [dict create \
    capture ::GX::MathematicsAlgebra::captureHistory validate ::GX::MathematicsAlgebra::validateHistory \
    replay ::GX::MathematicsAlgebra::historyProjection]

proc ::GX::MathematicsAlgebra::checkHistoryEntries {record entries selected} {
    variable historyOwner
    ::GX::scientificHistoryValidate $historyOwner $record
    set results {}
    foreach row $entries {
        if {[dict get $row slot] eq {result}} {lappend results $row}
    }
    set index [dict get $record base count]
    if {$index+[llength [dict get $record steps]]!=[llength $results] ||
        $selected >= [llength $entries]-[llength [dict get $record steps]]+[dict get $record cursor]} {
        error {Saved Algebra History and notebook positions differ.}
    }
    foreach step [dict get $record steps] {
        set row [lindex $results $index]
        incr index
        if {[dict get $step result_ids] ne [list [dict get $row carrier_sha256]] ||
            [dict get $step targets] ne [dict get $row datasets] ||
            [dict get $step parameters provider] ne [dict get $row provider] ||
            [dict get $step parameters version] ne [dict get $row version] ||
            [dict get $step working_unit] ne [dict get $row unit] ||
            [dict get $step operation] ne [dict get $row operation]} {
            error {Saved Algebra History differs from its scientific result.}
        }
    }
}

proc ::GX::MathematicsAlgebra::historyTicket {w} {
    variable pages
    set scope [publicationContext $w]
    set receipt $::GX::MathematicsExplorer::ui($w,doc_receipt)
    if {$receipt ne {}} {
        set current [::GX::nativeWorkspaceMetadata [dict get $receipt id]]
        foreach field {generation revision} {
            if {[dict get $receipt $field] ne [dict get $current $field]} {error {The Algebra Workspace changed. Reopen it before continuing.}}
        }
        lappend scope [dict get $receipt revision]
    }
    return [list $scope [dict get $pages($w) generation] [dict get $pages($w) history] [dict get $pages($w) operands]]
}

proc ::GX::MathematicsAlgebra::historyBusy {w} {
    variable pages
    variable closing
    return [expr {![info exists pages($w)] || $closing || $::GX::FunctionGUIRead::closePending ||
        [reviewHeld $w] || [dict get $pages($w) pending] ne {} ||
        [dict exists $pages($w) restore] || [dict exists $pages($w) publication] ||
        [dict exists $pages($w) branchReview]}]
}

proc ::GX::MathematicsAlgebra::prepareHistoryApply {w} {
    variable pages
    if {[historyBusy $w]} {return {}}
    set ticket [historyTicket $w]
    if {[activeResultCount $pages($w)] < [llength [dict get $pages($w) steps]]} {
        dict set pages($w) branchReview 1
        try {
            set decision [tk_messageBox -parent $w -type okcancel -default cancel -icon warning \
                -title {Branch Algebra History} -message {A successful calculation here will replace the later Algebra steps. Continue?}]
        } finally {
            if {[info exists pages($w)]} {dict unset pages($w) branchReview}
        }
        if {$decision ne {ok} || [historyBusy $w] || [historyTicket $w] ne $ticket} {return {}}
    }
    return $ticket
}

proc ::GX::MathematicsAlgebra::commitResult {w proof carrier ticket} {
    variable pages
    variable historyOwner
    if {$ticket ne [historyTicket $w] || [reviewHeld $w]} {error {The Algebra Workspace changed during calculation.}}
    set record [captureHistory $w]
    set cursor [dict get $record cursor]
    if {$cursor < [llength [dict get $record steps]]} {
        set record [::GX::scientificHistoryBranch $historyOwner $record $cursor]
    }
    set before [::GX::scientificHistoryState $record]
    set index [dict get $before count]
    set row [notebookEntry result $proof]
    validateNotebookOperands $row
    set hash [dict get $row carrier_sha256]
    set next [dict create count [expr {$index+1}] result $hash]
    set semantic [dict create api_id SCIENTIFIC_RECIPE_API_v1 api_version 1 operation [dict get $row operation] \
        parameters [dict create provider [dict get $row provider] version [dict get $row version]] \
        targets [dict get $row datasets] result_ids [list $hash] working_unit [dict get $row unit] \
        description [dict get $row operation] timestamp [clock seconds]]
    set record [::GX::scientificRecipeAppend $record $before $next $semantic]
    dict set record cursor [llength [dict get $record steps]]
    ::GX::scientificHistoryValidate $historyOwner $record
    dict set proof notebook_position [list result $index]
    set page $pages($w)
    # A new branch may calculate the exact same Function at the same position.
    # Its presentation belongs to the new occurrence.
    if {$index < [llength [dict get $page steps]]} {
        dict for {position saved} [dict get $page views] {
            lassign $position slot ordinal
            if {$slot eq {result} && $ordinal >= $index} {dict unset page views $position}
        }
    }
    dict set page steps [lreplace [dict get $page steps] $index end $proof]
    dict set page carriers $hash $carrier
    dict set page history $record
    set pages($w) $page
    return $proof
}

proc ::GX::MathematicsAlgebra::navigateHistory {w delta} {
    variable pages
    variable historyOwner
    if {[historyBusy $w]} return
    set page $pages($w)
    set record [dict get $page history]
    if {$record eq {}} return
    set cursor [expr {[dict get $record cursor]+$delta}]
    if {$cursor<0 || $cursor>[llength [dict get $record steps]]} return
    if {[catch {
        historyTicket $w
        set record [::GX::scientificHistoryNavigate $historyOwner $record $cursor]
        set active [dict get [::GX::scientificHistoryState $record] count]
        set proof [lindex [dict get $page steps] [expr {$active-1}]]
        if {$active==0} {
            set proof {}
            foreach slot {left right} {
                if {[dict exists $page operands $slot]} {set proof [dict get $page operands $slot];break}
            }
        }
        if {[winfo exists $w.publishAlgebra]} {destroy $w.publishAlgebra}
        dict set pages($w) history $record
        if {$proof ne {}} {
            show $w $proof
        } else {
            rememberCanvas $w
            retireLayout $w
            dict set pages($w) shown {}
            dict unset pages($w) rendered
            ::GX::MathematicalCanvas::clear $w.pages.algebra.formula.canvas
            ::GX::FunctionViewer::setText $w.algebraInspector.details {No active Algebra result.}
            controls $w
            $w.pages.algebra.status configure -text {No active Algebra result.}
        }
    } message]} {$w.pages.algebra.status configure -text $message}
}

proc ::GX::MathematicsAlgebra::historyMenu {w} {
    set menu $w.top.workspace.menu
    $menu add separator
    $menu add command -label {Cancel Algebra request} -state disabled \
        -command [list ::GX::MathematicsAlgebra::cancel $w]
    $menu add command -label {Undo Algebra operation} -accelerator Ctrl+Z -state disabled \
        -command [list ::GX::MathematicsAlgebra::navigateHistory $w -1]
    $menu add command -label {Redo Algebra operation} -accelerator Ctrl+Y -state disabled \
        -command [list ::GX::MathematicsAlgebra::navigateHistory $w 1]
    historyControls $w
}

proc ::GX::MathematicsAlgebra::historyStrip {w} {
    variable pages
    set strip $w.pages.algebra.history
    if {![info exists pages($w)] || ![winfo exists $strip]} {return}
    set page $pages($w)
    set results [dict get $page steps]
    set count [llength $results]
    set active [activeResultCount $page]
    if {$count} {
        $strip.summary configure -text "Algebra History — $active of $count operations applied"
    } else {
        $strip.summary configure -text {Algebra History — no operations yet}
    }
    if {[winfo manager $strip] ne {pack}} {return}
    set expanded [expr {$count && [winfo manager $w.pages.algebra.formula] eq {}}]
    if {!$expanded} {
        pack forget $strip.steps $strip.scroll
        pack configure $strip -fill x -expand 0
        return
    }
    set labels {}
    dict for {slot operand} [dict get $page operands] {
        foreach operation [dict get $operand operations] {
            dict set labels [dict get $operand provider_id] [dict get $operation operation_id] [dict get $operation label]
        }
    }
    set lines {}
    set index 0
    foreach proof $results {
        incr index
        set provider [dict get $proof operation provider_id]
        set id [dict get $proof operation operation_id]
        set label [expr {[dict exists $labels $provider $id] ? [dict get $labels $provider $id] : $id}]
        set line "$index. $label"
        if {$index>$active} {append line { (undone)}}
        lappend lines $line
    }
    set content [join $lines "\n"]
    if {[$strip.steps get 1.0 end-1c] ne $content} {
        ::GX::FunctionViewer::setText $strip.steps $content
    }
    pack $strip.scroll -side right -fill y
    pack $strip.steps -fill both -expand 1
    pack configure $strip -fill both -expand 1
}

proc ::GX::MathematicsAlgebra::historyControls {w} {
    variable pages
    set menu $w.top.workspace.menu
    if {![winfo exists $menu] || [catch {$menu index {Undo Algebra operation}}]} return
    set cancel $w.pages.algebra.command.cancel
    if {[winfo exists $cancel]} {$menu entryconfigure {Cancel Algebra request} -state [$cancel cget -state]}
    set cursor 0
    set count 0
    if {[info exists pages($w)] && ![historyBusy $w] && [dict get $pages($w) history] ne {}} {
        set record [dict get $pages($w) history]
        set cursor [dict get $record cursor]
        set count [llength [dict get $record steps]]
    }
    $menu entryconfigure {Undo Algebra operation} -state [expr {$cursor>0 ? {normal} : {disabled}}]
    $menu entryconfigure {Redo Algebra operation} -state [expr {$cursor<$count ? {normal} : {disabled}}]
}

proc ::GX::MathematicsAlgebra::historyKey {w widget delta} {
    if {[$w.pages select] eq "$w.pages.algebra" && [string match "$w.pages.algebra.*" $widget] &&
        [winfo class $widget] ni {Entry TEntry Text}} {
        navigateHistory $w $delta
        return -code break
    }
}
