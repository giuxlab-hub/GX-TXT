# SPDX-License-Identifier: GPL-3.0-or-later
# Dataset Transform owns structural recipes; storage and commit remain in the
# existing Canonical Dataset, Schema, Metadata and Publication authorities.
namespace eval ::GX::DatasetTransform {
    variable serial 0
    variable plans;array set plans {}
    variable views;array set views {}
    variable streams;array set streams {}
}
proc ::GX::datasetTransformOperations {} {
    return {project_variables subset_rows concat_rows merge_columns join_by_key rename_reorder curve_bundle build_family extract_family_member split_family split_intervals convert_units calibrate_variables transform_xy reverse_rows reverse_range reverse_sequence combine_selection sort_rows baseline_correct log_variables smooth_curve}
}
proc ::GX::datasetTransformDescribeOperation {operation} {
    if {$operation ni [datasetTransformOperations]} {error "Unknown Dataset Transform operation '$operation'"}
    return [dict create api_id DATASET_TRANSFORM_API_v1 api_version 1 operation $operation manifest DATASET_TRANSFORM_MANIFEST_v1 create_only 1 interpolation none bounded_input_chunk_rows 65536 temporary_index disk metadata_policies {inherit_single_source inherit_primary merge_common explicit} ordering explicit]
}
proc ::GX::_datasetTransformSourceSnapshot {session id} {
    set payload [sessionInspectionDatasetPayload $id $session]
    return [dict create dataset_id $id sha256 [dict get $payload sha256] schema [datasetVariableSchemaV3 $id] metadata [datasetMetadataRead $session $id] coordinate_context [_datasetCoordinateStored $session $id]]
}
proc ::GX::_datasetTransformNormalize {session manifest} {
    if {[catch {dict size $manifest}]} {error "Dataset Transform Manifest must be a dictionary"}
    foreach key [dict keys $manifest] {
        if {$key ni {api_id api_version operation sources output options schema_policy metadata_policy}} {error "Unknown Dataset Transform Manifest field '$key'"}
    }
    foreach key {api_version operation sources} {if {![dict exists $manifest $key]} {error "Dataset Transform Manifest needs '$key'"}}
    if {[dict get $manifest api_version] ne "1"} {error "Unsupported Dataset Transform Manifest version"}
    datasetTransformDescribeOperation [dict get $manifest operation]
    foreach key {output options schema_policy} {
        if {![dict exists $manifest $key]} {dict set manifest $key [dict create]}
        if {[catch {dict size [dict get $manifest $key]}]} {error "Manifest $key must be a dictionary"}
    }
    set output [dict get $manifest output]
    if {[dict exists $manifest options metadata_overrides]} {
        set normalized {}
        dict for {key value} [dict get $manifest options metadata_overrides] {
            set key [_datasetMetadataUserKey $key]
            if {[string match transform.* $key]} {error {Transform provenance cannot be overridden}}
            dict set normalized $key $value
        }
        dict set manifest options metadata_overrides $normalized
    }
    foreach key [dict keys $output] {if {$key ni {dataset_id member_outputs contract storage display_name notes}} {error "Unsupported transform output field '$key'"}}
    if {[dict exists $output dataset_id] && [dict get $output dataset_id] ne ""} {dict set output dataset_id [datasetPublicationV2RequestedId [dict get $output dataset_id]]}
    if {![dict exists $output contract]} {dict set output contract auto}
    if {![dict exists $output storage]} {dict set output storage auto}
    if {[dict get $output storage] ni {auto csv hdf5}} {error "Transform storage must be auto, csv or hdf5"}
    set intervalResolution {}
    if {[dict get $manifest operation] eq {split_intervals}} {
        if {[dict get $output contract] ne {table.generic}} {error {Split by Intervals requires table.generic output}}
        if {[datasetPublicationV2DictDefault $manifest metadata_policy {}] ne {explicit}} {error {Split by Intervals requires explicit metadata policy}}
        if {[dict exists $output dataset_id]} {error {Split by Intervals uses an output prefix, not a single Dataset ID}}
        if {[llength [dict get $manifest sources]] != 1} {error {Split by Intervals requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {Split by Intervals requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "Split by Intervals does not combine with source '$key'"}}
        if {[dict keys [dict get $manifest options]] ne {split_intervals}} {error {Split by Intervals requires only its own options}}
        set a [dict get $manifest options split_intervals]
        if {[catch {dict size $a}] || [lsort [dict keys $a]] ne {axis_variable_id boundary_policy intervals mode nonfinite_policy overlap_policy prefix row_variable_id temporal_set_id}} {error {Split by Intervals requires explicit mode, axis, intervals, policies, prefix, ordinal and Temporal Set fields}}
        set mode [dict get $a mode]
        if {$mode ni {coordinate temporal_set}} {error {Invalid Split by Intervals mode}}
        if {[dict get $a overlap_policy] ni {reject allow}} {error {Invalid Split by Intervals overlap policy}}
        if {[dict get $a boundary_policy] ni {half_open last_closed}} {error {Invalid Split by Intervals boundary policy}}
        if {[dict get $a nonfinite_policy] ni {error omit}} {error {Invalid Split by Intervals nonfinite policy}}
        set prefix [dict get $a prefix]
        if {![regexp {^[A-Za-z0-9][A-Za-z0-9_.-]*$} $prefix]} {error {Split by Intervals requires a valid nonempty Dataset prefix}}
        dict set a row_variable_id [datasetPublicationV2ValidateId variable [dict get $a row_variable_id]]
        set intervals [dict get $a intervals]
        set parts {}
        if {$mode eq {coordinate}} {
            if {[dict get $a temporal_set_id] ne {}} {error {Coordinate mode does not accept a Temporal Set}}
            dict set a axis_variable_id [datasetPublicationV2ValidateId variable [dict get $a axis_variable_id]]
            if {[llength $intervals]<1||[llength $intervals]>128} {error {Split by Intervals requires 1..128 intervals}}
            foreach interval $intervals {
                if {[catch {dict size $interval}]||[lsort [dict keys $interval]] ne {end start}} {error {Each interval requires start and end}}
                foreach k {start end} {
                    set b [dict get $interval $k]
                    if {[string length $b]>64||![regexp {^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$} $b]} {error {Interval bounds must be explicit finite decimal numbers}}
                }
                lappend parts $interval
            }
        } else {
            if {[llength $intervals]||[dict get $a axis_variable_id] ne {}||[dict get $a boundary_policy] ne {half_open}||[dict get $a nonfinite_policy] ne {error}} {error {Temporal Set mode uses its native half-open resolution and no coordinate overrides}}
            set sid [dict get $a temporal_set_id]
            if {$sid eq {}} {error {Select an existing Temporal Set ID}}
            set info [temporalSetResolveInfo $sid]
            if {[dict get $info source_dataset_id] ne [dict get $src dataset_id]} {error {Temporal Set belongs to a different source Dataset}}
            set n [dict get $info member_count]
            if {$n<1||$n>128} {error {Split by Intervals supports 1..128 resolved Temporal Set members}}
            for {set i 1} {$i<=$n} {incr i} {lappend parts [_temporalSetMemberFromInfo $info $i]}
            set intervalResolution [dict create definition [temporalSetRead $sid] info [dict remove $info members] members $parts]
        }
        set mapping {};set i 0
        foreach part $parts {
            set member [format {part_%03d} [incr i]]
            set id [datasetPublicationV2ValidateId dataset [format {%s%03d} $prefix $i]]
            if {$id eq [dict get $src dataset_id]} {error {Split output may not replace its source}}
            dict set mapping $member $id
        }
        if {[dict exists $output member_outputs] && [dict get $output member_outputs] ne $mapping} {error {Split by Intervals member_outputs differs from resolved ordered mapping}}
        dict set output member_outputs $mapping
        dict set manifest options split_intervals $a
    }
    if {[dict get $manifest operation] in {split_family split_intervals}} {
        if {![dict exists $output member_outputs] || ![dict size [dict get $output member_outputs]]} {error "split_family requires explicit output member_outputs mapping"}
        set ids {};set normalized [dict create]
        dict for {member requested} [dict get $output member_outputs] {
            set id [datasetPublicationV2RequestedId $requested]
            if {[string trim $requested] eq "" || $id in $ids} {error "Split outputs require distinct nonempty requested Dataset IDs"}
            lappend ids $id;dict set normalized $member $id
        }
        dict set output member_outputs $normalized
    } elseif {[dict exists $output member_outputs]} {error "member_outputs is only valid for a multiple-output split"}
    set allowedOptions {variable_ids rename display_labels start count reorder ranges steps keys mode join duplicate_policy representation x_tolerance member_id members member_variable_id source_member_ids family_axes family_units target_units x_variable_id y_variable_id matrix metadata metadata_overrides include_lineage lineage_prefix order_variable_ids descending polar_output preserve_auxiliary calibration_variable_ids expected_coordinate_revision}
    lappend allowedOptions row_index lag_lead missing_values duplicate_rows group_rows grouped_aggregation pivot_long_wide pivot_wide_long split_intervals transpose_table baseline_options baseline_variable_id corrected_variable_id row_variable_id logarithms smoothing_options smoothed_variable_id residual_variable_id
    foreach key [dict keys [dict get $manifest options]] {if {$key ni $allowedOptions} {error "Unknown Dataset Transform option '$key'"}}
    if {[dict exists $manifest options split_intervals] && [dict get $manifest operation] ne {split_intervals}} {error {split_intervals requires split_intervals operation}}
    if {[dict exists $manifest options transpose_table]} {
        if {[dict get $manifest operation] ne {project_variables}} {error {transpose_table requires project_variables}}
        if {[dict get $output contract] ne {table.generic}} {error {Transpose Table requires table.generic output}}
        if {[datasetPublicationV2DictDefault $manifest metadata_policy {}] ne {explicit}} {error {Transpose Table requires explicit metadata policy}}
        if {[llength [dict get $manifest sources]] != 1} {error {Transpose Table requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {Transpose Table requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "Transpose Table does not combine with source '$key'"}}
        if {[dict keys [dict get $manifest options]] ne {transpose_table}} {error {Transpose Table requires only its own options}}
        set t [dict get $manifest options transpose_table]
        if {[catch {dict size $t}] || [lsort [dict keys $t]] ne {id_policy output_row_id prefix row_label_id value_variable_ids}} {error {Transpose Table requires explicit value IDs, label ID, ID policy, output row ID and prefix}}
        set keys {}
        foreach k [dict get $t value_variable_ids] {lappend keys [datasetPublicationV2ValidateId variable $k]}
        if {![llength $keys]||[llength $keys]>1024} {error {Transpose Table requires 1..1024 value Variables}}
        if {[llength [lsort -unique $keys]] != [llength $keys]} {error {Transpose Table value Variable IDs must be unique}}
        dict set t value_variable_ids $keys
        if {[dict get $t id_policy] ni {ordinal label_ids}} {error {Invalid Transpose Table ID policy}}
        set label [dict get $t row_label_id]
        if {$label ne {}} {set label [datasetPublicationV2ValidateId variable $label];dict set t row_label_id $label}
        if {$label in $keys} {error {Transpose Table row label must differ from value Variables}}
        if {[dict get $t id_policy] eq {label_ids} && $label eq {}} {error {label_ids requires an explicit row label Variable}}
        set rowid [datasetPublicationV2ValidateId variable [dict get $t output_row_id]]
        dict set t output_row_id $rowid
        datasetPublicationV2ValidateId variable "${rowid}_label"
        if {[dict get $t id_policy] eq {ordinal}} {
            if {![regexp {^[A-Za-z][A-Za-z0-9_.-]*$} [dict get $t prefix]]} {error {Transpose Table requires a valid nonempty prefix for ordinal IDs}}
        } elseif {[dict get $t prefix] ne {}} {error {label_ids requires an empty prefix}}
        dict set manifest options transpose_table $t
    }
    if {[dict exists $manifest options pivot_wide_long]} {
        if {[dict get $manifest operation] ne {project_variables}} {error {pivot_wide_long requires project_variables}}
        if {[dict get $output contract] ne {table.generic}} {error {Pivot Wide Long requires table.generic output}}
        if {[datasetPublicationV2DictDefault $manifest metadata_policy {}] ne {explicit}} {error {Pivot Wide Long requires explicit metadata policy}}
        if {[llength [dict get $manifest sources]] != 1} {error {pivot_wide_long requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {pivot_wide_long requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "pivot_wide_long does not combine with source '$key'"}}
        foreach key [dict keys [dict get $manifest options]] {if {$key ne {pivot_wide_long}} {error "pivot_wide_long does not combine with '$key'"}}
        set p [dict get $manifest options pivot_wide_long]
        if {[catch {dict size $p}] || [lsort [dict keys $p]] ne {category_variable_id lineage_prefix mode row_key_ids value_variable_id wide_value_ids}} {
            error {pivot_wide_long requires explicit mode, lists, output IDs and lineage prefix}
        }
        set mode [dict get $p mode]
        if {$mode ni {explicit_columns restore_pivot}} {error {Invalid Pivot Wide Long mode}}
        if {$mode eq {restore_pivot}} {
            foreach key {row_key_ids wide_value_ids category_variable_id value_variable_id} {
                if {[dict get $p $key] ne {}} {error {restore_pivot requires empty explicit binding fields}}
            }
        } else {
            set all {}
            foreach field {row_key_ids wide_value_ids} {
                set keys {}
                foreach k [dict get $p $field] {lappend keys [datasetPublicationV2ValidateId variable $k]}
                if {![llength $keys]} {error {Pivot Wide Long requires nonempty row keys and wide value IDs}}
                dict set p $field $keys
                lappend all {*}$keys
            }
            foreach key {category_variable_id value_variable_id} {
                dict set p $key [datasetPublicationV2ValidateId variable [dict get $p $key]]
                lappend all [dict get $p $key]
            }
            if {[llength [lsort -unique $all]] != [llength $all]} {error {Pivot Wide Long input and output role IDs must be distinct}}
        }
        if {![regexp {^[A-Za-z][A-Za-z0-9_.-]*$} [dict get $p lineage_prefix]]} {error {Pivot Wide Long requires a valid nonempty lineage prefix}}
        dict set manifest options pivot_wide_long $p
    }
    if {[dict exists $manifest options pivot_long_wide]} {
        if {[dict get $manifest operation] ne {project_variables}} {error {pivot_long_wide requires project_variables}}
        if {[dict get $output contract] ne {table.generic}} {error {Pivot Long Wide requires table.generic output}}
        if {[datasetPublicationV2DictDefault $manifest metadata_policy {}] ne {explicit}} {error {Pivot Long Wide requires explicit metadata policy}}
        if {[llength [dict get $manifest sources]] != 1} {error {pivot_long_wide requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {pivot_long_wide requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "pivot_long_wide does not combine with source '$key'"}}
        foreach key [dict keys [dict get $manifest options]] {if {$key ne {pivot_long_wide}} {error "pivot_long_wide does not combine with '$key'"}}
        set p [dict get $manifest options pivot_long_wide]
        if {[catch {dict size $p}] || [lsort [dict keys $p]] ne {absent_policy column_key_ids prefix row_key_ids value_variable_id}} {
            error {pivot_long_wide requires row/column keys, value Variable ID, absent policy and prefix}
        }
        set all {}
        foreach field {row_key_ids column_key_ids} {
            set keys {}
            foreach k [dict get $p $field] {lappend keys [datasetPublicationV2ValidateId variable $k]}
            if {![llength $keys]} {error {Pivot Long Wide requires nonempty row and column keys}}
            dict set p $field $keys
            lappend all {*}$keys
        }
        dict set p value_variable_id [datasetPublicationV2ValidateId variable [dict get $p value_variable_id]]
        lappend all [dict get $p value_variable_id]
        if {[llength [lsort -unique $all]] != [llength $all]} {error {Pivot Long Wide row keys, column keys and value must be distinct}}
        if {[dict get $p absent_policy] ni {error masked}} {error {Invalid Pivot Long Wide absent cell policy}}
        if {![regexp {^[A-Za-z][A-Za-z0-9_.-]*$} [dict get $p prefix]]} {error {Pivot Long Wide requires a valid nonempty output prefix}}
        dict set manifest options pivot_long_wide $p
    }
    if {[dict exists $manifest options grouped_aggregation]} {
        if {[dict get $manifest operation] ne {project_variables}} {error {grouped_aggregation requires project_variables}}
        if {[dict get $output contract] ne {table.generic}} {error {Grouped Aggregation requires table.generic output}}
        if {[datasetPublicationV2DictDefault $manifest metadata_policy {}] ne {explicit}} {error {Grouped Aggregation requires explicit metadata policy}}
        if {[llength [dict get $manifest sources]] != 1} {error {grouped_aggregation requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {grouped_aggregation requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "grouped_aggregation does not combine with source '$key'"}}
        foreach key [dict keys [dict get $manifest options]] {if {$key ne {grouped_aggregation}} {error "grouped_aggregation does not combine with '$key'"}}
        set a [dict get $manifest options grouped_aggregation]
        if {[catch {dict size $a}] || [lsort [dict keys $a]] ne {key_variable_ids missing_policy nonfinite_policy prefix value_variable_id}} {
            error {grouped_aggregation requires explicit keys, value Variable ID, policies and output prefix}
        }
        set keys {}
        foreach k [dict get $a key_variable_ids] {lappend keys [datasetPublicationV2ValidateId variable $k]}
        if {![llength $keys]} {error {Grouped Aggregation requires at least one key Variable ID}}
        if {[llength [lsort -unique $keys]] != [llength $keys]} {error {Grouped Aggregation key IDs must be unique}}
        dict set a key_variable_ids $keys
        dict set a value_variable_id [datasetPublicationV2ValidateId variable [dict get $a value_variable_id]]
        if {[dict get $a value_variable_id] in $keys} {error {Grouped Aggregation value Variable must differ from the keys}}
        if {[dict get $a missing_policy] ni {reject equal distinct}} {error {Invalid Grouped Aggregation missing key policy}}
        if {[dict get $a nonfinite_policy] ni {omit error}} {error {Invalid Grouped Aggregation nonfinite value policy}}
        set prefix [dict get $a prefix]
        if {$prefix eq {} || ![regexp {^[A-Za-z][A-Za-z0-9_.-]*$} $prefix]} {error {Grouped Aggregation requires a valid nonempty output prefix}}
        dict set manifest options grouped_aggregation $a
    }
    if {[dict exists $manifest options group_rows]} {
        if {[dict get $manifest operation] ne {project_variables}} {error {group_rows requires project_variables}}
        if {[dict get $output contract] ne {table.generic}} {error {Group Rows requires table.generic output}}
        if {[llength [dict get $manifest sources]] != 1} {error {group_rows requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {group_rows requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "group_rows does not combine with source '$key'"}}
        foreach key [dict keys [dict get $manifest options]] {if {$key ni {group_rows metadata metadata_overrides}} {error "group_rows does not combine with '$key'"}}
        set g [dict get $manifest options group_rows]
        if {[catch {dict size $g}] || [lsort [dict keys $g]] ne {count_variable_id group_variable_id key_variable_ids missing_policy order source_row_variable_id}} {
            error {group_rows requires explicit keys, missing policy, order and three output IDs}
        }
        set keys {}
        foreach k [dict get $g key_variable_ids] {lappend keys [datasetPublicationV2ValidateId variable $k]}
        if {![llength $keys]} {error {Group Rows requires at least one key Variable ID}}
        if {[llength [lsort -unique $keys]] != [llength $keys]} {error {Group Rows key IDs must be unique}}
        dict set g key_variable_ids $keys
        if {[dict get $g missing_policy] ni {reject equal distinct}} {error {Invalid Group Rows missing policy}}
        if {[dict get $g order] ni {original grouped}} {error {Invalid Group Rows order}}
        set ids {}
        foreach k {group_variable_id count_variable_id source_row_variable_id} {
            dict set g $k [datasetPublicationV2ValidateId variable [dict get $g $k]]
            lappend ids [dict get $g $k]
        }
        if {[llength [lsort -unique $ids]] != 3} {error {Group Rows output Variable IDs must be distinct}}
        dict set manifest options group_rows $g
    }
    if {[dict exists $manifest options duplicate_rows]} {
        if {[dict get $manifest operation] ne {subset_rows}} {error {duplicate_rows requires subset_rows}}
        if {[dict get $output contract] ne {table.generic}} {error {Duplicate Rows requires table.generic output}}
        if {[llength [dict get $manifest sources]] != 1} {error {duplicate_rows requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {duplicate_rows requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "duplicate_rows does not combine with source '$key'"}}
        foreach key [dict keys [dict get $manifest options]] {if {$key ni {duplicate_rows metadata metadata_overrides}} {error "duplicate_rows does not combine with '$key'"}}
        set d [dict get $manifest options duplicate_rows]
        if {[catch {dict size $d}] || [lsort [dict keys $d]] ne {count_variable_id key_mode key_variable_ids missing_policy retention source_row_variable_id}} {
            error {duplicate_rows requires explicit keys, retention, missing policy and output IDs}
        }
        set mode [dict get $d key_mode]
        if {$mode ni {all_columns selected_keys}} {error {Invalid Duplicate Rows key mode}}
        set keys [dict get $d key_variable_ids]
        if {$mode eq {all_columns} && [llength $keys]} {error {all_columns requires an empty explicit key list}}
        if {$mode eq {selected_keys} && ![llength $keys]} {error {selected_keys requires a nonempty key list}}
        set validated {}
        foreach k $keys {lappend validated [datasetPublicationV2ValidateId variable $k]}
        if {[llength [lsort -unique $validated]] != [llength $validated]} {error {Duplicate Rows key IDs must be unique}}
        dict set d key_variable_ids $validated
        if {[dict get $d retention] ni {first last error}} {error {Invalid Duplicate Rows retention}}
        if {[dict get $d missing_policy] ni {reject equal distinct}} {error {Invalid Duplicate Rows missing policy}}
        foreach k {count_variable_id source_row_variable_id} {dict set d $k [datasetPublicationV2ValidateId variable [dict get $d $k]]}
        if {[dict get $d count_variable_id] eq [dict get $d source_row_variable_id]} {error {Duplicate Rows output Variable IDs must be distinct}}
        dict set manifest options duplicate_rows $d
    }
    if {[dict exists $manifest options missing_values]} {
        if {[llength [dict get $manifest sources]] != 1} {error {missing_values requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {missing_values requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "missing_values does not combine with source '$key'"}}
        foreach key [dict keys [dict get $manifest options]] {if {$key ni {missing_values metadata metadata_overrides}} {error "missing_values does not combine with '$key'"}}
        set m [dict get $manifest options missing_values]
        if {[catch {dict size $m}] || [lsort [dict keys $m]] ne {action flag_variable_id mask_variable_id output_variable_id policy replacement source_row_variable_id source_variable_id}} {
            error {missing_values requires explicit action, policy, source, mask, replacement and output IDs}
        }
        set action [dict get $m action]
        if {$action ni {drop_missing keep_missing flag fill_constant}} {error {Invalid Missing Values action}}
        set expected [expr {$action in {drop_missing keep_missing} ? "subset_rows" : "project_variables"}]
        if {[dict get $manifest operation] ne $expected} {error "Missing Values action requires $expected"}
        if {$action in {drop_missing keep_missing} && [dict get $output contract] ne {table.generic}} {error {Missing Values row selection requires table.generic output}}
        set policy [dict get $m policy]
        if {$policy ni {nonfinite nan_or_missing infinite empty_text mask_false}} {error {Invalid Missing Values policy}}
        foreach key {source_variable_id source_row_variable_id} {dict set m $key [datasetPublicationV2ValidateId variable [dict get $m $key]]}
        if {$policy eq {mask_false}} {
            dict set m mask_variable_id [datasetPublicationV2ValidateId variable [dict get $m mask_variable_id]]
        } elseif {[dict get $m mask_variable_id] ne {}} {error {Mask ID requires mask_false policy}}
        set ids [list [dict get $m source_row_variable_id]]
        if {$action in {flag fill_constant}} {
            dict set m flag_variable_id [datasetPublicationV2ValidateId variable [dict get $m flag_variable_id]]
            lappend ids [dict get $m flag_variable_id]
        } elseif {[dict get $m flag_variable_id] ne {}} {error {Row selection does not generate a missing flag}}
        if {$action eq {fill_constant}} {
            dict set m output_variable_id [datasetPublicationV2ValidateId variable [dict get $m output_variable_id]]
            lappend ids [dict get $m output_variable_id]
            if {[dict get $m replacement] eq {}} {error {Missing Values requires an explicit nonempty replacement}}
        } elseif {[dict get $m output_variable_id] ne {} || [dict get $m replacement] ne {}} {error {Output value ID and replacement require fill_constant}}
        if {[llength [lsort -unique $ids]] != [llength $ids]} {error {Missing Values output Variable IDs must be distinct}}
        dict set manifest options missing_values $m
    }
    if {[dict exists $manifest options lag_lead]} {
        if {[dict get $manifest operation] ne "project_variables"} {error {lag_lead requires project_variables}}
        if {[llength [dict get $manifest sources]] != 1} {error {lag_lead requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {lag_lead requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "lag_lead does not combine with source '$key'"}}
        foreach key [dict keys [dict get $manifest options]] {if {$key ni {lag_lead metadata metadata_overrides}} {error "lag_lead does not combine with '$key'"}}
        set lag [dict get $manifest options lag_lead]
        if {[catch {dict size $lag}] || [lsort [dict keys $lag]] ne {boundary_policy group_variable_id offset output_variable_id scope source_row_variable_id source_variable_id valid_variable_id}} {
            error {lag_lead requires explicit source, offset, scope, group, boundary and three output IDs}
        }
        set offset [dict get $lag offset]
        if {![regexp {^-?[1-9][0-9]*$} $offset] || ![string is wideinteger -strict $offset] || abs($offset)>2147483647} {
            error {lag_lead offset must be a nonzero signed integer within +/-2147483647}
        }
        if {[dict get $lag boundary_policy] ne {masked}} {error {lag_lead requires masked boundary policy}}
        set scope [dict get $lag scope]
        if {$scope ni {global by_group}} {error {lag_lead scope must be global or by_group}}
        set group [dict get $lag group_variable_id]
        if {$scope eq {global} && $group ne {}} {error {Global lag_lead requires an empty group ID}}
        if {$scope eq {by_group}} {dict set lag group_variable_id [datasetPublicationV2ValidateId variable $group]}
        foreach key {source_variable_id output_variable_id valid_variable_id source_row_variable_id} {
            dict set lag $key [datasetPublicationV2ValidateId variable [dict get $lag $key]]
        }
        set ids [list [dict get $lag output_variable_id] [dict get $lag valid_variable_id] [dict get $lag source_row_variable_id]]
        if {[llength [lsort -unique $ids]] != 3} {error {Lag/Lead output Variable IDs must be distinct}}
        dict set manifest options lag_lead $lag
    }
    if {[dict exists $manifest options row_index]} {
        if {[dict get $manifest operation] ne "project_variables"} {error {row_index requires project_variables}}
        if {[llength [dict get $manifest sources]] != 1} {error {row_index requires exactly one complete canonical Dataset}}
        set src [lindex [dict get $manifest sources] 0]
        if {![dict exists $src dataset_id] || [dict get $src dataset_id] eq {}} {error {row_index requires a canonical Dataset}}
        foreach key [dict keys $src] {if {$key ni {dataset_id member_id}} {error "row_index does not combine with source '$key'"}}
        foreach key [dict keys [dict get $manifest options]] {if {$key ni {row_index metadata metadata_overrides}} {error "row_index does not combine with '$key'"}}
        set index [dict get $manifest options row_index]
        if {[catch {dict size $index}] || [lsort [dict keys $index]] ne {base variable_id}} {error {row_index requires exactly variable_id and base}}
        set base [dict get $index base]
        if {$base ni {0 1}} {error {row_index base must be 0 or 1}}
        set vid [datasetPublicationV2ValidateId variable [dict get $index variable_id]]
        dict set manifest options row_index [dict create variable_id $vid base $base]
    }
    if {[dict get $manifest operation] eq "baseline_correct"} {
        foreach key [dict keys [dict get $manifest options]] {if {$key ni {baseline_options baseline_variable_id corrected_variable_id row_variable_id x_variable_id y_variable_id metadata metadata_overrides}} {error "Baseline correction does not combine with '$key'; use an explicit subsequent transform"}}
        foreach source [dict get $manifest sources] {
            foreach key [dict keys $source] {if {$key ni {dataset_id member_id variable_ids x_variable_id y_variable_id start count rows row_filters selection_id}} {error "Baseline correction does not combine with source '$key'"}}
        }
    } else {
        foreach key {baseline_options baseline_variable_id corrected_variable_id} {if {[dict exists $manifest options $key]} {error "$key requires baseline_correct"}}
    }
    if {[dict get $manifest operation] eq "smooth_curve"} {
        foreach key [dict keys [dict get $manifest options]] {if {$key ni {smoothing_options smoothed_variable_id residual_variable_id row_variable_id x_variable_id y_variable_id metadata metadata_overrides}} {error "Smoothing does not combine with '$key'; use a subsequent transform"}}
        foreach source [dict get $manifest sources] {foreach key [dict keys $source] {if {$key ni {dataset_id member_id variable_ids x_variable_id y_variable_id start count rows row_filters selection_id}} {error "Smoothing does not combine with source '$key'"}}}
    } else {foreach key {smoothing_options smoothed_variable_id residual_variable_id} {if {[dict exists $manifest options $key]} {error "$key requires smooth_curve"}}}
    if {[dict get $manifest operation] eq "log_variables"} {
        foreach key [dict keys [dict get $manifest options]] {if {$key ni {logarithms row_variable_id metadata metadata_overrides}} {error "Logarithmic columns do not combine with '$key'; use a subsequent transform"}}
        foreach source [dict get $manifest sources] {
            foreach key [dict keys $source] {if {$key ni {dataset_id member_id variable_ids start count rows row_filters selection_id}} {error "Logarithmic columns do not combine with source '$key'"}}
        }
    } elseif {[dict exists $manifest options logarithms]} {error {logarithms requires log_variables}}
    if {[dict get $manifest operation] ni {baseline_correct log_variables smooth_curve}&&[dict exists $manifest options row_variable_id]} {
        error {row_variable_id requires baseline_correct, log_variables or smooth_curve}
    }
    dict for {key value} [dict get $manifest schema_policy] {
        if {$key ni {dtype_policy unit_policy} || ($key eq "dtype_policy" && $value ne "strict") || ($key eq "unit_policy" && $value ne "explicit")} {error "Unsupported Dataset Transform schema policy '$key=$value'"}
    }
    dict set manifest output $output
    set sources {};set members {};set snapshots {}
    foreach source [dict get $manifest sources] {
        if {[catch {dict size $source}] || (![dict exists $source dataset_id] && ![dict exists $source native_geometry])} {error "Every transform source needs a Dataset or owned Native geometry"}
        foreach key [dict keys $source] {
            if {$key ni {dataset_id member_id variable_ids variable_map x_variable_id y_variable_id start count rows row_operation row_filters selection_filters selection_operation family_coordinates convert_units assume_units selection_id order_variable_ids reverse native_geometry}} {error "Unknown transform source field '$key'"}
        }
        set id [datasetPublicationV2DictDefault $source dataset_id {}]
        if {$id ne {}} {datasetPublicationV2ValidateId source_dataset $id}
        if {[dict exists $source native_geometry]} {
            if {[dict get $manifest operation] ni {concat_rows curve_bundle build_family}} {error "Owned Native geometry materialization requires concat_rows, curve_bundle or build_family"}
            set geometry [dict get $source native_geometry]
            foreach key [dict keys $geometry] {if {$key ni {xy_resource row_resource gap_resource x_variable y_variable}} {error "Unknown Native geometry source field '$key'"}}
            foreach key {xy_resource x_variable y_variable} {if {![dict exists $geometry $key]} {error "Native geometry source requires $key"}}
            set reference [dict get $geometry xy_resource];interactiveDocumentResourceInfo $reference
            if {[dict get $reference metadata format] ne "native2d.float64_xy_le_v1"||[dict get $reference size_bytes]%16} {error "Native geometry requires owned float64 XY rows"}
            set count [expr {[dict get $reference size_bytes]/16}]
            foreach {key width} {row_resource 8 gap_resource 1} {if {[dict exists $geometry $key]} {set ref [dict get $geometry $key];interactiveDocumentResourceInfo $ref;if {[dict get $ref size_bytes]!=$count*$width} {error "Native geometry $key shape differs from XY rows"}}}
        }
        if {![dict exists $source member_id]} {dict set source member_id "member[expr {[llength $sources]+1}]"}
        set member [dict get $source member_id]
        datasetPublicationV2ValidateId dataset $member
        if {$member in $members} {error "Duplicate transform member ID '$member'"}
        lappend members $member
        if {[dict exists $source selection_id]} {
            set selection [sessionInspectionSelection [dict get $source selection_id] $session]
            if {[dict get $selection source_dataset_id] ne $id} {error "Selection belongs to a different Dataset"}
            set filters [datasetPublicationV2DictDefault $source row_filters {}]
            foreach axis {x y} {
                if {$axis eq "y" && [dict get $selection type] ne "rectangle"} continue
                lappend filters [dict create filter_variable_id [dict get $selection ${axis}_variable_id] predicate between_inclusive lower [dict get $selection ${axis}_min] upper [dict get $selection ${axis}_max]]
            }
            dict set source selection_filters [lrange $filters [llength [datasetPublicationV2DictDefault $source row_filters {}]] end]
        }
        if {$id ne {}} {lappend snapshots [_datasetTransformSourceSnapshot $session $id]}
        lappend sources $source
    }
    if {![llength $sources]} {error "Dataset Transform needs at least one source"}
    dict set manifest sources $sources
    if {[dict get $manifest operation] eq "calibrate_variables"} {
        if {[llength $sources]!=1||[dict exists [lindex $sources 0] native_geometry]} {error {Calibration materialization requires one canonical Dataset}}
        foreach key [dict keys [lindex $sources 0]] {if {$key ni {dataset_id member_id}} {error {Calibration materializes complete source tuples; use a separate structural transform for selections/conversions}}}
        foreach key [dict keys [dict get $manifest options]] {if {$key ni {calibration_variable_ids expected_coordinate_revision metadata metadata_overrides}} {error "Calibration does not combine with '$key'; use an explicit subsequent transform"}}
        foreach key {calibration_variable_ids expected_coordinate_revision} {if {![dict exists $manifest options $key]} {error "Calibration requires '$key'"}}
        set requested [dict get $manifest options calibration_variable_ids]
        if {![llength $requested]||[llength [lsort -unique $requested]]!=[llength $requested]} {error {Calibration needs unique selected Variable IDs}}
        set id [dict get [lindex $sources 0] dataset_id]
        set context [datasetCoordinateRead $session $id]
        _datasetCoordinateExpected [_datasetCoordinateStored $session $id] [dict get $manifest options expected_coordinate_revision]
        foreach vid $requested {
            set variable [datasetVariableV3ById $id $vid]
            if {![dict exists $context variables $vid]||![dict get $variable enabled]||[dict get $variable rank]!=1} {error "Calibration requires an enabled real table Variable '$vid'"}
        }
    } elseif {[dict exists $manifest options calibration_variable_ids]||[dict exists $manifest options expected_coordinate_revision]} {error {Calibration options require calibrate_variables}}
    if {$snapshots eq {}} {dict set manifest metadata_policy explicit}
    set policy [datasetPublicationV2DictDefault $manifest metadata_policy [expr {[llength $sources]==1 ? "inherit_single_source" : "merge_common"}]]
    if {$policy ni {inherit_single_source inherit_primary merge_common explicit}} {error "Unknown transform metadata policy '$policy'"}
    if {$policy eq "inherit_single_source" && [llength $sources]!=1} {error "inherit_single_source requires exactly one source"}
    dict set manifest metadata_policy $policy
    dict set manifest api_id DATASET_TRANSFORM_MANIFEST_v1
    return [list $manifest $snapshots $intervalResolution]
}
proc ::GX::datasetTransformPlan {session manifest} {_datasetTransformPlanInternal $session $manifest ""}
proc ::GX::_datasetTransformGeometryOwners {manifest} {
    set owners {}
    foreach source [dict get $manifest sources] {
        if {![dict exists $source native_geometry]} continue
        foreach key {xy_resource row_resource gap_resource} {
            if {![dict exists $source native_geometry $key]} continue
            set reference [dict get $source native_geometry $key]
            interactiveDocumentResourceInfo $reference
            set id [dict get $reference document_id];set owner [interactiveDocumentRead $id]
            dict set owners $id [dict create generation [dict get $owner generation] revision [dict get $owner revision]]
        }
    }
    return $owners
}
proc ::GX::_datasetTransformPlanInternal {session manifest job} {
    variable ::GX::DatasetTransform::plans;variable ::GX::DatasetTransform::serial
    variable scriptDir
    set session [file normalize $session]
    set ::GX::currentSession $session
    loadDatasetRegistry $session
    lassign [_datasetTransformNormalize $session $manifest] manifest snapshots intervalResolution
    set geometryOwners [_datasetTransformGeometryOwners $manifest]
    set f [file tempfile directory];close $f;file delete -- $directory;file mkdir $directory
    try {
        # Resolve owned resource authority in CORE. Only this private worker
        # manifest receives staged paths; plugins supply no filesystem paths.
        set workerManifest $manifest;set stagedSources {};set resourceIndex 0
        foreach source [dict get $manifest sources] {
            if {[dict exists $source native_geometry]} {
                foreach key {xy_resource row_resource gap_resource} {
                    if {![dict exists $source native_geometry $key]} continue
                    set reference [dict get $source native_geometry $key]
                    set reader [interactiveDocumentResourceOpenReader $reference]
                    set path [file join $directory geometry_[incr resourceIndex].bin];set channel [open $path wb]
                    set stagedBytes 0
                    try {while 1 {
                        set chunk [interactiveDocumentResourceNext $reader];puts -nonewline $channel [dict get $chunk bytes];incr stagedBytes [string length [dict get $chunk bytes]]
                        if {$job ne {}} {_datasetTransformResponsiveBoundary $job stage_geometry $stagedBytes [dict get $reference size_bytes]}
                        if {[dict get $chunk eof]} break
                    }} finally {close $channel;interactiveDocumentResourceCloseReader $reader}
                    dict set source _${key}_file $path
                }
            }
            lappend stagedSources $source
        }
        dict set workerManifest sources $stagedSources
        if {$intervalResolution ne {}} {dict set workerManifest _interval_resolution $intervalResolution}
        if {[dict exists $manifest options pivot_wide_long] && [dict get $manifest options pivot_wide_long mode] eq {restore_pivot}} {
            # Only the current canonical source's CORE receipt may supply the
            # private inverse envelope. No caller-supplied mapping or paths.
            set snapshot [lindex $snapshots 0]
            set md [dict get $snapshot metadata]
            if {![dict exists $md transform.manifest options pivot_long_wide] || ![dict exists $md transform.effective effective_options pivot_long_wide]} {
                error {restore_pivot requires a direct CORE Pivot Long Wide Dataset}
            }
            set report [dict get $md transform.effective]
            set opt [dict get $report effective_options]
            if {[dict get $report output_dataset_id] ne [dict get $snapshot dataset_id] ||
                [dict get $md transform.manifest options pivot_long_wide] ne [dict get $opt pivot_long_wide]} {
                error {restore_pivot receipt does not identify this Dataset}
            }
            set envelope [dict create pivot_long_wide [dict get $opt pivot_long_wide] source_fingerprints [dict get $report source_fingerprints]]
            foreach k {pivot_input_variables pivot_column_map pivot_row_count pivot_column_count pivot_present_cells pivot_absent_cells} {
                dict set envelope $k [dict get $opt $k]
            }
            dict set workerManifest _pivot_inverse $envelope
        }
        if {[dict get $manifest operation] eq "calibrate_variables"} {
            set context [datasetCoordinateRead $session [dict get [lindex $stagedSources 0] dataset_id]]
            # Private worker envelope, derived only from the verified public
            # context. Callers cannot supply or override calibration numbers.
            set calibrations {}
            foreach vid [dict get $manifest options calibration_variable_ids] {
                dict set calibrations $vid [dict get $context variables $vid]
            }
            dict set workerManifest _coordinate_calibration $calibrations
        }
        set f [open [file join $directory runtime.ini] w]
        puts $f "\[runtime\]\nsession=$session\nmodule_id=core.dataset_transform\noperation=plan";close $f
        set f [open [file join $directory request.utf8] w];fconfigure $f -encoding utf-8 -translation lf;puts -nonewline $f $workerManifest;close $f
        set command [list [runtimeToolRequired python] -B [file join $scriptDir core python dataset_transform_worker_v1.py] [file join $directory runtime.ini] [file join $directory request.utf8] $directory]
        if {$job eq ""} {set report [exec {*}$command]} else {set report [_datasetTransformResponsiveWorker $job $command]}
        if {[catch {dict size $report}]} {error "Dataset Transform worker returned an invalid plan"}
        if {[_datasetTransformGeometryOwners $manifest] ne $geometryOwners} {error "Native geometry owner changed while planning; plan again"}
        foreach snapshot $snapshots {
            if {[_datasetTransformSourceSnapshot $session [dict get $snapshot dataset_id]] ne $snapshot} {error "Source Dataset changed while planning; plan again"}
        }
        set token "transform-plan#[pid]-[incr serial]"
        set plans($token) [dict create session $session session_token [interactiveDocumentSessionToken] directory $directory manifest $manifest snapshots $snapshots geometry_owners $geometryOwners report $report]
        set directory ""
        return [dict merge $report [dict create plan_id $token manifest $manifest status ready]]
    } finally {if {$directory ne ""} {file delete -force -- $directory}}
}
proc ::GX::datasetTransformValidate {session manifest} {
    set plan [datasetTransformPlan $session $manifest]
    set result [dict remove $plan plan_id]
    datasetTransformReleasePlan [dict get $plan plan_id]
    return [dict merge $result [dict create valid 1]]
}
proc ::GX::datasetTransformReleasePlan {token} {
    variable ::GX::DatasetTransform::plans;variable ::GX::DatasetTransform::views
    if {![info exists plans($token)]} {error "Unknown Dataset Transform plan"}
    foreach view [array names views] {if {[dict get $views($view) plan_id] eq $token} {error "Plan has an open transform view"}}
    file delete -force -- [dict get $plans($token) directory]
    unset plans($token)
}
proc ::GX::_datasetTransformRequire {token} {
    variable ::GX::DatasetTransform::plans;variable currentSession
    if {![info exists plans($token)]} {error "Unknown or released Dataset Transform plan"}
    set record $plans($token)
    if {[interactiveDocumentSessionToken] ne [dict get $record session_token]} {error "Dataset Transform belongs to a different Session lifetime"}
    if {[_datasetTransformGeometryOwners [dict get $record manifest]] ne [dict get $record geometry_owners]} {error "Native geometry owner revision/generation changed; plan again"}
    foreach snapshot [dict get $record snapshots] {
        if {[_datasetTransformSourceSnapshot [dict get $record session] [dict get $snapshot dataset_id]] ne $snapshot} {error "Dataset Transform source/schema/metadata changed; plan again"}
    }
    return $record
}
proc ::GX::datasetTransformOpenView {session manifestOrPlan {member ""}} {
    variable ::GX::DatasetTransform::views;variable ::GX::DatasetTransform::serial
    set ownsPlan [expr {![dict exists $manifestOrPlan plan_id]}]
    if {!$ownsPlan} {set plan $manifestOrPlan} else {set plan [datasetTransformPlan $session $manifestOrPlan]}
    set token [dict get $plan plan_id]
    set record [_datasetTransformRequire $token]
    if {$member ne "" && ![dict exists $record report family_parts $member]} {error "Unknown split-family view member"}
    set view "transform-view#[pid]-[incr serial]";set views($view) [dict create plan_id $token owns_plan $ownsPlan member $member]
    return $view
}
proc ::GX::datasetTransformOpenViewStream {view {variableIds {}} {chunkRows 4096} {options {}}} {
    variable ::GX::DatasetTransform::views;variable ::GX::DatasetTransform::streams;variable ::GX::DatasetTransform::serial
    if {![info exists views($view)]} {error "Unknown or closed Dataset Transform view"}
    if {![string is entier -strict $chunkRows] || $chunkRows<1 || $chunkRows>65536} {error "Transform chunk_rows must be 1..65536"}
    set record [_datasetTransformRequire [dict get $views($view) plan_id]]
    set report [dict get $record report]
    set member [dict get $views($view) member]
    set filename values.hexrows
    if {$member ne ""} {
        dict set report row_count [dict get $report family_parts $member]
        set index [lsearch -exact [dict keys [dict get $record manifest output member_outputs]] $member]
        set filename [format part_%06d.hexrows $index]
        set specs {}
        foreach spec [dict get $report variables] {dict set spec shape [dict get $report row_count];dict set spec axis_count [dict get $report row_count];lappend specs $spec}
        dict set report variables $specs
    }
    set allIds [lmap v [dict get $report variables] {dict get $v variable_id}]
    if {$variableIds eq {}} {set variableIds $allIds}
    set indices {};set variables {}
    foreach id $variableIds {
        set index [lsearch -exact $allIds $id]
        if {$index<0 || $index in $indices} {error "Unknown or duplicate transform Variable ID '$id'"}
        lappend indices $index;lappend variables [lindex [dict get $report variables] $index]
    }
    foreach key [dict keys $options] {if {$key ni {start count}} {error "Unknown transform stream option '$key'"}}
    set start [datasetPublicationV2DictDefault $options start 0];set count [datasetPublicationV2DictDefault $options count -1]
    set total [dict get $report row_count]
    if {![string is entier -strict $start] || ![string is entier -strict $count] || $start<0 || $start>$total || $count< -1 || ($count>=0 && $start+$count>$total)} {error "Transform stream range is outside the view"}
    if {$count<0} {set count [expr {$total-$start}]}
    set f [open [file join [dict get $record directory] $filename] r];fconfigure $f -encoding ascii -translation lf
    for {set i 0} {$i<$start} {incr i} {gets $f}
    set stream "transform-stream#[pid]-[incr serial]"
    set streams($stream) [dict create api_version 3 dataset_id "" storage_provider logical_transform contract [dict get $report contract] view $view channel $f variables $variables variable_ids $variableIds selected_variable_ids $variableIds ids $variableIds indices $indices position $start start $start remaining $count row_count $total chunk_rows $chunkRows chunks_read 0 rows_returned 0]
    return $stream
}
proc ::GX::datasetTransformStreamMetadata {stream} {
    variable ::GX::DatasetTransform::streams
    if {![info exists streams($stream)]} {error "Unknown or closed Dataset Transform stream"}
    return [dict remove $streams($stream) channel indices view remaining position]
}
proc ::GX::datasetTransformStreamNext {stream} {
    variable ::GX::DatasetTransform::streams
    if {![info exists streams($stream)]} {error "Unknown or closed Dataset Transform stream"}
    set record $streams($stream);set values [dict create]
    foreach id [dict get $record ids] {dict set values $id {}}
    set count [expr {min([dict get $record remaining],[dict get $record chunk_rows])}]
    set f [dict get $record channel];set offset [dict get $record position]
    for {set i 0} {$i<$count} {incr i} {
        if {[gets $f line]<0} {error "Truncated private transform row transport"}
        set fields [split $line \t]
        foreach id [dict get $record ids] index [dict get $record indices] {
            dict lappend values $id [encoding convertfrom utf-8 [binary decode hex [lindex $fields $index]]]
        }
    }
    dict incr record position $count;dict incr record remaining [expr {-$count}]
    dict incr record chunks_read;dict incr record rows_returned $count;set streams($stream) $record
    set columns {}
    foreach spec [dict get $record variables] {lappend columns [dict merge $spec [dict create values [dict get $values [dict get $spec variable_id]] count $count transport values]]}
    return [dict create api_version 3 offset $offset start $offset nrows $count row_count $count values $values columns $columns selected_variable_ids [dict get $record ids] eof [expr {[dict get $record remaining]==0}]]
}
proc ::GX::datasetTransformStreamDiagnostics {stream} {
    variable ::GX::DatasetTransform::streams
    if {![info exists streams($stream)]} {error "Unknown or closed Dataset Transform stream"}
    set record $streams($stream)
    return [dict create api_version 3 storage_provider logical_transform chunk_rows [dict get $record chunk_rows] chunks_read [dict get $record chunks_read] rows_returned [dict get $record rows_returned] temporary_index disk registry_entries_created 0]
}
proc ::GX::datasetTransformStreamClose {stream} {
    variable ::GX::DatasetTransform::streams
    if {![info exists streams($stream)]} {error "Unknown or closed Dataset Transform stream"}
    close [dict get $streams($stream) channel];unset streams($stream)
}
proc ::GX::datasetTransformCloseView {view} {
    variable ::GX::DatasetTransform::views;variable ::GX::DatasetTransform::streams
    if {![info exists views($view)]} {error "Unknown or closed Dataset Transform view"}
    foreach stream [array names streams] {if {[dict get $streams($stream) view] eq $view} {datasetTransformStreamClose $stream}}
    set record $views($view)
    unset views($view)
    if {[dict get $record owns_plan]} {datasetTransformReleasePlan [dict get $record plan_id]}
}
proc ::GX::_datasetTransformBaselineLineage {record} {
    # Track the current Variable alias separately from captured scientific IDs.
    # This survives projection/renaming, unit conversion and row transforms.
    set lineage {};set report [dict get $record report]
    foreach snapshot [dict get $record snapshots] {
        set metadata [dict get $snapshot metadata];set previous [datasetPublicationV2DictDefault $metadata transform.baseline_lineage {}]
        if {$previous eq {}&&[dict exists $metadata transform.effective baseline_receipt]} {
            set receipt [dict get $metadata transform.effective baseline_receipt]
            set previous [list [dict create variable_id [dict get $receipt corrected_variable_id] correction $receipt]]
        }
        foreach binding $previous {
            foreach mapping [dict get $report variable_mapping] {
                if {[dict get $mapping source_dataset_id] eq [dict get $snapshot dataset_id]&&[dict get $mapping source_variable_id] eq [dict get $binding variable_id]} {
                    set current [dict replace $binding variable_id [dict get $mapping output_variable_id]]
                    if {$current ni $lineage} {lappend lineage $current}
                }
            }
        }
    }
    if {[dict exists $record manifest options lag_lead]} {
        set lag [dict get $record manifest options lag_lead]
        foreach binding $lineage {
            if {[dict get $binding variable_id] eq [dict get $lag source_variable_id]} {
                lappend lineage [dict replace $binding variable_id [dict get $lag output_variable_id]]
            }
        }
    }
    if {[dict exists $record manifest options missing_values]} {
        set m [dict get $record manifest options missing_values]
        if {[dict get $m action] eq {fill_constant}} {
            foreach binding $lineage {
                if {[dict get $binding variable_id] eq [dict get $m source_variable_id]} {
                    lappend lineage [dict replace $binding variable_id [dict get $m output_variable_id]]
                }
            }
        }
    }
    if {[dict exists $report baseline_receipt]} {
        set receipt [dict get $report baseline_receipt]
        lappend lineage [dict create variable_id [dict get $receipt corrected_variable_id] correction $receipt]
    }
    return $lineage
}
proc ::GX::_datasetTransformSmoothingLineage {record} {
    # Track the current Variable alias separately from captured scientific IDs.
    # This survives projection/renaming, unit conversion and row transforms.
    set lineage {};set report [dict get $record report]
    foreach snapshot [dict get $record snapshots] {
        set metadata [dict get $snapshot metadata];set previous [datasetPublicationV2DictDefault $metadata transform.smoothing_lineage {}]
        if {$previous eq {}&&[dict exists $metadata transform.effective smoothing_receipt]} {
            set receipt [dict get $metadata transform.effective smoothing_receipt]
            set previous [list [dict create variable_id [dict get $receipt smoothed_variable_id] smoothing $receipt]]
        }
        foreach binding $previous {
            # Polar-only publication removes Cartesian columns from the final
            # mapping. Recover only its declared input aliases before deriving
            # angle/radius ancestry; discard removed columns at the end.
            if {[dict exists $record manifest options polar_output]} {
                set polar [dict get $record manifest options polar_output]
                if {$polar ne {}&&[datasetPublicationV2DictDefault $polar representation both] ne "cartesian"} {
                    foreach input [dict get $record manifest sources] {
                        if {[datasetPublicationV2DictDefault $input dataset_id {}] ne [dict get $snapshot dataset_id]} continue
                        set aliases [datasetPublicationV2DictDefault $input variable_map [datasetPublicationV2DictDefault [dict get $record manifest options] rename {}]]
                        set id [datasetPublicationV2DictDefault $aliases [dict get $binding variable_id] [dict get $binding variable_id]]
                        if {$id in [list [dict get $polar x_variable_id] [dict get $polar y_variable_id]]} {
                            set current [dict replace $binding variable_id $id];if {$current ni $lineage} {lappend lineage $current}
                        }
                    }
                }
            }
            foreach mapping [dict get $report variable_mapping] {
                if {[dict get $mapping source_dataset_id] eq [dict get $snapshot dataset_id]&&[dict get $mapping source_variable_id] eq [dict get $binding variable_id]} {
                    set current [dict replace $binding variable_id [dict get $mapping output_variable_id]]
                    if {$current ni $lineage} {lappend lineage $current}
                }
            }
        }
    }
    set dependencies {}
    if {[dict exists $report logarithm_receipt]} {
        foreach transform [dict get $report logarithm_receipt transforms] {
            lappend dependencies [list [list [dict get $transform source_variable_id]] [list [dict get $transform output_variable_id]]]
        }
    }
    if {[dict exists $report baseline_receipt]} {
        set receipt [dict get $report baseline_receipt]
        lappend dependencies [list [list [dict get $receipt x_variable_id] [dict get $receipt original_y_variable_id]] [list [dict get $receipt baseline_variable_id] [dict get $receipt corrected_variable_id]]]
    }
    set options [dict get $record manifest options]
    if {[dict exists $options lag_lead]} {
        set lag [dict get $options lag_lead]
        lappend dependencies [list [list [dict get $lag source_variable_id]] [list [dict get $lag output_variable_id]]]
    }
    if {[dict exists $options missing_values]} {
        set m [dict get $options missing_values]
        if {[dict get $m action] eq {fill_constant}} {
            lappend dependencies [list [list [dict get $m source_variable_id]] [list [dict get $m output_variable_id]]]
        }
    }
    if {[dict get $report operation] eq "transform_xy"} {
        set x [dict get $options x_variable_id];set y [dict get $options y_variable_id]
        lassign [dict get $options matrix] a b c d tx ty
        foreach input [list $x $y] first [list $a $b] second [list $c $d] {
            set targets {};if {$first!=0} {lappend targets $x};if {$second!=0} {lappend targets $y}
            lappend dependencies [list [list $input] $targets]
        }
        # Replaced axes must not inherit an input's same-name binding when the
        # actual affine coefficient is zero.
        set originalLineage $lineage;set lineage {}
        foreach binding $originalLineage {if {[dict get $binding variable_id] ni [list $x $y]} {lappend lineage $binding}}
    } else {set originalLineage $lineage}
    foreach dependency $dependencies {
        lassign $dependency inputs outputs
        foreach binding $originalLineage {
            if {[dict get $binding variable_id] ni $inputs} continue
            foreach output $outputs {set current [dict replace $binding variable_id $output];if {$current ni $lineage} {lappend lineage $current}}
        }
    }
    if {[dict exists $options polar_output]&&[dict get $options polar_output] ne {}} {
        set polar [dict get $options polar_output]
        if {[datasetPublicationV2DictDefault $polar representation both] ne "cartesian"} {
            set inputs [list [dict get $polar x_variable_id] [dict get $polar y_variable_id]]
            set previous $lineage
            foreach binding $previous {
                if {[dict get $binding variable_id] ni $inputs} continue
                foreach output [list [datasetPublicationV2DictDefault $polar theta_variable_id theta] [datasetPublicationV2DictDefault $polar radius_variable_id r]] {
                    set current [dict replace $binding variable_id $output];if {$current ni $lineage} {lappend lineage $current}
                }
            }
        }
    }
    if {[dict exists $report smoothing_receipt]} {
        set receipt [dict get $report smoothing_receipt]
        foreach field {smoothed_variable_id residual_variable_id} {
            set generated [dict get $receipt $field]
            # Both the smoother and its removed component depend on every local
            # neighborhood. Carry all inherited input-Y ancestry to both outputs.
            set previous $lineage
            foreach binding $previous {
                if {[dict get $binding variable_id] in [list [dict get $receipt x_variable_id] [dict get $receipt original_y_variable_id]]} {
                    set current [dict replace $binding variable_id $generated]
                    if {$current ni $lineage} {lappend lineage $current}
                }
            }
            lappend lineage [dict create variable_id $generated smoothing $receipt]
        }
    }
    set outputIds {};foreach variable [dict get $report variables] {lappend outputIds [dict get $variable variable_id]}
    set retained {};foreach binding $lineage {if {[dict get $binding variable_id] in $outputIds&&$binding ni $retained} {lappend retained $binding}}
    return $retained
}
proc ::GX::_datasetTransformLogarithmLineage {record} {
    set report [dict get $record report];set lineage {};set operation [dict get $report operation]
    foreach snapshot [dict get $record snapshots] {
        foreach binding [datasetPublicationV2DictDefault [dict get $snapshot metadata] transform.logarithm_lineage {}] {
            foreach mapping [dict get $report variable_mapping] {
                if {[dict get $mapping source_dataset_id] ne [dict get $snapshot dataset_id]||[dict get $mapping source_variable_id] ne [dict get $binding variable_id]} continue
                set current [dict replace $binding variable_id [dict get $mapping output_variable_id]]
                set reason {}
                if {[llength [dict get $record snapshots]]!=1||$operation ni {project_variables subset_rows rename_reorder convert_units calibrate_variables reverse_rows reverse_range reverse_sequence sort_rows baseline_correct log_variables smooth_curve}} {
                    set reason {Subsequent multi-source or numerical transform has not certified an unchanged log ratio}
                }
                if {[dict exists $record manifest options pivot_long_wide] || [dict exists $record manifest options pivot_wide_long] || [dict exists $record manifest options transpose_table]} {
                    set reason {Reshaping reassigns row identity; original ratio sequence is not certified}
                }
                foreach conversion [dict get $report conversions] {
                    if {[dict get $conversion variable_id] eq [dict get $binding variable_id]} {set reason {Subsequent unit conversion changed the captured log-ratio coordinates}}
                }
                foreach calibration [dict get $report calibrations] {
                    if {[dict get $calibration variable_id] eq [dict get $binding variable_id]&&![dict get $calibration identity]} {set reason {Subsequent calibration changed the captured log-ratio coordinates}}
                }
                if {$reason ne {}} {dict set current inverse_eligible 0;dict set current inverse_reason $reason}
                if {$current ni $lineage} {lappend lineage $current}
            }
        }
    }
    if {[dict exists $record manifest options lag_lead]} {
        set lag [dict get $record manifest options lag_lead]
        foreach binding $lineage {
            if {[dict get $binding variable_id] eq [dict get $lag source_variable_id]} {
                lappend lineage [dict replace $binding variable_id [dict get $lag output_variable_id] inverse_eligible 0 inverse_reason {Lag/Lead output has shifted row identity and masked boundaries}]
            }
        }
    }
    if {[dict exists $record manifest options missing_values]} {
        set m [dict get $record manifest options missing_values]
        if {[dict get $m action] eq {fill_constant}} {
            foreach binding $lineage {
                if {[dict get $binding variable_id] eq [dict get $m source_variable_id]} {
                    lappend lineage [dict replace $binding variable_id [dict get $m output_variable_id] inverse_eligible 0 inverse_reason {Explicit constant substitution is not an unchanged log ratio}]
                }
            }
        }
    }
    if {[dict exists $report logarithm_receipt]} {
        foreach transform [dict get $report logarithm_receipt transforms] {
            lappend lineage [dict create variable_id [dict get $transform output_variable_id] transform $transform inverse_eligible 1 inverse_reason {}]
        }
    }
    return $lineage
}
# A source column binding is sealed against that source's payload and row
# span. A structural transform is not a new statistical calculation. Keep
# the original receipt as historical provenance; rebind an active receipt
# only for a demonstrably row-preserving, value-preserving single-source
# projection/rename. In particular a multi-member bundle must not inherit
# bindings to the source's now absent or differently aligned columns.
proc ::GX::_datasetTransformRebindStatisticalColumn {record binding} {
    set manifest [dict get $record manifest]
    set sources [dict get $manifest sources]
    set report [dict get $record report]
    if {[llength $sources]!=1||[dict get $manifest operation] ni {project_variables rename_reorder}} {return {}}
    set source [lindex $sources 0]
    foreach key [dict keys $source] {if {$key ni {dataset_id member_id variable_ids variable_map}} {return {}}}
    foreach key [dict keys [dict get $manifest options]] {if {$key ni {variable_ids rename display_labels reorder metadata metadata_overrides}} {return {}}}
    set snapshot [lindex [dict get $record snapshots] 0]
    if {$snapshot eq {}||[dict get $source dataset_id] ne [dict get $snapshot dataset_id]} {return {}}
    if {[datasetPublicationV2DictDefault $binding seal {}] eq {}||[dict get $binding seal payload_sha256] ne [dict get $snapshot sha256]} {return {}}
    # The canonical input seal must still describe the input schema.
    if {[catch {set oldSchema [::GX::StatisticsV1::_bindingSchema $binding [dict get $snapshot schema]]}]||$oldSchema ne [dict get $binding seal variable_schema]} {return {}}
    set mapped {};set used {}
    dict for {quantity input} [dict get $binding column_variables] {
        set ids {}
        foreach item [dict get $report variable_mapping] {
            if {[dict get $item source_dataset_id] eq [dict get $source dataset_id]&&[dict get $item source_variable_id] eq $input} {lappend ids [dict get $item output_variable_id]}
        }
        if {[llength $ids]!=1||[lindex $ids 0] in $used} {return {}}
        set id [lindex $ids 0];lappend used $id;dict set mapped $quantity $id
    }
    if {[catch {
        set rebound [::GX::StatisticsV1::bindColumns [dict get $binding prototype] $mapped [dict get $binding row_count] [dict get $binding row_start]]
        set newSchema [::GX::StatisticsV1::_bindingSchema $rebound [dict get $report variables]]
    }]} {return {}}
    # Compare complete binding shapes, units and types under the ID map.
    foreach old $oldSchema fresh $newSchema {
        if {[dict remove $old variable_id] ne [dict remove $fresh variable_id]} {return {}}
    }
    return $rebound
}
proc ::GX::_datasetTransformIsStatisticalColumnBinding {value} {
    expr {![catch {dict get $value schema} schema] && $schema eq {gxtxt.statistical_result.column_binding.v1}}
}
proc ::GX::_datasetTransformStatisticalMetadata {record inherited} {
    set lineage {}
    foreach snapshot [dict get $record snapshots] {
        set metadata [dict get $snapshot metadata]
        foreach item [datasetPublicationV2DictDefault $metadata transform.statistical_binding_lineage {}] {
            if {$item ni $lineage} {lappend lineage $item}
        }
        dict for {key value} $metadata {
            if {[lindex [split $key .] end] eq {statistical_results}} {set entries $value
            } elseif {[_datasetTransformIsStatisticalColumnBinding $value]} {set entries [dict create {} $value]
            } else {continue}
            dict for {name binding} $entries {
                if {![_datasetTransformIsStatisticalColumnBinding $binding]} continue
                set item [dict create source_dataset_id [dict get $snapshot dataset_id] source_sha256 [dict get $snapshot sha256] metadata_key $key record_name $name binding $binding applicability source_payload_only]
                if {$item ni $lineage} {lappend lineage $item}
            }
        }
    }
    # Only inherited metadata is eligible for this treatment. Explicit new
    # records/overrides remain subject to normal publication validation.
    dict for {key value} $inherited {
        if {[lindex [split $key .] end] eq {statistical_results}} {
            set remaining $value
            dict for {name binding} $value {
                if {![_datasetTransformIsStatisticalColumnBinding $binding]} continue
                set rebound [_datasetTransformRebindStatisticalColumn $record $binding]
                if {$rebound eq {}} {dict unset remaining $name} else {dict set remaining $name $rebound}
            }
            if {[dict size $remaining]} {dict set inherited $key $remaining} else {dict unset inherited $key}
        } elseif {[_datasetTransformIsStatisticalColumnBinding $value]} {
            set rebound [_datasetTransformRebindStatisticalColumn $record $value]
            if {$rebound eq {}} {dict unset inherited $key} else {dict set inherited $key $rebound}
        }
    }
    return [list $inherited $lineage]
}
proc ::GX::_datasetTransformMetadata {record} {
    set manifest [dict get $record manifest];set snapshots [dict get $record snapshots]
    set policy [dict get $manifest metadata_policy]
    set result [dict create];set conflicts [dict create]
    if {$snapshots ne {}&&$policy in {inherit_single_source inherit_primary}} {set result [dict get [lindex $snapshots 0] metadata]}
    if {$policy eq "explicit"} {set result [datasetPublicationV2DictDefault [dict get $manifest options] metadata {}]}
    if {$snapshots ne {}&&$policy eq "merge_common"} {
        set result [dict get [lindex $snapshots 0] metadata]
        foreach snapshot [lrange $snapshots 1 end] {
            set metadata [dict get $snapshot metadata]
            dict for {key value} $result {
                if {![dict exists $metadata $key] || [dict get $metadata $key] ne $value} {
                    dict set conflicts $key 1;dict unset result $key
                }
            }
        }
    }
    if {$policy eq {explicit}} {
        lassign [_datasetTransformStatisticalMetadata $record {}] ignored statisticalLineage
    } else {
        lassign [_datasetTransformStatisticalMetadata $record $result] result statisticalLineage
    }
    set result [dict merge $result [datasetPublicationV2DictDefault [dict get $manifest options] metadata_overrides {}]]
    foreach key [dict keys $result] {if {[string match transform.* $key]} {dict unset result $key}}
    dict set result transform.api_version 1
    dict set result transform.manifest $manifest
    dict set result transform.effective [dict get $record report]
    set smoothing [_datasetTransformSmoothingLineage $record]
    if {$smoothing ne {}} {dict set result transform.smoothing_lineage $smoothing}
    set baseline [_datasetTransformBaselineLineage $record]
    if {$baseline ne {}} {dict set result transform.baseline_lineage $baseline}
    set logarithms [_datasetTransformLogarithmLineage $record]
    if {$logarithms ne {}} {dict set result transform.logarithm_lineage $logarithms}
    if {$statisticalLineage ne {}} {dict set result transform.statistical_binding_lineage $statisticalLineage}
    dict set result transform.metadata_conflicts [lsort [dict keys $conflicts]]
    dict set result transform.producer core.dataset_transform
    dict set result transform.producer_version 1.0.0
    dict set result transform.timestamp [clock format [clock seconds] -format %Y-%m-%dT%H:%M:%S%z]
    set output [dict get $manifest output]
    if {[dict exists $output display_name]} {dict set result dataset.display_name [dict get $output display_name]}
    return $result
}
proc ::GX::datasetTransformExecute {session manifestOrPlan} {
    set own [expr {![dict exists $manifestOrPlan plan_id]}]
    if {$own} {set plan [datasetTransformPlan $session $manifestOrPlan]} else {set plan $manifestOrPlan}
    try {
        if {[dict get [_datasetTransformRequire [dict get $plan plan_id]] manifest operation] in {split_family split_intervals}} {
            return [datasetCatalogTransaction ::GX::_datasetTransformExecuteSplit $session $plan]
        }
        return [_datasetTransformMaterialize $session $plan]
    } finally {
        if {$own} {datasetTransformReleasePlan [dict get $plan plan_id]}
    }
}
proc ::GX::_datasetTransformExecuteSplit {session plan} {
    set record [_datasetTransformRequire [dict get $plan plan_id]]
    set ids [dict values [dict get $record manifest output member_outputs]]
    foreach id $ids {if {[datasetField $id id ""] ne ""} {error "Dataset ID '$id' already exists"}}
    set created {};set results {}
    try {
        dict for {member id} [dict get $record manifest output member_outputs] {
            set result [_datasetTransformMaterialize $session $plan $member]
            lappend created $id;lappend results $result
        }
    } on error {reason options} {
        set rollbackErrors {}
        foreach id [lreverse $created] {
            if {[catch {datasetDelete $session $id} cleanupError]} {lappend rollbackErrors "$id: $cleanupError"}
        }
        if {[llength $rollbackErrors]} {append reason "; split rollback failed: [join $rollbackErrors {; }]"}
        return -options $options $reason
    }
    return [dict create api_version 1 operation [dict get $record manifest operation] dataset_ids $ids datasets $results]
}
proc ::GX::_datasetTransformMaterialize {session plan {member ""} {job ""}} {
    set record [_datasetTransformRequire [dict get $plan plan_id]]
    set manifest [dict get $record manifest];set output [dict get $manifest output];set report [dict get $record report]
    if {$member ne ""} {
        dict set output dataset_id [dict get $output member_outputs $member]
        dict set report row_count [dict get $report family_parts $member]
        dict set report output_member_id $member
        set specs {}
        foreach spec [dict get $report variables] {dict set spec shape [dict get $report row_count];dict set spec axis_count [dict get $report row_count];lappend specs $spec}
        dict set report variables $specs
    }
    if {![dict exists $output dataset_id] || [dict get $output dataset_id] eq ""} {error "Materialization requires an explicit output Dataset ID"}
    set sourceIds [lmap snapshot [dict get $record snapshots] {dict get $snapshot dataset_id}]
    set bindings {};foreach source [dict get $report source_fingerprints] {if {[dict get $source dataset_id] eq {}} continue;foreach variable [dict get $source variable_ids] {lappend bindings "[dict get $source dataset_id]:$variable"}}
    set definition [dict create dataset_id [dict get $output dataset_id] contract [dict get $report contract] storage [dict get $output storage] expected_rows [dict get $report row_count] estimated_numeric_bytes [expr {[dict get $report row_count]*[llength [dict get $report variables]]*8}] producer_version 1.0.0 source "CORE Dataset Transform" source_dataset_ids $sourceIds source_variable_ids $bindings structured_metadata [_datasetTransformMetadata $record] provenance $manifest notes [datasetPublicationV2DictDefault $output notes ""]]
    set publication [datasetPublicationV2Prepare $session core.dataset_transform $definition]
    set publicationInfo [datasetPublicationV2PlanInfo $publication]
    dict set report output_storage_provider [dict get $publicationInfo provider]
    dict set report output_dataset_id [dict get $output dataset_id]
    dict set record report $report
    datasetPublicationV2SetPlanMetadata $publication [_datasetTransformMetadata $record]
    set writer "";set view "";set stream ""
    try {
        set writer [datasetPublicationV2OpenWriter $publication]
        datasetPublicationV2DeclareDimension $writer row 0 [dict create extendible 1]
        foreach spec [dict get $report variables] {
            # The plan describes final shape; the append writer initially owns
            # an empty extendible dimension and grows its schema transactionally.
            datasetPublicationV2DeclareVariable $writer [dict get $spec variable_id] [dict remove $spec shape maxshape axis_count]
        }
        set view [datasetTransformOpenView $session $plan $member]
        # Publication accepts bounded bulk columns. Avoid hundreds of small
        # index/provider transactions for large complete-tuple results.
        set chunkRows [expr {$job eq "" ? 65536 : [_datasetTransformResponsiveChunkRows $job]}]
        set stream [datasetTransformOpenViewStream $view {} $chunkRows]
        set rows 0
        if {$job ne ""} {_datasetTransformResponsiveBoundary $job materializing $rows [dict get $report row_count]}
        while {1} {
            set chunk [datasetTransformStreamNext $stream]
            if {[dict get $chunk nrows]} {datasetPublicationV2Append $writer row [dict get $chunk values]}
            incr rows [dict get $chunk nrows]
            if {$job ne ""} {_datasetTransformResponsiveBoundary $job materializing $rows [dict get $report row_count]}
            if {[dict get $chunk eof]} break
        }
        if {$job ne ""} {
            _datasetTransformResponsiveBoundary $job precommit $rows [dict get $report row_count]
            # Final verification follows the last event-loop boundary. Commit
            # itself never yields or permits cancellation after registry writes.
            _datasetTransformRequire [dict get $plan plan_id]
        }
        set result [_datasetCoordinateTransformFinalize $session $writer $record];set writer ""
        return [dict merge $result [dict create row_count [dict get $report row_count] contract [dict get $report contract]]]
    } finally {
        if {$writer ne ""} {catch {datasetPublicationV2Abort $writer}}
        if {$stream ne ""} {datasetTransformStreamClose $stream}
        if {$view ne ""} {datasetTransformCloseView $view}
    }
}
proc ::GX::datasetTransformProvenance {session datasetId} {
    set metadata [datasetMetadataRead $session $datasetId]
    set result [dict create]
    dict for {key value} $metadata {if {[string match transform.* $key]} {dict set result [string range $key 10 end] $value}}
    return $result
}
# Table Stream remains the shared read path. Only dispatch on this authority's
# opaque prefix; ordinary canonical streams retain their original implementation.
foreach {name implementation} {tableStreamNext datasetTransformStreamNext tableStreamMetadata datasetTransformStreamMetadata tableStreamDiagnostics datasetTransformStreamDiagnostics tableStreamClose datasetTransformStreamClose} {
    rename ::GX::$name ::GX::${name}_before_transform_v1
    proc ::GX::$name {stream args} [string map [list @IMPL@ $implementation @NAME@ $name] {
        if {[string match transform-stream#* $stream]} {tailcall ::GX::@IMPL@ $stream {*}$args}
        tailcall ::GX::@NAME@_before_transform_v1 $stream {*}$args
    }]
}
