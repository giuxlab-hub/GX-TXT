# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::LtspicePreview {
    variable designFile [file join [file dirname [info script]] .. source design.gxtxt-viewer]
    variable mounts {}
    variable serial 0
}

proc ::GX::LtspicePreview::get {object key {default {}}} {
    return [::GX::datasetPublicationV2DictDefault $object $key $default]
}

proc ::GX::LtspicePreview::preview {context} {
    return [dict create tabs [list [dict create id simulation label {LTspice Results} kind gui role complementary]]]
}

proc ::GX::LtspicePreview::status {host message} {
    ::GX::datasetPreviewGuiControlSet $host status $message
}

proc ::GX::LtspicePreview::roleIds {id group} {
    set roles {}
    foreach member [get $group members] {
        set dataset [dict get $member dataset_id]
        if {[::GX::datasetField $dataset id {}] eq {}} continue
        dict lappend roles [dict get $member role] $dataset
    }
    # Where several modes of one run were imported, prefer the active Dataset
    # and its immediate siblings over unrelated representations of that run.
    foreach role [dict keys $roles] {
        set ids [dict get $roles $role]
        set ordered {}
        foreach dataset $ids {
            if {$dataset eq $id || [string first "$id." $dataset]==0} {lappend ordered $dataset}
        }
        foreach dataset $ids {if {$dataset ni $ordered} {lappend ordered $dataset}}
        dict set roles $role $ordered
    }
    return $roles
}

proc ::GX::LtspicePreview::screen {number} {
    if {$number eq {}} {return {}}
    return [format %.7g $number]
}

