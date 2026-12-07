# GX-TXT Dataset Variable Schema API v3
# SPDX-License-Identifier: GPL-3.0-or-later
# Additive multidimensional metadata over the stable dataset_id + variable_id
# identity established by API v2.

namespace eval ::GX {
    variable datasetVariableSchemaApiVersion 3
}

proc ::GX::datasetSchemaV3FieldDefaults {} {
    return {
        dtype float64
        rank 1
        shape ""
        dimension_ids row
        coordinate_variable_ids ""
        coordinate_role data
        axis_kind explicit
        axis_origin ""
        axis_step ""
        axis_count ""
        component_ids ""
        group_id ""
    }
}

proc ::GX::datasetSchemaEnsureV3 {session id} {
    if {[datasetField $id id ""] eq ""} { error "Unknown dataset: $id" }
    if {[datasetField $id representation_kind {}] eq {complete_object}} {return}
    if {[datasetField $id variable_schema_api_version ""] ni {2 3}} {
        datasetSchemaEnsure $session $id
    }
    set count [datasetField $id var_count 0]
    if {![string is integer -strict $count] || $count < 0} { error "Invalid variable count for dataset $id" }
    # An additive read projection is not a producer declaration. In particular,
    # legacy rank/extent omissions must not be persisted as invented v3 facts.
    # The explicit v3 writer below promotes only a fully validated schema.
}

proc ::GX::_datasetVariableSchemaV3Projection {id} {
    set v2 [datasetVariableSchema $id]
    set out {}
    set index 0
    set rows [datasetField $id row_count ""]
    foreach variable $v2 {
        incr index
        foreach {field default} [datasetSchemaV3FieldDefaults] {
            if {$field eq "dtype" && [dict get $variable value_kind] eq "text"} {set default string}
            if {$field eq "shape" && [string is integer -strict $rows] && $rows >= 0} {set default $rows}
            dict set variable $field [datasetField $id var${index}_$field $default]
        }
        lappend out $variable
    }
    return $out
}

# Compatibility projection for the pre-P012 Tektronix CSV producer: it
# published rank-one columns without row_count, then older schema readers
# persisted a v3 label with empty shapes. Recover the actual row extent from
# the authenticated local canonical CSV, never from an assumed dimension.
# Only this precise legacy declaration is admitted. No registry field is
# written, and genuine multidimensional or contradictory schemas still fail.
proc ::GX::_datasetSchemaV3LegacyTektronixProjection {session id variables} {
    if {[datasetField $id source_module {}] ne {acq.tektronix_current_log} ||
        [datasetField $id acquisition_handler_api_version {}] ne {1} ||
        [datasetField $id kind {}] ne {timeseries.table} ||
        [datasetField $id format {}] ne {csv} ||
        [datasetField $id storage_kind text] ne {text} ||
        [datasetField $id storage_provider {}] ni {{} csv} ||
        [datasetField $id row_count {}] ne {} || ![llength $variables]} {return $variables}
    set missing 0;set headers {};set index 0
    foreach variable $variables {
        incr index
        if {[dict get $variable rank] ne {1} ||
            [dict get $variable dimension_ids] ne {row} ||
            [dict get $variable axis_kind] ne {explicit} ||
            [dict get $variable coordinate_variable_ids] ne {} ||
            [dict get $variable component_ids] ne {} ||
            [dict get $variable canonical_position] ne $index} {return $variables}
        if {[dict get $variable shape] eq {}} {set missing 1}
        lappend headers [dict get $variable canonical]
    }
    if {!$missing} {return $variables}
    set path [datasetResolvePath $session $id]
    set expected [datasetField $id canonical_sha256 [datasetField $id sha256 {}]]
    if {$session eq {} || ![_datasetDeletePathWithin $path $session] || ![file isfile $path] ||
        ![regexp -nocase {^[0-9a-f]{64}$} $expected]} {
        error {Legacy Tektronix CSV has no verifiable canonical source}
    }
    set stamp [_datasetAccessPathStamp $path]
    if {![string equal -nocase [sha256File $path] $expected]} {
        error {Legacy Tektronix canonical CSV checksum differs from the registered source}
    }
    set fd [open $path r];fconfigure $fd -encoding utf-8 -translation auto
    set rows 0
    try {
        if {[gets $fd line]<0 || [datasetSchemaCsvSplit $line , $fd] ne $headers} {
            error {Legacy Tektronix canonical CSV header differs from the declared variables}
        }
        while {[gets $fd line]>=0} {
            if {[string trim $line] eq {}} continue
            if {[llength [datasetSchemaCsvSplit $line , $fd]] != [llength $headers]} {
                error {Legacy Tektronix canonical CSV has an inconsistent row width}
            }
            incr rows
        }
    } finally {close $fd}
    _datasetAccessCheckBinding [list $path $stamp]
    set out {}
    foreach variable $variables {
        set shape [dict get $variable shape]
        if {$shape eq {}} {dict set variable shape $rows
        } elseif {[datasetSchemaV3SplitIds $shape] ne [list $rows]} {
            error {Legacy Tektronix canonical CSV row count contradicts its declared shape}
        }
        lappend out $variable
    }
    return $out
}

