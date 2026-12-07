# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::LtspiceResults {
    variable executable [file join [file dirname [info script]] ltspice-results]
}

proc ::GX::LtspiceResults::get {object key {default {}}} {
    if {[dict exists $object $key]} {return [dict get $object $key]}
    return $default
}

proc ::GX::LtspiceResults::config {request key} {
    set cfg [dict get $request config]
    return [get $cfg $key [::GX::moduleConfigField acq.ltspice_results $key default {}]]
}

proc ::GX::LtspiceResults::adjacent {root extensions} {
    foreach extension $extensions {
        foreach suffix [list $extension [string toupper $extension]] {
            if {[file isfile "$root.$suffix"]} {return [file normalize "$root.$suffix"]}
        }
    }
    return {}
}

proc ::GX::LtspiceResults::sources {request} {
    set source [dict get $request source_path]
    set suffix [string tolower [file extension $source]]
    set root [file rootname $source]
    set raw {}; set log {}; set netlist {}; set warnings {}
    set mode [dict get {{Summary only} summary {Final values} final {Selected data} selected {Full import} full} [config $request mode]]
    if {$suffix eq {.raw}} {
        set raw $source
        set log [adjacent $root log]
        if {[config $request log_path] ne {}} {
            set log [file normalize [config $request log_path]]
            if {![file isfile $log]} {error {The selected companion LOG does not exist.}}
        } elseif {$log ne {} && abs([file mtime $log]-[file mtime $raw])>600} {
            # Same-stem files from another run can remain beside a new result.
            # An explicit LOG selection permits pairing copied/archived files.
            lappend warnings {An adjacent LOG has a different modification time. Select it explicitly to associate it.}
            set log {}
        }
    } elseif {$suffix eq {.log}} {
        set log $source
        set mode summary
        set raw [adjacent $root raw]
        if {$raw ne {} && abs([file mtime $log]-[file mtime $raw])>600} {set raw {}}
    } else {error {Select an LTspice .raw or .log file.}}
    if {[config $request associate_netlist]} {
        set netlist [adjacent $root {net cir}]
        if {$netlist ne {} && [file mtime $netlist]>[file mtime $source]+2} {
            lappend warnings {The adjacent netlist is newer than the simulation result.}
            set netlist {}
        }
    }
    return [dict create source $source raw $raw log $log netlist $netlist mode $mode suffix $suffix warnings $warnings]
}

proc ::GX::LtspiceResults::options {request mode} {
    set optionalRaw [expr {[string equal -nocase [file extension [dict get $request source_path]] .log] ? 1 : 0}]
    set options [dict create mode [list text $mode] optional_raw [list text $optionalRaw]]
    foreach name {quantities steps minimum maximum} {
        dict set options $name [list text [config $request $name]]
    }
    return [::GX::nativeWorkspaceJsonEncode [list object $options]]
}

proc ::GX::LtspiceResults::nativeCommand {operation request paths directory} {
    variable executable
    if {![file executable $executable]} {error {Build the LTspice C++ reader using the module Makefile.}}
    return [list $executable $operation [dict get $paths raw] [dict get $paths log] [dict get $paths netlist] \
        $directory [options $request [dict get $paths mode]]]
}

proc ::GX::LtspiceResults::prepareWorker {request directory} {
    set paths [sources $request]
    set raw [dict get $paths raw]
    # Tiny or summary-only imports spend their time in publication. A Netlist
    # association can change parser inputs after the Registry is acquired.
    if {[dict get $paths suffix] ne {.raw} || [dict get $paths mode] ni {full selected} ||
        [config $request netlist_dataset] ne {} ||
        ([config $request associate_netlist] && [dict get $paths netlist] ne {}) ||
        [file size $raw]<1048576} {return {}}
    set inputs [list $raw]
    set log [dict get $paths log]
    if {$log ne {}} {lappend inputs $log}
    # The reader holds bounded RAW blocks and per-column buffers before each
    # flush. Charge a conservative reservation as input width and size grow.
    set memory [expr {64+min(256,([file size $raw]+1048575)/1048576)}]
    return [dict create command [nativeCommand import $request $paths $directory] \
        signature [nativeCommand import $request $paths {}] inputs $inputs ram_mib $memory \
        scratch_bytes [expr {2*[file size $raw]}]]
}

