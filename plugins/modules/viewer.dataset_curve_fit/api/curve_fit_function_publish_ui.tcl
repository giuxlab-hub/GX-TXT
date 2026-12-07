# Explicit publication of a committed accepted fit through the registered Job owner.
# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::FitFunctionPublish {
    variable state
    variable input
    variable serial 0
    variable registrar [file join [file dirname [info script]] accepted_function_register.tcl]
}
proc ::GX::FitFunctionPublish::current {d token} {
    variable state
    if {![winfo exists $d] || ![info exists state($d)] || [dict get $state($d) token] ne $token} {return 0}
    if {[catch {::GX::interactiveDocumentSessionToken} now] || $now ne [dict get $state($d) sessionToken]} {return 0}
    if {[catch {file stat [dict get $state($d) session] id}] ||
        $id(dev) ne [dict get $state($d) device] || $id(ino) ne [dict get $state($d) inode]} {return 0}
    return 1
}
proc ::GX::FitFunctionPublish::open {w} {
    variable state
    variable input
    variable serial
    set selection [$w.left.viewport.content.accepted.list curselection]
    if {[llength $selection] != 1} {error {Select one accepted fit.}}
    set record [lindex $::GX::DatasetCurveFit::state($w,records) [lindex $selection 0]]
    set document $::GX::DatasetCurveFit::state($w,documentId)
    if {$document eq {}} {error {Save the Curve Fitter Workspace before publishing its accepted fit.}}
    if {[catch {set reference [::GX::DatasetCurveFit::resultReference $document [dict get $record fit_curve_id]]} reason]} {
        error "Save the Curve Fitter Workspace and select its committed accepted fit.\n$reason"
    }
    set selectedHash [::GX::datasetStorageSha256Text $::GX::currentSession [dict get $record provenance]]
    set info [::GX::DatasetCurveFit::resultInfo $reference]
    if {$selectedHash ne [dict get $reference provenance_sha256] ||
        [dict get $record label] ne [dict get $info accepted_name] ||
        [dict get $record model] ne [dict get $info model]} {
        error {The selected fit differs from its saved Workspace. Save and select it again.}
    }
    set provider [::GX::DatasetCurveFit::functionProviderForModel [dict get $info model]]
    set d $w.acceptedFunction
    if {[winfo exists $d]} {raise $d;return}
    set session [::GX::sessionInspectionCurrentSession]
    file stat $session identity
    set token [incr serial]
    set state($d) [dict create token $token session $session sessionToken [::GX::interactiveDocumentSessionToken] \
        device $identity(dev) inode $identity(ino) reference $reference provider $provider active {} listener {}]
    set input($d,id) {}
    set input($d,title) [dict get $record label]
    toplevel $d
    wm title $d {Publish accepted fit as Function Dataset}
    wm transient $d $w
    ttk::frame $d.body -padding 12
    pack $d.body -fill both -expand 1
    grid columnconfigure $d.body 1 -weight 1
    ttk::label $d.body.source -text "Accepted fit: [dict get $record label]" -wraplength 360
    grid $d.body.source -row 0 -column 0 -columnspan 2 -sticky w -pady 4
    foreach {key label row} {id {New Function Dataset ID} 1 title {Function title} 2} {
        ttk::label $d.body.${key}Label -text $label
        ttk::entry $d.body.$key -textvariable ::GX::FitFunctionPublish::input($d,$key)
        grid $d.body.${key}Label -row $row -column 0 -sticky w -padx {0 8} -pady 3
        grid $d.body.$key -row $row -column 1 -sticky ew -pady 3
    }
    ttk::label $d.body.note -text {The committed accepted fit will be checked again before publication. No refit is performed.} -wraplength 360
    grid $d.body.note -row 3 -column 0 -columnspan 2 -sticky w -pady 4
    ttk::label $d.body.status -text {} -wraplength 360 -justify left
    grid $d.body.status -row 4 -column 0 -columnspan 2 -sticky ew -pady 4
    ttk::button $d.body.close -text Close -command [list destroy $d]
    ttk::button $d.body.publish -text {Publish Function} -command [list ::GX::FitFunctionPublish::submit $d $token]
    grid $d.body.close -row 5 -column 0 -sticky e -pady 6
    grid $d.body.publish -row 5 -column 1 -sticky e -pady 6
    bind $d <Escape> [list destroy $d]
    bind $d <Destroy> [list ::GX::FitFunctionPublish::closed $d %W]
    focus $d.body.id
}
proc ::GX::FitFunctionPublish::closed {d actual} {
    variable state
    variable input
    if {$actual ne $d || ![info exists state($d)]} return
    set listener [dict get $state($d) listener]
    if {$listener ne {}} {catch {::GX::scriptJobUnsubscribe $listener}}
    unset state($d)
    catch {unset input($d,id)}
    catch {unset input($d,title)}
}
proc ::GX::FitFunctionPublish::finish {d token message} {
    variable state
    if {![current $d $token]} return
    set listener [dict get $state($d) listener]
    if {$listener ne {}} {catch {::GX::scriptJobUnsubscribe $listener};dict set state($d) listener {}}
    dict set state($d) active {}
    $d.body.publish configure -state normal
    $d.body.status configure -text $message
}
proc ::GX::FitFunctionPublish::submit {d token} {
    variable state
    variable input
    variable registrar
    if {![current $d $token] || [dict get $state($d) active] ne {}} return
    if {[catch {
        set id [string trim $input($d,id)]
        set title [string trim $input($d,title)]
        if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,99}$} $id]} {error {Enter a new Dataset ID of up to 100 characters, starting with a letter.}}
        if {$title eq {} || [string length $title] > 256 || [regexp {[\r\n\x00]} $title]} {error {Enter a single-line Function title of 1 to 256 characters.}}
        set reference [dict get $state($d) reference]
        set actual [::GX::DatasetCurveFit::resultReference [dict get $reference document_id] [dict get $reference fit_curve_id]]
        if {$actual ne $reference} {error {The accepted fit changed. Close this dialog and select it again.}}
        set encodedRef {}
        foreach key {schema document_id generation fit_curve_id provenance_sha256} {dict set encodedRef $key [list text [dict get $reference $key]]}
        set fields [dict create reference [list object $encodedRef] title [list text $title] dataset_id [list text $id] provider [list text [dict get $state($d) provider]]]
        set request [binary encode base64 -maxlen 0 [encoding convertto utf-8 [::GX::nativeWorkspaceJsonEncode [list object $fields]]]]
        dict set state($d) active [dict create dataset $id request $request job {}]
        $d.body.publish configure -state disabled
        $d.body.status configure -text {Preparing the registered Session Job…}
        set command [list {*}[auto_execok tclsh] $registrar $::GX::scriptDir [dict get $state($d) session] [dict get $state($d) device] [dict get $state($d) inode]]
        ::GX::scriptJobAsync $command {} [list ::GX::FitFunctionPublish::registered $d $token] {timeout_ms 30000}
    } reason]} {finish $d $token $reason}
}
proc ::GX::FitFunctionPublish::registered {d token response} {
    variable state
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set reg [dict get $response result]
        dict set state($d) registration $reg
        set options [dict create session [dict get $state($d) session] expected_script [dict get $reg expected_script]]
        set args [dict create fit_request [dict get $state($d) active request]]
        set var ::GX::_scriptJobAdmissionWorkspaceAccess
        set existed [info exists $var]
        if {$existed} {set old [set $var]}
        set $var read_only
        try {::GX::scriptJobSubmit [dict get $reg reference] $args $options [list ::GX::FitFunctionPublish::admitted $d $token]} finally {
            if {$existed} {set $var $old} else {unset $var}
        }
    } reason]} {finish $d $token $reason}
}
proc ::GX::FitFunctionPublish::admitted {d token response} {
    variable state
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set job [dict get $response result id]
        dict set state($d) active job $job
        dict set state($d) listener [::GX::_scriptJobSubscribeAdmitted $job [list ::GX::FitFunctionPublish::event $d $token]]
        $d.body.status configure -text "Job $job submitted. Closing this dialog leaves the Job in Jobs."
    } reason]} {finish $d $token $reason}
}
proc ::GX::FitFunctionPublish::event {d token event} {
    variable state
    if {![current $d $token] || [dict get $state($d) active job] ne [dict get $event job_id]} return
    if {![dict get $event terminal]} {
        if {[dict exists $event state]} {$d.body.status configure -text "Job [dict get $event job_id]: [dict get $event state]."}
        return
    }
    set job [dict get $event job_id]
    catch {::GX::scriptJobUnsubscribe [dict get $state($d) listener]}
    dict set state($d) listener {}
    ::GX::scriptJobAsync [::GX::scriptJobCommand inspect $job] {} [list ::GX::FitFunctionPublish::inspected $d $token]
}
proc ::GX::FitFunctionPublish::inspected {d token response} {
    variable state
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set result [dict get $response result]
        set reg [dict get $state($d) registration]
        if {[dict get $result id] ne [dict get $state($d) active job] || [dict get $result session] ne [dict get $state($d) session] ||
            [dict get $result reference] ne [dict get $reg reference] || [dict get $result snapshot_validation] ne {verified} ||
            [dict get $result source_sha256] ne [dict get $reg expected_script expected_sha256]} {error {The completed Job differs from the submitted Function client.}}
        set ids [dict get $result published_datasets]
        if {[dict get $result state] ne {COMPLETED}} {
            set job [dict get $result id]
            dict set state($d) active terminalState [dict get $result state]
            dict set state($d) active committed $ids
            ::GX::scriptJobAsync [::GX::scriptJobCommand log_read $job 0 262144 1] {} [list ::GX::FitFunctionPublish::failedLog $d $token] {max_bytes 524288}
        } else {
            if {$ids ne [list [dict get $state($d) active dataset]]} {error {The Job publication receipt differs from the selected Dataset ID. Inspect the Job before retrying.}}
            if {[catch {::GX::loadDatasetRegistry [dict get $state($d) session]} reloadError]} {
                error "Function Dataset [lindex $ids 0] was published, but refreshing the Session failed: $reloadError"
            }
            catch {::GX::refreshResults}
            catch {::GX::refreshGraphs}
            finish $d $token "Function Dataset [lindex $ids 0] published. Open it in the Dataset Browser."
        }
    } reason]} {finish $d $token $reason}
}
proc ::GX::FitFunctionPublish::failedLog {d token response} {
    variable state
    if {![current $d $token]} return
    set message "Job [dict get $state($d) active job]: [dict get $state($d) active terminalState]."
    set ids [dict get $state($d) active committed]
    if {[llength $ids]} {append message " Committed Datasets: [join $ids {, }]."}
    if {[dict get $response ok] && [dict get $response result available]} {
        set text [string trim [dict get $response result content]]
        if {$text ne {}} {append message "\n[string range $text end-700 end]"}
    }
    finish $d $token $message
}
