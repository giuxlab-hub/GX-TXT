# SPDX-License-Identifier: GPL-3.0-or-later
# The article owns its editable source. The Function owner authenticates the notation.
namespace eval ::GX::TeXFormula {
    variable dialogs
    variable serial 0
}
proc ::GX::TeXFormula::articleForm {window form} {
    set module viewer.scientific_latex
    set instance [dict get $::GX::ViewerGui::instances $window]
    if {$form ne {project_section} || [dict get $instance module] ne $module ||
        [dict get $instance provider] ne {scientific_latex} || [dict get $instance mode] ne {runtime} ||
        ![info exists ::GX::ViewerDevelopment::windows] ||
        ![dict exists $::GX::ViewerDevelopment::windows $window runtime_module_root]} {return 0}
    set descriptor [::GX::moduleField $module descriptor {}]
    expr {$descriptor ne {} && [file dirname [file normalize $descriptor]] eq
        [dict get $::GX::ViewerDevelopment::windows $window runtime_module_root]}
}
proc ::GX::TeXFormula::anchor {window form} {
    if {![articleForm $window $form]} {error {Open the installed Scientific LaTeX Article Workspace to insert a formula}}
    set article [::GX::_viewerGuiTeXCurrent $window $form]
    set record [::GX::_viewerGuiTeXRecord $window $form]
    set text [dict get $record source_widget]
    if {[$text cget -state] ne {normal}} {error {The article source is read-only}}
    set range [$text tag ranges sel]
    if {![llength $range]} {set range [list [$text index insert] [$text index insert]]}
    ::GX::documentNativeEnsure
    set bytes [encoding convertto utf-8 [::GX::sourceSurfaceGet $text]]
    return [dict create article [::GX::_viewerGuiTeXStamp $article] session [dict get $record session_token] \
        widget $text widget_id [winfo id $text] range $range \
        source_size [string length $bytes] source_sha256 [::GX::NativeDocument::snapshotCache digest $bytes]]
}
proc ::GX::TeXFormula::choose {window form} {
    variable dialogs
    set d $window.texFormula
    if {[winfo exists $d]} {raise $d;focus $d.dataset;return}
    if {[catch {
        set target [anchor $window $form]
    } reason]} {::GX::_viewerGuiTeXSetText $window $form tex_status $reason;return}
    toplevel $d
    wm title $d {Insert Formula from Dataset}
    wm transient $d $window
    set dialogs($d) [dict create window $window form $form anchor $target]
    ttk::label $d.sourceLabel -text {Function Dataset}
    ttk::combobox $d.dataset -state readonly -exportselection 0 -width 38
    ttk::button $d.review -text {Review formula} -command [list ::GX::TeXFormula::review $d]
    ttk::label $d.modeLabel -text {Insert as}
    ttk::combobox $d.mode -state readonly -exportselection 0 -values {{Display math} {Inline math} {Aligned display} {Existing math fragment}}
    $d.mode current 0
    ttk::label $d.details -text {} -wraplength 590 -justify left
    text $d.preview -height 8 -width 56 -wrap char -font TkFixedFont -state disabled -exportselection 0 \
        -yscrollcommand [list $d.scroll set]
    ttk::scrollbar $d.scroll -command [list $d.preview yview]
    ttk::label $d.status -text {Review the source before inserting the formula.} -wraplength 590 -justify left
    ttk::frame $d.buttons
    ttk::button $d.buttons.insert -text {Insert formula} -state disabled -command [list ::GX::TeXFormula::checkInsert $d]
    ttk::button $d.buttons.cancel -text Cancel -command [list destroy $d]
    pack $d.buttons.cancel $d.buttons.insert -side right -padx 4
    grid $d.sourceLabel -row 0 -column 0 -sticky w -padx 6 -pady 4
    grid $d.dataset -row 0 -column 1 -sticky ew -padx 4
    grid $d.review -row 0 -column 2 -sticky e -padx 4
    grid $d.modeLabel -row 1 -column 0 -sticky w -padx 6
    grid $d.mode -row 1 -column 1 -columnspan 2 -sticky ew -padx 4
    grid $d.details -row 2 -column 0 -columnspan 3 -sticky ew -padx 6 -pady 4
    grid $d.preview -row 3 -column 0 -columnspan 2 -sticky nsew -padx 6
    grid $d.scroll -row 3 -column 2 -sticky ns
    grid $d.status -row 4 -column 0 -columnspan 3 -sticky ew -padx 6 -pady 5
    grid $d.buttons -row 5 -column 0 -columnspan 3 -sticky ew -padx 4 -pady 4
    grid columnconfigure $d 1 -weight 1
    grid rowconfigure $d 3 -weight 1
    # Reserve room for provenance and text after the asynchronous review arrives.
    set line [font metrics TkDefaultFont -linespace]
    set width [expr {min([winfo vrootwidth $window]-32, 77*[font measure TkDefaultFont 0])}]
    set height [expr {min([winfo vrootheight $window]-75, 25*$line)}]
    wm geometry $d ${width}x${height}
    bind $d.dataset <<ComboboxSelected>> [list ::GX::TeXFormula::reset $d]
    bind $d.mode <<ComboboxSelected>> [list ::GX::TeXFormula::show $d]
    bind $d <Escape> [list destroy $d]
    bind $d <Destroy> [list ::GX::TeXFormula::closed $d %W]
    try {
        dict set dialogs($d) catalog [::GX::datasetCatalogSubscribe [list ::GX::TeXFormula::catalogChanged $d]]
        catalogChanged $d
    } on error {reason options} {
        $d.review state disabled
        $d.status configure -text $reason
    }
    focus $d.dataset
}
proc ::GX::TeXFormula::catalogChanged {d args} {
    variable dialogs
    if {![info exists dialogs($d)]} return
    if {[dict get $dialogs($d) anchor session] ne [::GX::interactiveDocumentSessionToken]} {
        destroy $d
        return
    }
    set snapshot [::GX::datasetCatalogSnapshot [::GX::sessionInspectionCurrentSession]]
    if {![dict get $snapshot projection_ready]} {
        reset $d
        $d.review state disabled
        $d.status configure -text "Dataset catalog status: [dict get $snapshot projection_status]."
        return
    }
    set ids {}
    foreach row [dict get $snapshot datasets] {
        if {[dict get $row kind] eq {mathematical.function}} {lappend ids [dict get $row dataset_id]}
    }
    set ids [lsort -dictionary $ids]
    set previous [$d.dataset get]
    if {[$d.dataset cget -values] ne $ids} {$d.dataset configure -values $ids}
    if {![llength $ids]} {
        reset $d
        $d.dataset set {}
        $d.review state disabled
        $d.status configure -text {This Session contains no mathematical Function Datasets.}
    } else {
        $d.review state !disabled
        if {$previous ni $ids} {
            reset $d
            $d.dataset current 0
        }
    }
}
proc ::GX::TeXFormula::closed {d actual} {
    variable dialogs
    if {$d ne $actual || ![info exists dialogs($d)]} return
    set old $dialogs($d);unset dialogs($d)
    if {[dict exists $old catalog]} {::GX::datasetCatalogUnsubscribe [dict get $old catalog]}
    if {[dict exists $old revision_request]} {::GX::ScientificRead::cancel [dict get $old revision_request]}
    if {[dict exists $old token]} {::GX::FunctionGUIRead::retire [dict get $old token] {Article formula review closed}}
}
proc ::GX::TeXFormula::reset {d} {
    variable dialogs
    set old $dialogs($d)
    foreach key {request token notation revision_request} {dict unset dialogs($d) $key}
    if {[dict exists $old revision_request]} {::GX::ScientificRead::cancel [dict get $old revision_request]}
    if {[dict exists $old token]} {::GX::FunctionGUIRead::retire [dict get $old token] {Another formula was selected}}
    $d.mode state !disabled
    $d.buttons.insert state disabled
    ::GX::FunctionViewer::setText $d.preview {}
    $d.details configure -text {}
    $d.status configure -text {Review the selected Function Dataset.}
}
proc ::GX::TeXFormula::live {request} {
    variable dialogs
    lassign $request d sequence dataset
    expr {[info exists dialogs($d)] && [winfo exists $d.dataset] && [dict exists $dialogs($d) request] &&
        [dict get $dialogs($d) request] eq $request && [$d.dataset get] eq $dataset}
}
proc ::GX::TeXFormula::failed {request reason} {
    variable dialogs
    if {![live $request]} return
    set d [lindex $request 0]
    dict unset dialogs($d) notation
    $d.mode state !disabled
    $d.buttons.insert state disabled
    ::GX::FunctionViewer::setText $d.preview {}
    $d.status configure -text $reason
}
proc ::GX::TeXFormula::target {d} {
    variable dialogs
    set s $dialogs($d)
    set current [anchor [dict get $s window] [dict get $s form]]
    if {$current ne [dict get $s anchor]} {error {The article, its source or the insertion selection changed. Close this dialog and choose the insertion point again.}}
    return $current
}
proc ::GX::TeXFormula::review {d} {
    variable dialogs;variable serial
    reset $d
    set request [list $d [incr serial] [$d.dataset get]]
    dict set dialogs($d) request $request
    $d.status configure -text {Reading the canonical Function Dataset…}
    if {[catch {target $d;::GX::ScientificRead::_beginDatasetOpen [$d.dataset get] $request} reason]} {failed $request $reason}
}
proc ::GX::TeXFormula::bindRead {request token revision} {
    variable dialogs
    if {![live $request]} {error {The formula selection has changed}}
    set d [lindex $request 0]
    target $d
    ::GX::FunctionGUIRead::bind $token $d $revision
    dict set dialogs($d) token $token
    after 0 [list ::GX::TeXFormula::start $request $token $revision]
}
proc ::GX::TeXFormula::start {request token revision} {
    if {![live $request]} return
    if {[catch {::GX::FunctionGUIRead::start $token [lindex $request 0] $revision [list ::GX::TeXFormula::readDone $request]} reason]} {
        failed $request $reason
        ::GX::FunctionGUIRead::retire $token $reason
    }
}
proc ::GX::TeXFormula::checkCurrent {request token} {
    expr {[live $request] && ![catch {::GX::FunctionGUIRead::current $token}]}
}
proc ::GX::TeXFormula::readDone {request token response} {
    if {![dict get $response ok]} {failed $request [dict get $response error];return}
    if {![live $request]} {::GX::FunctionGUIRead::finishPresentation $token;return}
    verifyRevision $request $token $response
}
proc ::GX::TeXFormula::verifyRevision {request token response} {
    variable dialogs
    set d [lindex $request 0]
    if {[catch {
        set entry [::GX::FunctionGUIRead::current $token]
        set rid [::GX::ScientificRead::request revision [dict get $entry context session] [list [dict get $entry id]] \
            [list ::GX::TeXFormula::checkCurrent $request $token] [list ::GX::TeXFormula::verified $request $token $response]]
        dict set dialogs($d) revision_request $rid
    } reason]} {
        failed $request $reason
        ::GX::FunctionGUIRead::finishPresentation $token
    }
}
proc ::GX::TeXFormula::verified {request token response rid revision} {
    variable dialogs
    if {![live $request]} {::GX::FunctionGUIRead::finishPresentation $token;return}
    set d [lindex $request 0]
    dict unset dialogs($d) revision_request
    try {
        set entry [::GX::FunctionGUIRead::current $token]
        if {![dict get $revision ok] || [dict get $revision result] ne [dict get $entry revision]} {
            error {The reviewed Function Dataset revision changed. Review its current definition.}
        }
        set anchor [target $d]
        if {[lindex $response 0] eq {insert}} {
            set text [dict get $anchor widget]
            lassign [dict get $anchor range] first last
            lassign $response action mode value
            if {[$d.mode get] ne $mode || [fragment $d] ne $value} {error {The requested formula layout changed. Review it again.}}
            set removed [encoding convertto utf-8 [$text get $first $last]]
            set size [expr {[dict get $anchor source_size] - [string length $removed] + [string length [encoding convertto utf-8 $value]]}]
            if {$size > [dict get [::GX::interactiveDocumentTeXApiInfo] source_bytes_max]} {error {The formula would exceed the TeX source size limit}}
            set previous [$text cget -autoseparators]
            $text configure -autoseparators 0
            $text edit separator
            try {$text replace $first $last $value} finally {$text edit separator;$text configure -autoseparators $previous}
            $text mark set insert "$first + [string length $value] chars"
            $text see insert
            destroy $d
            focus $text
        } else {
            set proof [dict get $response function_read_result]
            lassign [::GX::FunctionViewer::admittedArtifact $token [dict get $response job_id] $proof] bytes typed source
            dict set dialogs($d) notation [dict get $source notation]
            set id [dict get $entry id]
            set packages [join [dict get $source notation latex packages] {, }]
            set header [format "Dataset %s · %s\nRevision SHA-256  %s\nDefinition SHA-256  %s\nRequired packages  %s" $id \
                [dict get $proof provider_id] [dict get $entry owner revision_sha256] [dict get $proof source_definition_sha256] $packages]
            append header "\n" [dict get $source notation qualification]
            $d.details configure -text $header
            show $d
        }
    } on error {message options} {failed $request $message} finally {::GX::FunctionGUIRead::finishPresentation $token}
}
proc ::GX::TeXFormula::fragment {d} {
    variable dialogs
    set math [dict get $dialogs($d) notation latex display]
    switch -exact -- [$d.mode get] {
        {Display math} {return [format {\[%s\]} $math]}
        {Inline math} {return [format {\(%s\)} $math]}
        {Aligned display} {return [format {\[\begin{aligned}&%s\end{aligned}\]} $math]}
        {Existing math fragment} {return $math}
        default {error {Select a supported math context}}
    }
}
proc ::GX::TeXFormula::show {d} {
    variable dialogs
    if {![dict exists $dialogs($d) notation]} return
    ::GX::FunctionViewer::setText $d.preview [fragment $d]
    $d.status configure -text {The preview includes the complete qualified definition. Add any required packages to the article preamble before building.}
    if {![dict exists $dialogs($d) revision_request]} {$d.buttons.insert state !disabled}
}
proc ::GX::TeXFormula::checkInsert {d} {
    variable dialogs
    if {![dict exists $dialogs($d) notation] || [dict exists $dialogs($d) revision_request]} return
    $d.buttons.insert state disabled
    $d.status configure -text {Verifying the current source revision…}
    set intent [list insert [$d.mode get] [fragment $d]]
    $d.mode state disabled
    verifyRevision [dict get $dialogs($d) request] [dict get $dialogs($d) token] $intent
}
