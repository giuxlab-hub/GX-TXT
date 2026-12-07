# SPDX-License-Identifier: GPL-3.0-or-later
# Large notebooks store raw GXMF carriers and ordered native typed values
# through the same managed Resource owner used by portable Workspaces.
namespace eval ::GX::MathematicsAlgebra {
    variable carrierFormat gxtxt.mathematics.algebra-gxmf-pack.v1
    variable indexFormat gxtxt.mathematics.algebra-gxmf-index.v1
    variable entryFormat gxtxt.mathematics.algebra-entries.gxval.v1
    variable historyFormat gxtxt.mathematics.algebra-history.gxval.v1
}

proc ::GX::MathematicsAlgebra::resourceValue {wire format limit} {
    if {[lindex $wire 0] ne {resource}} {error {Expected a native notebook Resource reference.}}
    set reference [::GX::nativeWorkspaceDecode $wire]
    if {[lsort [dict keys $reference]] ne {api_id document_id metadata owner_generation sha256 size_bytes} ||
        [dict get $reference api_id] ne {INTERACTIVE_DOCUMENT_RESOURCE_API_v1} ||
        [dict get $reference metadata format] ne $format ||
        [dict get $reference owner_generation] eq {} ||
        ![regexp {^[a-f0-9]{64}$} [dict get $reference sha256]] ||
        [dict get $reference size_bytes] < 1 || [dict get $reference size_bytes] > $limit ||
        ![::GX::workspaceNative typed_equivalent $wire [::GX::nativeWorkspaceEncode {resource {named resource_metadata}} $reference]]} {
        error {Invalid Algebra notebook Resource type, identity or size.}
    }
    return $reference
}

proc ::GX::MathematicsAlgebra::readResourceBytes {reference} {
    set reader [::GX::interactiveDocumentResourceOpenReader $reference]
    try {
        set bytes [binary format a* {}]
        while {1} {
            set part [::GX::interactiveDocumentResourceNext $reader]
            append bytes [dict get $part bytes]
            if {[dict get $part eof]} break
        }
        return $bytes
    } finally {::GX::interactiveDocumentResourceCloseReader $reader}
}

proc ::GX::MathematicsAlgebra::carrierIndex {fields} {
    variable carrierFormat
    variable indexFormat
    if {[lindex [dict get $fields packs] 0] ne {array}} {error {Invalid Algebra Function pack list.}}
    set packs {}
    foreach wire [lindex [dict get $fields packs] 1] {
        lappend packs [resourceValue $wire $carrierFormat 16777280]
    }
    set indexRef [resourceValue [dict get $fields index] $indexFormat 67108864]
    set wire [::GX::nativeWorkspaceValueDecode [readResourceBytes $indexRef]]
    set locations [::GX::nativeWorkspaceDecode $wire]
    if {![::GX::workspaceNative typed_equivalent $wire [::GX::nativeWorkspaceEncode {map {tuple {int int int}}} $locations]]} {
        error {Invalid Algebra Function index.}
    }
    set carriers {}
    set ranges {}
    dict for {hash triple} $locations {
        lassign $triple pack offset size
        if {![regexp {^[0-9a-f]{64}$} $hash] || $pack < 0 || $pack >= [llength $packs] ||
            $offset < 0 || $size < 1 || $offset + $size > [dict get [lindex $packs $pack] size_bytes]} {
            error {Invalid Algebra Function range.}
        }
        dict set carriers $hash [dict create pack [lindex $packs $pack] offset $offset size $size]
        dict lappend ranges $pack [list $offset $size]
    }
    for {set i 0} {$i < [llength $packs]} {incr i} {
        set end 0
        foreach span [lsort -integer -index 0 [dict get $ranges $i]] {
            lassign $span offset size
            if {$offset != $end} {error {Algebra Function ranges are incomplete or overlap.}}
            incr end $size
        }
        if {$end != [dict get [lindex $packs $i] size_bytes]} {error {Incomplete Algebra Function pack.}}
    }
    return $carriers
}