proc ::GX::LtspiceResults::native {operation request paths {directory {}}} {
    if {$operation eq {inspect}} {
        # The preliminary view needs a bounded LOG survey and RAW header only.
        set raw [exec {*}[nativeCommand inspect $request $paths {}]]
    } else {
        set usingPrepared 0
        if {[info commands ::GX::_acquisitionManagedAdoptPreparedWorker] ne {}} {
            set usingPrepared [::GX::_acquisitionManagedAdoptPreparedWorker \
                [nativeCommand import $request $paths {}] $directory]
        }
        if {!$usingPrepared} {
            ::GX::acquisitionHandlerExecuteWorker [nativeCommand import $request $paths $directory] $request
        }
        set fd [open [file join $directory result.json] r]
        try {fconfigure $fd -encoding utf-8; set raw [read $fd]} finally {close $fd}
    }
    return [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $raw]]
}

proc ::GX::LtspiceResults::inspect {request} {
    if {[catch {
        set paths [sources $request]
        set report [native inspect $request $paths]
        set log [get $report log]
        set raw [get $report raw]
        set mode [dict get $paths mode]
        set source [dict get $paths source]
        set details [dict create Filename [file tail $source] {File size (bytes)} [file size $source]             {Import mode} [dict get {summary {Summary only} final {Final values} selected {Selected data} full {Full import}} $mode]             {LOG file} [expr {[dict get $paths log] eq {} ? {Unavailable} : [file tail [dict get $paths log]]}]             Netlist [expr {[dict get $paths netlist] eq {} ? {Unavailable} : [file tail [dict get $paths netlist]]}]]
        set logged [get $log step_count [llength [get $log steps]]]
        if {$raw ne {}} {
            set quantities [lmap quantity [dict get $raw quantities] {dict get $quantity name}]
            dict set details {Analysis type} [dict get $raw analysis]
            dict set details {Saved samples} [dict get $raw available_samples]
            dict set details {RAW layout} [expr {[dict get $raw fast_access] ? {Fast Access} : {Standard binary}}]
            dict set details {Electrical quantities} [expr {[llength $quantities]-([dict get $raw has_axis] ? 1 : 0)}]
            dict set details Quantities [join $quantities {; }]
            set steps [expr {[dict get $raw stepped] && ![dict get $raw has_axis] ?
                [dict get $raw available_samples] :
                $logged ? $logged : [dict get $raw stepped] ? {Determined from the RAW axis during import} : 1}]
            dict set details {Simulation runs} $steps
            set width 0
            set chosen [lmap name [split [config $request quantities] {;}] {string tolower [string trim $name]}]
            foreach quantity [dict get $raw quantities] {
                if {$mode ne {selected} || $chosen eq {{}} || [dict get $quantity coordinate] ||
                    [string tolower [dict get $quantity name]] in $chosen} {incr width [dict get $quantity output_bytes]}
            }
            if {[dict get $raw stepped] || $mode eq {final}} {incr width 8}
            set bytes [expr {$width*[dict get $raw available_samples]}]
            if {$mode eq {selected}} {
                set ratio 1.0
                    if {[string is integer -strict $steps] && [config $request steps] ne {}} {
                        set ratio [expr {$ratio * min(1.0, double([llength [regexp -all -inline {\d+} [config $request steps]]])/$steps)}]
                }
                set bytes "[format %.2f [expr {$bytes*$ratio/1048576.0}]] MiB before interval filtering"
                if {[config $request minimum] ne {} || [config $request maximum] ne {}} {
                    append bytes {; exact interval count is determined during import}
                }
            } elseif {$mode eq {final}} {
                set bytes [expr {[string is integer -strict $steps] ? "$steps rows · [expr {$steps*$width}] bytes" : "$width bytes per run"}]
            } elseif {$mode eq {summary}} {set bytes {0 waveform bytes}} else {
                set bytes "[format %.2f [expr {$bytes/1048576.0}]] MiB of canonical values before storage overhead"
            }
            dict set details {Estimated numerical data} $bytes
        } else {
            dict set details {Reported steps} $logged
            dict set details {Estimated numerical data} {0 waveform bytes}
        }
        set warnings [dict get $paths warnings]
        if {[get $report warning] ne {}} {lappend warnings [get $report warning]}
        if {$mode eq {summary} && [dict get $paths log] eq {}} {
            lappend warnings {The RAW header is available. Measurements and solver diagnostics require the LOG.}
        }
    } message]} {
        return [dict create recognized 0 warnings [list $message] preview_metadata [dict create Diagnostic $message]]
    }
    set format [expr {[dict get $paths suffix] eq {.raw} ? {ltspice.raw} : {ltspice.log}}]
    return [dict create recognized 1 format $format variables {} preview_rows {}         metadata $details preview_metadata $details preview_kind metadata warnings $warnings]
}