proc ::GX::datasetVariableSchemaV3 {id} {
    return [_datasetVariableSchemaV3ForSession $::GX::currentSession $id]
}

proc ::GX::_datasetVariableSchemaV3ForSession {session id} {
    if {[set lock [_datasetLockRead $session $id]] ne {}} {return [lindex [dict get $lock preview_source] 2]}
    if {[datasetField $id representation_kind {}] eq {complete_object}} {return {}}
    datasetSchemaEnsureV3 $session $id
    set variables [_datasetVariableSchemaV3Projection $id]
    # Legacy v2 gets the same compatibility view, without altering its stored
    # version or fields. A genuinely declared v3 must satisfy the v3 contract.
    if {[datasetField $id variable_schema_api_version ""] eq "3"} {
        set variables [_datasetSchemaV3LegacyTektronixProjection $session $id $variables]
        set known [_datasetSchemaV3VariableIndex $variables]
        foreach variable $variables {
            if {[catch {datasetSchemaV3ValidateVariable $id $variable $known} reason options]} {
                return -options $options "Dataset '$id' declares Variable Schema v3 but Variable '[dict get $variable variable_id]' is invalid: $reason. Original declarations are retained; review or restore them through the original schema/producer owner. No automatic downgrade or missing dimensions were inferred."
            }
        }
    }
    return $variables
}

proc ::GX::_datasetSchemaV3VariableIndex {variables} {
    set byId {}
    foreach variable $variables {
        set vid [dict get $variable variable_id]
        if {![dict exists $byId $vid]} {dict set byId $vid $variable}
    }
    return $byId
}

proc ::GX::datasetVariableV3ById {id variableId} {
    foreach variable [datasetVariableSchemaV3 $id] {
        if {[dict get $variable variable_id] eq $variableId} { return $variable }
    }
    error "Dataset $id has no variable_id $variableId"
}

proc ::GX::datasetSchemaV3SplitIds {value} {
    set out {}
    foreach item [split [string map {"," ";"} $value] ";"] {
        set item [string trim $item]
        if {$item ne ""} { lappend out $item }
    }
    return $out
}