proc ::GX::MathematicsAlgebra::readPackedCarrier {location hash size} {
    set ref [dict get $location pack]
    set offset [dict get $location offset]
    if {$size != [dict get $location size]} {error {The selected Function length differs from its notebook entry.}}
    if {$size <= 1048576} {
        set bytes [lindex [::GX::interactiveDocumentResourceReadRanges $ref [list [list $offset $size]]] 0]
    } else {
        set bytes [string range [readResourceBytes $ref] $offset [expr {$offset+$size-1}]]
    }
    if {[::GX::workspaceNative mathematical_carrier_sha256 $bytes] ne $hash} {error {The notebook Function differs from its original bytes.}}
    return $bytes
}

proc ::GX::MathematicsAlgebra::layoutCarrier {stored proof} {
    if {![dict exists $stored pack]} {return $stored}
    set raw [readPackedCarrier $stored [dict get $proof carrier_sha256] [dict get $proof carrier_byte_count]]
    return [binary encode base64 -maxlen 0 [zlib compress $raw 1]]
}

proc ::GX::MathematicsAlgebra::layoutRequest {fields} {
    try {
        return [::GX::nativeWorkspaceJsonEncode [list object $fields]]
    } trap {GX WORKSPACE LIMIT} {message options} {
        if {![dict exists $fields deflate_base64]} {return -options $options $message}
    }
    # Raw GXMF can occupy the full 16 MiB carrier budget. Its Base64 wire
    # representation can exceed a Workspace scalar while fitting the layout
    # worker's 32 MiB request. All scientific metadata uses the native codec.
    lassign [dict get $fields deflate_base64] kind base64
    set length [string length $base64]
    if {$kind ne {text} || $length == 0 || $length % 4 != 0 ||
        $length > 4*((16777280+65536+2)/3) ||
        ![regexp {^[A-Za-z0-9+/]+={0,2}$} $base64]} {error {Invalid saved Algebra carrier encoding.}}
    set header [::GX::nativeWorkspaceJsonEncode [list object [dict remove $fields deflate_base64]]]
    # Base64 contains no JSON quoting or escape characters.
    set request [string replace $header end end [format {,"deflate_base64":"%s"%c} $base64 125]]
    if {[string length [encoding convertto utf-8 $request]] > 33554432} {
        error {Saved Algebra layout request exceeds the 32 MiB worker limit.}
    }
    return $request
}

proc ::GX::MathematicsAlgebra::readResourceNotebook {typed} {
    variable entryFormat
    variable historyFormat
    variable entryShape
    variable savedEntryShape
    lassign $typed kind fields
    if {$kind ne {object} || [lsort [dict keys $fields]] ni {
        {entries index packs schema selected} {entries history index packs schema selected}
    } || [lindex [dict get $fields selected] 0] ne {int} ||
        [lindex [dict get $fields entries] 0] ne {array}} {
        error {Invalid managed Algebra notebook.}
    }
    set carriers [carrierIndex $fields]
    set schema [lindex [dict get $fields schema] 1]
    set shape [expr {$schema eq {gxtxt.mathematics.algebra-notebook.v5} ? $savedEntryShape : $entryShape}]
    set entries {}
    set logicalBytes 0
    foreach wire [lindex [dict get $fields entries] 1] {
        set ref [resourceValue $wire $entryFormat 67108864]
        if {[incr logicalBytes [dict get $ref size_bytes]] > 67108864} {
            error {Ordered Algebra entry metadata exceeds the 64 MiB native transport budget.}
        }
        set page [::GX::nativeWorkspaceValueDecode [readResourceBytes $ref]]
        set rows [::GX::nativeWorkspaceDecode $page]
        if {![llength $rows] || ![::GX::workspaceNative typed_equivalent $page [::GX::nativeWorkspaceEncode [list array $shape] $rows]]} {
            error {Invalid typed Algebra notebook entries.}
        }
        foreach row $rows {
            if {[dict get $carriers [dict get $row carrier_sha256] size] != [dict get $row carrier_byte_count]} {
                error {Algebra entry length differs from its Function Resource.}
            }
            lappend entries $row
        }
    }
    set history {}
    if {[dict exists $fields history]} {
        set ref [resourceValue [dict get $fields history] $historyFormat 67108864]
        set wire [::GX::nativeWorkspaceValueDecode [readResourceBytes $ref]]
        set history [::GX::nativeWorkspaceHistoryDecode $wire ::GX::nativeWorkspaceDecode]
        if {$history eq {} || ![::GX::workspaceNative typed_equivalent $wire [encodeHistory $history]]} {
            error {Invalid scientific History field types.}
        }
    }
    set value [dict create schema $schema entries $entries carriers $carriers selected [lindex [dict get $fields selected] 1]]
    return [validateNotebookEntries $value $history]
}