proc ::GX::LtspiceResults::link {session paths request} {
    if {![config $request associate_netlist]} {return {}}
    set chosen [config $request netlist_dataset]
    set netlist [dict get $paths netlist]
    if {$chosen ne {}} {
        if {[::GX::datasetField $chosen contract {}] ne {circuit.netlist}} {
            error {The selected Dataset ID does not identify a Netlist Dataset.}
        }
        return $chosen
    }
    if {$netlist eq {}} {return {}}
    set candidates {}
    set sha [::GX::sha256File $netlist]
    foreach id [::GX::sessionInspectionDatasetIds $session] {
        if {[::GX::datasetField $id contract {}] eq {circuit.netlist} &&
            [::GX::datasetField $id source_original_path {}] eq $netlist &&
            [::GX::datasetField $id source_sha256 {}] eq $sha} {
            lappend candidates $id
        }
    }
    return [expr {[llength $candidates]==1 ? [lindex $candidates 0] : {}}]
}

proc ::GX::LtspiceResults::csvLine {row} {
    return [join [lmap cell $row {
        set clean [string map [list \r { } \n { } \" {""}] $cell]
        format {"%s"} $clean
    }] ,]
}

proc ::GX::LtspiceResults::table {directory id fields rows metadata role} {
    set relative "$id.csv"
    set names {}; set units {}; set roles {}; set schemas {}; set column 0
    foreach field $fields {
        lassign $field key label dtype unit
        incr column
        set semantic [expr {$dtype eq {string} ? {label} : {measure}}]
        lappend names $key; lappend units $unit; lappend roles $semantic
        set valueKind [expr {$dtype eq {string} ? {text} : {number}}]
        lappend schemas [dict create variable_id $key canonical $key display_label $label \
            source_column $column dtype $dtype value_kind $valueKind unit $unit semantic_role $semantic]
    }
    set fd [open [file join $directory $relative] {WRONLY CREAT EXCL}]
    try {
        fconfigure $fd -encoding utf-8 -translation lf
        puts $fd [csvLine $names]
        foreach row $rows {puts $fd [csvLine $row]}
    } finally {close $fd}
    dict set metadata ltspice.role $role
    return [dict create dataset_id $id contract table.generic format csv path $relative variables $names         units $units semantic_roles $roles variable_schema $schemas declared_value_types 1 row_count [llength $rows] source {LTspice simulation}         provenance {LTspice RAW header and original LOG observations} structured_metadata $metadata]
}

proc ::GX::LtspiceResults::groupId {paths} {
    # Prefer the exact RAW inode/revision as the shared run anchor. Standalone
    # LOG imports have the LOG revision as their own anchor until explicitly linked.
    set path [dict get $paths raw]
    if {$path eq {}} {set path [dict get $paths log]}
    file stat $path info
    set token [list $path $info(dev) $info(ino) $info(size) $info(mtime) $info(ctime)]
    set digest [::GX::datasetStorageSha256Text $::GX::currentSession $token]
    return "ltspice.[string range $digest 0 23]"
}

proc ::GX::LtspiceResults::copyLog {directory id path metadata} {
    set relative "$id.log"
    set fd [open $path rb]
    try {
        # A companion LOG can be selected through a filesystem link. Preserve
        # its bytes in an owned file rather than publishing the link itself.
        set header [read $fd 6]
        set output [open [file join $directory $relative] {WRONLY CREAT EXCL} 0600]
        try {
            fconfigure $output -translation binary
            puts -nonewline $output $header
            fcopy $fd $output
        } finally {close $output}
    } finally {close $fd}
    set prefix [binary encode hex $header]
    set encoding utf-8
    if {[string match fffe* $prefix] || [string range $prefix 2 3] eq {00}} {set encoding utf-16-le}
    if {[string match feff* $prefix]} {set encoding utf-16-be}
    dict set metadata ltspice.role log
    dict set metadata text.encoding $encoding
    dict set metadata text.language plaintext
    dict set metadata text.original_filename [file tail $path]
    return [dict create dataset_id $id contract document.text format txt path $relative variables {} units {}         semantic_roles {} source {LTspice LOG} storage_kind text media_type text/plain         provenance {Original LTspice LOG bytes} structured_metadata $metadata]
}

# Resolve hierarchy only when every named instance has one exact definition.
# The instance path differentiates nodes in repeated subcircuit definitions.
proc ::GX::LtspiceResults::circuitObject {index scope name kind} {
    set segments [split [string tolower $name] :]
    set path {}
    foreach segment [lrange $segments 0 end-1] {
        set hits [get [dict get $index components] [list $scope $segment]]
        if {[llength $hits]!=1} {return {}}
        set instance [lindex $hits 0]
        set definition [get $instance reference]
        if {[get $definition kind] ne {subcircuit} || [get $definition definition_id] eq {}} {return {}}
        lappend path [dict get $instance id]
        set scope [dict get $definition definition_id]
    }
    set tail [lindex $segments end]
    set definitions [dict get $index $kind]
    set hits [get $definitions [list $scope $tail]]
    if {![llength $hits] && $kind eq {nodes}} {
        set hits [get $definitions [list [dict get $index global] $tail]]
        if {[llength $hits]} {set path {}}
    }
    if {[llength $hits]!=1} {return {}}
    return [dict create object [lindex $hits 0] instance_path $path]
}

proc ::GX::LtspiceResults::quantityLinks {session id raw} {
    if {$id eq {} || $raw eq {}} {return {}}
    ::GX::modulePublicApiActivate contract.netlist NETLIST_DATASET_API_v1
    set netlist [dict get [::GX::NetlistDataset::read $id $session] netlist]
    set main {}; set global {}
    foreach scope [dict get $netlist scopes] {
        switch -- [dict get $scope kind] {
            circuit {set main [dict get $scope id]}
            global {set global [dict get $scope id]}
        }
    }
    if {$main eq {}} {return {}}
    set nodes {}; set components {}; set links {}
    foreach n [dict get $netlist nodes] {
        dict lappend nodes [list [dict get $n scope_id] [string tolower [dict get $n name]]] $n
    }
    foreach c [dict get $netlist components] {
        dict lappend components [list [dict get $c scope_id] [string tolower [dict get $c identifier]]] $c
    }
    set index [dict create nodes $nodes components $components global $global]
    foreach quantity [dict get $raw quantities] {
        set name [dict get $quantity name]
        if {[regexp -nocase {^V\(([^,()]+)(?:,([^,()]+))?\)$} $name -> first second]} {
            set a [circuitObject $index $main $first nodes]
            set b [circuitObject $index $main $second nodes]
            if {$a ne {} && ($second eq {} || $b ne {})} {
                set link [dict create kind node positive [dict get $a object id] positive_instance_path [dict get $a instance_path]]
                if {$b ne {}} {
                    dict set link negative [dict get $b object id]
                    dict set link negative_instance_path [dict get $b instance_path]
                }
                dict set links $name $link
            }
        } elseif {[regexp -nocase {^I\(([^()]+)\)$} $name -> component]} {
            set target [circuitObject $index $main $component components]
            if {$target ne {}} {
                dict set links $name [dict create kind component id [dict get $target object id] \
                    instance_path [dict get $target instance_path]]
            }
        } elseif {[regexp -nocase {^Ix\(([^()]+):([0-9]+)\)$} $name -> component position]} {
            set target [circuitObject $index $main $component components]
            if {$target ne {} && $position>0 && $position<=[llength [dict get $target object terminals]]} {
                set terminal [lindex [dict get $target object terminals] [expr {$position-1}]]
                dict set links $name [dict create kind terminal id [dict get $terminal id] \
                    instance_path [dict get $target instance_path] position $position]
            }
        }
    }
    return $links
}

proc ::GX::LtspiceResults::wavePlan {id raw metadata netlist mode} {
    set variables {}; set columns {}
    set role [expr {$mode eq {final} ? {final_values} : {waveforms}}]
    foreach schema [dict get $raw schemas] {
        lassign [list [dict get $schema variable_id] [dict get $schema role] [dict get $schema coordinate]] vid semantic coordinate
        set item [dict create dtype [dict get $schema dtype] name $vid canonical $vid             display_label [dict get $schema label] unit [dict get $schema unit] semantic_role $semantic value_kind number]
        if {$vid eq {axis}} {dict set item coordinate_role coordinate}
        if {$coordinate ne {}} {dict set item coordinate_variable_ids $coordinate}
        lappend variables [dict create variable_id $vid schema $item path [dict get $schema path]]
        dict set columns $vid [dict remove $schema path]
    }
    dict set metadata ltspice.role $role
    dict set metadata ltspice.columns $columns
    set contract [expr {[dict get $raw analysis] eq {Transient} && $mode ne {final} ? {timeseries.table} : {table.generic}}]
    set definition [dict create dataset_id $id contract $contract storage hdf5 producer_version 1.0.1         source {LTspice RAW} provenance {Original saved LTspice samples with exact axes and no resampling}         structured_metadata $metadata]
    if {$netlist ne {}} {dict set definition source_dataset_ids [list $netlist]}
    return [dict create definition $definition row_count [dict get $raw rows] variables $variables]
}

proc ::GX::LtspiceResults::stepParameters {log} {
    set result {}
    foreach step [get $log steps] {
        dict set result [dict get $step index] [dict get $step parameters]
    }
    return $result
}

proc ::GX::LtspiceResults::numericOrMissing {value} {
    if {$value eq {}} {return NaN}
    return $value
}

proc ::GX::LtspiceResults::resultTables {directory prefix metadata raw log} {
    set outputs {}
    set runs [get $raw runs]
    set parameters [stepParameters $log]
    set measurements [get $log measurements]
    set diagnostics [get $log diagnostics]
    set fields {{step Step int64 {}} {saved_samples {Saved samples} int64 {}} {imported_samples {Imported samples} int64 {}}         {first_axis {First recorded coordinate} float64 {}} {last_axis {Last recorded coordinate} float64 {}}}
    set paramNames {}
    dict for {step entries} $parameters {
        foreach name [dict keys $entries] {if {$name ni $paramNames} {lappend paramNames $name}}
    }
    set index 0
    foreach name $paramNames {
        lappend fields [list "parameter_[incr index]" $name float64 {}] [list "expression_$index" "$name expression" string {}]
    }
    if {$runs eq {}} {
        foreach step [dict keys $parameters] {lappend runs [dict create step $step]}
    }
    set stepRows {}
    foreach run $runs {
        set step [dict get $run step]
        set row [list $step [get $run available NaN] [get $run imported 0] [get $run axis_first NaN] [get $run axis_last NaN]]
        set entries [get $parameters $step]
        foreach name $paramNames {
            set info [get $entries $name]
            set value [get $info value]
            lappend row [numericOrMissing $value] [get $info expression]
        }
        lappend stepRows $row
    }
    if {[llength $stepRows]} {
        set stepMetadata $metadata
        if {[dict exists $log step_groups]} {dict set stepMetadata ltspice.log_step_groups [dict get $log step_groups]}
        lappend outputs [table $directory "$prefix.steps" $fields $stepRows $stepMetadata steps]
    }
    set sampling {}
    foreach run $runs {
        foreach bucket [get [get $run sampling] distribution] {
            lappend sampling [list [dict get $run step] [dict get $bucket first] [dict get $bucket last] \
                [dict get $bucket count] [numericOrMissing [get $bucket minimum]] \
                [numericOrMissing [get $bucket maximum]] [numericOrMissing [get $bucket mean]]]
        }
    }
    if {[llength $sampling]} {
        set unit [get [lindex [get $raw quantities] 0] unit]
        set fields [list {step Step int64 {}} [list first {First saved coordinate} float64 $unit] \
            [list last {Last saved coordinate} float64 $unit] {count {Saved samples} int64 {}} \
            [list minimum {Minimum saved interval} float64 $unit] [list maximum {Maximum saved interval} float64 $unit] \
            [list mean {Mean saved interval} float64 $unit]]
        lappend outputs [table $directory "$prefix.sampling" $fields $sampling $metadata sampling]
    }
    if {[llength $measurements]} {
        # A grouped LOG measurement ordinal does not establish a RAW run ID.
        set grouped [dict exists $log step_groups]
        set stepLabel [expr {$grouped ? {LOG step} : {Step}}]
        set measurementParameters [expr {$grouped ? {} : $paramNames}]
        set fields [list [list step $stepLabel float64 {}] {*}{ {measurement Measurement string {}} {result Result float64 {}} {unit Unit string {}}
            {status Status string {}} {expression Expression string {}} {directive Directive string {}}
            {condition Conditions string {}} {depends_on Dependencies string {}} {analysis Analysis string {}}
            {representation Representation string {}} {secondary {Phase or imaginary part} float64 {}} {secondary_unit {Secondary unit} string {}}
            {netlist_line {Netlist line} int64 {}} {log_line {LOG line} int64 {}} {reported {Reported result} string {}}}]
        set index 0
        foreach name $measurementParameters {lappend fields [list "parameter_[incr index]" $name float64 {}]}
        set rows {}; set names {}; set byRun {}; set secondary {}; set columnUnits {}
        foreach m $measurements {
            set step [get $m step]
            set value [get $m value]
            set result [numericOrMissing $value]
            set name [dict get $m name]
            set other [get $m secondary]
            set actualStep $step
            if {!$grouped && !$step && $parameters eq {}} {set actualStep 1}
            if {$name ni $names} {lappend names $name}
            if {!$grouped && [get $m status] eq {Calculated} && $actualStep} {
                dict set byRun $actualStep $name $result
                dict set columnUnits $name [get $m unit]
                if {$other ne {}} {
                    set phaseLabel [expr {[get $m representation] eq {polar} ? "$name (phase)" : "$name (imaginary)"}]
                    dict set secondary $phaseLabel [get $m secondary_unit]
                    dict set byRun $actualStep $phaseLabel $other
                }
            }
            set shownStep $actualStep
            if {!$actualStep} {set shownStep NaN}
            set row [list $shownStep $name $result [get $m unit] [dict get $m status] \
                [get $m expression] [get $m directive] [get $m conditions] [join [get $m dependencies] {, }] \
                [get $m analysis] [get $m representation] [numericOrMissing $other] [get $m secondary_unit] \
                [get $m netlist_line 0] [dict get $m log_line] [get $m reported]]
            set entries [get $parameters $step]
            foreach parameter $measurementParameters {
                set val [get [get $entries $parameter] value]
                lappend row [numericOrMissing $val]
            }
            lappend rows $row
        }
        lappend outputs [table $directory "$prefix.measurements" $fields $rows $metadata measurements]

        # A wide parameter/result table supplies independently selectable numeric
        # Variables for existing plot, statistics and fitting tools.
        set columns {{step Step int64 {}}}
        set i 0
        foreach name $paramNames {lappend columns [list "p[incr i]" $name float64 {}]}
        set i 0
        foreach name $names {
            lappend columns [list "m[incr i]" $name float64 [get $columnUnits $name]]
        }
        dict for {name unit} $secondary {lappend columns [list "m[incr i]" $name float64 $unit]}
        set rows {}
        set indices [lsort -integer -unique [concat [dict keys $parameters] [dict keys $byRun]]]
        if {$indices eq {}} {set indices 1}
        foreach step $indices {
            set row [list $step]
            set entries [get $parameters $step]
            foreach name $paramNames {
                set val [get [get $entries $name] value]
                lappend row [numericOrMissing $val]
            }
            foreach name [concat $names [dict keys $secondary]] {lappend row [get [get $byRun $step] $name NaN]}
            lappend rows $row
        }
        lappend outputs [table $directory "$prefix.measurement_series" $columns $rows $metadata measurements]
    }
    if {[llength $diagnostics]} {
        set rows [lmap d $diagnostics {list [dict get $d line] [dict get $d category] [dict get $d text]}]
        lappend outputs [table $directory "$prefix.diagnostics" {{line {LOG line} int64 {}}             {category Category string {}} {message Message string {}}} $rows $metadata diagnostics]
    }
    return $outputs
}

proc ::GX::LtspiceResults::import {request} {
    set paths [sources $request]
    set directory [dict get $request output_dir]
    set numericDirectory [get $request numeric_output_dir $directory]
    set session [dict get $request session_path]
    set id [dict get $request dataset_id]
    set mode [dict get $paths mode]
    set netlist [link $session $paths $request]
    if {$netlist ne {}} {
        ::GX::modulePublicApiActivate contract.netlist NETLIST_DATASET_API_v1
        set net [dict get [::GX::NetlistDataset::read $netlist $session] original_bytes]
        set temp [file join $directory measurement-source.net]
        set fd [open $temp wb]
        try {puts -nonewline $fd $net} finally {close $fd}
        dict set paths netlist $temp
    }
    set rawPath [dict get $paths raw]
    set logPath [dict get $paths log]
    set selectedLog [expr {[dict get $paths suffix] eq {.log} || [config $request import_log]}]
    set logHash [expr {$logPath eq {} ? {} : [::GX::sha256File $logPath]}]
    set report [native import $request $paths $numericDirectory]
    set raw [get $report raw]
    set log [get $report log]
    if {[get $report warning] ne {}} {dict lappend paths warnings [get $report warning]}
    if {$raw eq {}} {dict set paths raw {}; set rawPath {}}
    set groupId [groupId $paths]
    set existing {}
    foreach group [::GX::datasetGroupList $session] {
        if {[dict get $group group_id] eq $groupId} {set existing $group;break}
    }
    set logId {}
    if {$existing ne {} && $logHash ne {}} {
        foreach member [dict get $existing members] {
            set other [dict get $member dataset_id]
            if {[dict get $member role] eq {circuit.log} && [dict get $member canonical_sha256] eq $logHash} {
                set logId $other
                break
            }
        }
    }
    if {$logPath ne {} && [::GX::sha256File $logPath] ne $logHash} {
        error {The accompanying LOG changed while it was being read.}
    }
    set rows [get $raw rows 0]
    set analysis [get $raw analysis]
    if {$analysis eq {}} {
        set types [lsort -unique [lsearch -all -inline -not -exact [lmap m [get $log measurements] {get $m analysis}] {}]]
        set analysis [join $types {, }]
    }
    if {$selectedLog && $logPath ne {} && $logId eq {}} {set logId "$id.log"}
    set simulationStatus {Status unavailable}
    if {[dict exists $log general {total elapsed time}]} {set simulationStatus {Execution time recorded}}
    foreach diagnostic [get $log diagnostics] {
        if {[dict get $diagnostic category] eq {Error}} {set simulationStatus {Errors reported}; break}
    }
    set stepCount [llength [get $raw runs]]
    if {!$stepCount} {set stepCount [llength [get $log steps]]}
    if {!$stepCount && $raw ne {} && ![dict get $raw stepped]} {set stepCount 1}
    set runDescriptors [lmap run [get $raw runs] {
        if {[dict exists $run sampling distribution]} {dict unset run sampling distribution}
        set run
    }]
    set info [dict create ltspice.source LTspice ltspice.analysis $analysis ltspice.mode $mode ltspice.wave_family $id \
        ltspice.simulation_group $groupId ltspice.raw [file tail $rawPath] ltspice.raw_bytes [get $raw raw_bytes 0] \
        ltspice.log [file tail $logPath] ltspice.log_bytes [expr {$logPath eq {} ? 0 : [file size $logPath]}] \
        ltspice.log_dataset $logId ltspice.netlist_dataset $netlist ltspice.available_samples [get $raw available_samples 0] \
        ltspice.imported_samples $rows ltspice.quantities [get $raw quantities] ltspice.raw_header [get $raw header] \
        ltspice.runs $runDescriptors ltspice.general [get $log general] ltspice.warnings [dict get $paths warnings] \
        ltspice.step_count $stepCount ltspice.simulation_status $simulationStatus \
        ltspice.quantity_links [quantityLinks $session $netlist $raw]]
    if {[dict exists $log step_groups]} {
        set association [get [lindex [get $log steps] 0] association]
        if {$association ne {}} {dict set info ltspice.step_parameter_association $association}
    }
    set bytes 0
    set waveParts [get $raw waves]
    foreach part [concat [list $raw] $waveParts] {
        foreach field [get $part schemas] {incr bytes [file size [file join $numericDirectory [dict get $field path]]]}
    }
    dict set info ltspice.numeric_bytes $bytes

    set overview {}
    foreach {label key} {{Analysis} analysis {Mode} mode {RAW file} raw {RAW bytes} raw_bytes {LOG file} log         {LOG bytes} log_bytes {Log Dataset} log_dataset {Netlist Dataset} netlist_dataset {Saved samples} available_samples         {Imported samples} imported_samples {Simulation runs identified} step_count {Canonical numeric bytes} numeric_bytes} {
        lappend overview [list $label [dict get $info ltspice.$key]]
    }
    dict for {key value} [get $log general] {lappend overview [list [string totitle $key] $value]}
    set outputs {}; set plans {}; set members {}
    if {[llength $waveParts]} {
        set first 1
        foreach part $waveParts {
            set partStep [dict get $part step]
            set partId [expr {$first ? $id : "$id.run$partStep"}]
            set first 0
            set partInfo $info
            dict set partInfo ltspice.imported_samples [dict get $part rows]
            dict set partInfo ltspice.current_run $partStep
            dict set partInfo ltspice.runs [list [lindex $runDescriptors [expr {$partStep-1}]]]
            set ownBytes 0
            foreach schema [dict get $part schemas] {incr ownBytes [file size [file join $numericDirectory [dict get $schema path]]]}
            dict set partInfo ltspice.numeric_bytes $ownBytes
            lappend plans [wavePlan $partId [dict merge $raw $part] $partInfo $netlist $mode]
            lappend members [dict create dataset_id $partId role circuit.waveforms required 1]
        }
    } elseif {$rows} {
        lappend plans [wavePlan $id $raw $info $netlist $mode]
        lappend members [dict create dataset_id $id role [expr {$mode eq {final} ? {circuit.final_values} : {circuit.waveforms}}] required 1]
    } else {
        lappend outputs [table $directory $id {{item Item string {}} {detail Detail string {}}} $overview $info overview]
    }
    if {$selectedLog && $logId eq "$id.log"} {
        lappend outputs [copyLog $directory $logId $logPath $info]
        lappend outputs {*}[resultTables $directory $id $info $raw $log]
        if {[::GX::sha256File [file join $directory "$logId.log"]] ne $logHash} {
            error {The preserved LOG bytes differ from the selected LOG.}
        }
    } elseif {[llength [get $raw runs]]} {
        lappend outputs {*}[resultTables $directory $id $info $raw [dict remove $log measurements diagnostics]]
    }
    foreach output $outputs {
        set role [dict get $output structured_metadata ltspice.role]
        lappend members [dict create dataset_id [dict get $output dataset_id] role circuit.$role required 1]
    }
    if {$netlist ne {} && [::GX::datasetGroupForDataset $session $netlist] eq {}} {
        set namespace [::GX::datasetNamespaceGet $session $netlist]
        set target [get $existing namespace module/acq.ltspice_results]
        set original "module/[::GX::datasetField $netlist source_module {}]"
        set member [dict create dataset_id $netlist role circuit.netlist required 0 contract circuit.netlist \
            canonical_sha256 [::GX::datasetField $netlist canonical_sha256]]
        if {$namespace eq $target} {
            lappend members $member
        } elseif {$namespace eq $original} {
            dict set member relocate_from $namespace
            lappend members $member
        }
    }
    set title [file rootname [file tail [dict get $paths source]]]
    set group [dict create group_id $groupId display_name "LTspice · $title" group_contract circuit.simulation         primary_dataset_id $id members $members]
    if {$existing ne {}} {dict set group expected_revision [dict get $existing revision]}
    set result [dict create datasets $outputs dataset_group $group]
    if {[llength $plans]} {
        dict set result prepared_publications $plans
        dict set result prepared_buffers_consumable 1
    }
    return $result
}
