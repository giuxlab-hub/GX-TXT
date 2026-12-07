# SPDX-License-Identifier: GPL-3.0-or-later
# Native Dataset Browser adapter; archive and transaction ownership stay in CORE.
namespace eval ::GX::NamespaceGui {variable state;variable decisions}
proc ::GX::NamespaceGui::start {operation arguments callback} {
    variable state
    if {[info exists state(request)]} {error {A Namespace transfer is already running}}
    set session [::GX::sessionInspectionCurrentSession]
    if {![info exists state(token)] || $session ne $state(session) || [::GX::interactiveDocumentSessionToken] ne $state(token)} {error {Session changed; reopen Namespace ZIP.}}
    file lstat $session identity
    if {$identity(type) ne {directory}} {error {Session is unavailable}}
    set token [::GX::interactiveDocumentSessionToken]
    set payload [dict merge [dict create schema gxtxt.namespace_gui.v1 operation $operation session $session identity [list $identity(dev) $identity(ino)]] $arguments]
    if {[string bytelength $payload]>1048576} {error {Namespace request is too large}}
    set command [list {*}[auto_execok tclsh] [file join $::GX::scriptDir app gui portable_namespace_worker.tcl] $::GX::scriptDir]
    set state(request) [::GX::_scriptJobAsyncTracked $command $payload [list ::GX::NamespaceGui::finished $operation $callback $session $token] \
        [dict create timeout_ms 1800000 max_bytes 8388608 separate_stderr 1 label {Namespace ZIP}]]
    if {$operation eq {import} && [winfo exists .gxNamespaceZip]} {grab set .gxNamespaceZip}
    set progress [expr {$operation eq {import}?{Import in progress… Other application controls are unavailable until it completes.}:{Working…}}]
    if {[winfo exists .gxNamespaceZip]} {.gxNamespaceZip.status configure -text $progress;foreach b {next cancel} {if {[winfo exists .gxNamespaceZip.actions.$b]} {.gxNamespaceZip.actions.$b state disabled}}}
}
proc ::GX::NamespaceGui::finished {operation callback session token response} {
    variable state
    unset -nocomplain state(request)
    if {$operation eq {import} && [winfo exists .gxNamespaceZip] && [grab current .gxNamespaceZip] eq {.gxNamespaceZip}} {grab release .gxNamespaceZip}
    set current [expr {$::GX::currentSession eq $session && [::GX::interactiveDocumentSessionToken] eq $token}]
    if {!$current} {
        set note {The Session changed while the Namespace operation was running. Check the original Session and destination before retrying.}
        if {[winfo exists .gxNamespaceZip]} {destroy .gxNamespaceZip}
        tk_messageBox -parent . -icon warning -title {Namespace ZIP} -message $note
        return
    }
    if {[winfo exists .gxNamespaceZip]} {foreach b {next cancel} {if {[winfo exists .gxNamespaceZip.actions.$b]} {.gxNamespaceZip.actions.$b state !disabled}}}
    if {![dict get $response ok]} {
        set message [dict get $response error]
        if {$operation in {export import}} {append message "\n\nCheck the destination before retrying if the worker was interrupted."}
        if {[winfo exists .gxNamespaceZip]} {.gxNamespaceZip.status configure -text $message} else {tk_messageBox -parent . -icon error -title {Namespace ZIP} -message $message}
        return
    }
    uplevel #0 [list {*}$callback [dict get $response result]]
}
proc ::GX::NamespaceGui::window {title} {
    if {[winfo exists .gxNamespaceZip]} {destroy .gxNamespaceZip}
    set w .gxNamespaceZip;toplevel $w;wm title $w $title;wm transient $w .
    wm protocol $w WM_DELETE_WINDOW [list ::GX::NamespaceGui::cancel]
    ttk::label $w.status -text {} -wraplength 480 -justify left
    ttk::frame $w.actions
    ttk::button $w.actions.next -text Continue
    ttk::button $w.actions.cancel -text Cancel -command ::GX::NamespaceGui::cancel
    pack $w.actions.cancel -side right -padx 4;pack $w.actions.next -side right -padx 4
    pack $w.status -side bottom -fill x -padx 10 -pady 5
    pack $w.actions -side bottom -fill x -padx 10 -pady 5
    return $w
}
proc ::GX::NamespaceGui::cancel {} {
    variable state
    if {[info exists state(request)]} return
    if {[winfo exists .gxNamespaceZip]} {destroy .gxNamespaceZip}
}
proc ::GX::NamespaceGui::bindSession {} {
    variable state
    set state(session) [::GX::sessionInspectionCurrentSession]
    set state(token) [::GX::interactiveDocumentSessionToken]
}
proc ::GX::NamespaceGui::beginExport {{selected {}}} {
    variable state
    if {[info exists state(request)]} {return}
    bindSession
    set w [window {Export Namespace ZIP}]
    if {$selected ne {}} {set state(namespaces) [list $selected];exportReview;return}
    ttk::label $w.prompt -text {Select one or more Namespaces. Descendants are included.}
    listbox $w.names -selectmode extended -exportselection 0 -height 12
    ttk::scrollbar $w.scroll -command [list $w.names yview];$w.names configure -yscrollcommand [list $w.scroll set]
    pack $w.prompt -anchor w -padx 10 -pady 5;pack $w.scroll -side right -fill y;pack $w.names -fill both -expand 1 -padx 10
    $w.actions.next configure -text {Review} -command ::GX::NamespaceGui::chooseExport
    start list {} ::GX::NamespaceGui::listed
}
proc ::GX::NamespaceGui::listed {names} {
    set w .gxNamespaceZip
    foreach name $names {if {$name ne {pending} && ![string match {pending/*} $name]} {$w.names insert end $name}}
    $w.status configure -text {Select Namespaces to review.}
}
proc ::GX::NamespaceGui::chooseExport {} {
    variable state
    set state(namespaces) {};foreach i [.gxNamespaceZip.names curselection] {lappend state(namespaces) [.gxNamespaceZip.names get $i]}
    if {![llength $state(namespaces)]} {.gxNamespaceZip.status configure -text {Select at least one Namespace.};return}
    exportReview
}
proc ::GX::NamespaceGui::exportReview {} {variable state;start export_review [dict create namespaces $state(namespaces)] ::GX::NamespaceGui::exportReviewed}
proc ::GX::NamespaceGui::display {title content button callback} {
    set w [window $title]
    text $w.details -width 58 -height 12 -wrap word -yscrollcommand [list $w.scroll set]
    ttk::scrollbar $w.scroll -command [list $w.details yview]
    $w.details insert end $content;$w.details configure -state disabled
    pack $w.scroll -side right -fill y;pack $w.details -fill both -expand 1 -padx 10 -pady 5
    $w.actions.next configure -text $button -command $callback
    return $w
}
proc ::GX::NamespaceGui::exportReviewed {review} {
    variable state;set state(review) $review
    set text "The following contents will be exported:\n"
    foreach {key label} {roots Roots namespaces Namespaces datasets Datasets groups Groups} {append text "\n$label ([llength [dict get $review $key]]):\n[join [dict get $review $key] \n]\n"}
    display {Review Namespace export} $text {Choose ZIP…} ::GX::NamespaceGui::exportChoose
}
proc ::GX::NamespaceGui::exportChoose {} {
    variable state
    set archive [::GX::workspaceSaveFile export_dir -title {Export Namespace ZIP} -initialfile {namespaces.gxtxt-namespace.zip} -defaultextension .zip -filetypes {{{GX-TXT Namespace ZIP} {.zip}} {{All files} *}}]
    if {$archive eq {}} return
    start export [dict create namespaces $state(namespaces) archive $archive review $state(review)] ::GX::NamespaceGui::exportDone
}
proc ::GX::NamespaceGui::exportDone {result} {
    if {[winfo exists .gxNamespaceZip]} {destroy .gxNamespaceZip}
    set message "Namespace ZIP exported."
    foreach {key label} {archive {Archive} sha256 {SHA-256} file_count {Files}} {
        if {[dict exists $result $key]} {append message "\n$label: [dict get $result $key]"}
    }
    tk_messageBox -parent . -title {Namespace ZIP exported} -message $message
}
proc ::GX::NamespaceGui::beginImport {} {
    variable state
    if {[info exists state(request)]} return
    bindSession
    set archive [::GX::workspaceOpenFile session_open_dir -title {Import Namespace ZIP} -filetypes {{{GX-TXT Namespace ZIP} {.zip}} {{All files} *}}]
    if {$archive eq {}} return
    set state(archive) $archive
    window {Review Namespace import}
    start import_review [dict create archive $archive] ::GX::NamespaceGui::importReviewed
}
proc ::GX::NamespaceGui::importReviewed {review} {
    variable state;variable decisions;array unset decisions
    set state(review) $review
    set text "Archive SHA-256: [dict get $review archive_sha256]\n"
    foreach {key label} {namespaces Namespaces datasets Datasets groups Groups} {
        append text "\n$label (source → destination):\n"
        dict for {source target} [dict get $review $key] {append text "$source → $target\n"}
    }
    set unresolved [dict get $review unresolved_source_dataset_ids]
    if {[llength $unresolved]} {append text "\nUnresolved external source Dataset IDs (references remain unresolved):\n[join $unresolved \n]\n"}
    set collisions [dict get $review collisions]
    dict for {id row} $collisions {
        append text "\nCollision: $id\nExisting Namespace: [dict get $row existing_namespace]\nDestination Namespace: [dict get $row destination_namespace]\nExisting label: [dict get $row existing_label]\nExisting SHA-256: [dict get $row existing_sha256]\nIncoming SHA-256: [dict get $row incoming_sha256]\nDependencies: [join [dict get $row dependencies] {, }]\n"
        if {[dict get $row replace_reason] ne {}} {append text "Replace unavailable: [dict get $row replace_reason]\n"}
    }
    set w [display {Review Namespace import} $text {Import} ::GX::NamespaceGui::importCommit]
    if {[dict size $collisions]} {
        $w.details configure -state normal
        $w.details insert end "\nChoose a resolution for every Dataset collision:\n"
        set n 0
        dict for {id row} $collisions {
            set decisions($id) {}
            set f $w.details.c[incr n];ttk::frame $f
            ttk::label $f.label -text $id -wraplength 200
            ttk::radiobutton $f.keep -text {Keep both} -variable ::GX::NamespaceGui::decisions($id) -value keep_both
            ttk::radiobutton $f.replace -text Replace -variable ::GX::NamespaceGui::decisions($id) -value replace
            if {[dict get $row replace_reason] ne {}} {$f.replace state disabled}
            pack $f.label $f.keep $f.replace -side left -padx 4
            $w.details window create end -window $f
            $w.details insert end "\n"
        }
        $w.details configure -state disabled
    }
}
proc ::GX::NamespaceGui::importCommit {} {
    variable state;variable decisions
    set choices {}
    dict for {id row} [dict get $state(review) collisions] {
        if {![info exists decisions($id)] || $decisions($id) ni {replace keep_both}} {.gxNamespaceZip.status configure -text "Choose a resolution for $id.";return}
        dict set choices $id $decisions($id)
    }
    set warnings {}
    dict for {id decision} $choices {
        if {$decision ne {replace}} continue
        set row [dict get $state(review) collisions $id]
        append warnings "\n$id: [dict get $row existing_namespace] → [dict get $row destination_namespace]"
        if {[llength [dict get $row dependencies]]} {append warnings "\nAffected references: [join [dict get $row dependencies] {, }]"}
    }
    if {$warnings ne {}} {
        set answer [tk_messageBox -parent .gxNamespaceZip -type yesno -default no -icon warning -title {Confirm Dataset replacement} \
            -message "Replace the following existing Datasets? References remain and may become stale; results are not recalculated. Review Namespace changes and affected references:$warnings"]
        if {$answer ne {yes}} return
    }
    start import [dict create archive $state(archive) review $state(review) decisions $choices] ::GX::NamespaceGui::importDone
}
proc ::GX::NamespaceGui::importDone {result} {
    if {[winfo exists .gxNamespaceZip]} {destroy .gxNamespaceZip}
    # The worker committed the Session Manifest in another interpreter. Merge
    # its declarations into this live Session before a later ordinary Save.
    set created $::GX::cfg(dataset_namespace_created)
    foreach name [dict values [dict get $result namespaces]] {lappend created $name}
    set ::GX::cfg(dataset_namespace_created) [lsort -dictionary -unique $created]
    catch {::GX::datasetBrowserForceRefresh}
    set message "Namespace ZIP imported."
    foreach {key label} {namespaces Namespaces datasets Datasets groups Groups replacements {Collision decisions}} {
        append message "\n$label: [dict size [dict get $result $key]]"
    }
    set unresolved [dict get $result unresolved_source_dataset_ids]
    if {[llength $unresolved]} {append message "\nUnresolved external sources: [join $unresolved {, }]"}
    if {[dict exists $result receipt]} {append message "\nReceipt: [dict get $result receipt]"}
    if {[dict exists $result cleanup_diagnostic]} {
        append message "\nThe import is committed. Cleanup requires attention: [string range [dict get $result cleanup_diagnostic] 0 2047]"
    }
    tk_messageBox -parent . -title {Namespace ZIP imported} -message $message
}
