# GX-TXT Session Inspection API v1
# SPDX-License-Identifier: GPL-3.0-or-later
# Read-only, structured Session snapshot for exporters and archival tools.

namespace eval ::GX {
    variable sessionInspectionApiVersion 1
    variable sessionInspectionRegistryCache {}
    variable sessionInspectionRegistryAppliedBudget {}
    variable sessionInspectionRegistryReaders {}
    variable sessionInspectionRegistryReaderCounter 0
}

proc ::GX::_sessionInspectionRequire {{session ""}} {
    variable currentSession
    if {$session eq ""} { set session $currentSession }
    if {$session eq "" || ![file isdirectory $session]} { error "Session Inspection API requires an open or existing Session." }
    set session [file normalize $session]
    if {![file isfile [file join $session metadata manifest.ini]]} { error "Session is missing metadata/manifest.ini." }
    return $session
}

# Public current-Session context for modules that must create Session-owned
# resources. This returns a validated path, not a mutable CORE registry.
proc ::GX::sessionInspectionCurrentSession {} {
    return [_sessionInspectionRequire]
}

proc ::GX::_sessionInspectionLocalFile {session relative subject} {
    # Inspect the recorded components before normalization can resolve links.
    set path $session
    set type directory
    foreach component [file split $relative] {
        if {$type ne "directory"} {error "$subject is missing: $relative"}
        if {$component eq "."} continue
        if {$component eq ".."} {
            if {$path eq $session} {error "$subject escapes the Session."}
            set path [file dirname $path]
            continue
        }
        set path [file join $path $component]
        if {[catch {file lstat $path entry}]} {error "$subject is missing: $relative"}
        set type $entry(type)
        if {$type eq "link"} {error "$subject contains a symlink."}
    }
    if {$type ne "file"} {error "$subject is missing: $relative"}
    return $path
}

proc ::GX::sessionInspectionResolveResource {relative {session ""} {expectedSha ""}} {
    set session [_sessionInspectionRequire $session]
    if {$relative eq "" || [file pathtype $relative] ne "relative" || [regexp {[\r\n]} $relative]} {
        error "Session resource path must be nonempty and relative"
    }
    set path [_sessionInspectionLocalFile $session $relative "Session resource"]
    set canonical [string range $path [expr {[string length $session]+1}] end]
    set digest [string tolower [sha256File $path]]
    if {$expectedSha ne ""} {
        if {![regexp {^[0-9a-fA-F]{64}$} $expectedSha] ||
            ![string equal -nocase $digest $expectedSha]} {
            error "Session resource SHA-256 mismatch"
        }
    }
    return [dict create path $path relative_path $canonical sha256 $digest size_bytes [file size $path]]
}

proc ::GX::_sessionInspectionSelectionRecords {session} {
    set path [file join $session metadata dataset_selections.ini]
    if {![file isfile $path]} {return [dict create]}
    set ini [parseIni $path]
    set ids [expr {[dict exists $ini dataset_selection_api.ids] ?
        [splitList [dict get $ini dataset_selection_api.ids]] : {}}]
    set records [dict create]
    foreach id $ids {
        if {![regexp {^sel_[0-9]+$} $id]} {error "Invalid Dataset Selection ID '$id'"}
        set prefix "dataset_selection.$id."
        set record [dict create]
        foreach key [dict keys $ini] {
            if {[string first $prefix $key] != 0} continue
            dict set record [string range $key [string length $prefix] end] [dict get $ini $key]
        }
        if {![dict exists $record id] || [dict get $record id] ne $id} {
            error "Dataset Selection '$id' has mismatched registry identity"
        }
        dict set records $id $record
    }
    return $records
}

proc ::GX::sessionInspectionSelectionIds {{session ""}} {
    return [lsort -dictionary [dict keys [_sessionInspectionSelectionRecords [_sessionInspectionRequire $session]]]]
}

proc ::GX::sessionInspectionSelection {selectionId {session ""}} {
    set records [_sessionInspectionSelectionRecords [_sessionInspectionRequire $session]]
    if {![dict exists $records $selectionId]} {error "Unknown Dataset Selection '$selectionId'"}
    return [dict get $records $selectionId]
}

proc ::GX::_sessionInspectionB64 {value} {
    return [binary encode base64 -maxlen 0 [encoding convertto utf-8 $value]]
}

proc ::GX::_sessionInspectionWriteRec {fd category object field value} {
    puts $fd "REC\t$category\t[_sessionInspectionB64 $object]\t[_sessionInspectionB64 $field]\t[_sessionInspectionB64 $value]"
}