proc ::GX::LtspicePreview::guiMount {host context} {
    variable designFile
    variable mounts
    set session $::GX::currentSession
    set id [dict get $context dataset_id]
    set metadata [::GX::datasetMetadataRead $session $id]
    set group {}
    if {[get $metadata ltspice.simulation_group] ne {}} {
        catch {set group [::GX::datasetGroupGet $session [dict get $metadata ltspice.simulation_group]]}
    }
    set roles [roleIds $id $group]
    set mode [get $metadata ltspice.mode]
    set waveform {}
    if {$mode in {full selected}} {
        set waveform [lindex [get $roles circuit.waveforms] 0]
    } elseif {$mode eq {final}} {
        set waveform [lindex [get $roles circuit.final_values] 0]
    }
    set waveInfo [expr {$waveform eq {} ? {} : [::GX::datasetMetadataRead $session $waveform]}]
    set measures {}; set series {}
    foreach candidate [get $roles circuit.measurements] {
        if {[string match *.measurement_series $candidate] && $series eq {}} {set series $candidate}
        if {[string match *.measurements $candidate] && $measures eq {}} {set measures $candidate}
    }
    set logId [get $metadata ltspice.log_dataset [lindex [get $roles circuit.log] 0]]
    if {$logId eq {}} {set logId [lindex [get $roles circuit.log] 0]}
    set net [get $metadata ltspice.netlist_dataset [lindex [get $roles circuit.netlist] 0]]
    if {$net eq {}} {set net [lindex [get $roles circuit.netlist] 0]}

    ::GX::viewerGuiDesignPreviewMount [::GX::viewerGuiDesignRead $designFile] $host ::GX::LtspicePreview::action
    set modeLabel [get {summary {Summary only} final {Final values} selected {Selected data} full {Full import}} $mode $mode]
    ::GX::datasetPreviewGuiControlSet $host header "[get $group display_name {LTspice Simulation}] · [get $metadata ltspice.analysis {Analysis unavailable}] · $modeLabel"
    set overview [list [list {Dataset} $id] [list {Import mode} $modeLabel]]
    foreach {label key} {{RAW file} raw {Original RAW bytes} raw_bytes {LOG file} log {Original LOG bytes} log_bytes
        {Available saved samples} available_samples {Imported samples} imported_samples {Identified runs} step_count
        {Imported numeric bytes} numeric_bytes {Simulation status} simulation_status} {
        set value [get $metadata ltspice.$key]
        if {$value ne {}} {lappend overview [list $label $value]}
    }
    set quantities [get $metadata ltspice.quantities]
    if {[llength $quantities]} {
        lappend overview [list {Available quantities} [join [lmap q $quantities {dict get $q name}] {; }]]
    }
    lappend overview [list {Original LOG Dataset} [expr {$logId eq {} ? {Unavailable} : $logId}]]         [list {Associated Netlist Dataset} [expr {$net eq {} ? {Unavailable} : $net}]]
    dict for {key value} [get $metadata ltspice.general] {
        if {$key eq {circuit}} {set value [file tail [string map [list \\ /] $value]]}
        lappend overview [list [string totitle $key] $value]
    }
    foreach run [lrange [get $metadata ltspice.runs] 0 99] {
        if {[dict exists $run axis_first]} {
            lappend overview [list "Run [dict get $run step] axis" "[screen [dict get $run axis_first]] to [screen [dict get $run axis_last]]"]
        }
    }
    ::GX::datasetPreviewGuiTableSet $host overview_table $overview
    ::GX::datasetPreviewGuiControlState $host netlist_button [dict create enabled [expr {$net ne {} && [::GX::datasetField $net id {}] ne {}}]]
    ::GX::datasetPreviewGuiControlState $host original_button [dict create enabled [expr {$logId ne {} && [::GX::datasetField $logId id {}] ne {}}]]

    set stepId [lindex [get $roles circuit.steps] 0]
    set samplingId [lindex [get $roles circuit.sampling] 0]
    set diagnostics [lindex [get $roles circuit.diagnostics] 0]
    mountTable $host steps_panel $session $stepId
    mountTable $host measure_panel $session $measures
    mountTable $host diagnostics_panel $session $diagnostics

    set columns {}
    dict for {vid column} [get $waveInfo ltspice.columns] {
        if {$vid ni {axis step}} {dict set columns [dict get $column label] $vid}
    }
    set runs {}
    set stats {}; set histogram {}
    foreach run [get $waveInfo ltspice.runs] {
        set step [dict get $run step]
        if {[dict get $run imported] > 0} {dict set runs $step [dict merge $run [dict create dataset $waveform]]}
        set sampling [get $run sampling]
        if {$sampling eq {} || [llength $stats]>=1000} continue
        lappend stats [list $step [screen [get $sampling minimum]] [screen [get $sampling maximum]]             [screen [get $sampling mean]] [dict get $sampling positive_intervals] [dict get $sampling zero_intervals]]
        foreach bin [dict get $sampling bins] {
            set decade [dict get $bin decade]
            if {[llength $histogram]<1000} {lappend histogram [list $step "10^$decade to 10^[expr {$decade+1}]" [dict get $bin count]]}
        }
    }
    if {[dict exists $waveInfo ltspice.current_run]} {
        set family [get $waveInfo ltspice.wave_family [regsub {\.run[0-9]+$} $waveform {}]]
        foreach candidate [get $roles circuit.waveforms] {
            if {$candidate eq $waveform} continue
            set sibling [::GX::datasetMetadataRead $session $candidate]
            if {[get $sibling ltspice.wave_family [regsub {\.run[0-9]+$} $candidate {}]] ne $family} continue
            foreach run [get $sibling ltspice.runs] {
                if {[dict get $run imported]>0} {
                    dict set runs [dict get $run step] [dict merge $run [dict create dataset $candidate]]
                }
            }
        }
    }
    ::GX::datasetPreviewGuiTableSet $host sampling_stats $stats
    ::GX::datasetPreviewGuiTableSet $host sampling_histogram $histogram
    set selectionX {}; set selectionY {}
    if {$series ne {}} {
        foreach variable [::GX::datasetVariableSchemaV3 $series] {
            set key [dict get $variable variable_id]
            set label [get $variable display_label $key]
            if {$key eq {step} || [regexp {^p[0-9]+$} $key]} {dict set selectionX $label $key}
            if {[regexp {^m[0-9]+$} $key]} {dict set selectionY $label $key}
        }
        ::GX::datasetPreviewGuiChoicesSet $host measure_x [dict keys $selectionX]
        ::GX::datasetPreviewGuiChoicesSet $host measure_y [dict keys $selectionY]
    }
    ::GX::datasetPreviewGuiControlState $host measure_button [dict create enabled [expr {[dict size $selectionX] && [dict size $selectionY]}]]
    foreach control {sampling_count_button sampling_spacing_button} {
        ::GX::datasetPreviewGuiControlState $host $control [dict create enabled [expr {$samplingId ne {}}]]
    }
    set canPlot [expr {$waveform ne {} && [dict size $columns] && [dict size $runs] && [dict exists $waveInfo ltspice.columns axis]}]
    if {$canPlot} {
        ::GX::datasetPreviewGuiChoicesSet $host quantity [dict keys $columns]
        ::GX::datasetPreviewGuiChoicesSet $host run [lsort -integer [dict keys $runs]]
        if {[dict exists $waveInfo ltspice.current_run]} {
            ::GX::datasetPreviewGuiControlSet $host run [dict get $waveInfo ltspice.current_run]
        }
    }
    ::GX::datasetPreviewGuiControlState $host draw_button [dict create enabled $canPlot]
    foreach control {first_row row_length} {
        ::GX::datasetPreviewGuiControlState $host $control [dict create enabled $canPlot]
    }
    ::GX::datasetPreviewGuiControlState $host exact_button [dict create enabled [expr {$waveform ne {}}]]
    set notice [expr {$mode eq {final} ? {Final values are the last saved samples for each run.} : \
        {Leave the row fields blank to plot the whole run. Enter a row range to inspect a smaller window.}}]
    ::GX::datasetPreviewGuiControlSet $host wave_notice $notice
    dict set mounts $host [dict create group [get $group group_id] wave $waveform columns $columns runs $runs series $series \
        measure_x $selectionX measure_y $selectionY log $logId netlist $net \
        analysis [get $waveInfo ltspice.analysis] sampling $samplingId windows {}]
    set notebook [::GX::datasetPreviewGuiControlConfigure $host main_tabs {}]
    bind $notebook <<NotebookTabChanged>> +[list after idle ::GX::datasetPreviewLiveNavigationRefresh]
    foreach {tab visible} [list waveform_tab [expr {$waveform ne {}}] sampling_tab [llength $stats] steps_tab [expr {$stepId ne {}}]         measurements_tab [expr {$measures ne {}}] diagnostics_tab [expr {$diagnostics ne {} || $logId ne {}}]] {
        if {!$visible} {catch {$notebook hide [::GX::datasetPreviewGuiControlConfigure $host $tab {}]}}
    }
    set message [expr {$mode eq {full} ? {Full RAW import · original saved samples} : "Partial RAW import · $modeLabel"}]
    foreach warning [get $metadata ltspice.warnings] {append message " · $warning"}
    dict set mounts $host import_status $message
    status $host $message
}

