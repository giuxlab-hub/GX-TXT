# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::DatasetCurveFit {}
# Fitter-owned History representation. Native History still owns every step,
# byte limit, branch, revision, journal and durability acknowledgement.
proc ::GX::DatasetCurveFit::_historyFieldKey {args} {return [list @gxtxt.fitter.history.fields.v2 {*}$args]}
proc ::GX::DatasetCurveFit::_historyFieldValue {value} {return [list gxtxt.fitter.history.value.v1 $value]}
proc ::GX::DatasetCurveFit::_historyFieldGet {snapshot key} {
    set value [dict get $snapshot $key]
    if {[llength $value]!=2 || [lindex $value 0] ne {gxtxt.fitter.history.value.v1}} {error {Invalid Fitter History value envelope}}
    return [lindex $value 1]
}
proc ::GX::DatasetCurveFit::_historyProject {payload} {
    if {[dict exists $payload [_historyFieldKey layout]]} {
        _historyUnproject $payload
        return $payload
    }
    workspaceValidate $payload
    set result [dict create [_historyFieldKey layout] [_historyFieldValue fields_v2] [_historyFieldKey fields] [_historyFieldValue [dict keys $payload]]]
    dict for {key value} $payload {
        switch -- $key {
            records {
                set ids {}
                foreach record $value {
                    set id [dict get $record fit_curve_id]
                    if {$id eq {} || $id in $ids} {error {History requires distinct accepted fit identities}}
                    lappend ids $id
                    dict set result [_historyFieldKey fit $id fields] [_historyFieldValue [dict keys $record]]
                    dict for {field data} $record {
                        _historyFieldShape [_historyFieldKey fit $id field $field]
                        dict set result [_historyFieldKey fit $id field $field] [_historyFieldValue $data]
                    }
                }
                dict set result [_historyFieldKey fits] [_historyFieldValue $ids]
            }
            workspace_sources {
                set ids {}
                foreach source $value {
                    set id [dict get $source id]
                    if {$id eq {} || $id in $ids || [lsort [dict keys $source]] ne {id state visible}} {error {History requires complete distinct source identities}}
                    lappend ids $id
                    dict set result [_historyFieldKey source $id fields] [_historyFieldValue [dict keys $source]]
                    dict set result [_historyFieldKey source $id visible] [_historyFieldValue [dict get $source visible]]
                    set state [dict get $source state]
                    dict set result [_historyFieldKey source $id state_fields] [_historyFieldValue [dict keys $state]]
                    dict for {field data} $state {dict set result [_historyFieldKey source $id state $field] [_historyFieldValue $data]}
                }
                dict set result [_historyFieldKey sources] [_historyFieldValue $ids]
            }
            default {
                # Unknown keys must not collide with the reserved address space.
                _historyRootFieldShape $key
                dict set result $key $value
            }
        }
    }
    return $result
}
proc ::GX::DatasetCurveFit::_historyUnproject {snapshot} {
    if {![dict exists $snapshot [_historyFieldKey layout]]} {
        dict for {key value} $snapshot {_historyRootFieldShape $key}
        return $snapshot
    }
    if {[_historyFieldGet $snapshot [_historyFieldKey layout]] ne {fields_v2}} {error {Unsupported Fitter History layout}}
    set result {};set consumed [list [_historyFieldKey layout] [_historyFieldKey fields]]
    set fields [_historyFieldGet $snapshot [_historyFieldKey fields]]
    if {[llength $fields]!=[llength [lsort -unique $fields]]} {error {Duplicate Fitter History fields}}
    foreach key $fields {
        switch -- $key {
            records {
                set value {};set order [_historyFieldKey fits];lappend consumed $order
                set ids [_historyFieldGet $snapshot $order]
                if {[llength $ids]!=[llength [lsort -unique $ids]]} {error {Duplicate History fit identity}}
                foreach id $ids {
                    set address [_historyFieldKey fit $id fields];lappend consumed $address
                    set fitFields [_historyFieldGet $snapshot $address];set record {}
                    if {[llength $fitFields]!=[llength [lsort -unique $fitFields]]} {error {Duplicate History fit field}}
                    foreach field $fitFields {
                        set address [_historyFieldKey fit $id field $field];lappend consumed $address
                        _historyFieldShape $address
                        dict set record $field [_historyFieldGet $snapshot $address]
                    }
                    if {$id eq {} || [dict get $record fit_curve_id] ne $id} {error {History fit identity differs from its address}}
                    lappend value $record
                }
            }
            workspace_sources {
                set value {};set order [_historyFieldKey sources];lappend consumed $order
                set ids [_historyFieldGet $snapshot $order]
                if {[llength $ids]!=[llength [lsort -unique $ids]]} {error {Duplicate History source identity}}
                foreach id $ids {
                    if {$id eq {}} {error {Empty History source identity}}
                    set address [_historyFieldKey source $id fields];lappend consumed $address
                    set sourceFields [_historyFieldGet $snapshot $address]
                    if {[lsort $sourceFields] ne {id state visible}} {error {Invalid History source fields}}
                    set source {}
                    foreach field $sourceFields {
                        if {$field eq {id}} {dict set source id $id} elseif {$field eq {visible}} {
                            set address [_historyFieldKey source $id visible];lappend consumed $address
                            dict set source visible [_historyFieldGet $snapshot $address]
                        } else {
                            set address [_historyFieldKey source $id state_fields];lappend consumed $address
                            set stateFields [_historyFieldGet $snapshot $address];set state {}
                            if {[llength $stateFields]!=[llength [lsort -unique $stateFields]]} {error {Duplicate History source state field}}
                            foreach stateField $stateFields {
                                set address [_historyFieldKey source $id state $stateField];lappend consumed $address
                                _historyFieldShape $address
                                dict set state $stateField [_historyFieldGet $snapshot $address]
                            }
                            dict set source state $state
                        }
                    }
                    lappend value $source
                }
            }
            default {_historyRootFieldShape $key;lappend consumed $key;set value [dict get $snapshot $key]}
        }
        dict set result $key $value
    }
    if {[lsort [dict keys $snapshot]] ne [lsort $consumed]} {error {Unreferenced or missing Fitter History fields}}
    workspaceValidate $result
    return $result
}
proc ::GX::DatasetCurveFit::_historyRootFieldShape {key} {
    return [dict get [lindex [dict get $::GX::WorkspaceScientificCodec::shapes fitter_workspace] 1] $key]
}
proc ::GX::DatasetCurveFit::_historyFieldDataShape {key} {
    if {![catch {llength $key}] && [lindex $key 0] eq {@gxtxt.fitter.history.fields.v2}} {
        set parts [lrange $key 1 end]
        if {$parts eq {layout}} {return text}
        if {$parts in {fields fits sources}} {return {array text}}
        if {[lindex $parts 0] eq {fit}} {
            if {[llength $parts]==3 && [lindex $parts 2] eq {fields}} {return {array text}}
            if {[llength $parts]==4 && [lindex $parts 2] eq {field}} {
                return [dict get [lindex [dict get $::GX::WorkspaceScientificCodec::shapes fitter_accepted_record] 1] [lindex $parts 3]]
            }
        }
        if {[lindex $parts 0] eq {source}} {
            if {[llength $parts]==3} {
                switch -- [lindex $parts 2] {
                    fields - state_fields {return {array text}}
                    visible {return bool}
                }
            }
            if {[llength $parts]==4 && [lindex $parts 2] eq {state}} {
                return [dict get [lindex [dict get $::GX::WorkspaceScientificCodec::shapes fitter_source_state] 1] [lindex $parts 3]]
            }
        }
        error {Invalid Fitter History field address}
    }
    if {$key in {records workspace_sources}} {error {Mixed Fitter History layouts}}
    return [_historyRootFieldShape $key]
}
proc ::GX::DatasetCurveFit::_historyFieldShape {key} {
    set shape [_historyFieldDataShape $key]
    if {![catch {llength $key}] && [lindex $key 0] eq {@gxtxt.fitter.history.fields.v2}} {
        return [list tuple [list text $shape]]
    }
    return $shape
}
proc ::GX::DatasetCurveFit::_historyFieldCheck {key value} {
    if {$value ne {@gxtxt.recipe.delete} && ![catch {llength $key}] && [lindex $key 0] eq {@gxtxt.fitter.history.fields.v2}} {
        if {[llength $value]!=2 || [lindex $value 0] ne {gxtxt.fitter.history.value.v1}} {error {Invalid Fitter History value envelope}}
        if {$key eq [_historyFieldKey layout] && [lindex $value 1] ne {fields_v2}} {error {Unsupported Fitter History layout}}
    }
    return $value
}
proc ::GX::DatasetCurveFit::_historyFieldsEncode {snapshot} {
    set result {}
    dict for {key value} $snapshot {
        set shape [_historyFieldShape $key]
        _historyFieldCheck $key $value
        dict set result $key [expr {$value eq {@gxtxt.recipe.delete} ? [list text $value] : [::GX::nativeWorkspaceEncode $shape $value]}]
    }
    return [list object $result]
}
proc ::GX::DatasetCurveFit::_historyFieldsDecode {typed} {
    if {[lindex $typed 0] ne {object}} {error {Fitter History state must be an object}}
    set result {}
    dict for {key child} [lindex $typed 1] {
        set shape [_historyFieldShape $key]
        set value [expr {$child eq {text @gxtxt.recipe.delete} ? {@gxtxt.recipe.delete} : [::GX::nativeWorkspaceShapeDecode $shape $child]}]
        dict set result $key [_historyFieldCheck $key $value]
    }
    return $result
}
proc ::GX::DatasetCurveFit::_historyProjectRecord {record} {
    # Preserve the full retained timeline, including redo branches and semantic
    # metadata. Only the host snapshot/patch representation changes.
    set before [dict get $record base];set projected [_historyProject $before]
    set result $record;dict set result base $projected;set steps {}
    foreach step [dict get $record steps] {
        set after [::GX::scientificRecipeApplyPatch $before [dict get $step patch]]
        set next [_historyProject $after];set patch {}
        dict for {key value} $next {if {![dict exists $projected $key] || [dict get $projected $key] ne $value} {dict set patch $key $value}}
        dict for {key value} $projected {if {![dict exists $next $key]} {dict set patch $key @gxtxt.recipe.delete}}
        dict set step patch $patch;lappend steps $step
        set before $after;set projected $next
    }
    dict set result steps $steps
    ::GX::scientificHistoryValidate viewer.dataset_curve_fit $result
    return $result
}
proc ::GX::DatasetCurveFit::_historyMigrationGuard {w expected revision} {
    set actual [::GX::_scientificHistoryGuard $w]
    foreach key {owner handle token document_id document_generation} {
        if {[dict exists $expected $key]!=[dict exists $actual $key] ||
            ([dict exists $expected $key] && [dict get $expected $key] ne [dict get $actual $key])} {
            error {History owner changed during field migration}
        }
    }
    if {[dict get [::GX::historyNative status [dict get $actual handle]] revision]!=$revision} {error {History changed during field migration}}
    return $actual
}
proc ::GX::DatasetCurveFit::_historyMigrate {w expected revision record} {
    set projected [_historyProjectRecord $record]
    _historyMigrationGuard $w $expected $revision
    # The SAME native journal orders this checkpoint before the following
    # append. Existing monitoring and Save/Close own durable acknowledgement.
    return [::GX::historyNative replace [dict get $expected handle] $projected [::GX::historyNative auxiliary [dict get $expected handle]] $revision]
}
proc ::GX::DatasetCurveFit::_historyRecordOperation {w description} {
    variable state
    set adapter [::GX::_scientificHistoryGuard $w]
    set handle [dict get $adapter handle]
    set revision [dict get [::GX::historyNative status $handle] revision]
    set before [::GX::historyNative state $handle]
    set snapshot [_historyCapture $w]
    _historyMigrationGuard $w $adapter $revision
    if {[dict exists [dict get $adapter record base] [_historyFieldKey layout]] || $before eq $snapshot} {
        return [::GX::scientificHistoryViewerRecordOperation $w $description $snapshot]
    }
    # Only a real edit migrates legacy storage. Do not rewrite a clean reader.
    set old [::GX::historyNative record $handle]
    set auxiliary [::GX::historyNative auxiliary $handle]
    set migratedRevision {}
    set restored [expr {[info exists state($w,historyRestoreSerial)] ? $state($w,historyRestoreSerial) : 0}]
    try {
        set receipt [_historyMigrate $w $adapter $revision $old]
        set migratedRevision [dict get $receipt revision]
        dict set ::GX::ScientificHistory::viewers $w record [::GX::historyNative summary $handle]
        dict set ::GX::ScientificHistory::viewers $w accepted_revision $migratedRevision
        dict set ::GX::ScientificHistory::viewers $w dirty 1
        ::GX::_historyMonitorSchedule $w
        ::GX::_historyRefreshSchedule $w
        _historyMigrationGuard $w $adapter $migratedRevision
        return [::GX::scientificHistoryViewerRecordOperation $w $description [_historyProject $snapshot]]
    } on error {message options} {
        set ownedRevision [expr {$migratedRevision eq {} ? $revision : $migratedRevision}]
        if {[catch {_historyMigrationGuard $w $adapter $ownedRevision} changed]} {
            # A new owner/accepted operation must never be overwritten by this
            # failed attempt. Preserve it, and surface the original refusal.
            append message "\nHistory rollback was not applied: $changed"
            return -options $options $message
        }
        set rollbackErrors {}
        set currentRestored [expr {[info exists state($w,historyRestoreSerial)] ? $state($w,historyRestoreSerial) : 0}]
        if {$currentRestored==$restored && [catch {::GX::_historyRestore $w $before rollback} failure]} {lappend rollbackErrors $failure}
        if {$migratedRevision ne {}} {
            if {[catch {
                _historyMigrationGuard $w $adapter $migratedRevision
                set receipt [::GX::historyNative replace $handle $old $auxiliary $migratedRevision]
                dict set ::GX::ScientificHistory::viewers $w record [::GX::historyNative summary $handle]
                dict set ::GX::ScientificHistory::viewers $w accepted_revision [dict get $receipt revision]
                dict set ::GX::ScientificHistory::viewers $w dirty [dict get $adapter dirty]
                ::GX::_historyMonitorSchedule $w
                ::GX::_historyRefreshSchedule $w
            } failure]} {lappend rollbackErrors $failure}
        }
        if {$rollbackErrors ne {}} {append message "\nHistory rollback remains unresolved: [join $rollbackErrors {; }]"}
        return -options $options $message
    }
}