proc ::GX::_sessionInspectionFiles {session {dir ""}} {
    if {$dir eq ""} { set dir $session }
    set out {}
    foreach p [lsort -dictionary [glob -nocomplain -directory $dir * .*]] {
        set tail [file tail $p]
        if {$tail in {. ..}} continue
        if {[file type $p] eq "link"} {
            # Exporters see the link as an artifact/reference; they never follow
            # directory links through this inspection API.
            if {[file isfile $p]} { lappend out $p }
            continue
        }
        if {[file isdirectory $p]} { lappend out {*}[::GX::_sessionInspectionFiles $session $p] } elseif {[file isfile $p]} { lappend out $p }
    }
    return $out
}

proc ::GX::sessionInspectionSummary {{session ""}} {
    variable version
    set session [_sessionInspectionRequire $session]
    set mf [parseIni [file join $session metadata manifest.ini]]
    set out [dict create session_name [file tail $session] framework_version $version]
    foreach {key manifestKey} {
        experiment_name experiment.name
        experiment_project experiment.project
        experiment_date experiment.date
        experiment_operator experiment.operator
        experiment_tags experiment.tags
        experiment_objective experiment.objective
    } {
        dict set out $key [expr {[dict exists $mf $manifestKey] ? [dict get $mf $manifestKey] : ""}]
    }
    return $out
}

proc ::GX::sessionInspectionDatasetIds {{session ""} {formats {}}} {
    set records [_sessionInspectionDatasetRecords [_sessionInspectionRequire $session]]
    if {![llength $formats]} {return [lsort -dictionary [dict keys $records]]}
    set wanted [lmap format $formats {string tolower $format}]
    set ids {}
    dict for {id record} $records {
        if {[dict exists $record format] && [string tolower [dict get $record format]] in $wanted} {lappend ids $id}
    }
    return [lsort -dictionary $ids]
}

proc ::GX::sessionInspectionDataset {datasetId {session ""}} {
    set session [_sessionInspectionRequire $session]
    set records [_sessionInspectionDatasetRecords $session [list $datasetId]]
    if {![dict exists $records $datasetId]} { error "Dataset '$datasetId' is not registered in the Session." }
    return [dict get $records $datasetId]
}

proc ::GX::_sessionInspectionDatasetRecords {session {requested {}} {workVariable {}}} {
    if {$workVariable eq {}} {
        set records [_sessionInspectionRegistryRawRecords $session]
    } else {
        upvar 1 $workVariable work
        set records [_sessionInspectionRegistryRawRecords $session {} work]
        dict set work records_validated [dict size $records]
    }
    set result [dict create]
    # Decoded raw sections are not scientific authority. Validate every ID on
    # every scientific call, including an exact-byte cache hit.
    dict for {id fields} $records {
        if {![dict exists $fields id]} continue
        if {[dict get $fields id] ne $id} {
            error "Dataset registry section 'dataset.$id' has mismatched ID '[dict get $fields id]'."
        }
        if {$requested eq {}} {dict set result $id $fields}
    }
    foreach id $requested {
        if {[dict exists $records $id id]} {dict set result $id [dict get $records $id]}
    }
    return $result
}

proc ::GX::_sessionInspectionRegistryBudget {} {
    if {[catch {configurationGet dataset.registry_cache_mib} mib]} {set mib 512}
    return [expr {$mib * 1048576}]
}
proc ::GX::_sessionInspectionRegistryTrim {budget {reserve 0}} {
    variable sessionInspectionRegistryCache
    set retained $reserve
    dict for {key entry} $sessionInspectionRegistryCache {incr retained [dict get $entry cost]}
    foreach key [dict keys $sessionInspectionRegistryCache] {
        if {$retained <= $budget} break
        incr retained -[dict get $sessionInspectionRegistryCache $key cost]
        dict unset sessionInspectionRegistryCache $key
    }
}
proc ::GX::_sessionInspectionRegistryApplyBudget {} {
    variable sessionInspectionRegistryAppliedBudget
    set budget [_sessionInspectionRegistryBudget]
    if {$budget eq $sessionInspectionRegistryAppliedBudget} return
    set sessionInspectionRegistryAppliedBudget $budget
    _sessionInspectionRegistryTrim $budget
    if {[info exists ::GX::datasetAuthorityReadSnapshot]} {set ::GX::datasetAuthorityReadSnapshot {}}
    if {[info exists ::GX::datasetAuthorityAcquisitionSections]} {
        # The next qualified publication can retain a new snapshot within the
        # new budget. Active authoritative Dataset state stays installed.
        set ::GX::datasetAuthorityAcquisitionSections {}
    }
}