proc ::GX::LtspicePreview::mountTable {host panel session dataset} {
    if {$dataset eq {}} return
    set parent [::GX::datasetPreviewGuiControlConfigure $host $panel {}]
    # Load only the tab being shown. The idle callback also lets the module
    # actor return before the ordinary paged table enters its read owner.
    set load [list ::GX::LtspicePreview::mountTableAfter $host $parent $session $dataset]
    bind $parent <Map> +[list after idle $load]
}

proc ::GX::LtspicePreview::mountTableAfter {host parent session dataset} {
    variable mounts
    if {![dict exists $mounts $host] || $::GX::currentSession ne $session ||
        ![winfo exists $parent] || ![winfo viewable $parent] || [winfo exists $parent.table]} return
    set table [::GX::datasetPreviewCreateTable $parent.table $session $dataset]
    if {![winfo exists $table]} return
    pack $table -fill both -expand 1
    set tree $table.tree
    foreach column {message expression directive condition reported} {
        if {$column in [$tree cget -columns]} {$tree column $column -width 290 -stretch 1}
    }
}

proc ::GX::LtspicePreview::window {host title} {
    variable mounts; variable serial
    set w .gxLtspicePreview[incr serial]
    toplevel $w
    wm title $w $title
    wm geometry $w 960x580
    bind $w <Escape> [list destroy $w]
    dict lappend mounts $host windows $w
    return $w
}

