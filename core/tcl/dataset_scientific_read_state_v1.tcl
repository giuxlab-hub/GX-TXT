# SPDX-License-Identifier: GPL-3.0-or-later
# Private value transport. These values are not an independent read authority.
namespace eval ::GX::ScientificRead {
    variable stateNames {datasetRegistry datasetAuthorityBaseline datasetAuthorityLoadedSession datasetAuthorityReadSnapshot datasetAuthorityFailure}
    variable inputNames {cfg moduleCatalog moduleEnabled moduleOrder semanticDefinitions configurationValues moduleBinding moduleBindingIdentity moduleCfg repeatableValue variableReferenceIdentity datasetSchemaRegenerator}
    variable ownerNames {datasetAuthorityActive datasetAuthorityRecord _datasetAuthorityPendingRecordUnchanged datasetPublicationV2ValidateId _datasetAuthoritySemanticContext datasetAuthorityLoaded datasetAuthorityReadUnchanged datasetAuthorityTransaction _datasetAuthorityChannelRequest datasetAuthorityRequest _datasetRevisionLookupRecord _datasetRevisionSelectedToken _datasetRevisionPairOwned datasetRevisionToken loadDatasetRegistry loadDatasetRegistry_before_catalog loadDatasetRegistry_v1_before_schema datasetRegistryIds datasetRegistryPath datasetField datasetResolvePath datasetSchemaEnsure datasetSchemaEnsureV3 _datasetSchemaValueInferencePending datasetSchemaInferValues datasetSchemaInferSemantics _datasetSchemaSemanticFields datasetSchemaSplitNames semanticRegistryInfer semanticRegistryList semanticRegistryDefinition moduleIsEnabled moduleField parseIni iniUnescape _datasetMetadataPath _datasetMetadataReadRecord _sessionInspectionDatasetRecords _sessionInspectionRegistryRawRecords _sessionInspectionRegistryParseRawChannel sha256File}
}
proc ::GX::ScientificRead::owners {} {
    variable ownerNames
    set result {}
    foreach name $ownerNames {
        set command ::GX::$name
        if {![llength [info commands $command]]} {dict set result $name absent;continue}
        if {[interp alias {} $command] ne {} || [info procs $command] eq {}} {error {An altered scientific command cannot cross a GUI read yield}}
        set args {}
        foreach argument [info args $command] {
            set hasDefault [info default $command $argument default]
            lappend args [list $argument $hasDefault [expr {$hasDefault?$default:{}}]]
        }
        dict set result $name [list $args [info body $command]]
    }
    return $result
}
proc ::GX::ScientificRead::values {names} {
    set out {}
    foreach name $names {
        set variable ::GX::$name
        if {[array exists $variable]} {
            set pairs [array get $variable]
            dict set out $name [list array $pairs]
        } elseif {[info exists $variable]} {
            set value [set $variable]
            # This fixed user layout field contains only tab/panel visibility,
            # active page and a split fraction. It has no scientific input role.
            # Keep every other Configuration value in the original guard.
            if {$name eq {configurationValues}} {set value [dict remove $value viewers.mathematics_explorer.presentation]}
            dict set out $name [list scalar $value]
        } else {dict set out $name [list absent {}]}
    }
    return $out
}
proc ::GX::ScientificRead::state {} {variable stateNames;values $stateNames}
proc ::GX::ScientificRead::inputs {} {variable inputNames;values $inputNames}
proc ::GX::ScientificRead::sameValues {left right} {
    if {[dict size $left]!=[dict size $right]} {return 0}
    dict for {name pair} $left {
        if {![dict exists $right $name]} {return 0}
        lassign $pair kind data
        lassign [dict get $right $name] otherKind otherData
        if {$kind ne $otherKind} {return 0}
        if {$kind eq {array}} {
            if {[dict size $data]!=[dict size $otherData]} {return 0}
            dict for {key value} $data {
                if {![dict exists $otherData $key] || [dict get $otherData $key] ne $value} {return 0}
            }
        } elseif {$data ne $otherData} {return 0}
    }
    return 1
}
proc ::GX::ScientificRead::validateValues {value names} {
    if {[lsort [dict keys $value]] ne [lsort $names]} {error {Unexpected scientific state fields}}
    foreach name $names {
        set pair [dict get $value $name]
        if {[llength $pair]!=2 || [lindex $pair 0] ni {absent scalar array}} {error {Invalid scientific state field}}
        if {[lindex $pair 0] eq {array}} {
            set data [lindex $pair 1]
            if {[llength $data]%2 || [dict size $data]*2!=[llength $data]} {error {Duplicate scientific array fields}}
        } elseif {[lindex $pair 0] eq {absent} && [lindex $pair 1] ne {}} {error {Invalid absent scientific state}}
    }
}
proc ::GX::ScientificRead::install {value names} {
    validateValues $value $names
    if {{datasetAuthorityBaseline} in $names} {set ::GX::datasetAuthorityRegistryReadProof {}}
    foreach name $names {
        set variable ::GX::$name
        lassign [dict get $value $name] kind data
        unset -nocomplain $variable
        switch $kind {array {array set $variable $data} scalar {set $variable $data}}
    }
}
# Private lossless encoding for the two overlapping Registry representations.
# The baseline is an opaque scalar to the Authority. Keep its literal spelling
# and order. Only the flat Tcl array has unordered key/value semantics.
proc ::GX::ScientificRead::baselineArray {baseline} {
    set flat {}
    if {[llength $baseline] != 2*[dict size $baseline]} {error {Duplicate Registry baseline records}}
    dict for {id record} $baseline {
        if {[llength $record] != 2*[dict size $record]} {error {Duplicate Registry baseline fields}}
        dict for {key value} $record {
            if {[string range $key 0 [string length $id]] ne "$id," || [dict exists $flat $key]} {
                error {Ambiguous Registry baseline field}
            }
            dict set flat $key $value
        }
    }
    return $flat
}
proc ::GX::ScientificRead::packState {operation state} {
    if {$operation ni {registry revision revision_pair}} {return $state}
    lassign [dict get $state datasetAuthorityBaseline] baseKind baseline
    lassign [dict get $state datasetRegistry] arrayKind live
    if {$baseKind ne {scalar} || $arrayKind ne {array} || [string length $baseline] < 1048576} {
        return $state
    }
    if {[llength $live] != 2*[dict size $live]} {error {Duplicate scientific array fields}}
    if {[catch {baselineArray $baseline} flat]} {return $state}
    set changed {}
    set missing {}
    dict for {key value} $live {
        if {![dict exists $flat $key] || [dict get $flat $key] ne $value} {
            dict set changed $key $value
        }
    }
    dict for {key value} $flat {
        if {![dict exists $live $key]} {lappend missing $key}
    }
    # Ineligible or disjoint projections retain the original wire format.
    set delta [list baseline_array_v1 $changed $missing]
    set rawElement [list [dict get $state datasetRegistry]]
    set packedElement [list $delta]
    # Tcl's internal modified UTF-8 length is an upper bound and the
    # character count a lower bound. Compare the actual wire bytes on overlap.
    if {[string bytelength $packedElement] < [string length $rawElement] ||
        ([string length $packedElement] < [string bytelength $rawElement] &&
         [string length [encoding convertto utf-8 $packedElement]] <
         [string length [encoding convertto utf-8 $rawElement]])} {
        if {[string bytelength $live] > 33554432 &&
            [string length [encoding convertto utf-8 $live]] > 33554432} {
            error {Scientific Registry array exceeds32MiB}
        }
        dict set state datasetRegistry $delta
    }
    return $state
}
proc ::GX::ScientificRead::unpackState {operation state} {
    set entry [dict get $state datasetRegistry]
    if {[lindex $entry 0] ne {baseline_array_v1}} {return $state}
    if {$operation ni {registry revision revision_pair} || [llength $entry] != 3} {error {Invalid Registry array encoding}}
    set base [dict get $state datasetAuthorityBaseline]
    if {[llength $base] != 2 || [lindex $base 0] ne {scalar}} {error {Missing Registry array baseline}}
    set flat [baselineArray [lindex $base 1]]
    lassign $entry variant changed missing
    if {[llength $changed] != 2*[dict size $changed]} {error {Duplicate Registry array changes}}
    foreach key $missing {
        if {![dict exists $flat $key] || [dict exists $changed $key]} {error {Invalid removed Registry array field}}
        dict unset flat $key
    }
    dict for {key value} $changed {dict set flat $key $value}
    # Each literal is used once in the new array, with no plugins, nested
    # references or decompression. Bound its actual UTF-8 representation too.
    if {[string bytelength $flat] > 33554432 &&
        [string length [encoding convertto utf-8 $flat]] > 33554432} {
        error {Scientific Registry array exceeds32MiB}
    }
    dict set state datasetRegistry [list array $flat]
    return $state
}
proc ::GX::ScientificRead::boundedRead {path maximum} {
    file lstat $path info
    if {$info(type) ne {file} || $info(nlink)!=1 || $info(size)>$maximum} {error {Invalid scientific read resource}}
    set channel [open $path rb]
    try {set bytes [read $channel [expr {$maximum+1}]]} finally {close $channel}
    if {[string length $bytes]>$maximum} {error {Scientific read resource exceeds its budget}}
    set value [encoding convertfrom utf-8 $bytes]
    if {[encoding convertto utf-8 $value] ne $bytes} {error {Scientific read resource is not canonical UTF-8}}
    dict size $value
    if {[dict exists $value schema] && [dict get $value schema] in {
        gxtxt.scientific_read_request.v1 gxtxt.scientific_read_state.v1
    }} {
        dict set value state [unpackState [dict get $value operation] [dict get $value state]]
    }
    return $value
}
proc ::GX::ScientificRead::writeData {path value} {
    if {[dict exists $value schema] && [dict get $value schema] in {
        gxtxt.scientific_read_request.v1 gxtxt.scientific_read_state.v1
    }} {
        dict set value state [packState [dict get $value operation] [dict get $value state]]
    }
    set bytes [encoding convertto utf-8 $value]
    if {[string length $bytes]>33554432} {error {Scientific read state exceeds32MiB}}
    set fd [open $path {WRONLY CREAT EXCL} 0600]
    try {fconfigure $fd -translation binary -encoding binary;puts -nonewline $fd $bytes} finally {close $fd}
    return [dict create bytes [string length $bytes] sha256 [::GX::sha256File $path]]
}
proc ::GX::ScientificRead::sessionIdentity {session expected} {
    file lstat $session s
    if {$s(type) ne {directory} || [list $s(dev) $s(ino)] ne $expected} {error {Scientific read Session identity changed}}
}