# Read exactly the declared output. Checking the stream before its final byte
# also distinguishes a complete stream from one followed by unused input.
proc ::GX::MathematicsAlgebra::unpackForStorage {encoded size} {
    if {$size < 1 || $size > 16777280 || [string length $encoded] > 4*((16777280+65536+2)/3)} {
        error {The saved Algebra carrier exceeds its size bound.}
    }
    set compressed [binary decode base64 -strict $encoded]
    set stream [zlib stream decompress]
    try {
        $stream put [string range $compressed 0 end-1]
        set bytes [$stream get [expr {$size+1}]]
        if {[$stream eof] || [string length $bytes] > $size} {error {Invalid compressed Algebra carrier.}}
        $stream put [string index $compressed end]
        append bytes [$stream get [expr {$size+1-[string length $bytes]}]]
        if {![$stream eof] || [string length $bytes] != $size} {error {Incomplete or oversized Algebra carrier.}}
        return $bytes
    } finally {$stream close}
}

proc ::GX::MathematicsAlgebra::storeValue {writer format typed previous} {
    return [storeValueBytes $writer $format [::GX::nativeWorkspaceValueEncode $typed] $previous]
}

proc ::GX::MathematicsAlgebra::storeValueBytes {writer format bytes previous} {
    if {$previous ne {}} {
        set ref [resourceValue $previous $format 67108864]
        if {[dict get $ref size_bytes] == [string length $bytes] && [readResourceBytes $ref] eq $bytes} {
            return $previous
        }
    }
    set ref [{*}$writer [dict create format $format] $bytes]
    return [::GX::nativeWorkspaceEncode {resource {named resource_metadata}} $ref]
}

proc ::GX::MathematicsAlgebra::storePack {writer group values prior} {
    variable carrierFormat
    set reference {}
    set offset 0
    set reusable 1
    dict for {hash size} $group {
        if {![dict exists $prior $hash]} {set reusable 0; break}
        set location [dict get $prior $hash]
        if {$reference eq {}} {set reference [dict get $location pack]}
        if {$reference ne [dict get $location pack] || $offset != [dict get $location offset] || $size != [dict get $location size]} {
            set reusable 0
            break
        }
        incr offset $size
    }
    if {$reusable && $offset == [dict get $reference size_bytes]} {
        ::GX::interactiveDocumentResourceInfo $reference
    } else {
        set bytes [binary format a* {}]
        dict for {hash size} $group {
            set stored [lindex [dict get $values $hash] 1]
            if {[dict exists $stored pack]} {
                set raw [readPackedCarrier $stored $hash $size]
            } else {
                set raw [unpackForStorage $stored $size]
                if {[::GX::workspaceNative mathematical_carrier_sha256 $raw] ne $hash} {error {The admitted Function digest differs before Save.}}
            }
            append bytes $raw
        }
        set reference [{*}$writer [dict create format $carrierFormat] $bytes]
    }
    return [::GX::nativeWorkspaceEncode {resource {named resource_metadata}} $reference]
}