proc ::GX::LtspicePreview::nativePlot {w dataset x y title logarithmic {kind line_marker} {yLog 0} {step {}}} {
    ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
    set spec [::GX::PlotDatasetAPIv4::newSpec -title $title]
    set panel [lindex [dict get $spec panels] 0]
    if {$logarithmic} {dict set panel axes x scale log}
    if {$yLog} {dict set panel axes y_left scale log}
    set series {}
    set styles {{line_style solid marker circle} {line_style dashed marker square} {line_style dotted marker diamond}}
    if {[llength $y]>1} {dict set spec native_presentation legend placement below}
    foreach variable $y {
        set schema [::GX::datasetVariableV3ById $dataset $variable]
        set specSeries [dict create id $variable dataset_id $dataset x_variable_id $x y_variable_id $variable \
            axis left kind $kind label [get $schema display_label $variable]]
        if {[llength $y]>1} {dict set specSeries style [lindex $styles [llength $series]]}
        if {$step ne {}} {
            dict set specSeries row_filters [list [dict create filter_variable_id step predicate exact_equal value $step]]
        }
        lappend series $specSeries
    }
    dict set panel series $series
    dict set spec panels [list $panel]
    if {[winfo exists $w.plot]} {
        ::GX::PlotDatasetAPIv4::widgetConfigure $w.plot $spec {retain_presentation 1}
    } else {
        set plot [::GX::PlotDatasetAPIv4::widgetCreate $w.plot $spec {retain_presentation 1}]
        pack $plot -fill both -expand 1
    }
}

