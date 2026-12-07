# SPDX-License-Identifier: GPL-3.0-or-later
# GUI delivery of a complete, provider-authenticated mathematical fragment.
namespace eval ::GX::FunctionSnippet {
    variable pending
    variable serial 0
    variable copyOwner {}
}
proc ::GX::FunctionSnippet::mount {viewer} {
    set tools $viewer.pages.formula.canvas.tools
    $tools.latex configure -command [list ::GX::FunctionSnippet::fromViewer $viewer copy]
    ttk::button $tools.export -text {Export LaTeX snippet…} -state disabled \
        -command [list ::GX::FunctionSnippet::fromViewer $viewer export]
    pack $tools.export -in $tools.clipboard -side left -padx 2
}
proc ::GX::FunctionSnippet::available {viewer enabled} {
    if {!$enabled} {::GX::MathematicalCanvas::retireLatex $viewer.pages.formula.canvas}
    set flag [expr {$enabled ? {!disabled} : {disabled}}]
    foreach button {pages.formula.canvas.tools.latex pages.formula.canvas.tools.export pages.latex.copy pages.latex.actions.export} {
        if {[winfo exists $viewer.$button]} {$viewer.$button state $flag}
    }
}
proc ::GX::FunctionSnippet::menu {menu dataset active} {
    set enabled [expr {![catch {::GX::viewerProviderEnabled viewer.mathematics_explorer mathematical_function} ok] && $ok}]
    set state [expr {$enabled ? {normal} : {disabled}}]
    $menu add command -label {Open Formula Preview} -state $state \
        -command [list ::GX::datasetPageAction FunctionSnippet::openPreview $dataset $active]
    foreach {action label} {copy {Copy LaTeX} export {Export LaTeX snippet…}} {
        $menu add command -label $label -state $state -command [list ::GX::datasetPageAction FunctionSnippet::fromBrowser $dataset $active $action]
    }
}
proc ::GX::FunctionSnippet::checkRow {dataset active} {
    set tree .top.nb.channels.browser.tree
    if {($active && $::GX::variableDatasetChoice ne [::GX::datasetInspectionImportedChoice $dataset]) ||
        (!$active && [$tree selection] ne [list [::GX::datasetBrowserNode dataset $dataset]])} {
        error {The requested Function Dataset changed}
    }
}
proc ::GX::FunctionSnippet::openPreview {dataset active} {
    checkRow $dataset $active
    ::GX::ScientificRead::_beginPresentation $dataset formula_preview $active
}
proc ::GX::FunctionSnippet::progress {parent dataset action origin} {
    variable serial
    variable pending
    variable copyOwner
    if {$action ni {copy export}} {error {Unknown LaTeX snippet action}}
    if {$parent ne {.}} {
        foreach key [array names pending] {
            if {[dict get $pending($key) parent] eq $parent && [winfo exists $key]} {raise $key;return {}}
        }
    }
    set prefix [expr {$parent eq {.} ? {} : $parent}]
    set w $prefix.functionSnippet[incr serial]
    toplevel $w
    wm transient $w $parent
    wm title $w [expr {$action eq {copy} ? {Copy LaTeX} : {Export LaTeX snippet}}]
    ttk::label $w.source -text $dataset -font TkHeadingFont
    ttk::label $w.status -text {Checking the current Function Dataset…} -wraplength 440 -justify left
    ttk::button $w.cancel -text Cancel -command [list destroy $w]
    pack $w.source $w.status -anchor w -padx 10 -pady 4
    pack $w.cancel -anchor e -padx 10 -pady 6
    set pending($w) [dict create parent $parent id $dataset action $action origin $origin session [::GX::interactiveDocumentSessionToken]]
    if {$action eq {copy}} {set copyOwner $w}
    bind $w <Escape> [list destroy $w]
    bind $w <Destroy> [list ::GX::FunctionSnippet::close $w %W]
    return $w
}
proc ::GX::FunctionSnippet::check {w} {
    variable pending
    variable copyOwner
    if {![info exists pending($w)] || ![winfo exists $w]} {error {The snippet request has closed}}
    set entry $pending($w)
    if {[dict get $entry session] ne [::GX::interactiveDocumentSessionToken]} {error {The source Session changed}}
    if {[dict get $entry action] eq {copy} && $copyOwner ne $w} {error {A newer clipboard request superseded this one}}
    lassign [dict get $entry origin] origin widget identity
    set id [dict get $entry id]
    if {$origin eq {viewer}} {
        if {![winfo exists $widget] || [winfo id $widget] ne $identity ||
            ![dict exists $::GX::FunctionViewer::windows $widget phase] ||
            [dict get $::GX::FunctionViewer::windows $widget phase] ne {ready}} {error {The original Formula Preview is no longer current}}
    } elseif {$origin eq {active}} {
        if {$::GX::variableDatasetChoice ne [::GX::datasetInspectionImportedChoice $id]} {error {The active Dataset changed}}
    } elseif {![winfo exists $widget] || [winfo id $widget] ne $identity ||
        [$widget selection] ne [list [::GX::datasetBrowserNode dataset $id]]} {error {The selected Browser row changed}}
    if {[dict exists $entry token]} {::GX::FunctionGUIRead::current [dict get $entry token]}
    return $entry
}
proc ::GX::FunctionSnippet::close {w actual} {
    variable pending
    if {$actual ne $w || ![info exists pending($w)]} return
    set entry $pending($w)
    unset pending($w)
    if {[dict exists $entry opening]} {::GX::ScientificRead::cancelSnippetOpen [dict get $entry opening] $w}
    if {[dict exists $entry read]} {::GX::ScientificRead::cancel [dict get $entry read]}
    if {[dict exists $entry token] && [lindex [dict get $entry origin] 0] ne {viewer}} {
        set token [dict get $entry token]
        ::GX::FunctionGUIRead::retire $token {Snippet review closed}
        ::GX::FunctionGUIRead::finishPresentation $token
    }
}
proc ::GX::FunctionSnippet::failed {w reason} {
    variable pending
    if {![info exists pending($w)] || ![winfo exists $w.status]} return
    $w.status configure -text $reason
    $w.cancel configure -text Close
    if {[dict exists $pending($w) token] && [lindex [dict get $pending($w) origin] 0] ne {viewer}} {
        ::GX::FunctionGUIRead::finishPresentation [dict get $pending($w) token]
    }
}
proc ::GX::FunctionSnippet::fromBrowser {id active action} {
    variable pending
    if {![::GX::viewerProviderEnabled viewer.mathematics_explorer mathematical_function]} {error {Enable the Mathematical Function Viewer to read its notation}}
    if {[::GX::datasetField $id contract {}] ne {mathematical.function}} {error {Select a mathematical Function Dataset}}
    set tree .top.nb.channels.browser.tree
    set origin [expr {$active ? [list active] : [list row $tree [winfo id $tree]]}]
    set w [progress . $id $action $origin]
    if {$w eq {}} return
    if {[catch {
        check $w
        set task [::GX::ScientificRead::_beginPresentation $id snippet $w]
        if {[info exists pending($w)]} {dict set pending($w) opening $task}
    } reason]} {failed $w $reason}
}
proc ::GX::FunctionSnippet::bindRead {w token revision} {
    variable pending
    check $w
    ::GX::FunctionGUIRead::bind $token $w $revision
    dict set pending($w) token $token
    after 0 [list ::GX::FunctionSnippet::start $w $token $revision]
}
proc ::GX::FunctionSnippet::start {w token revision} {
    if {![winfo exists $w]} return
    if {[catch {
        check $w
        ::GX::FunctionGUIRead::start $token $w $revision [list ::GX::FunctionSnippet::received $w]
    } reason]} {
        failed $w $reason
        ::GX::FunctionGUIRead::retire $token $reason
    }
}
proc ::GX::FunctionSnippet::received {w token response} {
    if {![dict get $response ok]} {failed $w [dict get $response error];return}
    prepare $w $token [dict get $response job_id] [dict get $response function_read_result]
}
proc ::GX::FunctionSnippet::fromViewer {viewer action} {
    set state [dict get $::GX::FunctionViewer::windows $viewer]
    if {[dict get $state phase] ne {ready}} return
    set token [dict get $state token]
    if {[catch {::GX::FunctionGUIRead::current $token} current]} {
        ::GX::FunctionGUIRead::retire $token $current
        return
    }
    set w [progress $viewer [dict get $current id] $action [list viewer $viewer [winfo id $viewer]]]
    if {$w eq {}} return
    prepare $w $token [dict get $state job] [dict get $state proof]
}
proc ::GX::FunctionSnippet::prepare {w token job proof} {
    variable pending
    if {![info exists pending($w)]} {return}
    try {
        dict set pending($w) token $token
        set entry [check $w]
        if {[dict get $entry action] eq {export}} {
            set path [::GX::workspaceSaveFile export_dir -parent $w -title {Export LaTeX snippet} -defaultextension .tex \
                -initialfile "[dict get $entry id].tex" -filetypes {{{LaTeX snippet} {.tex}}} -confirmoverwrite 0]
            if {$path eq {}} {destroy $w;return}
            check $w
            set path [file normalize $path]
            set session [file normalize [::GX::sessionInspectionCurrentSession]]
            if {$path eq $session || [string first $session/ $path]==0} {error {Choose a destination outside the scientific Session}}
            set prior [::GX::_filePublicationIdentity $path]
            if {$prior ne {} && [tk_messageBox -parent $w -icon question -type yesno -default no \
                -title {Replace LaTeX snippet} -message "Replace the existing file?\n$path"] ne {yes}} {destroy $w;return}
            check $w
            dict set pending($w) destination [list $path $prior]
        }
        set item [::GX::FunctionGUIRead::current $token]
        set read [::GX::ScientificRead::request revision [dict get $item context session] [list [dict get $item id]] \
            [list ::GX::FunctionSnippet::isCurrent $w] [list ::GX::FunctionSnippet::publish $w $token $job $proof]]
        dict set pending($w) read $read
    } on error {reason options} {failed $w $reason}
}
proc ::GX::FunctionSnippet::isCurrent {w} {expr {![catch {check $w}]}}
proc ::GX::FunctionSnippet::publish {w token job proof read result} {
    variable pending
    if {![info exists pending($w)] || ![dict exists $pending($w) read] || [dict get $pending($w) read] ne $read} return
    dict unset pending($w) read
    try {
        set entry [check $w]
        if {![dict get $result ok] || [dict get $result result] ne [dict get $proof dataset_revision]} {
            error {The original Dataset revision could not be verified. Reopen the current Function.}
        }
        lassign [::GX::FunctionViewer::admittedArtifact $token $job $proof] carrier typed source
        set latex [dict get $source notation latex display]
        set bytes [encoding convertto utf-8 $latex]
        if {$latex eq {} || [string length $bytes]>262144} {error {The complete LaTeX fragment exceeds the supported notation profile or is empty}}
        check $w
        if {[dict get $entry action] eq {copy}} {
            clipboard clear -displayof .
            clipboard append -displayof . -- $latex
            set status {Copied LaTeX}
        } else {
            lassign [dict get $entry destination] path prior
            set artifact [dict create id snippet destination $path expected_sha256 [::GX::NativeDocument::snapshotCache digest $bytes] \
                writer [list ::GX::FunctionSnippet::write $path $prior $bytes]]
            ::GX::filePublicationPublishBundle [list $artifact] [expr {$prior eq {} ? {create_only} : {replace}}]
            set status "Exported LaTeX to $path"
        }
        set packages [join [dict get $source notation latex packages] {, }]
        set message "$status · [dict get $entry id] · LaTeX packages: $packages"
        if {[lindex [dict get $entry origin] 0] eq {viewer}} {
            set viewer [lindex [dict get $entry origin] 1]
            $viewer.header.status configure -text $message
        }
        ::GX::setStatus $message 100
        destroy $w
    } on error {reason options} {failed $w $reason}
}
proc ::GX::FunctionSnippet::write {path approved bytes channel context} {
    if {[::GX::_filePublicationIdentity $path] ne $approved} {error {The export destination changed after selection}}
    puts -nonewline $channel $bytes
}
