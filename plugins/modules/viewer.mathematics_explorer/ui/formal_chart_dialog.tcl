# Select and publish a formal chart through the registered public-provider Job.
# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::FormalChartDialog {
    variable state
    variable input
    variable admissions
    variable serial 0
    variable registrar [file join [file dirname [info script]] formal_chart_register.tcl]
}
proc ::GX::FormalChartDialog::current {d token} {
    variable state
    if {![winfo exists $d] || ![info exists state($d)] || [dict get $state($d) token] ne $token} {return 0}
    if {[catch {::GX::interactiveDocumentSessionToken} now] || $now ne [dict get $state($d) sessionToken]} {return 0}
    if {[catch {file stat [dict get $state($d) session] id}] || $id(dev) ne [dict get $state($d) device] || $id(ino) ne [dict get $state($d) inode]} {return 0}
    return 1
}
proc ::GX::FormalChartDialog::open {w} {
    variable state; variable input; variable serial
    set d $w.formalChart
    if {[winfo exists $d]} {raise $d;return}
    if {[catch {set session [::GX::sessionInspectionCurrentSession];file stat $session id;set st [::GX::interactiveDocumentSessionToken]} reason]} {::GX::MathematicsExplorer::_notify $w $reason;return}
    set token [incr serial]
    set state($d) [dict create token $token session $session sessionToken $st device $id(dev) inode $id(ino) context {} context_sha {} active {} listener {} monitor {}]
    foreach {key value} {regime {} family {} dataset {} label {}} {set input($d,$key) $value}
    toplevel $d;wm title $d {Create a formal chart Function};wm transient $d $w
    ttk::frame $d.body -padding 12;pack $d.body -fill both -expand 1
    # Discovery and Job diagnostics can change the form height after the window is mapped.
    # Reserve the buttons first so they remain reachable while the form scrolls.
    ttk::frame $d.body.actions
    pack $d.body.actions -side bottom -fill x -pady {6 0}
    set form [::GX::uiFieldScrollableCreate $d.body.fields 560]
    dict set state($d) form $form
    $d.body.fields.scroll configure -height 360
    pack $d.body.fields -side top -fill both -expand 1
    grid columnconfigure $form 1 -weight 1
    ttk::label $form.regimeLabel -text {Chart regime}
    ttk::combobox $form.regime -state disabled -textvariable ::GX::FormalChartDialog::input($d,regime)
    grid $form.regimeLabel -row 0 -column 0 -sticky w -padx {0 10} -pady 3
    grid $form.regime -row 0 -column 1 -sticky ew -pady 3
    bind $form.regime <<ComboboxSelected>> [list ::GX::FormalChartDialog::regimeChanged $d $token]
    ttk::label $form.familyLabel -text {Chart family}
    ttk::combobox $form.family -state disabled -textvariable ::GX::FormalChartDialog::input($d,family)
    grid $form.familyLabel -row 1 -column 0 -sticky w -padx {0 10} -pady 3
    grid $form.family -row 1 -column 1 -sticky ew -pady 3
    foreach {key caption row} {dataset {New Dataset ID} 3 label {Dataset label} 4} {
        ttk::label $form.${key}Label -text $caption
        ttk::entry $form.$key -textvariable ::GX::FormalChartDialog::input($d,$key)
        grid $form.${key}Label -row $row -column 0 -sticky w -padx {0 10} -pady 3
        grid $form.$key -row $row -column 1 -sticky ew -pady 3
    }
    ttk::label $form.details -text {Loading the installed chart context…} -justify left -wraplength 560
    grid $form.details -row 2 -column 0 -columnspan 2 -sticky ew -pady 5
    ttk::label $form.note -text {Formal chart reference only. No interpolation, fitted curve or numerical evaluation is provided.} -justify left -wraplength 560
    grid $form.note -row 5 -column 0 -columnspan 2 -sticky ew -pady 5
    ttk::label $form.status -text {} -justify left -wraplength 560
    grid $form.status -row 6 -column 0 -columnspan 2 -sticky ew -pady 5
    ttk::button $d.body.actions.cancel -text {Cancel Job} -state disabled -command [list ::GX::FormalChartDialog::cancel $d $token]
    ttk::button $d.body.actions.close -text Close -command [list destroy $d]
    ttk::button $d.body.actions.create -text {Create stored Function} -state disabled -command [list ::GX::FormalChartDialog::publish $d $token]
    pack $d.body.actions.create $d.body.actions.close $d.body.actions.cancel -side right -padx 3
    bind $form <Configure> +[list ::GX::FormalChartDialog::wrap $form %w]
    set footerWidth 42
    foreach button {cancel close create} {
        incr footerWidth [winfo reqwidth $d.body.actions.$button]
    }
    wm minsize $d $footerWidth [expr {[winfo reqheight $d.body.actions.create] + 120}]
    bind $d <F1> [list ::GX::documentationBrowserOpenModuleWindow viewer.mathematics_explorer $d]
    bind $d <Escape> [list destroy $d];bind $d <Destroy> [list ::GX::FormalChartDialog::closed $d %W]
    set fields [dict create action [list text context]]
    launch $d $token context $fields
    monitor $d $token
}
proc ::GX::FormalChartDialog::wrap {form width} {
    set width [expr {max(100, $width - 4)}]
    foreach widget {details note status} {
        if {[$form.$widget cget -wraplength] != $width} {
            $form.$widget configure -wraplength $width
        }
    }
}
proc ::GX::FormalChartDialog::monitor {d token} {
    variable state
    if {![winfo exists $d] || ![info exists state($d)] || [dict get $state($d) token] ne $token} return
    set form [dict get $state($d) form]
    if {![current $d $token]} {
        if {[dict get $state($d) active] ne {} && [dict get $state($d) active job] ne {}} {catch {::GX::scriptJobCancel [dict get $state($d) active job]}}
        $form.status configure -text {The Session changed. Cancellation was requested for any active Job; check Jobs for its terminal outcome.}
        foreach widget {regime family} {$form.$widget configure -state disabled}
        $d.body.actions.create configure -state disabled
        return
    }
    dict set state($d) monitor [after 500 [list ::GX::FormalChartDialog::monitor $d $token]]
}
proc ::GX::FormalChartDialog::closed {d actual} {
    variable state;variable input
    if {$actual ne $d || ![info exists state($d)]} return
    if {[dict get $state($d) monitor] ne {}} {after cancel [dict get $state($d) monitor]}
    if {[dict get $state($d) listener] ne {}} {catch {::GX::scriptJobUnsubscribe [dict get $state($d) listener]}}
    unset state($d)
    foreach key {regime family dataset label} {unset -nocomplain input($d,$key)}
}
proc ::GX::FormalChartDialog::regimeChanged {d token} {
    variable state;variable input
    if {![current $d $token]} return
    set form [dict get $state($d) form]
    set index [$form.regime current];set chart [dict get $state($d) context chart]
    if {$index<0 || $index>=[llength [dict get $chart regimes]]} return
    set row [lindex [dict get $chart regimes] $index]
    $form.familyLabel configure -text "[string map {_ { }} [string totitle [dict get $row family_parameter]]] ([dict get $row family_unit])"
    $form.family configure -values [dict get $row family_values] -state readonly
    $form.family current 0
    set detail "Input: [string map {_ { }} [dict get $row input]] ([dict get $row input_unit])\nOutput: [string map {_ { }} [dict get $row output]] ([dict get $row output_unit])"
    foreach condition [dict get $chart fixed_conditions] {
        set v [dict get $condition value]
        switch -- [dict get $v kind] {
            integer {set shown [dict get $v decimal]}
            decimal {set shown "[dict get $v coefficient] × 10^[dict get $v exponent] (exact)"}
            default {error {The chart context has an unsupported fixed condition.}}
        }
        append detail "\n[string map {_ { }} [dict get $condition quantity]]: $shown [dict get $condition unit]"
    }
    set source [dict get $chart source];append detail "\nSource: [dict get $source title], printed page [dict get $source printed_page]."
    $form.details configure -text $detail
}
proc ::GX::FormalChartDialog::publish {d token} {
    variable state;variable input
    if {![current $d $token] || [dict get $state($d) active] ne {}} return
    set form [dict get $state($d) form]
    if {[catch {
        set index [$form.regime current];set rows [dict get $state($d) context chart regimes]
        if {$index<0 || $index>=[llength $rows]} {error {Choose a chart regime.}}
        set row [lindex $rows $index];set value $input($d,family)
        if {$value ni [dict get $row family_values]} {error {Choose an available chart family.}}
        set target [string trim $input($d,dataset)];::GX::datasetPublicationV2ValidateId dataset $target
        set label [string trim $input($d,label)]
        if {$label eq {} || [string length $label]>256 || [regexp {[[:cntrl:]]} $label]} {error {Enter a single-line Dataset label of up to 256 characters.}}
        if {![string is entier -strict $value]} {error {The selected chart family is not an exact integer.}} 
        set fields [dict create action [list text publish] context_sha256 [list text [dict get $state($d) context_sha]] regime [list text [dict get $row id]] value [list int $value] dataset_id [list text $target] label [list text $label]]
        launch $d $token publish $fields
    } reason]} {$form.status configure -text $reason}
}
proc ::GX::FormalChartDialog::launch {d token action fields} {
    variable state;variable registrar
    if {![current $d $token] || [dict get $state($d) active] ne {}} return
    set form [dict get $state($d) form]
    set request [binary encode base64 -maxlen 0 [encoding convertto utf-8 [::GX::nativeWorkspaceJsonEncode [list object $fields]]]]
    dict set state($d) active [dict create action $action fields $fields request $request job {} cancel_requested 0]
    foreach widget {regime family dataset label} {$form.$widget configure -state disabled}
    $d.body.actions.create configure -state disabled;$d.body.actions.cancel configure -state normal
    $form.status configure -text {Preparing the registered chart Job…}
    set cmd [list {*}[auto_execok tclsh] $registrar $::GX::scriptDir [dict get $state($d) session] [dict get $state($d) device] [dict get $state($d) inode]]
    if {[catch {::GX::scriptJobAsync $cmd {} [list ::GX::FormalChartDialog::registered $d $token] {timeout_ms 30000}} reason]} {finish $d $token $reason}
}
proc ::GX::FormalChartDialog::registered {d token response} {
    variable state;variable admissions
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        if {[dict get $state($d) active cancel_requested]} {finish $d $token {Cancelled before Job submission.};return}
        set reg [dict get $response result];dict set state($d) registration $reg
        set opts [dict create session [dict get $state($d) session] expected_script [dict get $reg expected_script]]
        set admissions($token) [dict create session [dict get $state($d) session] sessionToken [dict get $state($d) sessionToken] device [dict get $state($d) device] inode [dict get $state($d) inode] cancel_requested 0]
        if {[catch {::GX::scriptJobSubmit [dict get $reg reference] [dict create chart_request [dict get $state($d) active request]] $opts [list ::GX::FormalChartDialog::admitted $d $token]} reason]} {unset admissions($token);error $reason}
    } reason]} {finish $d $token $reason}
}
proc ::GX::FormalChartDialog::admitted {d token response} {
    variable state;variable admissions
    if {![info exists admissions($token)]} return
    set custody $admissions($token);unset admissions($token)
    set stale [expr {[catch {::GX::interactiveDocumentSessionToken} now] || $now ne [dict get $custody sessionToken]}]
    if {[catch {file stat [dict get $custody session] identity}] || $identity(dev) ne [dict get $custody device] || $identity(ino) ne [dict get $custody inode]} {set stale 1}
    if {![current $d $token]} {
        if {($stale || [dict get $custody cancel_requested]) && ![catch {dict get $response ok} ok] && $ok && ![catch {dict get $response result id} job]} {catch {::GX::scriptJobCancel $job}}
        return
    }
    set form [dict get $state($d) form]
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set job [dict get $response result id];dict set state($d) active job $job
        dict set state($d) listener [::GX::_scriptJobSubscribeAdmitted $job [list ::GX::FormalChartDialog::event $d $token]]
        $form.status configure -text "Job $job submitted. Closing this dialog leaves the Job in Jobs."
        if {[dict get $state($d) active cancel_requested]} {catch {::GX::scriptJobCancel $job}}
    } reason]} {finish $d $token $reason}
}
proc ::GX::FormalChartDialog::cancel {d token} {
    variable state;variable admissions
    if {![current $d $token] || [dict get $state($d) active] eq {}} return
    set form [dict get $state($d) form]
    dict set state($d) active cancel_requested 1
    if {[info exists admissions($token)]} {dict set admissions($token) cancel_requested 1}
    set job [dict get $state($d) active job]
    if {$job ne {} && [catch {::GX::scriptJobCancel $job} reason]} {$form.status configure -text $reason;return}
    $form.status configure -text {Cancellation requested. The terminal Job outcome remains in Jobs.}
}
proc ::GX::FormalChartDialog::event {d token event} {
    variable state
    if {![current $d $token] || [dict get $state($d) active job] ne [dict get $event job_id]} return
    set form [dict get $state($d) form]
    if {![dict get $event terminal]} {$form.status configure -text "Job [dict get $event job_id]: [dict get $event state].";return}
    catch {::GX::scriptJobUnsubscribe [dict get $state($d) listener]};dict set state($d) listener {}
    if {[catch {::GX::scriptJobAsync [::GX::scriptJobCommand inspect [dict get $event job_id]] {} [list ::GX::FormalChartDialog::inspected $d $token]} reason]} {finish $d $token "Check Jobs for the terminal outcome. $reason"}
}
proc ::GX::FormalChartDialog::inspected {d token response} {
    variable state
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set result [dict get $response result];set reg [dict get $state($d) registration]
        if {[dict get $result id] ne [dict get $state($d) active job] || [dict get $result session] ne [dict get $state($d) session] || [dict get $result reference] ne [dict get $reg reference] || [dict get $result snapshot_validation] ne {verified} || [dict get $result source_sha256] ne [dict get $reg expected_script expected_sha256]} {error {The completed Job differs from the submitted chart client.}}
        dict set state($d) active committed [dict get $result published_datasets];dict set state($d) active terminal [dict get $result state]
        if {![dict exists $result parameters chart_request] || [dict get $result parameters chart_request] ne [dict get $state($d) active request]} {error {The inspected Job request differs from the submitted chart selection.}}
        ::GX::scriptJobAsync [::GX::scriptJobCommand log_read [dict get $result id] 0 262144 1] {} [list ::GX::FormalChartDialog::logged $d $token] {max_bytes 524288}
    } reason]} {finish $d $token $reason}
}
proc ::GX::FormalChartDialog::logged {d token response} {
    variable state
    if {![current $d $token]} return
    set form [dict get $state($d) form]
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set chunk [dict get $response result];set ticket [dict get $state($d) active]
        if {[dict get $ticket terminal] ne {COMPLETED}} {
            set reason "Job [dict get $ticket job]: [dict get $ticket terminal]."
            if {[dict get $chunk available]} {append reason "\n[string range [string trim [dict get $chunk content]] end-700 end]"}
            if {[llength [dict get $ticket committed]]} {append reason "\nCommitted Datasets: [join [dict get $ticket committed] {, }]."}
            error $reason
        }
        if {![dict get $chunk available] || ![regexp -line {^GXTXT_FORMAL_CHART ([A-Za-z0-9+/=]+)\r?$} [dict get $chunk content] -> raw]} {error {The completed chart Job has no readable result.}}
        set report [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [binary decode base64 -strict $raw]]]]
        if {[dict get $report action] ne [dict get $ticket action]} {error {The chart report belongs to another operation.}}
        if {[dict get $ticket action] eq {context}} {
            if {[llength [dict get $ticket committed]]} {error {A context Job unexpectedly published a Dataset.}}
            set context [dict get $report context]
            if {[dict get $context schema] ne {gxtxt.formal-chart.construction-context.v1} || [dict get $context constructible_definition_kind] ne {formal_relation}} {error {The provider returned an unsupported chart context.}}
            dict set state($d) context $context;dict set state($d) context_sha [dict get $report context_sha256]
            set labels {};foreach row [dict get $context chart regimes] {lappend labels "[string map {_ { }} [string totitle [dict get $row id]]] ([dict get $row panel] chart)"}
            if {![llength $labels]} {error {The provider returned no chart regimes.}}
            $form.regime configure -values $labels -state readonly;$form.regime current 0
            regimeChanged $d $token
            finish $d $token {Choose a regime, family and new Dataset ID.}
        } else {
            set target [lindex [dict get $ticket fields dataset_id] 1]
            set fields [dict get $ticket fields];set recipe [dict get $report recipe]
            set context [dict get $state($d) context];set selected [lindex [dict get $fields regime] 1];set selectedValue [lindex [dict get $fields value] 1]
            set matching {};foreach row [dict get $context chart regimes] {if {[dict get $row id] eq $selected} {lappend matching $row}}
            if {[llength $matching]!=1 || [dict get $recipe regime kind] ne {enum_member} || [dict get $recipe regime value_id] ne $selected || [dict get $recipe family value] != $selectedValue || [dict get $recipe family quantity] ne [dict get [lindex $matching 0] family_parameter] || [dict get $recipe family unit] ne [dict get [lindex $matching 0] family_unit] || ![regexp {^[0-9a-f]{64}$} [dict get $report carrier_sha256]] || [dict get $report publication_receipt dataset_id] ne $target || [dict get $report publication_receipt sha256] ne [dict get $report carrier_sha256]} {error {The chart result differs from the selected typed recipe or committed carrier.}}
            if {[dict get $report dataset_id] ne $target || [dict get $report context_sha256] ne [lindex [dict get $ticket fields context_sha256] 1] || [dict get $report label] ne [lindex [dict get $ticket fields label] 1] || [dict get $ticket committed] ne [list $target]} {error {The published Dataset differs from the submitted request. Check Jobs and the Dataset catalog.}}
            if {[catch {::GX::loadDatasetRegistry [dict get $state($d) session]} reason]} {error "The Dataset was published, but refreshing the Session failed: $reason"}
            finish $d $token "Published Dataset $target."
        }
    } reason]} {finish $d $token $reason}
}
proc ::GX::FormalChartDialog::finish {d token message} {
    variable state
    if {![current $d $token]} return
    if {[dict get $state($d) listener] ne {}} {catch {::GX::scriptJobUnsubscribe [dict get $state($d) listener]};dict set state($d) listener {}}
    set form [dict get $state($d) form]
    set ticket [dict get $state($d) active]
    if {$ticket ne {} && [dict get $ticket action] eq {publish} && ![string match {Published Dataset *} $message]} {
        if {[dict exists $ticket committed] && [llength [dict get $ticket committed]]} {
            if {![string match {*Committed Datasets:*} $message]} {append message "\nCommitted Datasets: [join [dict get $ticket committed] {, }]."}
        } elseif {[dict get $ticket job] ne {}} {append message "\nCheck Job [dict get $ticket job] and the Dataset catalog for any committed outcome."}
    }
    dict set state($d) active {}
    $d.body.actions.cancel configure -state disabled
    foreach widget {dataset label} {$form.$widget configure -state normal}
    if {[dict get $state($d) context] ne {}} {
        foreach widget {regime family} {$form.$widget configure -state readonly}
        $d.body.actions.create configure -state normal
    }
    $form.status configure -text $message
}