proc ::GX::LtspicePreview::cancelWaveform {host} {
    variable mounts
    if {[dict exists $mounts $host waveform_after]} {
        after cancel [dict get $mounts $host waveform_after]
        dict unset mounts $host waveform_after
    }
    dict unset mounts $host waveform_request
    if {[dict exists $mounts $host waveform_ticket]} {
        set ticket [dict get $mounts $host waveform_ticket]
        dict unset mounts $host waveform_ticket
        catch {::GX::datasetPreviewGuiCacheCancel $host $ticket}
    }
}
proc ::GX::LtspicePreview::waveformCurrent {host request panel} {
    variable mounts
    expr {[dict exists $mounts $host waveform_request] &&
        [dict get $mounts $host waveform_request] eq $request && [winfo exists $panel]}
}
proc ::GX::LtspicePreview::scheduleWaveform {host panel dataset quantity run logarithmic kind selection} {
    variable mounts
    variable serial
    cancelWaveform $host
    set request [incr serial]
    dict set mounts $host waveform_request $request
    set title "LTspice waveform · Run $run"
    if {$selection eq {}} {
        set command [list ::GX::LtspicePreview::drawWaveform $host $request $panel $dataset $quantity $title $logarithmic $kind 0]
    } else {
        set command [list ::GX::LtspicePreview::prepareWaveform $host $request $panel $title $logarithmic $kind $selection]
    }
    status $host "Preparing waveform for run $run…"
    # Start the read after the action returns to the host event loop.
    dict set mounts $host waveform_after [after idle $command]
}
proc ::GX::LtspicePreview::prepareWaveform {host request panel title logarithmic kind selection} {
    variable mounts
    if {![waveformCurrent $host $request $panel]} return
    dict unset mounts $host waveform_after
    set callback [list ::GX::LtspicePreview::waveformReady $host $request $panel $title $logarithmic $kind]
    if {[catch {::GX::datasetPreviewGuiCachedCurvesRequest $host $callback $selection} result]} {
        waveformFinished $host $request $panel $result
    } elseif {[waveformCurrent $host $request $panel]} {
        dict set mounts $host waveform_ticket [dict get $result ticket]
    }
}
proc ::GX::LtspicePreview::waveformReady {host request panel title logarithmic kind receipt} {
    variable mounts
    if {![waveformCurrent $host $request $panel]} return
    dict unset mounts $host waveform_ticket
    if {[dict get $receipt status] ne {ready}} {
        waveformFinished $host $request $panel [dict get $receipt message]
        return
    }
    set modelKey [list [dict get $receipt key] $title $logarithmic $kind]
    set cacheLabel [expr {[dict get $receipt cache_hit] ? { · Cache hit} : {}}]
    set message "$title · [dict get $receipt total_rows] saved rows$cacheLabel"
    if {[winfo exists $panel.plot] && [get $mounts $host waveform_model_key] eq $modelKey} {
        waveformFinished $host $request $panel {} $message
        return
    }
    if {[catch {
        if {[dict get $receipt displayed_points]==0} {error {No finite samples are available in the selected window.}}
        set model [dict get $receipt model]
        dict set model title $title
        set panels {}
        foreach plot [dict get $model panels] {
            if {$logarithmic} {
                # The prepared linear padding can cross zero even when all
                # saved frequencies are positive. Use the actual curve bounds.
                set series [lindex [dict get $plot series] 0]
                lassign [dict get $series full_bounds] first yMin last
                if {$first<=0} {
                    # A zero-frequency sample cannot appear on a log axis.
                    set first Inf
                    foreach point [dict get $series points] {
                        set x [lindex $point 0]
                        if {$x>0 && $x<$first} {set first $x}
                    }
                }
                if {$first>0 && $last>=$first} {
                    if {$first==$last} {
                        set first [expr {$first/1.05}]
                        set last [expr {$last*1.05}]
                    }
                    dict set plot axes x scale log
                    dict set plot axes x min $first
                    dict set plot axes x max $last
                }
            }
            dict set plot series [lmap series [dict get $plot series] {dict replace $series kind $kind}]
            lappend panels $plot
        }
        dict set model panels $panels
        ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
        set options {prepared_model 1 retain_presentation 1}
        if {[winfo exists $panel.plot]} {
            ::GX::PlotDatasetAPIv4::widgetConfigure $panel.plot $model $options
        } else {
            ::GX::PlotDatasetAPIv4::widgetCreate $panel.plot $model $options
            pack $panel.plot -fill both -expand 1
        }
    } reason]} {
        waveformFinished $host $request $panel $reason
        return
    }
    dict set mounts $host waveform_model_key $modelKey
    waveformFinished $host $request $panel {} $message
}
proc ::GX::LtspicePreview::waveformFinished {host request panel {failure {}} {message {}}} {
    variable mounts
    if {![waveformCurrent $host $request $panel]} return
    dict unset mounts $host waveform_request
    if {$failure ne {}} {
        status $host "Waveform preview unavailable: $failure"
        return
    }
    if {$message eq {}} {set message [dict get $mounts $host import_status]}
    status $host $message
    bind $panel.plot <Map> {after idle ::GX::datasetPreviewLiveNavigationRefresh}
    after idle ::GX::datasetPreviewLiveNavigationRefresh
}
proc ::GX::LtspicePreview::drawWaveform {host request panel dataset quantity title logarithmic kind retries} {
    variable mounts
    if {![waveformCurrent $host $request $panel]} return
    dict unset mounts $host waveform_model_key
    dict unset mounts $host waveform_after
    set failed [catch {nativePlot $panel $dataset axis $quantity $title $logarithmic $kind} reason options]
    if {![waveformCurrent $host $request $panel]} return
    if {$failed && [get $options -errorcode] eq {GXTXT SCIENTIFIC_READ BUSY} && $retries < 200} {
        dict set mounts $host waveform_after [after 150 [list ::GX::LtspicePreview::drawWaveform \
            $host $request $panel $dataset $quantity $title $logarithmic $kind [expr {$retries+1}]]]
        status $host {Waiting for the current Dataset read…}
        return
    }
    waveformFinished $host $request $panel [expr {$failed ? $reason : {}}]
}