proc ::GX::datasetSchemaV3ValidateVariable {datasetId variable {known @resolve}} {
    set rank [dict get $variable rank]
    if {![string is integer -strict $rank] || $rank < 0} { error "rank must be an integer >= 0" }
    set shape [datasetSchemaV3SplitIds [dict get $variable shape]]
    if {[llength $shape] != $rank} { error "shape must contain exactly rank dimensions" }
    foreach size $shape { if {![string is integer -strict $size] || $size < 0} { error "shape entries must be integers >= 0" } }
    set dimensions [datasetSchemaV3SplitIds [dict get $variable dimension_ids]]
    if {[llength $dimensions] != $rank} { error "dimension_ids must contain exactly rank IDs" }
    if {[dict get $variable coordinate_role] ni {data coordinate auxiliary}} { error "coordinate_role must be data, coordinate, or auxiliary" }
    if {[dict get $variable axis_kind] ni {explicit uniform none}} { error "axis_kind must be explicit, uniform, or none" }
    if {[dict get $variable axis_kind] eq "uniform"} {
        foreach field {axis_origin axis_step axis_count} {
            set value [dict get $variable $field]
            if {![string is double -strict $value]} { error "$field is required and numeric for a uniform axis" }
        }
        if {[dict get $variable axis_step] == 0.0} { error "axis_step must be non-zero for a uniform axis" }
        if {![string is integer -strict [dict get $variable axis_count]] || [dict get $variable axis_count] < 0} { error "axis_count must be an integer >= 0" }
    }
    # Schema-wide checks reuse the same index. Standalone checks still resolve
    # canonical IDs from v2 without recursively validating the v3 projection.
    if {$known eq {@resolve}} {set known [_datasetSchemaV3VariableIndex [datasetVariableSchema $datasetId]]}
    foreach field {coordinate_variable_ids component_ids} {
        foreach related [datasetSchemaV3SplitIds [dict get $variable $field]] {
            if {![dict exists $known $related]} {error "$field references unknown variable_id $related"}
        }
    }
}

proc ::GX::datasetVariableSchemaV3Update {id changes} {
    variable datasetRegistry
    variable currentSession
    if {$::GX::DatasetPrivate::activeContext ne {}} {_datasetNamespaceRequireModuleWrite $currentSession [dict get $::GX::DatasetPrivate::activeContext module_id] $id}
    datasetSchemaEnsureV3 $currentSession $id
    if {![dict size $changes]} {return [datasetVariableSchemaV3 $id]}
    set allowed {dtype rank shape dimension_ids coordinate_variable_ids coordinate_role axis_kind axis_origin axis_step axis_count component_ids group_id}
    set slots [dict create]
    set candidates [dict create]
    set index 0
    foreach variable [_datasetVariableSchemaV3Projection $id] {
        incr index
        set vid [dict get $variable variable_id]
        if {[dict exists $slots $vid]} {error "Duplicate variable_id $vid in dataset $id"}
        dict set slots $vid $index
        dict set candidates $vid $variable
    }
    set staged [dict create]
    dict for {variableId fields} $changes {
        if {![dict exists $slots $variableId]} { error "Unknown variable_id $variableId in dataset $id" }
        set variable [dict get $candidates $variableId]
        dict for {field value} $fields {
            if {$field ni $allowed} { error "Field $field is not mutable through Dataset Variable Schema API v3" }
            if {[regexp {[\r\n]} $value]} { error "Schema fields must be single-line" }
            dict set variable $field $value
        }
        dict set staged $variableId $variable
        dict set candidates $variableId $variable
    }
    # A Dataset-wide v3 declaration cannot leave an unedited legacy Variable
    # internally incomplete. Validate the complete proposed schema first.
    dict for {variableId variable} $candidates {datasetSchemaV3ValidateVariable $id $variable $slots}
    set writes $staged
    if {[datasetField $id variable_schema_api_version ""] ne "3"} {set writes $candidates}
    dict for {variableId variable} $writes {
        set index [dict get $slots $variableId]
        foreach field $allowed { set datasetRegistry($id,var${index}_$field) [dict get $variable $field] }
    }
    set datasetRegistry($id,variable_schema_api_version) 3
    return [datasetVariableSchemaV3 $id]
}

