# SPDX-License-Identifier: GPL-3.0-or-later
# Preview configuration belongs to the existing Dataset metadata authority.
# Predicate normalization/execution belongs to Graph Series / Graph Selection.
proc ::GX::datasetPreviewCurveManifest {id} {
    set md [datasetMetadataRead $::GX::currentSession $id]
    if {[datasetPublicationV2DictDefault $md curve_digitizer.plugin_id {}] ne {viewer.curve_digitizer}} {return {}}
    modulePublicApiActivate viewer.curve_digitizer CURVE_DIGITIZER_DATASET_SCHEMA_API_v1
    return [::GX::CurveDigitizerDataset::read $id]
}
proc ::GX::scientificDatasetFilterDimensions {id {rowBudget 100000} {valueBudget 1024} {manualFamily {}} {semanticOnly 0}} {
    # Every compatible enabled Variable is selectable, regardless of its ID or
    # semantic role. Automatic hints never determine manual eligibility.
    set schema [datasetVariableSchemaV3 $id]
    set byId [_datasetSchemaV3VariableIndex $schema]
    set dimensions [_datasetScientificProfileScan $id $rowBudget $valueBudget $manualFamily $schema]
    set columns {}
    if {![catch {set manifest [datasetPreviewCurveManifest $id]}] && $manifest ne {}} {set columns [dict get $manifest columns]}
    set result {}
    foreach d $dimensions {
        set vid [dict get $d variable_id]
        dict set d dataset_id $id
        dict set d dtype [dict get $byId $vid dtype]
        foreach {role type} {family_parameter family curve_key curve calibration_key calibration} {
            if {[dict exists $columns $role] && [dict get $columns $role] eq $vid} {dict set d type $type}
        }
        if {[dict get $d type] eq "curve" && [dict exists $columns curve_name]} {
            dict set d label_variable [dict get $columns curve_name]
        }
        lappend result $d
    }
    return $result
}
proc ::GX::datasetPreviewConfigurationRead {id} {
    set draft [_datasetLockPreviewPreference $id]
    if {$draft ne {}} {return $draft}
    set md [datasetPrivateMetadataRead $::GX::currentSession $id]
    set saved [datasetPublicationV2DictDefault $md _gxtxt.framework.dataset_preview {}]
    if {[catch {dict get $saved version} v] || $v!=1} {return {}}
    return $saved
}
proc ::GX::_datasetPreviewConfiguredOptions {id} {
    # One existing metadata owner supplies defaults to the GUI, cache key and
    # renderer. Explicit options (including empty order) override these defaults.
    if {[datasetProviderFor $id] eq {remote}} {return {}}
    set defaults {}
    set saved [datasetPreviewConfigurationRead $id]
    foreach key {x y z selections ordering processed_image} {if {[dict exists $saved $key]} {dict set defaults $key [dict get $saved $key]}}
    if {![dict exists $defaults ordering]} {
        set ordering {}
        if {![catch {set manifest [datasetPreviewCurveManifest $id]}] && $manifest ne {}} {
            set ordering [dict get $manifest columns point_order]
        } else {
            set candidates {}
            set schema [datasetVariableSchemaV3 $id]
            set byId [_datasetSchemaV3VariableIndex $schema]
            foreach dimension [_datasetScientificProfileDimensions $id $schema] {
                set variable [dict get $byId [dict get $dimension variable_id]]
                if {[dict get $variable semantic_role] eq {point_order} && [dict get $variable dtype] ne {string}} {lappend candidates [dict get $variable variable_id]}
            }
            # Ambiguous role declarations require an explicit user choice.
            if {[llength $candidates]==1} {set ordering [lindex $candidates 0]}
        }
        dict set defaults ordering $ordering
    }
    return $defaults
}
proc ::GX::scientificDatasetFilterPersist {arrayName prefix} {
    upvar #0 $arrayName state
    set filters [dict remove $state($prefix,filters) @hidden_filters]
    dict set filters @predicates [datasetPublicationV2DictDefault $filters @predicates {}]
    set config [dict merge [datasetPreviewConfigurationRead $state($prefix,dataset)] [dict create version 1 selections $filters ordering $state($prefix,ordering) types $state($prefix,filterTypes) schema_identity [_datasetScientificProfileIdentity $state($prefix,dataset)]]]
    foreach axis {x y z} {if {[info exists state($prefix,$axis)]} {dict set config $axis $state($prefix,$axis)}}
    set id $state($prefix,dataset)
    if {[_datasetLockRead $::GX::currentSession $id] ne {}} {
        _datasetLockPreviewPreference $id $config
    } else {
        _datasetFrameworkMetadataUpdate $::GX::currentSession $id [dict create dataset_preview $config]
    }
    if {$prefix eq "previewMap"} {
        set state($prefix,status) [scientificDatasetFilterMode $state($prefix,dimensions) $state($prefix,filters) $state($prefix,separate)]
        if {[llength [info commands ::GX::datasetPreviewLiveSettingsChanged]]} {datasetPreviewLiveSettingsChanged}
    }
}
proc ::GX::scientificDatasetFilterControls {parent id arrayName prefix {reset 0} {manualFamily {}} {semanticOnly 0} {preparedDimensions @discover}} {
    upvar #0 $arrayName state
    if {$preparedDimensions eq "@discover"} {set dims [scientificDatasetFilterDimensions $id 100000 1024 $manualFamily $semanticOnly]} else {set dims $preparedDimensions}
    set saved [datasetPreviewConfigurationRead $id]
    set state($prefix,dataset) $id
    set priorTypes [expr {[info exists state($prefix,filterTypes)]?$state($prefix,filterTypes):{}}]
    if {![info exists state($prefix,filters)] || $reset} {
        set saved [datasetPreviewConfigurationRead $id]
        if {[dict exists $saved selections] && [dict exists $saved ordering]} {
            set state($prefix,filters) [dict get $saved selections]
            set state($prefix,ordering) [dict get $saved ordering]
            set priorTypes [datasetPublicationV2DictDefault $saved types {}]
        } else {
            set groups {}
            foreach d $dims {if {[dict get $d type] in {family curve calibration trace replicate}} {lappend groups [dict get $d variable_id]}}
            set state($prefix,filters) [dict create @grouping $groups @predicates {} @single_series 0]
            set state($prefix,ordering) [dict get [_datasetPreviewConfiguredOptions $id] ordering]
        }
    }
    set state($prefix,separate) 1
    set ids [lmap d $dims {dict get $d variable_id}]
    set valid {};set types {}
    foreach d $dims {dict set types [dict get $d variable_id] [dict get $d dtype]}
    dict for {vid values} $state($prefix,filters) {
        if {[string match @* $vid] || $vid ni $ids} continue
        set dtype [dict get $types $vid]
        if {[dict exists $priorTypes $vid] && [dict get $priorTypes $vid] ne $dtype} continue
        if {![catch {graphSeriesNormalizeFilters $id [list [dict create filter_variable_id $vid predicate in_set values $values]]}]} {
            foreach d $dims {if {[dict get $d variable_id] eq $vid} break}
            if {[dict get $d complete]} {
                set available {};set kept {}
                foreach value [dict get $d values] {
                    if {$dtype ne "string"} {set value [graphSeriesCanonicalMember $dtype $value]}
                    dict set available $value 1
                }
                foreach value $values {
                    set canonical $value
                    if {$dtype ne "string"} {set canonical [graphSeriesCanonicalMember $dtype $value]}
                    if {[dict exists $available $canonical]} {lappend kept $value}
                }
                set values $kept
            }
            if {[llength $values]} {dict set valid $vid $values}
        }
    }
    set predicates {}
    foreach filter [datasetPublicationV2DictDefault $state($prefix,filters) @predicates {}] {
        set vid [dict get $filter filter_variable_id]
        if {$vid ni $ids || [dict get $filter dtype] ne [dict get $types $vid]} continue
        if {![catch {set normalized [graphSeriesNormalizeFilters $id [list $filter]]}]} {lappend predicates {*}$normalized}
    }
    dict set valid @predicates $predicates
    dict set valid @grouping [lmap vid [datasetPublicationV2DictDefault $state($prefix,filters) @grouping {}] {if {$vid ni $ids} continue;set vid}]
    dict set valid @single_series [datasetPublicationV2DictDefault $state($prefix,filters) @single_series 0]
    set state($prefix,filters) $valid
    set state($prefix,filterTypes) $types
    if {$state($prefix,ordering) ni $ids} {set state($prefix,ordering) {}}
    set state($prefix,dimensions) $dims
    if {$preparedDimensions eq "@discover" && [dict exists $saved selections] && [dict exists $saved ordering] && [datasetPublicationV2DictDefault $saved schema_identity {}] ne [_datasetScientificProfileIdentity $id]} {scientificDatasetFilterPersist $arrayName $prefix}
    foreach child [winfo children $parent] {if {[winfo toplevel $child] ne $child} {destroy $child}}
    ttk::button $parent.configure -text {Filters / grouping…} -width 0 -command [list ::GX::scientificDatasetFilterConfigure $parent $arrayName $prefix]
    set i 0
    foreach d $dims {
        if {[dict get $d type] ni {family curve calibration}} continue
        set vid [dict get $d variable_id]
        set title [dict get {family Family curve Curve calibration Calibration} [dict get $d type]]
        ttk::frame $parent.f$i
        ttk::label $parent.f$i.label -text "$title: [dict get $d label]" -wraplength 180
        ttk::button $parent.f$i.choose -text {All values…} -width 0 -command [list ::GX::scientificDatasetFilterDialog $parent $arrayName $prefix $vid]
        pack $parent.f$i.label $parent.f$i.choose -side left -padx 2
        incr i
    }
    set state($prefix,filterParent) $parent
    scientificDatasetFilterLabels $arrayName $prefix
    # Reuse CORE's responsive control layout: one row when it fits, wrapping
    # whole selectors at larger fonts/narrow widths. Stable widget paths and
    # callbacks are retained; complete IDs/units remain in Configure.
    bind $parent <Configure> [list ::GX::_scientificDatasetFilterBarLayout $parent %w]
    _scientificDatasetFilterBarLayout $parent [winfo width $parent]
}
proc ::GX::_scientificDatasetFilterBarLayout {parent width} {
    if {![winfo exists $parent]} return
    set children [list $parent.configure]
    foreach child [winfo children $parent] {
        if {[regexp {\.f[0-9]+$} $child]} {lappend children $child}
    }
    uiFieldControlsLayout $parent $width $children
}
proc ::GX::scientificDatasetFilterLabels {arrayName prefix} {
    upvar #0 $arrayName state
    set i 0
    foreach d $state($prefix,dimensions) {
        if {[dict get $d type] ni {family curve calibration}} continue
        set values [datasetPublicationV2DictDefault $state($prefix,filters) [dict get $d variable_id] {}]
        set text [expr {[llength $values]?"[llength $values] selected…":"All values…"}]
        $state($prefix,filterParent).f$i.choose configure -text $text
        incr i
    }
}
proc ::GX::scientificDatasetFilterConfigure {parent arrayName prefix} {
    upvar #0 $arrayName state
    set w $parent.configureDialog;catch {destroy $w};toplevel $w;wm title $w {Dataset filters and independent series grouping};wm transient $w [winfo toplevel $parent]
    set state($prefix,draftIdentity) [list [interactiveDocumentSessionToken] $state($prefix,dataset) [_datasetScientificProfileIdentity $state($prefix,dataset)]]
    set state($prefix,draftPredicates) [datasetPublicationV2DictDefault $state($prefix,filters) @predicates {}]
    set state($prefix,draftSingle) [datasetPublicationV2DictDefault $state($prefix,filters) @single_series 0]
    ttk::label $w.help -text {Predicates choose which source rows are included; all predicates must match (AND). Grouping then splits those rows into independent 2D curves. Grouping and row order do not change 3D XYZ, which currently requires no row predicates.} -wraplength 680
    pack $w.help -fill x -padx 8 -pady 8
    ttk::frame $w.add;pack $w.add -fill x
    set labels [lmap d $state($prefix,dimensions) {format {%s — %s [%s]} [dict get $d label] [dict get $d variable_id] [dict get $d dtype]}]
    ttk::combobox $w.add.variable -values $labels -state readonly -width 35
    ttk::combobox $w.add.predicate -state readonly -width 20
    ttk::entry $w.add.value -width 24
    ttk::entry $w.add.upper -width 14
    ttk::button $w.add.go -text {Add predicate} -command [list ::GX::scientificDatasetFilterAdd $w $arrayName $prefix]
    foreach widget {variable predicate value upper go} {pack $w.add.$widget -side left -padx 3}
    bind $w.add.variable <<ComboboxSelected>> [list ::GX::scientificDatasetFilterPredicates $w $arrayName $prefix]
    bind $w.add.predicate <<ComboboxSelected>> [list ::GX::scientificDatasetFilterInputHelp $w $arrayName $prefix]
    ttk::label $w.syntax -text {} -wraplength 680 -justify left
    pack $w.syntax -fill x -padx 8
    listbox $w.predicates -height 5 -width 95 -exportselection 0
    pack $w.predicates -fill both -expand 1 -padx 8 -pady 6
    foreach filter $state($prefix,draftPredicates) {$w.predicates insert end $filter}
    ttk::button $w.remove -text {Remove selected predicate} -command [list ::GX::scientificDatasetFilterRemove $w $arrayName $prefix]
    pack $w.remove -anchor w -padx 8
    ttk::button $w.clear -text {Clear predicates in this draft} -command [list ::GX::scientificDatasetFilterClearDraft $w $arrayName $prefix]
    pack $w.clear -anchor w -padx 8 -pady 3
    ttk::label $w.groupLabel -text {Separate series by (Ctrl/Shift selects several variables):}
    pack $w.groupLabel -anchor w -padx 8 -pady 6
    listbox $w.groups -selectmode extended -exportselection 0 -height 6 -width 75
    pack $w.groups -fill both -expand 1 -padx 8
    set i 0
    foreach d $state($prefix,dimensions) {
        $w.groups insert end [lindex $labels $i]
        if {[dict get $d variable_id] in [datasetPublicationV2DictDefault $state($prefix,filters) @grouping {}]} {$w.groups selection set $i}
        incr i
    }
    ttk::checkbutton $w.single -text {I confirm that ungrouped rows represent one continuous scientific series} -variable ${arrayName}($prefix,draftSingle)
    pack $w.single -anchor w -padx 8 -pady 6
    ttk::label $w.groupHelp -text {Select grouping variables to keep different traces or experiments separate. With none selected, numeric-only rows form one curve; ambiguous text identities require your explicit single-series confirmation. Never confirm this merely to join independent experiments.} -wraplength 680 -justify left
    pack $w.groupHelp -fill x -padx 8
    ttk::frame $w.order;pack $w.order -fill x -padx 8
    ttk::label $w.order.label -text {Within-series order:}
    ttk::combobox $w.order.variable -values [linsert $labels 0 {Source row order}] -state readonly -width 48
    set idx [lsearch -exact [lmap d $state($prefix,dimensions) {dict get $d variable_id}] $state($prefix,ordering)]
    $w.order.variable current [expr {$idx+1}]
    pack $w.order.label $w.order.variable -side left -padx 3
    ttk::label $w.orderHelp -text {Source row order keeps acquisition order. Selecting a variable sorts points within each 2D series; this can change which points are joined, not the source values. Apply saves this configuration; closing the dialog cancels its draft.} -wraplength 680 -justify left
    pack $w.orderHelp -fill x -padx 8 -pady 4
    ttk::label $w.error -text {} -foreground #a02020 -wraplength 680;pack $w.error -fill x -padx 8
    ttk::button $w.apply -text {Apply configuration} -command [list ::GX::scientificDatasetFilterConfigureApply $w $arrayName $prefix]
    pack $w.apply -anchor e -padx 8 -pady 8
    ttk::button $w.manual -text {Help: filters, grouping and order} -command [list ::GX::documentationBrowserOpenApi GRAPH_SERIES_API_v1]
    pack $w.manual -anchor w -padx 8 -pady 4
    bind $w <F1> {::GX::documentationBrowserOpenApi GRAPH_SERIES_API_v1;break}
    # Existing Preview controls are ancestors of this toplevel. Keep its nested
    # form frames above their background after the shared appearance pass.
    raise $w.add;raise $w.order
    if {[llength $labels]} {$w.add.variable current 0;scientificDatasetFilterPredicates $w $arrayName $prefix} else {$w.add.go state disabled;$w.syntax configure -text {No enabled source Variable is available for a predicate.}}
}
proc ::GX::scientificDatasetFilterPredicates {w arrayName prefix} {
    upvar #0 $arrayName state
    set d [lindex $state($prefix,dimensions) [$w.add.variable current]]
    set predicates {exact_equal not_equal in_set}
    if {[dict get $d dtype] ne "string"} {lappend predicates less_than less_equal greater_than greater_equal between_inclusive is_finite is_nonfinite}
    $w.add.predicate configure -values $predicates;$w.add.predicate current 0
    scientificDatasetFilterInputHelp $w $arrayName $prefix
}
proc ::GX::scientificDatasetFilterInputHelp {w arrayName prefix} {
    upvar #0 $arrayName state
    set d [lindex $state($prefix,dimensions) [$w.add.variable current]]
    if {$d eq {}} {$w.syntax configure -text {No enabled source Variable is available.};return}
    set predicate [$w.add.predicate get];set unit [dict get $d unit]
    set context "[dict get $d variable_id], [dict get $d dtype][expr {$unit eq {}?{}:", source unit $unit"}]"
    switch $predicate {
        between_inclusive {set help {First field: lower bound. Last field: upper bound. Both are included; enter finite source-unit numbers with lower <= upper.}}
        in_set {set help {First field: one or more exact source values as a Tcl list, separated by spaces; brace text containing spaces. Last field is unused.}}
        is_finite - is_nonfinite {set help {No value or bound is needed for this predicate.}}
        default {set help {First field: one exact source value (not its rounded display label). Numeric values must be finite; use a decimal or scientific notation for float64 and exact decimal integers for integer identities. Last field is unused.}}
    }
    $w.syntax configure -text "$context\n$help"
    $w.add.value configure -state [expr {$predicate in {is_finite is_nonfinite}?{disabled}:{normal}}]
    $w.add.upper configure -state [expr {$predicate eq {between_inclusive}?{normal}:{disabled}}]
}
proc ::GX::scientificDatasetFilterClearDraft {w arrayName prefix} {
    upvar #0 $arrayName state
    if {[catch {scientificDatasetFilterDraftRequire $arrayName $prefix} reason]} {$w.error configure -text $reason;return}
    set state($prefix,draftPredicates) {}; $w.predicates delete 0 end
    $w.error configure -text {}
    $w.syntax configure -text {Draft predicates cleared. Apply to save; close to cancel. Existing family value selections are separate: use Select values / All rows in the parent controls to clear them.}
}
proc ::GX::scientificDatasetFilterAdd {w arrayName prefix} {
    upvar #0 $arrayName state
    if {[catch {
        scientificDatasetFilterDraftRequire $arrayName $prefix
        set d [lindex $state($prefix,dimensions) [$w.add.variable current]]
        if {$d eq {}} {error {Select an enabled source Variable before adding a predicate.}}
        set predicate [$w.add.predicate get]
        if {$predicate eq {between_inclusive}} {
            if {[string trim [$w.add.value get]] eq {}} {error {Enter the inclusive lower bound in the first value field, using the Variable's source unit.}}
            if {[string trim [$w.add.upper get]] eq {}} {error {Enter the inclusive upper bound in the last field, using the Variable's source unit.}}
        } elseif {$predicate eq {in_set} && [string trim [$w.add.value get]] eq {}} {
            error {Enter at least one exact source value in the first field; separate membership values with spaces.}
        } elseif {$predicate ni {is_finite is_nonfinite in_set} && [dict get $d dtype] ne {string} && [string trim [$w.add.value get]] eq {}} {
            error "Enter a finite [dict get $d dtype] source value for $predicate in the first value field. The last field is only for an inclusive upper bound."
        }
        set filter [dict create filter_variable_id [dict get $d variable_id] predicate $predicate]
        switch $predicate {
            in_set {dict set filter values [$w.add.value get]}
            between_inclusive {dict set filter lower [$w.add.value get];dict set filter upper [$w.add.upper get]}
            is_finite - is_nonfinite {}
            default {dict set filter value [$w.add.value get]}
        }
        set filter [lindex [graphSeriesNormalizeFilters $state($prefix,dataset) [list $filter]] 0]
        lappend state($prefix,draftPredicates) $filter;$w.predicates insert end $filter
    } reason]} {$w.error configure -text $reason} else {$w.error configure -text {}}
}
proc ::GX::scientificDatasetFilterRemove {w arrayName prefix} {
    upvar #0 $arrayName state
    set i [lindex [$w.predicates curselection] 0]
    if {$i eq {}} return
    set state($prefix,draftPredicates) [lreplace $state($prefix,draftPredicates) $i $i];$w.predicates delete $i
}
proc ::GX::scientificDatasetFilterConfigureApply {w arrayName prefix} {
    upvar #0 $arrayName state
    if {[catch {scientificDatasetFilterDraftRequire $arrayName $prefix} reason]} {$w.error configure -text $reason;return}
    set groups [lmap i [$w.groups curselection] {dict get [lindex $state($prefix,dimensions) $i] variable_id}]
    dict set state($prefix,filters) @grouping $groups
    dict set state($prefix,filters) @predicates $state($prefix,draftPredicates)
    dict set state($prefix,filters) @single_series $state($prefix,draftSingle)
    set i [expr {[$w.order.variable current]-1}]
    set state($prefix,ordering) [expr {$i<0?{}:[dict get [lindex $state($prefix,dimensions) $i] variable_id]}]
    scientificDatasetFilterPersist $arrayName $prefix
    destroy $w
}
proc ::GX::scientificDatasetFilterDraftRequire {arrayName prefix} {
    upvar #0 $arrayName state
    set now [list [interactiveDocumentSessionToken] $state($prefix,dataset) [_datasetScientificProfileIdentity $state($prefix,dataset)]]
    if {$now ne $state($prefix,draftIdentity)} {error {Dataset, schema or Session changed. Reopen filter configuration before applying.}}
}
proc ::GX::scientificDatasetFilterSelectionPredicates {dimensions selections} {
    # Row selection is independent of the 2D curve partition/order contract.
    # Keep explicit, hidden and legacy membership predicates in one owner.
    set filters [concat [datasetPublicationV2DictDefault $selections @predicates {}] [datasetPublicationV2DictDefault $selections @hidden_filters {}]]
    foreach d $dimensions {
        set vid [dict get $d variable_id];set values [datasetPublicationV2DictDefault $selections $vid {}]
        if {[llength $values]} {lappend filters [dict create filter_variable_id $vid predicate in_set values $values]}
    }
    return $filters
}
proc ::GX::_scientificDatasetFilterPlan {dimensions selections separate} {
    set filters [scientificDatasetFilterSelectionPredicates $dimensions $selections]
    set id [expr {[llength $dimensions]?[dict get [lindex $dimensions 0] dataset_id]:{}}]
    set groups [datasetPublicationV2DictDefault $selections @grouping {}]
    if {$id ne {} && ![catch {set manifest [datasetPreviewCurveManifest $id]}] && $manifest ne {}} {
        foreach role [dict get $manifest grouping_roles] {
            set vid [dict get $manifest columns $role]
            if {$vid ni $groups} {lappend groups $vid}
        }
    }
    if {![dict exists $selections @grouping] && $separate} {foreach d $dimensions {if {[dict get $d type] eq "family"} {lappend groups [dict get $d variable_id]}}}
    if {$groups eq {}} {
        set uncertain 0
        foreach d $dimensions {if {[dict get $d dtype] eq "string"} {set uncertain 1}}
        if {$uncertain && ![datasetPublicationV2DictDefault $selections @single_series 0]} {
            return -code error -errorcode {GXTXT SCIENTIFIC_DATASET CURVE_MEMBERSHIP_AMBIGUOUS} {Curve membership is ambiguous. Configure independent grouping variables or explicitly confirm a single scientific series.}
        }
    }
    return [dict create dataset_id $id filters $filters group_variable_ids $groups]
}
proc ::GX::scientificDatasetFilterRequests {dimensions selections separate} {
    set plan [_scientificDatasetFilterPlan $dimensions $selections $separate]
    set id [dict get $plan dataset_id];set filters [dict get $plan filters];set groups [dict get $plan group_variable_ids]
    if {$groups eq {}} {return [list $filters]}
    set filters [graphSeriesNormalizeFilters $id $filters]
    set ids $groups
    foreach f $filters {set vid [dict get $f filter_variable_id];if {$vid ni $ids} {lappend ids $vid}}
    set stream [tableStreamOpenDataset $::GX::currentSession $id $ids 2048 {numeric_transport values}]
    set combinations {}
    try {
        set byId [_datasetSchemaV3VariableIndex [datasetVariableSchemaV3 $id]]
        # Keep grouping types fixed for this stream instead of projecting the
        # complete schema again at each accepted row.
        set types [lmap vid $groups {dict get $byId $vid dtype}]
        while 1 {
            set chunk [tableStreamNext $stream];set values [dict get $chunk values]
            for {set row 0} {$row<[dict get $chunk row_count]} {incr row} {
                set accepted 1
                foreach f $filters {if {![::GX::GraphSelectionAPIv1::_matchesFilter [lindex [dict get $values [dict get $f filter_variable_id]] $row] $f]} {set accepted 0;break}}
                if {!$accepted} continue
                set key {};set valid 1
                foreach vid $groups dtype $types {
                    set value [lindex [dict get $values $vid] $row]
                    if {$dtype ne "string" && [catch {set value [graphSeriesCanonicalMember $dtype $value]}]} {set valid 0;break}
                    lappend key $value
                }
                if {!$valid} {error {Grouping contains missing/nonfinite identities. Filter them explicitly before connecting points.}}
                dict set combinations $key 1
                if {[dict size $combinations]>64} {error {More than 64 visible series; narrow the filters or choose other grouping variables.}}
            }
            if {[dict get $chunk eof]} break
        }
    } finally {tableStreamClose $stream}
    set requests {}
    foreach key [dict keys $combinations] {
        set request $filters
        foreach vid $groups value $key {lappend request [dict create filter_variable_id $vid predicate exact_equal value $value]}
        lappend requests $request
    }
    if {$requests eq {}} {error {No rows match the selected filters}}
    return $requests
}
proc ::GX::scientificDatasetFilterMode {dimensions selections separate} {
    set groups [datasetPublicationV2DictDefault $selections @grouping {}]
    if {[llength $dimensions]} {
        set id [dict get [lindex $dimensions 0] dataset_id]
        if {![catch {set manifest [datasetPreviewCurveManifest $id]}] && $manifest ne {}} {
            foreach role [dict get $manifest grouping_roles] {set vid [dict get $manifest columns $role];if {$vid ni $groups} {lappend groups $vid}}
        }
    }
    set summary "[llength [datasetPublicationV2DictDefault $selections @predicates {}]] configured predicates"
    if {$groups ne {}} {return "$summary; separate series by $groups"}
    if {[datasetPublicationV2DictDefault $selections @single_series 0]} {
        return "$summary; separate series by explicit single series"
    }
    return "$summary; curve grouping not configured"
}