proc ::GX::LtspicePreview::original {host dataset} {
    set w [window $host {Original LTspice LOG}]
    ::GX::sourceSurfaceCreate $w.source {mode read_only language plaintext notice {Original LTspice LOG}}
    pack $w.source -fill both -expand 1
    ttk::frame $w.bar
    ttk::button $w.bar.previous -text Previous -command [list ::GX::LtspicePreview::logPage $w $dataset -1]
    ttk::button $w.bar.next -text Next -command [list ::GX::LtspicePreview::logPage $w $dataset 1]
    ttk::label $w.bar.status
    ttk::button $w.bar.close -text Close -command [list destroy $w]
    pack $w.bar.previous $w.bar.next $w.bar.status -side left -padx 8
    pack $w.bar.close -side right -padx 8
    pack $w.bar -side bottom -fill x
    set ::GX::LtspicePreview::logOffsets($w) 0
    bind $w <Destroy> [list ::GX::LtspicePreview::logClosed $w %W]
    logPage $w $dataset 0
}

proc ::GX::LtspicePreview::logClosed {window widget} {
    if {$window eq $widget} {unset -nocomplain ::GX::LtspicePreview::logOffsets($window)}
}

proc ::GX::LtspicePreview::logPage {w dataset offset} {
    variable logOffsets
    set path [dict get [::GX::sessionInspectionDatasetPayload $dataset] path]
    set encoding [get [::GX::datasetMetadataRead $::GX::currentSession $dataset] text.encoding utf-8]
    set length [file size $path]
    set stride 32768
    set index [expr {max(0,min(($length-1)/$stride,$logOffsets($w)+$offset))}]
    set start [expr {$index*$stride}]
    set fd [open $path rb]
    try {seek $fd $start;set bytes [read $fd $stride]} finally {close $fd}
    if {$encoding in {utf-16-le utf-16-be}} {
        set codec [expr {$encoding eq {utf-16-le} ? {utf-16le} : {utf-16be}}]
        if {$codec ni [encoding names]} {set codec [expr {$encoding eq {utf-16-le} ? {unicode} : {unicodeBig}}]}
    } else {set codec utf-8}
    set display [string map [list \ufeff {} \r\n \n \r \n] [encoding convertfrom $codec $bytes]]
    ::GX::sourceSurfaceSet $w.source $display
    set logOffsets($w) $index
    $w.bar.status configure -text "Bytes [expr {$start+1}]–[expr {min($start+$stride,$length)}] of $length"
    $w.bar.previous state [expr {$index ? {!disabled} : {disabled}}]
    $w.bar.next state [expr {$start+$stride<$length ? {!disabled} : {disabled}}]
}