# Shared read-only raw-section owner. Its consumers retain their ORIGINAL
# validation behavior: scientific reads validate all; raw loads import in order.
proc ::GX::_sessionInspectionRegistryRawRecords {session {witnessVariable {}} {workVariable {}}} {
    if {$workVariable ne {}} {
        upvar 1 $workVariable work
        set work [dict create bytes_read 0]
    }
    if {$witnessVariable ne {}} {
        upvar 1 $witnessVariable witness
        set witness {}
    }
    set path [file join $session metadata datasets.ini]
    if {![file isfile $path]} {
        _sessionInspectionRegistryForget $path
        return [dict create]
    }
    variable sessionInspectionRegistryCache
    set budget [_sessionInspectionRegistryBudget]
    _sessionInspectionRegistryTrim $budget
    set fd [open $path r]
    fconfigure $fd -encoding utf-8
    set translation [fconfigure $fd -translation]
    set eofchar [fconfigure $fd -eofchar]
    set key {}
    set bytes {}
    set hit 0
    try {
        # Size selects a bounded read strategy. Only exact captured bytes
        # may reuse parsed rows, including on filesystems with coarse clocks.
        # Tcl 8.6 object lengths and split allocation costs need space
        # beyond the captured bytes. Admit the capture before decoding.
        set captureLimit [expr {min($budget / 4, (1 << 29) - 1)}]
        set limit [expr {min(4194304,$captureLimit)}]
        set stream [expr {$limit == 0}]
        set sizeKnown [expr {!$stream && ![catch {file size $path} size]}]
        if {$sizeKnown && $size>$limit} {
            if {$size <= $captureLimit && [_sessionInspectionLargeCacheAvailable]} {
                set available [_sessionInspectionRegistryHostHeadroom]
                set limit [expr {min($captureLimit,$available / 4)}]
                if {$size > $limit} {set stream 1}
            } else {
                set stream 1
            }
        }
        if {!$stream} {
            fconfigure $fd -encoding binary -translation binary
            set readLimit [expr {$sizeKnown ? min($size,$limit) : $limit}]
            set bytes [read $fd [expr {$readLimit+1}]]
            if {$workVariable ne {}} {dict set work bytes_read [string length $bytes]}
            if {[string length $bytes]>$readLimit} {
                # A growing file exceeded the bounded capture. Reuse this same
                # owned channel, not a reopened path, for the streaming fallback.
                seek $fd 0 start
                set stream 1
            }
        }
        if {$stream} {
            # Release an older snapshot and any partial capture before streaming.
            set bytes {}
            _sessionInspectionRegistryForget $path
            fconfigure $fd -encoding utf-8 -translation $translation -eofchar $eofchar
            set result [_sessionInspectionRegistryParseRawChannel $fd]
            if {$workVariable ne {}} {dict incr work bytes_read [tell $fd]}
        } else {
            set key [_sessionInspectionRegistryCacheKey $path]
            variable datasetAuthorityRegistrySections
            set owned [expr {[datasetAuthorityActive $session] &&
                [dict exists $datasetAuthorityRegistrySections channel] &&
                [dict get $datasetAuthorityRegistrySections channel] eq $::GX::datasetAuthorityChannel &&
                [dict get $datasetAuthorityRegistrySections bytes] eq $bytes}]
            if {$key ne {} && [dict exists $sessionInspectionRegistryCache $key] &&
                [dict get $sessionInspectionRegistryCache $key bytes] eq $bytes} {
                set result [dict get $sessionInspectionRegistryCache $key raw_records]
                set hit 1
            } elseif {$owned && [dict exists $datasetAuthorityRegistrySections raw_records]} {
                set result [dict get $datasetAuthorityRegistrySections raw_records]
            } else {
                # Parse the captured bytes with the ORIGINAL Tcl channel codec
                # and line parser. Do not hash one version and reopen another.
                set result [_sessionInspectionRegistryParseRawBytes $bytes $translation $eofchar]
            }
            if {$owned} {dict set datasetAuthorityRegistrySections raw_records $result}
        }
    } finally {close $fd}
    if {$key ne {}} {
        if {$hit} {
            set entry [dict get $sessionInspectionRegistryCache $key]
        } else {
            # Account for raw bytes, decoded values and Tcl dictionaries.
            # Avoid materializing a second string form of the whole Registry.
            set entries [dict size $result]
            dict for {id fields} $result {incr entries [dict size $fields]}
            set cost [expr {2*[string length $bytes] + 128*$entries}]
            set entry [dict create bytes $bytes raw_records $result cost $cost path [lindex $key 0] \
                generation [list [pid] [clock clicks] $::GX::sessionInspectionRegistryReaderCounter]]
        }
        # Retain exact captures in least-recently-used order under the
        # configured cache budget, independent of the number of Sessions.
        dict unset sessionInspectionRegistryCache $key
        if {[dict get $entry cost]<=$budget} {
            _sessionInspectionRegistryTrim $budget [dict get $entry cost]
            dict set sessionInspectionRegistryCache $key $entry
            if {$witnessVariable ne {}} {
                set witness [list $key [dict get $entry generation]]
            }
        }
    }
    return $result
}