# One public transaction across the v2 scientific and v3 typed fields.
proc ::GX::datasetVariableSchemaUpdateCombined {id changes} {
    if {![datasetAuthorityActive $::GX::currentSession]} {return [datasetAuthorityTransaction $::GX::currentSession ::GX::datasetVariableSchemaUpdateCombined $id $changes]}
    variable currentSession
    variable datasetRegistry
    if {$currentSession eq "" || ![file isdirectory $currentSession]} {error "Open a Session before editing Dataset schema"}
    if {[catch {dict size $changes}]} {error "Schema changes must be a dictionary keyed by Variable ID"}
    loadDatasetRegistry $currentSession
    if {[datasetField $id id ""] eq ""} {error "Unknown Dataset $id"}
    _datasetLockAssertWritable $id
    set v2Fields {enabled canonical unit canonical_unit to_canonical from_canonical display_label semantic_role semantic_source instrument_id instrument_channel value_kind value_format decimal_separator time_origin time_reference}
    set v3Fields {dtype rank shape dimension_ids coordinate_variable_ids coordinate_role axis_kind axis_origin axis_step axis_count component_ids group_id}
    set v2 [dict create];set v3 [dict create]
    dict for {vid fields} $changes {
        datasetVariableById $id $vid
        if {[catch {dict size $fields}]} {error "Changes for $vid must be a dictionary"}
        dict for {field value} $fields {
            if {$field in $v2Fields} {dict set v2 $vid $field $value
            } elseif {$field in $v3Fields} {dict set v3 $vid $field $value
            } else {error "Field $field is not mutable"}
        }
    }
    if {![dict size $v2] && ![dict size $v3]} {return [datasetVariableSchemaV3 $id]}
    # The v3 validator has no disk side effects. Run it against a temporary
    # registry view so malformed dimensions cannot follow a v2 CSV rewrite.
    set prior [array get datasetRegistry]
    if {[dict size $v3]} {
        try {datasetVariableSchemaV3Update $id $v3} finally {
            array unset datasetRegistry *;array set datasetRegistry $prior
        }
    }
    set registryPath [datasetRegistryPath $currentSession]
    set manifestPath [file join $currentSession metadata manifest.ini]
    set canonical [datasetResolvePath $currentSession $id]
    set snapshotBefore [datasetField $id schema_source_snapshot ""]
    set suffix ".schema-combined.[pid].[clock clicks].backup"
    set backups [dict create]
    lassign [_datasetMetadataPath $currentSession $id] metadataRelative metadataPath
    set metadataExisted [file isfile $metadataPath]
    # Typed-only fixes update the Registry. Avoid copying or journaling the
    # canonical payload, which may be very large and is never rewritten here.
    set paths [list $registryPath]
    set writesV2 [expr {[dict size $v2] > 0}]
    if {$writesV2} {lappend paths $manifestPath $canonical $metadataPath}
    foreach path $paths {
        if {$path ne {} && [_datasetDeletePathWithin $path $currentSession]} {datasetAuthorityEnlist $path}
        if {$path ne "" && [file isfile $path]} {
            file copy -force -- $path "$path$suffix"
            dict set backups $path "$path$suffix"
        }
    }
    set bindingBefore [array get ::GX::moduleBinding]
    set bindingIdBefore [array get ::GX::moduleBindingIdentity]
    set configBefore [array get ::GX::moduleCfg]
    set repeatBefore [array get ::GX::repeatableValue]
    set referenceBefore [array get ::GX::variableReferenceIdentity]
    if {[catch {
        if {[dict size $v2]} {datasetVariableSchemaUpdate $id $v2}
        if {[dict size $v3]} {datasetVariableSchemaV3Update $id $v3}
        _datasetRegistrySaveOne $currentSession $id
        set result [datasetVariableSchemaV3 $id]
    } failure options]} {
        if {$writesV2 && !$metadataExisted} {catch {file delete -force -- $metadataPath}}
        set snapshotAfter [datasetField $id schema_source_snapshot ""]
        dict for {path backup} $backups {catch {file copy -force -- $backup $path}}
        if {$snapshotAfter ne "" && $snapshotAfter ne $snapshotBefore} {
            catch {file delete -- [file join $currentSession $snapshotAfter]}
        }
        array unset datasetRegistry *;array set datasetRegistry $prior
        foreach {name values} [list moduleBinding $bindingBefore moduleBindingIdentity $bindingIdBefore moduleCfg $configBefore repeatableValue $repeatBefore variableReferenceIdentity $referenceBefore] {
            upvar 0 ::GX::$name target
            array unset target *;array set target $values
        }
        dict for {path backup} $backups {catch {file delete -force -- $backup}}
        return -options $options $failure
    }
    dict for {path backup} $backups {catch {file delete -force -- $backup}}
    return $result
}