proc ::GX::MathematicsAlgebra::storeResourceNotebook {writer notebook prior} {
    variable indexFormat
    variable entryFormat
    variable historyFormat
    set fields [lindex $notebook 1]
    set rows [lindex [dict get $fields entries] 1]
    set sizes {}
    foreach row $rows {
        set entry [lindex $row 1]
        set hash [lindex [dict get $entry carrier_sha256] 1]
        set size [lindex [dict get $entry carrier_byte_count] 1]
        if {$size < 1 || $size > 16777280 || ([dict exists $sizes $hash] && [dict get $sizes $hash] != $size)} {
            error {Invalid or conflicting lengths for one Function.}
        }
        dict set sizes $hash $size
    }
    set values [lindex [dict get $fields carriers] 1]
    if {[lsort [dict keys $sizes]] ne [lsort [dict keys $values]]} {error {The notebook Function inventory differs from its ordered entries.}}
    set oldLocations {}
    if {$prior ne {}} {set oldLocations [carrierIndex $prior]}
    set packs {}
    set group {}
    set index {}
    set offset 0
    dict for {hash size} $sizes {
        if {$offset && $offset + $size > 4194304} {
            lappend packs [storePack $writer $group $values $oldLocations]
            set group {}
            set offset 0
        }
        dict set group $hash $size
        dict set index $hash [list [llength $packs] $offset $size]
        incr offset $size
    }
    if {[dict size $group]} {lappend packs [storePack $writer $group $values $oldLocations]}
    set previousIndex [expr {[dict exists $prior index] ? [dict get $prior index] : {}}]
    set indexWire [storeValue $writer $indexFormat [::GX::nativeWorkspaceEncode {map {tuple {int int int}}} $index] $previousIndex]
    set pages {}
    set previous {}
    if {[dict exists $prior entries]} {set previous [lindex [dict get $prior entries] 1]}
    set logicalBytes 0
    set index 0
    while {$index < [llength $rows]} {
        set count [expr {min(32,[llength $rows]-$index)}]
        while {1} {
            set page [list array [lrange $rows $index [expr {$index+$count-1}]]]
            try {
                set bytes [::GX::nativeWorkspaceValueEncode $page]
                break
            } trap {GX WORKSPACE LIMIT} {message options} {
                if {$count == 1} {return -options $options $message}
                set count [expr {$count/2}]
            }
        }
        if {[incr logicalBytes [string length $bytes]] > 67108864} {
            error {Ordered Algebra entry metadata exceeds the 64 MiB native transport budget.}
        }
        lappend pages [storeValueBytes $writer $entryFormat $bytes [lindex $previous [llength $pages]]]
        incr index $count
    }
    set schema [expr {[dict get $fields schema] eq {text gxtxt.mathematics.algebra-notebook.v4} ?
        "gxtxt.mathematics.algebra-notebook.v5" : "gxtxt.mathematics.algebra-notebook.v3"}]
    set result [dict create schema [list text $schema] entries [list array $pages] packs [list array $packs] index $indexWire selected [dict get $fields selected]]
    if {[dict exists $fields history]} {
        set previous [expr {[dict exists $prior history] ? [dict get $prior history] : {}}]
        dict set result history [storeValue $writer $historyFormat [dict get $fields history] $previous]
    }
    return [list object $result]
}