proc ::GX::_sessionInspectionRegistryParseRawBytes {bytes translation eofchar} {
    variable sessionInspectionRegistryReaders
    variable sessionInspectionRegistryReaderCounter
    set token registry-reader#[incr sessionInspectionRegistryReaderCounter]
    dict set sessionInspectionRegistryReaders $token [dict create bytes $bytes position 0]
    set memory {}
    try {
        set memory [chan create read [list ::GX::_sessionInspectionRegistryMemory $token]]
        fconfigure $memory -encoding utf-8 -translation $translation -eofchar $eofchar
        return [_sessionInspectionRegistryParseRawChannel $memory]
    } finally {
        if {$memory ne {}} {close $memory}
        dict unset sessionInspectionRegistryReaders $token
    }
}

# The imported Registry may borrow a reference to an existing raw snapshot.
proc ::GX::_sessionInspectionRegistryWitnessAvailable {witness} {
    variable sessionInspectionRegistryCache
    lassign $witness key generation
    if {$key eq {} || ![dict exists $sessionInspectionRegistryCache $key] ||
        [dict get $sessionInspectionRegistryCache $key generation] ne $generation} {return 0}
    if {[string length [dict get $sessionInspectionRegistryCache $key bytes]] > 4194304 &&
        ![_sessionInspectionLargeCacheAvailable]} {
        # Release the retained large entry before the original pressured load
        # builds its pending record and falls back to the streaming parser.
        dict unset sessionInspectionRegistryCache $key
        return 0
    }
    return 1
}
proc ::GX::_sessionInspectionRegistryWitnessCurrent {path witness} {
    variable sessionInspectionRegistryCache
    set key [lindex $witness 0]
    if {![_sessionInspectionRegistryWitnessAvailable $witness] ||
        [_sessionInspectionRegistryCacheKey $path] ne $key} {return 0}
    set expected [dict get $sessionInspectionRegistryCache $key bytes]
    set length [string length $expected]
    file lstat $path before
    if {$before(type) ne {file} || $before(nlink) != 1 || $before(size) != $length} {return 0}
    set fd [open $path {RDONLY NONBLOCK}]
    try {
        fconfigure $fd -translation binary
        # Compare the entire Registry on one opened channel with bounded scratch.
        for {set start 0} {$start < $length} {incr start 65536} {
            set count [expr {min(65536, $length - $start)}]
            set end [expr {$start + $count - 1}]
            if {[read $fd $count] ne [string range $expected $start $end]} {return 0}
        }
        if {[read $fd 1] ne {} || ![eof $fd]} {return 0}
    } finally {close $fd}
    file lstat $path after
    foreach field {dev ino nlink size mtime ctime type} {
        if {$after($field) ne $before($field)} {return 0}
    }
    return [expr {[_sessionInspectionRegistryCacheKey $path] eq $key}]
}

# A failed or oversized kernel observation leaves the larger cache disabled.
proc ::GX::_sessionInspectionControlRead {path maximum} {
    set fd [open $path {RDONLY NONBLOCK}]
    try {
        set data [read $fd [expr {$maximum + 1}]]
        if {[string length $data] > $maximum} {error {Memory control observation exceeded its bound}}
        return $data
    } finally {close $fd}
}

proc ::GX::_sessionInspectionRegistryHostHeadroom {} {
    if {[catch {_sessionInspectionControlRead /proc/meminfo 32768} contents] ||
        ![regexp -line {^MemAvailable:[[:blank:]]+([0-9]+) kB$} $contents -> kib]} {return 0}
    return [expr {$kib * 1024}]
}

# Admit the host's full unified hierarchy only. A private cgroup namespace or
# subtree mount can hide ancestors whose memory controller still applies.
proc ::GX::_sessionInspectionUnboundedCgroup {} {
    # Linux reserves PROC_CGROUP_INIT_INO (0xEFFFFFFB) for the initial cgroup namespace.
    if {[file readlink /proc/self/ns/cgroup] ne {cgroup:[4026531835]}} {return 0}
    set membership [_sessionInspectionControlRead /proc/self/cgroup 4096]
    if {![regexp {^0::(/[-A-Za-z0-9_@.:/]*?)\n$} $membership -> group]} {return 0}
    set root /sys/fs/cgroup
    set roots 0
    foreach line [split [string trimright [_sessionInspectionControlRead /proc/self/mountinfo 131072] \n] \n] {
        set fields [split $line { }]
        set separator [lsearch -exact $fields -]
        if {$separator < 6 || [llength $fields] < $separator + 4} {return 0}
        set point [lindex $fields 4]
        if {$point eq $root} {
            if {[lindex $fields 3] ne {/} || [lindex $fields [expr {$separator+1}]] ne {cgroup2}} {return 0}
            incr roots
        } elseif {[string match "$root/*" $point]} {return 0}
    }
    if {$roots != 1 || [file type $root] ne {directory}} {return 0}
    if {{memory} ni [string trim [_sessionInspectionControlRead [file join $root cgroup.controllers] 4096]]} {return 0}
    set dir $root
    if {$group ne {/}} {
        foreach part [lrange [split $group /] 1 end] {
            if {$part in {{} . ..}} {return 0}
            set dir [file join $dir $part]
            if {[file type $dir] ne {directory}} {return 0}
            foreach limit {memory.max memory.high} {
                if {[string trim [_sessionInspectionControlRead [file join $dir $limit] 128]] ne {max}} {return 0}
            }
        }
    }
    return [expr {$membership eq [_sessionInspectionControlRead /proc/self/cgroup 4096]}]
}