proc ::GX::LtspicePreview::action {host event} {
    variable mounts
    if {![dict exists $mounts $host]} return
    set local [dict get $mounts $host]
    if {[catch {
        switch -- [dict get $event control_id] {
            draw_button {
                set quantity [::GX::datasetPreviewGuiControlGet $host quantity]
                set runId [::GX::datasetPreviewGuiControlGet $host run]
                if {![dict exists $local columns $quantity]} {error {Choose an available waveform quantity.}}
                if {![dict exists $local runs $runId]} {error {Choose an available simulation run.}}
                set y [dict get $local columns $quantity]
                set run [dict get $local runs $runId]
                set wave [dict get $run dataset]
                set count [dict get $run imported]
                set start [dict get $run start_row]
                set first [string trim [::GX::datasetPreviewGuiControlGet $host first_row]]
                set length [string trim [::GX::datasetPreviewGuiControlGet $host row_length]]
                if {$first ne {} || $length ne {}} {
                    if {$first eq {}} {set first 1}
                    if {![string is entier -strict $first] || $first<1 || $first>$count} {
                        error {First row must be within the selected run, starting at row 1.}
                    }
                    incr start [expr {$first-1}]
                    incr count [expr {1-$first}]
                    if {$length ne {}} {
                        if {![string is entier -strict $length] || $length<1 || $length>$count} {
                            error {The requested row count must fit within the selected run.}
                        }
                        set count $length
                    }
                }
                set selection {}
                if {$count>4096 || $start!=0 || $count!=[::GX::datasetField $wave row_count 0]} {
                    set window [dict create mode rows x_variable_id axis y_variable_id $y start $start count $count]
                    set selection [dict create dataset_id $wave group_id [dict get $local group] source_window $window]
                }
                set panel [::GX::datasetPreviewGuiControlConfigure $host wave_panel {}]
                scheduleWaveform $host $panel $wave $y $runId [expr {[dict get $local analysis] in {AC Noise}}]                     [expr {$count==1 ? {line_marker} : {line}}] $selection
            }
            exact_button {
                set wave [dict get $local wave]
                if {[dict size [dict get $local runs]]} {
                    set run [::GX::datasetPreviewGuiControlGet $host run]
                    if {[dict exists $local runs $run]} {set wave [dict get $local runs $run dataset]}
                }
                set table [::GX::datasetPreviewOpenTable $wave].table.tree
                set minimum [expr {20+[font measure TkDefaultFont {-1.23456789012345678e-308}]}]
                foreach column [$table cget -columns] {
                    if {[$table column $column -width]<$minimum} {$table column $column -width $minimum}
                }
            }
            measure_button {
                set x [dict get $local measure_x [::GX::datasetPreviewGuiControlGet $host measure_x]]
                set y [dict get $local measure_y [::GX::datasetPreviewGuiControlGet $host measure_y]]
                set w [window $host {LTspice Measurements}]
                try {nativePlot $w [dict get $local series] $x $y {LTspice Measurements} 0} on error {message options} {
                    destroy $w
                    return -options $options $message
                }
            }
            sampling_count_button - sampling_spacing_button {
                set step {}
                if {[dict size [dict get $local runs]]} {set step [::GX::datasetPreviewGuiControlGet $host run]}
                set count [expr {[dict get $event control_id] eq {sampling_count_button}}]
                set title [expr {$count ? {Saved samples by coordinate interval} : {Saved-sample intervals by coordinate interval}}]
                set y [expr {$count ? {count} : {minimum mean maximum}}]
                set w [window $host $title]
                try {nativePlot $w [dict get $local sampling] first $y $title 0 line_marker [expr {!$count}] $step} \
                on error {message options} {
                    destroy $w
                    return -options $options $message
                }
            }
            original_button {original $host [dict get $local log]}
            netlist_button {::GX::datasetPreviewGuiSelectDataset $host [dict get $local netlist]}
        }
    } message options]} {
        if {[dict get $options -code] ni {0 2}} {return -options $options $message}
    }
}

proc ::GX::LtspicePreview::guiDispose {host context reason} {
    variable mounts
    if {![dict exists $mounts $host]} return
    cancelWaveform $host
    foreach w [dict get $mounts $host windows] {if {[winfo exists $w]} {destroy $w}}
    dict unset mounts $host
}
