# Explicit publication of a saved Mathematics Function through the registered Job owner.
# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::WorkspaceFunctionPublish {
    variable state
    variable input
    variable serial 0
    variable registrar [file join [file dirname [info script]] workspace_function_register.tcl]
}
proc ::GX::WorkspaceFunctionPublish::current {d token} {
    variable state
    if {![winfo exists $d] || ![info exists state($d)] || [dict get $state($d) token] ne $token} {return 0}
    if {[catch {::GX::interactiveDocumentSessionToken} now] || $now ne [dict get $state($d) sessionToken]} {return 0}
    if {[catch {file stat [dict get $state($d) session] id}] ||
        $id(dev) ne [dict get $state($d) device] || $id(ino) ne [dict get $state($d) inode]} {return 0}
    return 1
}
proc ::GX::WorkspaceFunctionPublish::open {w} {
    variable state
    variable input
    variable serial
    upvar #0 ::GX::MathematicsExplorer::ui ui
    if {![info exists ui($w,doc_id)] || $ui($w,doc_id) eq {}} {
        error {Save the Mathematics Workspace before publishing a Function.}
    }
    set draft [::GX::MathematicsExplorer::_uiReadState $w]
    set saved $ui($w,saved_state)
    if {[dict get $draft schema] != 2 || [dict get $saved schema] != 2} {
        error {Open a saved Mathematics Workspace with named Function declarations.}
    }
    set selected [dict get $draft selected_function]
    foreach key {selected_function selected_branch view_axes} {
        dict set draft $key [dict get $saved $key]
    }
    if {![::GX::workspaceNative typed_equivalent [::GX::MathematicsExplorer::workspaceEncode $draft] \
            [::GX::MathematicsExplorer::workspaceEncode $saved]]} {
        error {Save changes to the mathematical declaration before publishing.}
    }
    set record [::GX::MathematicsExplorer::_declaredFunction $saved $selected]
    set reference [::GX::MathematicsExplorer::functionSourceReference $ui($w,doc_id) $selected]
    set receipt $ui($w,doc_receipt)
    foreach {key savedKey} {generation generation revision revision workspace_sha256 sha256} {
        if {[dict get $reference $key] ne [dict get $receipt $savedKey]} {
            error {The saved Mathematics Workspace changed. Reopen it before publishing.}
        }
    }
    set d $w.workspaceFunction
    if {[winfo exists $d]} {raise $d;return}
    set session [::GX::sessionInspectionCurrentSession]
    file stat $session identity
    set token [incr serial]
    set state($d) [dict create token $token session $session sessionToken [::GX::interactiveDocumentSessionToken] \
        device $identity(dev) inode $identity(ino) reference $reference active {} listener {}]
    set input($d,id) {}
    toplevel $d
    wm title $d {Publish selected Function Dataset}
    wm transient $d $w
    ttk::frame $d.body -padding 12
    pack $d.body -fill both -expand 1
    grid columnconfigure $d.body 1 -weight 1
    ttk::label $d.body.source -text "Saved Function: [dict get $record label]" -wraplength 360
    grid $d.body.source -row 0 -column 0 -columnspan 2 -sticky w -pady 4
    foreach {key label row} {id {New Function Dataset ID} 1} {
        ttk::label $d.body.${key}Label -text $label
        ttk::entry $d.body.$key -textvariable ::GX::WorkspaceFunctionPublish::input($d,$key)
        grid $d.body.${key}Label -row $row -column 0 -sticky w -padx {0 8} -pady 3
        grid $d.body.$key -row $row -column 1 -sticky ew -pady 3
    }
    ttk::label $d.body.note -text {The saved declaration, Units and domains will be checked again before publication.} -wraplength 360
    grid $d.body.note -row 3 -column 0 -columnspan 2 -sticky w -pady 4
    ttk::label $d.body.status -text {} -wraplength 360 -justify left
    grid $d.body.status -row 4 -column 0 -columnspan 2 -sticky ew -pady 4
    ttk::button $d.body.close -text Close -command [list destroy $d]
    ttk::button $d.body.publish -text {Publish Function} -command [list ::GX::WorkspaceFunctionPublish::submit $d $token]
    grid $d.body.close -row 5 -column 0 -sticky e -pady 6
    grid $d.body.publish -row 5 -column 1 -sticky e -pady 6
    bind $d <Escape> [list destroy $d]
    bind $d <Destroy> [list ::GX::WorkspaceFunctionPublish::closed $d %W]
    focus $d.body.id
}
proc ::GX::WorkspaceFunctionPublish::closed {d actual} {
    variable state
    variable input
    if {$actual ne $d || ![info exists state($d)]} return
    set listener [dict get $state($d) listener]
    if {$listener ne {}} {catch {::GX::scriptJobUnsubscribe $listener}}
    unset state($d)
    catch {unset input($d,id)}
}
proc ::GX::WorkspaceFunctionPublish::finish {d token message} {
    variable state
    if {![current $d $token]} return
    set listener [dict get $state($d) listener]
    if {$listener ne {}} {catch {::GX::scriptJobUnsubscribe $listener};dict set state($d) listener {}}
    dict set state($d) active {}
    $d.body.publish configure -state normal
    $d.body.status configure -text $message
}
proc ::GX::WorkspaceFunctionPublish::submit {d token} {
    variable state
    variable input
    variable registrar
    if {![current $d $token] || [dict get $state($d) active] ne {}} return
    if {[catch {
        set id [string trim $input($d,id)]
        if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,99}$} $id]} {error {Enter a new Dataset ID of up to 100 characters, starting with a letter.}}
        set reference [dict get $state($d) reference]
        set actual [::GX::MathematicsExplorer::functionSourceReference [dict get $reference document_id] [dict get $reference function_id]]
        if {$actual ne $reference} {error {The saved Mathematics Workspace changed. Close this dialog and reopen the Workspace.}}
        set encodedRef {}
        foreach key {schema document_id generation function_id workspace_sha256} {dict set encodedRef $key [list text [dict get $reference $key]]}
        dict set encodedRef revision [list int [dict get $reference revision]]
        set fields [dict create reference [list object $encodedRef] dataset_id [list text $id]]
        set request [binary encode base64 -maxlen 0 [encoding convertto utf-8 [::GX::nativeWorkspaceJsonEncode [list object $fields]]]]
        dict set state($d) active [dict create dataset $id request $request job {}]
        $d.body.publish configure -state disabled
        $d.body.status configure -text {Preparing the registered Session Job…}
        set command [list {*}[auto_execok tclsh] $registrar $::GX::scriptDir [dict get $state($d) session] [dict get $state($d) device] [dict get $state($d) inode]]
        ::GX::scriptJobAsync $command {} [list ::GX::WorkspaceFunctionPublish::registered $d $token] {timeout_ms 30000}
    } reason]} {finish $d $token $reason}
}
proc ::GX::WorkspaceFunctionPublish::registered {d token response} {
    variable state
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set reg [dict get $response result]
        dict set state($d) registration $reg
        set options [dict create session [dict get $state($d) session] expected_script [dict get $reg expected_script]]
        set args [dict create workspace_function_request [dict get $state($d) active request]]
        set var ::GX::_scriptJobAdmissionWorkspaceAccess
        set existed [info exists $var]
        if {$existed} {set old [set $var]}
        set $var read_only
        try {::GX::scriptJobSubmit [dict get $reg reference] $args $options [list ::GX::WorkspaceFunctionPublish::admitted $d $token]} finally {
            if {$existed} {set $var $old} else {unset $var}
        }
    } reason]} {finish $d $token $reason}
}
proc ::GX::WorkspaceFunctionPublish::admitted {d token response} {
    variable state
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set job [dict get $response result id]
        dict set state($d) active job $job
        dict set state($d) listener [::GX::_scriptJobSubscribeAdmitted $job [list ::GX::WorkspaceFunctionPublish::event $d $token]]
        $d.body.status configure -text "Job $job submitted. Closing this dialog leaves the Job in Jobs."
    } reason]} {finish $d $token $reason}
}
proc ::GX::WorkspaceFunctionPublish::event {d token event} {
    variable state
    if {![current $d $token] || [dict get $state($d) active job] ne [dict get $event job_id]} return
    if {![dict get $event terminal]} {
        if {[dict exists $event state]} {$d.body.status configure -text "Job [dict get $event job_id]: [dict get $event state]."}
        return
    }
    set job [dict get $event job_id]
    catch {::GX::scriptJobUnsubscribe [dict get $state($d) listener]}
    dict set state($d) listener {}
    ::GX::scriptJobAsync [::GX::scriptJobCommand inspect $job] {} [list ::GX::WorkspaceFunctionPublish::inspected $d $token]
}
proc ::GX::WorkspaceFunctionPublish::inspected {d token response} {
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
            ::GX::scriptJobAsync [::GX::scriptJobCommand log_read $job 0 262144 1] {} [list ::GX::WorkspaceFunctionPublish::failedLog $d $token] {max_bytes 524288}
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
proc ::GX::WorkspaceFunctionPublish::failedLog {d token response} {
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

proc ::GX::MathematicsExplorer::_uiPublishFunction {w} {
    if {[catch {::GX::WorkspaceFunctionPublish::open $w} message]} {_notify $w $message}
}