# Only the optional larger capture needs this live capability check. Use the
# original streaming reader under finite or unobservable memory limits.
proc ::GX::_sessionInspectionLargeCacheAvailable {} {
    if {[catch {
        set processLimits [_sessionInspectionControlRead /proc/self/limits 8192]
        set available [expr {
            [regexp -line {^Max address space[[:blank:]]+unlimited[[:blank:]]} $processLimits] &&
            [regexp -line {^Max data size[[:blank:]]+unlimited[[:blank:]]} $processLimits] &&
            [_sessionInspectionUnboundedCgroup]
        }]
    }]} {return 0}
    return $available
}

proc ::GX::_sessionInspectionRegistryCacheKey {path} {
    # Incarnation separates equal bytes belonging to different Session lifetimes.
    # Failure to obtain this optional key disables caching, not scientific reads.
    if {[catch {
        set directory [file dirname [file dirname $path]]
        file stat $directory state
        set key [list [file normalize $path] $state(dev) $state(ino)]
    }]} {return {}}
    return $key
}
proc ::GX::_sessionInspectionRegistryForget {path} {
    variable sessionInspectionRegistryCache
    if {[catch {file normalize $path} normalized]} return
    dict for {key entry} $sessionInspectionRegistryCache {
        if {[dict get $entry path] eq $normalized} {dict unset sessionInspectionRegistryCache $key}
    }
}
proc ::GX::_sessionInspectionRegistryMemory {token operation channel args} {
    variable sessionInspectionRegistryReaders
    switch -- $operation {
        initialize {return {initialize finalize watch read}}
        finalize {dict unset sessionInspectionRegistryReaders $token;return}
        watch {return}
        read {
            set position [dict get $sessionInspectionRegistryReaders $token position]
            set count [lindex $args 0]
            set bytes [dict get $sessionInspectionRegistryReaders $token bytes]
            set chunk [string range $bytes $position [expr {$position+$count-1}]]
            dict set sessionInspectionRegistryReaders $token position [expr {$position+[string length $chunk]}]
            return [binary format a* $chunk]
        }
        default {error {Unsupported private Registry memory channel operation}}
    }
}

# The original Registry line parser. Raw sections must be validated by the
# consuming owner; both bounded captures and streaming use this SAME parser.
proc ::GX::_sessionInspectionRegistryParseRawChannel {fd} {
    set sectionId {}
    set records {}
    while {[gets $fd originalLine] >= 0} {
        set line [string trim $originalLine]
        set first [string index $line 0]
        if {$first in {{} ";" "#"}} continue
        if {$first eq "\[" && [string index $line end] eq "\]" && [string length $line]>2} {
            set section [string range $line 1 end-1]
            set sectionId {}
            if {[string first "dataset." $section]==0} {
                set sectionId [string range $section 8 end]
            }
            continue
        }
        if {$sectionId eq {}} continue
        # The first equals separates the key; later equals belong to the value.
        # Keep the original line for labels whose trailing whitespace is data.
        set separator [string first = $line]
        if {$separator<1} continue
        set field [string trim [string range $line 0 [expr {$separator-1}]]]
        set value [string range $line [expr {$separator+1}] end]
        dict set records $sectionId $field [iniUnescape $value $field $originalLine]
    }
    return $records
}