# Inspect declared fields even when their relationships prevent normal access.
# Preserve the legacy read projection, including its verified extent recovery.
proc ::GX::_datasetSchemaV3ReviewRows {session id} {
    if {[datasetField $id representation_kind {}] eq {complete_object}} {return {}}
    datasetSchemaEnsureV3 $session $id
    set variables [_datasetVariableSchemaV3Projection $id]
    if {[datasetField $id variable_schema_api_version {}] eq {3}} {
        set variables [_datasetSchemaV3LegacyTektronixProjection $session $id $variables]
    }
    return $variables
}

# A draft is checked in memory. The existing Schema API owns every write.
proc ::GX::_datasetSchemaV3Review {id variables {changes {}}} {
    set candidates {}
    set issues {}
    set fields [datasetSchemaV3FieldDefaults]
    foreach variable $variables {
        set vid [dict get $variable variable_id]
        if {[dict exists $candidates $vid]} {
            lappend issues [list $vid {Duplicate variable ID. Repair the identity through the original importer or producer.}]
            continue
        }
        if {[dict exists $changes $vid]} {
            dict for {field value} [dict get $changes $vid] {
                if {![dict exists $fields $field] || [regexp {[\r\n]} $value]} {
                    lappend issues [list $vid "Invalid change to $field. Schema values must be single-line."]
                }
            }
            set variable [dict merge $variable [dict get $changes $vid]]
        }
        dict set candidates $vid $variable
    }
    dict for {vid fields} $changes {
        if {![dict exists $candidates $vid]} {lappend issues [list $vid {Variable is no longer present.}]}
    }
    set csvRows [datasetField $id row_count {}]
    set flatCsv [expr {[datasetField $id format {}] eq {csv} &&
        [string is integer -strict $csvRows] && $csvRows >= 0}]
    dict for {vid variable} $candidates {
        if {[catch {datasetSchemaV3ValidateVariable $id $variable $candidates} reason]} {
            lappend issues [list $vid $reason]
        } elseif {$flatCsv && [dict get $variable enabled]} {
            set shape [datasetSchemaV3SplitIds [dict get $variable shape]]
            if {[llength $shape] != 1 || [lindex $shape 0] != $csvRows} {
                lappend issues [list $vid "The variable must be a column of $csvRows rows to match this CSV Dataset."]
            }
        }
    }
    return $issues
}

# Match dangling references only by a unique exact name in the same Dataset.
# A suggestion is an editable value. It is never applied to a saved Dataset.
proc ::GX::_datasetSchemaV3SuggestReferences {variables variable} {
    set known [_datasetSchemaV3VariableIndex $variables]
    set aliases {}
    dict for {id row} $known {
        foreach field {canonical original_header} {
            dict set aliases [dict get $row $field] $id 1
        }
    }
    set suggestions {}
    foreach field {coordinate_variable_ids component_ids} {
        set original [datasetSchemaV3SplitIds [dict get $variable $field]]
        set resolved {}
        foreach token $original {
            if {![dict exists $known $token] && [dict exists $aliases $token]} {
                set matches [dict keys [dict get $aliases $token]]
                if {[llength $matches] == 1 && [lindex $matches 0] ne [dict get $variable variable_id]} {
                    set token [lindex $matches 0]
                }
            }
            lappend resolved $token
        }
        if {$resolved ne $original} {dict set suggestions $field [join $resolved {;}]}
    }
    return $suggestions
}

# CORE provider adapters use an opaque storage locator to bind a stable
# variable_id to a backend object. The locator is intentionally excluded from
# Dataset Variable Schema API v3 results and runtime metadata.
proc ::GX::datasetStorageMapVariable {id variableId locator} {
    variable datasetRegistry
    set index 0
    set current 0
    foreach variable [datasetVariableSchemaV3 $id] {
        incr current
        if {[dict get $variable variable_id] eq $variableId} { set index $current; break }
    }
    if {!$index} { error "Dataset $id has no variable_id $variableId" }
    set datasetRegistry($id,var${index}_storage_locator) $locator
    return $variableId
}

proc ::GX::datasetStorageVariableLocator {id variableId} {
    set index 0
    foreach variable [datasetVariableSchemaV3 $id] {
        incr index
        if {[dict get $variable variable_id] eq $variableId} { return [datasetField $id var${index}_storage_locator ""] }
    }
    error "Dataset $id has no variable_id $variableId"
}