proc ::GX::MathematicsAlgebra::saveNotebook {state expected token name properties notebook} {
    set save ::GX::MathematicsExplorer::_saveWorkspaceWithProperties
    if {$token ne [::GX::MathematicsExplorer::sessionToken]} {error {The Algebra Workspace belongs to a different Session.}}
    set create [expr {$expected eq {}}]
    set prior {}
    if {!$create} {
        set current [::GX::nativeWorkspaceMetadata [dict get $expected id]]
        foreach key {id generation revision} {
            if {[dict get $current $key] ne [dict get $expected $key]} {error {The mathematical Workspace changed before Save.}}
        }
        if {[dict get $current module_id] ne {viewer.mathematics_explorer} ||
            [dict get $current provider_id] ni {mathematics_explorer mathematics_explorer_v2}} {error {Foreign mathematical Workspace.}}
        set create [expr {[dict get $state schema] == 2 && [dict get $current provider_id] eq {mathematics_explorer}}]
        if {[dict exists $expected typed_properties]} {
            set old [lindex [dict get $expected typed_properties] 1]
            if {[dict exists $old mathematics.algebra_notebook]} {
                set fields [lindex [dict get $old mathematics.algebra_notebook] 1]
                if {[dict get $fields schema] in {{text gxtxt.mathematics.algebra-notebook.v3} {text gxtxt.mathematics.algebra-notebook.v5}}} {set prior $fields}
            }
        }
    }
    if {$notebook eq {}} {
        set receipt [$save $state $expected $token $name $properties]
        if {$prior ne {} && !$create && [catch {collectReleasedNotebookReferences $expected $token [notebookReferences $prior] {}} cleanup]} {
            dict set receipt cleanup_warning $cleanup
        }
        return $receipt
    }
    # Keep small historical Saves on their original single-commit path. A
    # reopened managed notebook keeps its Resource representation on later Saves.
    set fields [lindex $notebook 1]
    set managed [expr {$prior ne {} || [llength [lindex [dict get $fields entries] 1]] > 128}]
    set bytes 0
    dict for {hash carrier} [lindex [dict get $fields carriers] 1] {
        set value [lindex $carrier 1]
        if {[dict exists $value pack] || [incr bytes [string length $value]] > 1048576} {set managed 1; break}
    }
    if {!$managed} {
        try {
            return [$save $state $expected $token $name $properties]
        } trap {GX WORKSPACE LIMIT} {message options} {
            # These admission refusals occur before the native Save is queued.
            if {$message ni {{Workspace aggregate exceeds 16 MiB; use managed resources} {Workspace state exceeds 16 MiB; use managed resources}}} {
                return -options $options $message
            }
        }
    }
    set props [lindex $properties 1]
    if {$create} {
        set provider [expr {[dict get $state schema] == 2 ? "mathematics_explorer_v2" : "mathematics_explorer"}]
        if {$name eq {}} {set name [::GX::sessionWorkspaceAvailableName [dict get $state title]]}
        return [::GX::sessionWorkspaceCreateWithResources $provider $name $state \
            [list [namespace current]::newNotebookProperties $props $notebook $prior]]
    }
    set owner [dict get $expected id]
    variable resourceWrites
    variable saveSerial
    variable resourceCreations
    set previous [notebookReferences $prior]
    set tracking [incr saveSerial]
    set resourceWrites($tracking) {}
    set resourceCreations($tracking) {}
    try {
        set managed [storeResourceNotebook [list [namespace current]::writeTracked $owner $tracking] $notebook $prior]
        dict set props mathematics.algebra_notebook $managed
        set next [notebookReferences [lindex $managed 1]]
        set accepted [::GX::sessionWorkspaceUpdate $owner $state $expected 1 [list object $props]]
        # Submission has accepted this revision. Wait for its definitive durable
        # outcome without resubmitting it or rolling back on an observation timeout.
        while {1} {
            try {
                set durable [::GX::nativeWorkspaceFlush $owner]
                break
            } trap {GX WORKSPACE TIMEOUT} {} {continue}
        }
        foreach key {id generation revision} {
            if {[dict get $durable $key] ne [dict get $accepted $key]} {error {A different Workspace revision completed the Algebra Save.}}
        }
    } on error {message options} {
        set resourceWrites($tracking) {}
        if {![info exists accepted] && [catch {collectNotebookWrites $expected $token $resourceCreations($tracking)} cleanup]} {
            append message " Resource cleanup requires attention: $cleanup"
        }
        return -options $options $message
    } finally {unset resourceWrites($tracking) resourceCreations($tracking)}
    set result [dict merge $accepted $durable]
    if {[catch {collectReleasedNotebookReferences $expected $token $previous $next} cleanup]} {dict set result cleanup_warning $cleanup}
    return $result
}

proc ::GX::MathematicsAlgebra::newNotebookProperties {props notebook prior stage} {
    set wire [storeResourceNotebook [list ::GX::sessionWorkspaceStagedResourceWrite $stage] $notebook $prior]
    dict set props mathematics.algebra_notebook $wire
    return [list object $props]
}

proc ::GX::MathematicsAlgebra::notebookReferences {fields} {
    set refs {}
    if {$fields eq {}} {return $refs}
    set wires [concat [lindex [dict get $fields packs] 1] [lindex [dict get $fields entries] 1] [list [dict get $fields index]]]
    if {[dict exists $fields history]} {lappend wires [dict get $fields history]}
    foreach wire $wires {
        set ref [::GX::nativeWorkspaceDecode $wire]
        set identity [list [dict get $ref document_id] [dict get $ref owner_generation] [dict get $ref sha256]]
        dict set refs $identity $ref
    }
    return $refs
}