# Public, read-only canonical payload resolution for presentation modules.
# An opaque Dataset may not support numeric Dataset Access, but its original
# Session-owned payload is still available with identity and digest checks.
# Cheap guarded availability for Info; Payload remains the integrity-verifying reader.
proc ::GX::sessionInspectionDatasetLocation {datasetId {session ""}} {
    if {$session eq {}} {set session $::GX::currentSession}
    if {[set lock [_datasetLockRead $session $datasetId]] ne {}} {
        set result [_datasetLockPayload $session $lock]
        dict set result expected_sha256 [dict get $result sha256]
        dict set result size_bytes [dict get $lock size]
        dict set result integrity locked
        return $result
    }
    set session [_sessionInspectionRequire $session]
    set record [sessionInspectionDataset $datasetId $session]
    return [_sessionInspectionDatasetLocationFromRecord $session $datasetId $record]
}
proc ::GX::_sessionInspectionDatasetLocationFromRecord {session datasetId record} {
    if {![dict exists $record path]} { error "Dataset '$datasetId' has no payload path." }
    set relative [dict get $record path]
    if {$relative eq "" || [file pathtype $relative] ne "relative" ||
        [regexp {[\r\n]} $relative]} { error "Dataset '$datasetId' payload is not Session-relative." }
    set path [_sessionInspectionLocalFile $session $relative "Dataset '$datasetId' payload"]
    set expected [expr {[dict exists $record canonical_sha256] ? [dict get $record canonical_sha256] : ""}]
    if {![regexp {^[0-9a-fA-F]{64}$} $expected]} {
        error "Dataset '$datasetId' has no canonical SHA-256."
    }
    return [dict create dataset_id $datasetId path $path relative_path $relative expected_sha256 [string tolower $expected] size_bytes [file size $path] format [dict get $record format] contract [datasetPublicationV2DictDefault $record kind {}] integrity not_checked]
}
proc ::GX::sessionInspectionDatasetPayload {datasetId {session ""}} {
    if {$session eq {}} {set session $::GX::currentSession}
    if {[set lock [_datasetLockRead $session $datasetId]] ne {}} {return [_datasetLockPayload $session $lock]}
    set session [_sessionInspectionRequire $session]
    set record [sessionInspectionDataset $datasetId $session]
    if {[datasetPublicationV2DictDefault $record storage_provider {}] eq "remote"} {
        set origin [_datasetRemoteVerifyRecord $datasetId $record]
        return [dict create dataset_id $datasetId path {} relative_path {} sha256 [dict get $origin sha256] format [dict get $record format] contract [datasetPublicationV2DictDefault $record kind {}] remote_source $origin]
    }
    set result [_sessionInspectionDatasetLocationFromRecord $session $datasetId $record]
    if {![string equal -nocase [_sessionInspectionVerifiedDigest $session [dict get $result path] [dict get $result expected_sha256]] [dict get $result expected_sha256]]} {error "Dataset '$datasetId' payload SHA-256 mismatch."}
    return [dict create dataset_id $datasetId path [dict get $result path] relative_path [dict get $result relative_path] sha256 [dict get $result expected_sha256] format [dict get $result format] contract [dict get $result contract]]
}
proc ::GX::_sessionInspectionVerifiedDigest {session path expected} {
    variable sessionInspectionDigestSession
    variable sessionInspectionDigests
    if {![llength [info commands _interactiveDocumentCacheEnsure]] || ![_interactiveDocumentCacheEnsure] ||
        [catch {::GX::NativeDocument::snapshotCache identity $path} before]} {
        return [sha256File $path]
    }
    if {![info exists sessionInspectionDigestSession] || $sessionInspectionDigestSession ne $session} {
        set sessionInspectionDigestSession $session
        set sessionInspectionDigests {}
    }
    # Keep only verified hashes, never payload bytes. High-resolution ctime
    # also detects an in-place edit whose size and mtime were restored.
    set witness [list $before $expected]
    if {[dict exists $sessionInspectionDigests $path] && [dict get $sessionInspectionDigests $path] eq $witness} {return $expected}
    set actual [sha256File $path]
    if {[catch {::GX::NativeDocument::snapshotCache identity $path} after] || $after ne $before} {
        error {Dataset payload changed during SHA-256 verification.}
    }
    if {[string equal -nocase $actual $expected]} {dict set sessionInspectionDigests $path $witness}
    return $actual
}

proc ::GX::sessionInspectionFileInventory {{session ""}} {
    set session [_sessionInspectionRequire $session]
    set out {}
    foreach p [_sessionInspectionFiles $session] {
        set n [file normalize $p]
        set root [file normalize $session]
        if {[string first "$root/" "$n/"] != 0} continue
        set rel [string range $n [expr {[string length $root]+1}] end]
        lappend out [dict create path $rel size [file size $p] sha256 [sha256File $p] extension [string tolower [file extension $p]]]
    }
    return $out
}

