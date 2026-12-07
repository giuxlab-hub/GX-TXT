# Publish a selected saved physical Function through the original managed Job.
# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::PhysicalFunctionGraph {
    variable state
    variable input
    variable serial 0
    variable registrar [file join [file dirname [info script]] physical_function_graph_register.tcl]
}
proc ::GX::PhysicalFunctionGraph::current {d token} {
    variable state
    if {![winfo exists $d] || ![info exists state($d)] || [dict get $state($d) token] ne $token} {return 0}
    if {[catch {::GX::interactiveDocumentSessionToken} now] || $now ne [dict get $state($d) sessionToken]} {return 0}
    if {[catch {file stat [dict get $state($d) session] id}] ||
        $id(dev) ne [dict get $state($d) device] || $id(ino) ne [dict get $state($d) inode]} {return 0}
    return 1
}
proc ::GX::PhysicalFunctionGraph::open {w} {
    variable state;variable input;variable serial
    set d $w.physicalFunctionGraph
    if {[winfo exists $d]} {raise $d;return}
    set session [::GX::sessionInspectionCurrentSession];file stat $session id
    set token [incr serial]
    set state($d) [dict create token $token session $session sessionToken [::GX::interactiveDocumentSessionToken] device $id(dev) inode $id(ino) revision {} active {} listener {}]
    foreach {key value} {dataset {} count 128 lower {} upper {} output_id {} title {Physical Function Graph}} {set input($d,$key) $value}
    toplevel $d
    wm title $d {Graph a saved physical Function}
    wm transient $d $w
    ttk::frame $d.body -padding 12;pack $d.body -fill both -expand 1
    # Keep actions visible while the fields and changing status scroll.
    ttk::frame $d.body.actions
    pack $d.body.actions -side bottom -fill x -pady {6 0}
    set form [::GX::uiFieldScrollableCreate $d.body.fields 520]
    $d.body.fields.scroll configure -height 360
    pack $d.body.fields -side top -fill both -expand 1
    grid columnconfigure $form 1 -weight 1
    ttk::label $form.datasetLabel -text {Function Dataset}
    ttk::combobox $form.dataset -state readonly -textvariable ::GX::PhysicalFunctionGraph::input($d,dataset) -postcommand [list ::GX::PhysicalFunctionGraph::choices $d $token]
    grid $form.datasetLabel -row 0 -column 0 -sticky w -padx {0 8} -pady 3
    grid $form.dataset -row 0 -column 1 -sticky ew -pady 3
    bind $form.dataset <<ComboboxSelected>> [list ::GX::PhysicalFunctionGraph::selected $d $token]
    foreach {key label row} {count {Maximum samples} 1 lower {Window start (optional)} 2 upper {Window end (optional)} 3 output_id {New Dataset ID prefix} 4 title {Graph title} 5} {
        ttk::label $form.${key}Label -text $label
        ttk::entry $form.$key -textvariable ::GX::PhysicalFunctionGraph::input($d,$key)
        grid $form.${key}Label -row $row -column 0 -sticky w -padx {0 8} -pady 3
        grid $form.$key -row $row -column 1 -sticky ew -pady 3
    }
    ttk::label $form.note -text {Choose a saved Function. For Fourier, each Dataset has its own stored order. Window bounds use the Function input Unit. The Job checks sampling permission, domain and revision before publishing.} -wraplength 500 -justify left
    grid $form.note -row 6 -column 0 -columnspan 2 -sticky ew -pady 5
    ttk::label $form.status -text {} -wraplength 500 -justify left
    grid $form.status -row 7 -column 0 -columnspan 2 -sticky ew -pady 4
    ttk::button $d.body.actions.close -text Close -command [list destroy $d]
    ttk::button $d.body.actions.publish -text {Publish Graph} -command [list ::GX::PhysicalFunctionGraph::submit $d $token]
    pack $d.body.actions.publish $d.body.actions.close -side right -padx 3
    bind $form <Configure> +[list ::GX::PhysicalFunctionGraph::wrap $form %w]
    set footerWidth [expr {[winfo reqwidth $d.body.actions.close] + [winfo reqwidth $d.body.actions.publish] + 52}]
    wm minsize $d $footerWidth [expr {[winfo reqheight $d.body.actions.publish] + 120}]
    bind $d <Escape> [list destroy $d]
    bind $d <Destroy> [list ::GX::PhysicalFunctionGraph::closed $d %W]
    choices $d $token;focus $d.body.fields.scroll.content.dataset
}
proc ::GX::PhysicalFunctionGraph::wrap {form width} {
    set width [expr {max(100, $width - 4)}]
    foreach widget {note status} {
        if {[$form.$widget cget -wraplength] != $width} {$form.$widget configure -wraplength $width}
    }
}
proc ::GX::PhysicalFunctionGraph::choices {d token} {
    variable state
    if {![current $d $token]} return
    if {[catch {set snapshot [::GX::datasetCatalogSnapshot [dict get $state($d) session]]} reason]} {$d.body.fields.scroll.content.status configure -text $reason;return}
    set ids {}
    foreach row [dict get $snapshot datasets] {
        if {[dict exists $row kind] && [dict get $row kind] eq {mathematical.function}} {lappend ids [dict get $row dataset_id]}
    }
    $d.body.fields.scroll.content.dataset configure -values [lsort -dictionary $ids]
    if {![dict get $snapshot projection_ready]} {$d.body.fields.scroll.content.status configure -text {Loading Function Datasets…};after 300 [list ::GX::PhysicalFunctionGraph::choices $d $token]}
}
proc ::GX::PhysicalFunctionGraph::selected {d token} {
    variable state;variable input
    if {![current $d $token]} return
    dict set state($d) revision {}
    if {[catch {set revision [::GX::datasetRevisionToken $input($d,dataset) [dict get $state($d) session]]} reason]} {$d.body.fields.scroll.content.status configure -text $reason;return}
    dict set state($d) revision $revision
    $d.body.fields.scroll.content.status configure -text {Function revision selected. The Job will check sampling eligibility.}
}
proc ::GX::PhysicalFunctionGraph::closed {d actual} {
    variable state;variable input
    if {$actual ne $d || ![info exists state($d)]} return
    if {[dict get $state($d) listener] ne {}} {catch {::GX::scriptJobUnsubscribe [dict get $state($d) listener]}}
    unset state($d)
    foreach key {dataset count lower upper output_id title} {unset -nocomplain input($d,$key)}
}
proc ::GX::PhysicalFunctionGraph::finish {d token message} {
    variable state
    if {![current $d $token]} return
    if {[dict get $state($d) listener] ne {}} {catch {::GX::scriptJobUnsubscribe [dict get $state($d) listener]};dict set state($d) listener {}}
    dict set state($d) active {}
    $d.body.actions.publish configure -state normal
    $d.body.fields.scroll.content.status configure -text $message
    after idle [list ::GX::PhysicalFunctionGraph::showStatus $d]
}
proc ::GX::PhysicalFunctionGraph::showStatus {d} {
    if {[winfo exists $d.body.fields.scroll.content.status]} {
        ::GX::uiFieldScrollSee $d.body.fields.scroll $d.body.fields.scroll.content $d.body.fields.scroll.content.status
    }
}
proc ::GX::PhysicalFunctionGraph::submit {d token} {
    variable state;variable input;variable registrar
    if {![current $d $token] || [dict get $state($d) active] ne {}} return
    if {[catch {
        set dataset $input($d,dataset);set revision [dict get $state($d) revision]
        if {$dataset eq {} || $revision eq {}} {error {Choose a saved Function Dataset.}}
        if {[::GX::datasetRevisionToken $dataset [dict get $state($d) session]] ne $revision} {error {The Function changed. Select it again before publishing.}}
        set count $input($d,count)
        if {![string is integer -strict $count] || $count<1 || $count>4096} {error {Enter a whole sample count from 1 to 4096.}}
        set output [string trim $input($d,output_id)];set title [string trim $input($d,title)]
        if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,99}$} $output]} {error {Enter a new Dataset ID prefix of up to 100 characters, starting with a letter.}}
        if {$title eq {} || [string length $title]>256 || [regexp {[\r\n\x00]} $title]} {error {Enter a single-line Graph title of 1 to 256 characters.}}
        set fields [dict create dataset [list text $dataset] count [list int $count] output_id [list text $output] title [list text $title] expected_dataset_revision [list text $revision]]
        if {$input($d,lower) ne {} || $input($d,upper) ne {}} {
            set limits {}
            foreach key {lower upper} {set value [::GX::MathematicsExplorer::finiteNumber $input($d,$key) "Window $key bound"];dict set limits $key [list real $value]}
            if {$input($d,lower)>$input($d,upper)} {error {The window start must be at or below its end.}}
            dict set fields window [list object $limits]
        }
        set request [binary encode base64 -maxlen 0 [encoding convertto utf-8 [::GX::nativeWorkspaceJsonEncode [list object $fields]]]]
        dict set state($d) active [dict create dataset $dataset output $output request $request job {}]
        $d.body.actions.publish configure -state disabled;$d.body.fields.scroll.content.status configure -text {Preparing the registered Session Job…}
        set command [list {*}[auto_execok tclsh] $registrar $::GX::scriptDir [dict get $state($d) session] [dict get $state($d) device] [dict get $state($d) inode]]
        ::GX::scriptJobAsync $command {} [list ::GX::PhysicalFunctionGraph::registered $d $token] {timeout_ms 30000}
    } reason]} {finish $d $token $reason}
}
proc ::GX::PhysicalFunctionGraph::registered {d token response} {
    variable state
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set reg [dict get $response result];dict set state($d) registration $reg
        set options [dict create session [dict get $state($d) session] expected_script [dict get $reg expected_script]]
        set args [dict create physical_graph_request [dict get $state($d) active request]]
        ::GX::scriptJobSubmit [dict get $reg reference] $args $options [list ::GX::PhysicalFunctionGraph::admitted $d $token]
    } reason]} {finish $d $token $reason}
}
proc ::GX::PhysicalFunctionGraph::admitted {d token response} {
    variable state
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set job [dict get $response result id];dict set state($d) active job $job
        dict set state($d) listener [::GX::_scriptJobSubscribeAdmitted $job [list ::GX::PhysicalFunctionGraph::event $d $token]]
        $d.body.fields.scroll.content.status configure -text "Job $job submitted. Closing this dialog leaves the Job in Jobs."
    } reason]} {finish $d $token $reason}
}
proc ::GX::PhysicalFunctionGraph::reportFailed {d token reason} {
    variable state
    if {![current $d $token] || ![dict exists $state($d) active job]} return
    set ticket [dict get $state($d) active]
    set message "$reason\nJob [dict get $ticket job]"
    if {![dict exists $ticket committed]} {
        append message "\nThe Job receipt could not be verified. Check Jobs for publication details."
    } elseif {[llength [dict get $ticket committed]]} {
        append message "\nCommitted Datasets: [join [dict get $ticket committed] {, }]."
    }
    finish $d $token $message
}
proc ::GX::PhysicalFunctionGraph::event {d token event} {
    variable state
    if {![current $d $token] || ![dict exists $state($d) active job] ||
        [dict get $state($d) active job] ne [dict get $event job_id]} return
    if {![dict get $event terminal]} {if {[dict exists $event state]} {$d.body.fields.scroll.content.status configure -text "Job [dict get $event job_id]: [dict get $event state]."};return}
    catch {::GX::scriptJobUnsubscribe [dict get $state($d) listener]};dict set state($d) listener {}
    if {[catch {
        ::GX::scriptJobAsync [::GX::scriptJobCommand inspect [dict get $event job_id]] {} [list ::GX::PhysicalFunctionGraph::inspected $d $token]
    } reason]} {reportFailed $d $token $reason}
}
proc ::GX::PhysicalFunctionGraph::inspected {d token response} {
    variable state
    if {![current $d $token] || ![dict exists $state($d) active job]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set result [dict get $response result];set reg [dict get $state($d) registration]
        if {[dict get $result id] ne [dict get $state($d) active job] || [dict get $result session] ne [dict get $state($d) session] ||
            [dict get $result reference] ne [dict get $reg reference] || [dict get $result snapshot_validation] ne {verified} ||
            [dict get $result source_sha256] ne [dict get $reg expected_script expected_sha256]} {error {The completed Job differs from the submitted Graph client.}}
        set terminal [dict get $result state]
        dict set state($d) active committed [dict get $result published_datasets]
        dict set state($d) active terminal $terminal
        ::GX::scriptJobAsync [::GX::scriptJobCommand log_read [dict get $result id] 0 262144 1] {} [list ::GX::PhysicalFunctionGraph::logged $d $token] {max_bytes 524288}
    } reason]} {reportFailed $d $token $reason}
}
proc ::GX::PhysicalFunctionGraph::logged {d token response} {
    variable state
    if {![current $d $token] || ![dict exists $state($d) active committed]} return
    set ticket [dict get $state($d) active]
    set committed [dict get $ticket committed]
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set chunk [dict get $response result]
        if {[dict get $ticket terminal] ne {COMPLETED}} {
            set reason "[dict get $ticket terminal]."
            if {[dict get $chunk available] && [dict get $chunk job_id] eq [dict get $ticket job]} {
                set lastLine [string trim [lindex [split [string trim [dict get $chunk content]] \n] end]]
                if {[regexp {^gxtxt\.GXTXTBridgeError: (GXTXT:[A-Za-z0-9_:]+): (.+)$} $lastLine -> code detail]} {
                    set reason "[string range $detail 0 1023]\n$code"
                } elseif {$lastLine ne {}} {
                    append reason " [string range $lastLine 0 511]"
                }
            }
            append reason "\nOpen Jobs for the full diagnostic."
            error $reason
        }
        if {![dict get $chunk available] || ![regexp -line {^GXTXT_PHYSICAL_FUNCTION_GRAPH ([A-Za-z0-9+/=]+)\r?$} [dict get $chunk content] -> raw]} {error {The completed Job has no readable Graph report.}}
        set report [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [binary decode base64 -strict $raw]]]]
        if {[dict get $report dataset] ne [dict get $ticket dataset] || [dict get $report requested_output] ne [dict get $ticket output]} {error {The Graph report belongs to another request.}}
        set reported [dict get $report dataset_ids]
        set ledger [dict get $report publication_ledger]
        switch -- $ledger {
            recorded {
                if {$reported ne $committed} {error {The Graph report differs from the committed Dataset receipt.}}
            }
            unconfirmed {
                foreach id $committed {
                    if {$id ni $reported} {error {The Graph report differs from the committed Dataset receipt.}}
                }
                set prefix "[dict get $ticket output].part"
                foreach id $reported {
                    if {[string first $prefix $id] != 0 || ![regexp {^[1-9][0-9]*$} [string range $id [string length $prefix] end]]} {
                        error {The Graph report names a Dataset outside this request.}
                    }
                }
            }
            default {error {The Graph report has an unknown Dataset ledger status.}}
        }
        set status [dict get $report status]
        set message "Graph publication: $status."
        if {[dict exists $report message] && [dict get $report message] ne {}} {append message " [dict get $report message]"}
        if {[dict exists $report graph plot_id]} {append message " Graph: [dict get $report graph plot_id]."}
        if {[llength $reported]} {append message " Datasets: [join $reported {, }]."}
        if {$ledger eq {unconfirmed}} {append message " The Job publication ledger could not be confirmed."}
        if {[dict exists $report graph_render] && [dict get $report graph_render] eq {unconfirmed}} {
            append message " Rendering was not confirmed. Reopen the saved Graph to render it again."
        }
        if {[dict exists $report source_read_retirement_error]} {
            append message " Source read cleanup failed: [dict get $report source_read_retirement_error]"
        }
        if {[catch {::GX::loadDatasetRegistry [dict get $state($d) session]} reloadError]} {
            append message " Session refresh failed: $reloadError"
        } else {
            catch {::GX::refreshResults};catch {::GX::refreshGraphs}
        }
        finish $d $token $message
    } reason]} {reportFailed $d $token $reason}
}