proc ::GX::MathematicsAlgebra::collectReleasedNotebookReferences {held token previous retained} {
    set groups {}
    dict for {identity ref} $previous {
        if {[dict exists $retained $identity]} continue
        lassign $identity id generation hash
        dict set groups [list $id $generation] $hash $ref
    }
    dict for {key refs} $groups {
        lassign $key id generation
        # A live foreign Workspace owns its own pool. Deleted and imported
        # Resource owners keep their original generation in the native store.
        if {$id ne [dict get $held id] && [::GX::interactiveDocumentExists $id]} continue
        collectNotebookWrites [dict create id $id generation $generation] $token $refs
    }
}

proc ::GX::MathematicsAlgebra::writeTracked {owner trackingName metadata bytes} {
    # Tcl invokes the writer below storeResourceNotebook, through its pack or
    # page writer. Use a per-Save namespace token so nested calls stay isolated.
    variable resourceWrites
    variable resourceCreations
    set write [::GX::_managedResourceWriteWithDisposition $owner $metadata $bytes]
    set ref [dict get $write reference]
    set hash [dict get $ref sha256]
    dict set resourceWrites($trackingName) $hash $ref
    if {[dict get $write disposition] eq {created}} {
        dict set resourceCreations($trackingName) $hash $ref
    }
    return $ref
}

proc ::GX::MathematicsAlgebra::liveResources {owner} {
    variable pages
    variable resourceWrites
    set refs {}
    foreach w [array names pages] {
        if {[lindex [dict get $pages($w) context] 4] ne [::GX::interactiveDocumentSessionToken]} continue
        dict for {hash stored} [dict get $pages($w) carriers] {
            if {[dict exists $stored pack] && [dict get $stored pack document_id] eq $owner} {
                set ref [dict get $stored pack]
                dict set refs [dict get $ref sha256] $ref
            }
        }
    }
    foreach token [array names resourceWrites] {
        dict for {hash ref} $resourceWrites($token) {
            if {[dict get $ref document_id] eq $owner} {dict set refs $hash $ref}
        }
    }
    return [dict values $refs]
}

proc ::GX::MathematicsAlgebra::collectNotebookWrites {receipt token refs} {
    if {![dict size $refs] || $token ne [::GX::interactiveDocumentSessionToken]} return
    set owner [dict get $receipt id]
    if {[::GX::_documentResourceOwnerGeneration $owner] ne [dict get $receipt generation]} return
    # Keep an active GUI's previous pack until that editor replaces its bindings
    # or closes. Committed documents and History are protected by the collector.
    variable deferred
    set key [list $token $owner [dict get $receipt generation]]
    foreach ref [liveResources $owner] {
        set hash [dict get $ref sha256]
        if {[dict exists $refs $hash]} {
            dict set deferred $key $hash $ref
            dict unset refs $hash
        }
    }
    ::GX::_documentResourceCollectCandidates $owner {} $refs
}

proc ::GX::MathematicsAlgebra::releaseDeferred {} {
    variable deferred
    if {![info exists deferred] || ![dict size $deferred]} return
    if {![info exists ::GX::currentSession] || $::GX::currentSession eq {}} return
    set current [::GX::interactiveDocumentSessionToken]
    dict for {key refs} $deferred {
        lassign $key token id generation
        dict unset deferred $key
        if {$token ne $current} continue
        try {
            collectNotebookWrites [dict create id $id generation $generation] $token $refs
        } trap {GX WORKSPACE MISSING} {} {
            # The original Workspace owner has been removed.
            continue
        } on error {message options} {
            dict set deferred $key $refs
            return -options $options $message
        }
    }
}

proc ::GX::MathematicsAlgebra::adoptSavedCarriers {w receipt} {
    variable pages
    if {[info exists pages($w)] && [dict exists $receipt typed_properties]} {
        set props [lindex [dict get $receipt typed_properties] 1]
        if {[dict exists $props mathematics.algebra_notebook]} {
            set fields [lindex [dict get $props mathematics.algebra_notebook] 1]
            if {[dict get $fields schema] in {{text gxtxt.mathematics.algebra-notebook.v3} {text gxtxt.mathematics.algebra-notebook.v5}}} {
                set index [carrierIndex $fields]
                if {[lsort [dict keys $index]] ne [lsort [dict keys [dict get $pages($w) carriers]]]} {
                    error {The active Function inventory changed during Save.}
                }
                dict set pages($w) carriers $index
            }
        }
    }
    releaseDeferred
}