proc ::GX::sessionInspectionWriteSnapshot {path {session ""}} {
    set session [_sessionInspectionRequire $session]
    set path [file normalize $path]
    file mkdir [file dirname $path]
    set tmp "$path.tmp.[pid].[clock clicks]"
    set fd [open $tmp w]
    fconfigure $fd -encoding utf-8 -translation lf
    puts $fd "GXTXT_SESSION_INSPECTION_V1"
    set summary [sessionInspectionSummary $session]
    dict for {k v} $summary { _sessionInspectionWriteRec $fd session "" $k $v }

    set manifest [parseIni [file join $session metadata manifest.ini]]
    dict for {k v} $manifest { _sessionInspectionWriteRec $fd manifest "" $k $v }

    foreach id [sessionInspectionDatasetIds $session] {
        set ds [sessionInspectionDataset $id $session]
        dict for {k v} $ds { _sessionInspectionWriteRec $fd dataset $id $k $v }
        if {[llength [info commands ::GX::datasetMetadataRead]]} {
            if {![catch {set meta [datasetMetadataRead $session $id]}]} {
                dict for {k v} $meta { _sessionInspectionWriteRec $fd dataset_metadata $id $k $v }
            }
        }
        if {[llength [info commands ::GX::datasetUserNotes]]} {
            if {![catch {set note [datasetUserNotes $id]}] && $note ne ""} { _sessionInspectionWriteRec $fd dataset_note $id markup $note }
        }
    }
    if {[llength [info commands ::GX::scriptRegistryList]]} {
        foreach script [scriptRegistryList session $session] {
            set id [dict get $script id]
            foreach key {id name language scope description version revision sha256 required_apis source_scope source_id source_sha256 created_at updated_at} {
                _sessionInspectionWriteRec $fd script $id $key [dict get $script $key]
            }
            dict for {name descriptor} [dict get $script parameters] {
                foreach key {type required default description} {
                    _sessionInspectionWriteRec $fd script $id "parameter.$name.$key" [dict get $descriptor $key]
                }
            }
        }
    }
    foreach runDir [lsort -dictionary [glob -nocomplain -types d -directory [file join $session analysis scripts] *]] {
        set report [file join $runDir execution.ini]
        if {![file isfile $report]} continue
        set runId [file tail [file dirname $report]]
        set execution [parseIni $report]
        dict for {key value} $execution {
            _sessionInspectionWriteRec $fd script_execution $runId $key $value
        }
    }
    foreach moduleDir [lsort -dictionary [glob -nocomplain -types d -directory [file join $session metadata documentation] *]] {
        foreach snapshotDir [lsort -dictionary [glob -nocomplain -types d -directory $moduleDir *]] {
            set report [file join $snapshotDir record.ini]
            set manual [file join $snapshotDir manual.md]
            if {![file isfile $report] || ![file isfile $manual]} continue
            set record [parseIni $report]
            if {![dict exists $record documentation.sha256] || [dict get $record documentation.sha256] ne [sha256File $manual]} continue
            set identity "[file tail $moduleDir]/[file tail $snapshotDir]"
            dict for {key value} $record {
                _sessionInspectionWriteRec $fd module_documentation $identity $key $value
            }
            _sessionInspectionWriteRec $fd module_documentation $identity manual_path \
                "metadata/documentation/[file tail $moduleDir]/[file tail $snapshotDir]/manual.md"
        }
    }
    foreach rec [sessionInspectionFileInventory $session] {
        set rel [dict get $rec path]
        foreach k {size sha256 extension} { _sessionInspectionWriteRec $fd file $rel $k [dict get $rec $k] }
    }
    close $fd
    file rename -force -- $tmp $path
    return $path
}
# Additive bounded read-only Markdown discovery for Project Info; scientific
# payloads are never hashed merely to list a Session's documents.
proc ::GX::sessionInspectionMarkdownDocuments {{session {}}} {
    set session [_sessionInspectionRequire $session];set out {}
    foreach path [_sessionInspectionFiles $session] {
        if {[string tolower [file extension $path]] ne {.md}} continue
        set relative [string range $path [expr {[string length $session]+1}] end]
        if {[catch {set info [sessionInspectionResolveResource $relative $session]} reason]} {
            lappend out [dict create path $relative status unavailable diagnostic $reason size 0 sha256 {} extension .md]
        } else {
            lappend out [dict create path $relative status verified size [dict get $info size_bytes] sha256 [dict get $info sha256] extension .md]
        }
    }
    return $out
}

