# SPDX-License-Identifier: GPL-3.0-only
# Dataset Authority owns the durable lock. A locked read uses only its admitted
# Session projection and the saved identity, so it never probes the source.
namespace eval ::GX::DatasetLock {
    variable decoded {}
    variable decodedSession {}
    variable protected {}
    variable transition {}
    variable presentation {}
    variable unpacked {}
}

proc ::GX::_datasetLockHeader {record} {
    set lock [datasetPublicationV2DictDefault $record dataset_user_lock {}]
    if {$lock eq {} || [datasetPublicationV2DictDefault $lock version 0] ne {1}} {return {}}
    return $lock
}

proc ::GX::_datasetLockMode {record} {
    if {[_datasetLockHeader $record] ne {}} {return locked}
    set path [datasetPublicationV2DictDefault $record path {}]
    if {[datasetPublicationV2DictDefault $record storage_provider {}] eq {remote} ||
        [string is true -strict [datasetPublicationV2DictDefault $record immutable 0]] ||
        ![string match datasets/* $path] || [file pathtype $path] ne {relative} ||
        [regexp {(^|/)(\.|\.\.)(/|$)|\\} $path]} {return unavailable}
    return unlocked
}

proc ::GX::_datasetLockLease {session} {
    if {$::GX::ProjectSessionLease::path eq $session && $::GX::ProjectSessionLease::channel ne {}} {
        return $::GX::ProjectSessionLease::channel
    }
    # Headless consumers retain the same existing lifecycle lease as the GUI.
    # This branch runs on first admission, never on a subsequent locked read.
    set channel [_projectSessionLeaseAcquire $session]
    _projectSessionLeaseRelease
    set ::GX::ProjectSessionLease::channel $channel
    set ::GX::ProjectSessionLease::path $session
    return $channel
}
proc ::GX::_datasetLockLeaseCommand {channel mode} {
    puts -nonewline $channel $mode
    flush $channel
    if {[gets $channel response]<0} {error {Session lifecycle owner closed. Reopen the Session.}}
    if {$response ne {OK}} {error {Close this Session in the other GX-TXT process before unlocking the Dataset.}}
}

proc ::GX::_datasetLockCurrent {session id} {
    if {$session eq {} || $session ne $::GX::currentSession ||
        $session ne $::GX::datasetAuthorityLoadedSession} {return {}}
    if {$::GX::DatasetLock::transition eq [list $session $id]} {return {}}
    return [datasetField $id dataset_user_lock {}]
}
proc ::GX::_datasetLockRead {session id} {
    variable ::GX::DatasetLock::decoded
    variable ::GX::DatasetLock::decodedSession
    set lock [_datasetLockCurrent $session $id]
    if {$lock eq {} || [dict get $lock version] ne {1}} {return {}}
    if {$::GX::ProjectSessionLease::path ne $session || $::GX::ProjectSessionLease::channel eq {}} {
        _datasetLockLease $session
        # The previous registry load might have preceded the lifecycle lease.
        # Acquire a fresh owned projection once before trusting that record.
        if {$::GX::datasetAuthoritySession ne $session} {
            datasetAuthorityTransaction $session {list}
            set lock [_datasetLockCurrent $session $id]
            if {$lock eq {}} {return {}}
        }
    }
    if {$session ne $decodedSession} {set decoded {};set decodedSession $session}
    set token [dict get $lock token]
    if {![dict exists $decoded $token]} {
        set data [_datasetLockUnpack $lock]
        dict set decoded $token [dict merge [dict remove $lock sealed] $data]
    }
    return [dict get $decoded $token]
}
proc ::GX::_datasetLockUnpack {lock} {
    variable ::GX::DatasetLock::unpacked
    set token [dict get $lock token]
    set sealed [dict get $lock sealed]
    if {![dict exists $unpacked $token] || [dict get $unpacked $token sealed] ne $sealed} {
        set value [encoding convertfrom utf-8 [zlib decompress [binary decode base64 $sealed]]]
        dict set unpacked $token [dict create sealed $sealed value $value]
    }
    return [dict get $unpacked $token value]
}
proc ::GX::_datasetLockAssertWritable {id} {
    if {[datasetField $id dataset_user_lock {}] ne {}} {
        return -code error -errorcode {GX DATASET LOCKED} "Dataset '$id' is locked. Unlock it before making changes."
    }
}
proc ::GX::_datasetLockPayload {session lock} {
    set payload [dict get $lock payload]
    return [dict merge $payload [dict create path [file join $session [dict get $payload relative_path]]]]
}
proc ::GX::_datasetLockPreviewIdentity {session lock field} {
    set identity [dict get $lock $field]
    # An independently mutable linked input keeps its own currentness checks.
    set linked [datasetPublicationV2DictDefault [lindex $identity 3] curve_digitizer.source_dataset_id {}]
    if {$linked ne {}} {lset identity 7 [datasetViewerLinkedSourceIdentity $session $linked]}
    return $identity
}
proc ::GX::_datasetLockAssertPathWritable {path} {
    variable ::GX::DatasetLock::protected
    if {[dict exists $protected $path]} {_datasetLockAssertWritable [dict get $protected $path]}
}
proc ::GX::_datasetLockRegisterProtection {session id lock} {
    variable ::GX::DatasetLock::protected
    foreach relative [dict get $lock protected_paths] {dict set protected [file join $session $relative] $id}
}

proc ::GX::datasetLockSet {session id locked} {
    variable ::GX::DatasetLock::transition
    variable ::GX::DatasetLock::decoded
    if {$session eq {} || $session ne $::GX::currentSession || ![string is boolean -strict $locked]} {
        error {Choose a Dataset in the current Session.}
    }
    if {[datasetAuthorityActive] || $::GX::DatasetPrivate::activeContext ne {}} {
        error {Dataset protection is a Session owner operation.}
    }
    if {$transition ne {}} {error {A Dataset lock change is already running.}}
    set channel [_datasetLockLease $session]
    if {!$locked} {_datasetLockLeaseCommand $channel E}
    set transition [list $session $id]
    try {
        # Existing trusted handles observe the transition in memory before
        # the files can become writable. Other Session holders block unlock.
        return [datasetAuthorityTransaction $session ::GX::_datasetLockCommit $session $id $locked]
    } finally {
        set transition {}
        if {!$locked} {_datasetLockLeaseCommand $channel S}
    }
}

proc ::GX::_datasetLockCommit {session id locked} {
    variable datasetRegistry
    variable ::GX::DatasetLock::protected
    variable ::GX::DatasetLock::decoded
    if {[datasetField $id id {}] ne $id} {error {Unknown Dataset.}}
    set current [datasetField $id dataset_user_lock {}]
    if {$locked && $current ne {} || !$locked && $current eq {}} {return $locked}
    if {$locked} {
        set raw [_datasetRevisionLookupRecord $session $id]
        if {[_datasetLockMode $raw] ne {unlocked}} {error {Only an imported, writable Session-owned Dataset can be locked.}}
        set payload [sessionInspectionDatasetPayload $id $session]
        set relative [dict get $payload relative_path]
        set path [dict get $payload path]
        if {[_datasetDeleteStorageShared $session $id $path]} {error {The Dataset shares its backing file with another Dataset.}}
        lassign [_datasetMetadataPath $session $id $raw] metadataRel metadataPath
        set noteRel [datasetNoteRelativePath $id]
        set notesPath [file join $session $noteRel]
        if {[_datasetDeleteMetadataShared $session $id $metadataPath] ||
            [_datasetDeleteNoteShared $session $id $notesPath]} {error {The Dataset shares a metadata resource.}}
        set revision [_datasetRevisionSelectedToken $session $id $raw]
        set metadata [_datasetMetadataReadRecord $session $id $raw]
        set preview [datasetPreviewCacheSource $id]
        set curve [_curveSourceIdentity $session $id]
        set projection {}
        foreach key [array names datasetRegistry "$id,*"] {
            set field [string range $key [expr {[string length $id]+1}] end]
            if {![dict exists $raw $field] || [dict get $raw $field] ne $datasetRegistry($key)} {
                dict set projection $field $datasetRegistry($key)
            }
        }
        set sealed [dict create preview_source $preview viewer_source [datasetViewerScientificIdentity $id] \
            curve_identity $curve metadata $metadata revision_record [lindex $revision 3] \
            session_origin [sessionOriginRead $session] projection $projection]
        set modes {};set digests {}
        foreach rel [list $relative $metadataRel $noteRel] {
            set candidate [file join $session $rel]
            if {[file exists $candidate]} {
                _sessionInspectionLocalFile $session $rel {Dataset lock resource}
                set original [file attributes $candidate -permissions]
                dict set modes $rel $original
                dict set digests $rel [expr {$rel eq $relative ? [dict get $payload sha256] : [sha256File $candidate]}]
            } else {
                dict set digests $rel {}
            }
        }
        if {[dict get $digests $relative] ne [dict get $payload sha256] ||
            [dict get $digests $metadataRel] ne [lindex $revision 4]} {error {Dataset changed while preparing its lock.}}
        set lock [dict create version 1 token [parallelOctaveRandomToken] payload [dict remove $payload path] \
            size [file size $path] metadata_sha256 [lindex $revision 4] namespace [_datasetNamespaceFromMetadata $session $metadata] \
            protected_paths [list $relative $metadataRel $noteRel] modes $modes digests $digests \
            sealed [binary encode base64 -maxlen 0 [zlib compress [encoding convertto utf-8 $sealed]]]]
        dict for {rel mode} $modes {
            datasetAuthorityRequest PERMISSIONS "[format %04o [expr {$mode & 07555}]]\n[file join $session $rel]"
        }
        datasetAuthorityFault lock_permissions
        set datasetRegistry($id,dataset_user_lock) $lock
        set datasetRegistry($id,immutable) 1
        _datasetRegistrySaveIds $session [list $id] {dataset_user_lock immutable}
        datasetAuthorityFault lock_registry
        _datasetLockRegisterProtection $session $id $lock
    } else {
        dict for {rel mode} [dict get $current modes] {
            datasetAuthorityRequest PERMISSIONS "$mode\n[file join $session $rel]"
        }
        datasetAuthorityFault lock_permissions
        set raw [dict get [_datasetLockUnpack $current] revision_record]
        unset datasetRegistry($id,dataset_user_lock)
        if {[dict exists $raw $id,immutable]} {
            set datasetRegistry($id,immutable) [dict get $raw $id,immutable]
        } else {unset -nocomplain datasetRegistry($id,immutable)}
        _datasetRegistrySaveIds $session [list $id] {dataset_user_lock immutable}
        datasetAuthorityFault lock_registry
        foreach rel [dict get $current protected_paths] {dict unset protected [file join $session $rel]}
        dict unset decoded [dict get $current token]
    }
    return $locked
}

proc ::GX::datasetLockVerify {session id} {
    if {![datasetAuthorityActive $session]} {return [datasetAuthorityTransaction $session ::GX::datasetLockVerify $session $id]}
    set lock [datasetField $id dataset_user_lock {}]
    if {$lock eq {}} {error {Choose a locked Dataset to verify.}}
    set original [dict get [_datasetLockUnpack $lock] revision_record]
    set current [_datasetRevisionLookupRecord $session $id]
    set descriptor {}
    foreach field [lsort [dict keys [dict remove $current immutable dataset_user_lock]]] {
        dict set descriptor $id,$field [dict get $current $field]
    }
    if {$descriptor ne [dict remove $original $id,immutable] || [dict get $current dataset_user_lock] ne $lock ||
        ![string is true -strict [dict get $current immutable]]} {error {Locked Dataset Registry record differs from its verified revision.}}
    dict for {relative expected} [dict get $lock digests] {
        set candidate [file join $session $relative]
        if {$expected eq {}} {
            if {![catch {file lstat $candidate unused}]} {error "Unexpected locked Dataset resource: $relative"}
            continue
        }
        set path [_sessionInspectionLocalFile $session $relative {Locked Dataset resource}]
        if {[sha256File $path] ne $expected} {error "Locked Dataset integrity check failed for '$relative'."}
        if {[file attributes $path -permissions] & 0222} {error "Locked Dataset file protections are missing for '$relative'."}
    }
    return [dict create dataset_id $id valid 1]
}

# Preview controls can still request other derived representations while the
# scientific metadata is frozen. These presentation drafts are process-local.
proc ::GX::_datasetLockPreviewPreference {id {settings @read}} {
    variable ::GX::DatasetLock::presentation
    set lock [_datasetLockRead $::GX::currentSession $id]
    if {$lock eq {}} {return {}}
    set token [dict get $lock token]
    if {$settings ne {@read}} {dict set presentation $token $settings}
    return [datasetPublicationV2DictDefault $presentation $token {}]
}

# A release can preserve cache keys over reviewed read-path-only replacements.
# An unknown renderer binary or source digest always keeps its own identity.
proc ::GX::_datasetLockCompatibleRendererDigest {path actual} {
    variable ::GX::DatasetLock::compatibleRenderers
    if {[info exists compatibleRenderers] && [dict exists $compatibleRenderers $path $actual]} {
        return [dict get $compatibleRenderers $path $actual]
    }
    return $actual
}
set ::GX::DatasetLock::compatibility [file join [file dirname [info script]] dataset_lock_preview_compat.tcl]
if {[file isfile $::GX::DatasetLock::compatibility]} {source $::GX::DatasetLock::compatibility}
unset ::GX::DatasetLock::compatibility