# Read-only typed result projection of existing authorities, not a Results store.
proc ::GX::sessionInspectionResults {session {offset 0} {limit 500}} {
    set session [_sessionInspectionRequire $session]
    if {![string is integer -strict $offset] || $offset<0 || ![string is integer -strict $limit] || $limit<1 || $limit>1000} {error {Results query requires offset >= 0 and limit 1..1000}}
    set imports {};set scriptImports {}
    foreach path [lrange [lsort [glob -nocomplain -directory [file join $session metadata acquisitions] *.tcldict]] 0 9999] {
        if {[file type $path] ne {file} || [file size $path]>65536} continue
        set fd [open $path];fconfigure $fd -encoding utf-8;try {set receipt [read $fd]} finally {close $fd}
        if {[catch {dict get $receipt schema} schema] || $schema ne {gxtxt.acquisition_receipt.v1}} continue
        foreach output [dict get $receipt outputs] {if {[string match session:* $output]} {lappend scriptImports $receipt} else {dict lappend imports $output $receipt}}
    }
    set rows {};set records [_sessionInspectionDatasetRecords $session]
    foreach id [lsort -dictionary [dict keys $records]] {
        set dataset [dict get $records $id]
        set producer [datasetPublicationV2DictDefault $dataset producer_module [datasetPublicationV2DictDefault $dataset source_module unknown]]
        set category [expr {[moduleField $producer kind {}] eq {acquisition} ? {Acquisition/import} : ([moduleField $producer kind {}] eq {analysis} ? {Analysis} : ([moduleField $producer kind {}] eq {viewer} ? {Viewer publications} : {Canonical Datasets}))}]
        set receipt [dict create id dataset:$id category $category name $id type [datasetPublicationV2DictDefault $dataset contract [datasetPublicationV2DictDefault $dataset kind {}]] producer $producer state {Registered canonical output} dataset_id $id session $session timestamp [datasetPublicationV2DictDefault $dataset created_at {}] summary $dataset origin user_scientific]
        if {$category eq {Acquisition/import}} {
            if {[dict exists $imports $id]} {dict set receipt summary import_outcomes [dict get $imports $id];dict set receipt state {Import completed; canonical output registered}} else {dict set receipt historical_operation_status {Publication verified by Registry; historical import operation status is not independently recorded}}
        }
        lappend rows $receipt
    }
    foreach receipt $scriptImports {
        lappend rows [dict create id acquisition:[dict get $receipt id] category Acquisition/import name [join [dict get $receipt outputs] {, }] type session_script producer [dict get $receipt module_id] state [dict get $receipt state] session $session timestamp [dict get $receipt timestamp] summary $receipt origin user_scientific]
    }
    # Inspect only descriptor-declared reports, never a recursive technical tree.
    foreach module $::GX::moduleOrder {
        if {[moduleField $module kind {}] ne {analysis}} continue
        foreach name [splitList [moduleExpectedOutputs $module]] {
            if {![regexp {(_report\.(txt|md|html)|_summary\.ini)$} $name]} continue
            set relative [file join analysis [sanitize $module] $name]
            set reports [list [list "analysis:$module:$name" $relative]]
            if {[datasetPublicationUsesRunDirectory $module] && $name eq "join_report.txt"} {
                dict for {datasetId dataset} $records {
                    if {[datasetPublicationV2DictDefault $dataset source_module {}] ne $module ||
                        ![dict exists $dataset path]} continue
                    set csv [dict get $dataset path]
                    if {![regexp {^analysis/sequence[.]table_join/runs/sequence[.]table_join-analysis-[0-9]+-[0-9]+-[0-9]+/joined_sequence[.]csv$} $csv]} continue
                    lappend reports [list "analysis:$module:$name:$datasetId" [file join [file dirname $csv] $name] $datasetId]
                }
            }
            foreach report $reports {
                lassign $report id relative datasetId
                if {[catch {sessionInspectionResolveResource $relative $session} verified]} continue
                set path [dict get $verified path]
                set fd [open $path];fconfigure $fd -encoding utf-8
                try {set content [read $fd 32768];set truncated [expr {![eof $fd]}]} finally {close $fd}
                set label "[moduleField $module name] — $name"
                if {$datasetId ne {}} {append label " ($datasetId)"}
                lappend rows [dict create id $id category Analysis name $label type scientific_report producer $module state {Declared report available} session $session timestamp [clock format [file mtime $path] -format {%Y-%m-%dT%H:%M:%S%z}] summary [dict create relative_path $relative sha256 [dict get $verified sha256] text $content truncated $truncated] origin user_scientific]
            }
        }
    }
    foreach run [scriptExecutionRunSummaries $session] {
        if {[datasetPublicationV2DictDefault $run origin user_script] eq {core_service}} continue
        set id [dict get $run id]
        set category {User Script Jobs};set producer [datasetPublicationV2DictDefault $run reference unknown]
        if {[datasetPublicationV2DictDefault $run origin user_script] eq {scientific_provider}} {set category {Scientific Jobs};set producer SCIENTIFIC_EXECUTION_API_v1;dict unset run reference}
        lappend rows [dict create id script:$id category $category name [datasetPublicationV2DictDefault $run script_name $id] type script_job producer $producer state [datasetPublicationV2DictDefault $run state {not recorded}] job_id $id session $session timestamp [datasetPublicationV2DictDefault $run started {}] summary $run origin user_script]
    }
    set total [llength $rows]
    return [dict create api_id SESSION_INSPECTION_API_v1 projection user_results session $session offset $offset limit $limit total $total records [lrange $rows $offset [expr {$offset+$limit-1}]] has_next [expr {$offset+$limit<$total}] classification_owner {Dataset provenance / Script Job inspection}]
}
