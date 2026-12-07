# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::DatasetValidation {
    variable panel .top.nb.channels.views.validation
    variable active {}
    variable draft {}
    variable form
    variable fields {
        rank {Rank} shape {Shape} dimension_ids {Dimension IDs}
        coordinate_variable_ids {Coordinate IDs} component_ids {Component IDs}
        dtype {Data type} coordinate_role {Coordinate role} axis_kind {Axis kind}
        axis_origin {Axis origin} axis_step {Axis step} axis_count {Axis count}
        group_id {Group ID}
    }
}

proc ::GX::DatasetValidation::build {notebook} {
    variable panel
    variable fields
    ttk::frame $panel -padding 8
    $notebook add $panel -text Validation

    ttk::label $panel.source -anchor w -wraplength 580
    ttk::frame $panel.actions
    foreach {key label command} {
        validate {Validate Schema} validate
        payload {Verify Payload} verifyPayload
        edit {Edit Variable Schema} openEditor
    } {
        ttk::button $panel.actions.$key -text $label -command [namespace code $command]
        pack $panel.actions.$key -side left -padx {0 6}
    }
    ttk::frame $panel.report
    text $panel.report.text -height 7 -width 36 -wrap word -state disabled \
        -yscrollcommand [list $panel.report.scroll set]
    ttk::scrollbar $panel.report.scroll -orient vertical -command [list $panel.report.text yview]
    pack $panel.report.scroll -side right -fill y
    pack $panel.report.text -fill both -expand 1
    pack $panel.source $panel.actions -fill x -pady {0 5}

    set editor $panel.editor
    ttk::labelframe $editor -text {Variable Schema} -padding 6
    ttk::label $editor.caption -text Variable
    ttk::combobox $editor.variable -state readonly -width 28
    grid $editor.caption -row 0 -column 0 -sticky w -padx 3
    grid $editor.variable -row 0 -column 1 -columnspan 3 -sticky ew -padx 3
    bind $editor.variable <<ComboboxSelected>> [namespace code showVariable]
    ttk::label $editor.hint -text {Use semicolons between IDs or dimensions. Hover over the field labels for guidance.} \
        -anchor w -wraplength 450
    grid $editor.hint -row 1 -column 0 -columnspan 4 -sticky ew -padx 3 -pady 3
    set n 0
    foreach {field label} $fields {
        set row [expr {2 + $n/2}]
        set col [expr {2*($n%2)}]
        incr n
        ttk::label $editor.l$field -text $label
        # The field-specific widgets share the same staged value.
        set target [namespace current]::form($field)
        switch $field {
            coordinate_role - axis_kind {
                set options [dict get {coordinate_role {data coordinate auxiliary} axis_kind {explicit uniform none}} $field]
                ttk::combobox $editor.$field -state readonly -values $options -textvariable $target -width 13
            }
            coordinate_variable_ids - component_ids {
                ttk::combobox $editor.$field -textvariable $target -width 13
            }
            default {ttk::entry $editor.$field -textvariable $target -width 13}
        }
        grid $editor.l$field -row $row -column $col -sticky w -padx 3 -pady 2
        grid $editor.$field -row $row -column [expr {$col+1}] -sticky ew -padx 3 -pady 2
    }
    foreach {field hint} {
        rank {Number of dimensions. A scalar has rank 0.}
        shape {Size of each dimension in the stored data.}
        dimension_ids {Dimension IDs in storage order, with one ID for each rank.}
        coordinate_variable_ids {Stable IDs of variables that supply coordinates, for example v0001.}
        component_ids {Stable IDs of variables referenced as components.}
        axis_step {Spacing between points on a uniform axis.}
    } {
        bind $editor.l$field <Enter> [list ::GX::native2DViewportTooltipShow %W $hint]
        bind $editor.l$field <Leave> {catch {destroy .gxViewportTip}}
    }
    grid columnconfigure $editor {1 3} -weight 1
    ttk::frame $editor.commands
    foreach {key label command} {
        suggest {Use Suggested IDs} suggest
        save {Apply Fixes} save
        cancel Cancel {::GX::datasetPageEditorEnd validation}
    } {
        ttk::button $editor.commands.$key -text $label -command [namespace code $command]
        pack $editor.commands.$key -side left -padx {0 6}
    }
    grid $editor.commands -row [expr {2+($n+1)/2}] -column 0 -columnspan 4 -sticky w -padx 3 -pady {6 0}
    pack $panel.report -side top -fill both -expand 1
    selectionChanged none {}
}

proc ::GX::DatasetValidation::report {message} {
    variable panel
    set w $panel.report.text
    $w configure -state normal
    $w replace 1.0 end $message
    $w configure -state disabled
}

proc ::GX::DatasetValidation::selectionChanged {mode id} {
    variable panel
    variable active
    variable draft
    if {![winfo exists $panel]} return
    if {$mode ne {imported} || [::GX::datasetField $id id {}] eq {}} {set id {}}
    set token [expr {$id eq {} ? {} : [::GX::interactiveDocumentSessionToken]}]
    set selection [list $token $id]
    set changed [expr {$selection ne $active}]
    if {$changed && $draft ne {}} {closeEditor}
    set active $selection
    $panel.source configure -text [expr {$id eq {} ? {Activate a Dataset to validate its schema.} : "Dataset $id"}]
    set state [expr {$id eq {} ? {disabled} : {normal}}]
    foreach button {validate payload} {$panel.actions.$button configure -state $state}
    set canEdit [expr {$id ne {} && [editable $id] && $draft eq {}}]
    $panel.actions.edit configure -state [expr {$canEdit ? {normal} : {disabled}}]
    if {$changed} {
        if {$id eq {}} {
            report {}
        } elseif {[::GX::datasetField $id dataset_user_lock {}] ne {}} {
            report {This Dataset is locked. Unlock it in the Dataset Browser to edit its schema.}
        } else {
            report {Validate the declared variable schema or verify the stored payload.}
        }
    }
}

proc ::GX::DatasetValidation::editable {id} {
    set count [::GX::datasetField $id var_count 0]
    expr {[string is integer -strict $count] && $count > 0 &&
        [::GX::datasetField $id dataset_user_lock {}] eq {} &&
        [::GX::datasetField $id storage_provider {}] ne {remote} &&
        [::GX::datasetField $id representation_kind {}] ne {complete_object}}
}

proc ::GX::DatasetValidation::current {} {
    variable active
    lassign [::GX::datasetInspectionParseChoice $::GX::variableDatasetChoice] mode id
    if {$mode ne {imported} || $active ne [list [::GX::interactiveDocumentSessionToken] $id]} {
        error {The active Dataset changed. Select it again.}
    }
    return $id
}

proc ::GX::DatasetValidation::readRows {session id {forEdit 0}} {
    set rows [::GX::_datasetSchemaV3ReviewRows $session $id]
    set state [dict create rows $rows version [::GX::datasetField $id variable_schema_api_version {}]]
    if {$forEdit} {dict set state revision [::GX::datasetRevisionToken $id $session]}
    return $state
}

proc ::GX::DatasetValidation::validationText {id rows version changes} {
    if {![llength $rows]} {return {This Dataset declares no variable schema. Verify Payload checks its stored object.}}
    if {$version ne {3} && ![dict size $changes]} {
        return "Variable Schema $version is readable through the legacy schema adapter. Verify Payload checks the stored data."
    }
    set issues [::GX::_datasetSchemaV3Review $id $rows $changes]
    if {![llength $issues]} {
        if {[dict size $changes]} {return {The draft passes schema validation. Apply Fixes to save it.}}
        return "Variable Schema v3 is valid for [llength $rows] variable(s)."
    }
    set lines [lmap issue $issues {lassign $issue vid reason;format {%s — %s} $vid $reason}]
    return "Variable schema needs correction:\n[join $lines \n]"
}

proc ::GX::DatasetValidation::validate {} {
    variable draft
    if {[catch {
        set id [current]
        if {$draft eq {}} {
            set state [::GX::datasetAuthorityTransaction $::GX::currentSession \
                ::GX::DatasetValidation::readRows $::GX::currentSession $id]
            set changes {}
        } else {
            rememberVariable
            set state $draft
            set changes [dict get $draft changes]
        }
        set message [validationText $id [dict get $state rows] [dict get $state version] $changes]
    } error]} {set message "Schema validation failed — $error"}
    report $message
}

proc ::GX::DatasetValidation::verifyPayload {} {
    if {[catch {
        set id [current]
        set session $::GX::currentSession
        if {[::GX::datasetField $id dataset_user_lock {}] ne {}} {
            ::GX::datasetLockVerify $session $id
            set message {Locked Dataset integrity verified.}
        } else {
            set receipt [::GX::sessionInspectionDatasetPayload $id $session]
            if {[dict exists $receipt remote_source]} {
                set message {Remote Dataset identity verified.}
            } else {
                set message {Canonical payload SHA-256 verified.}
            }
            set format [string tolower [dict get $receipt format]]
            if {$format in {csv hdf5 h5} && [::GX::datasetField $id var_count 0] > 0} {
                if {[catch {checkStorage $session $id $format} checked]} {
                    append message "\nGX-TXT could not read the data with the current schema — $checked"
                } else {
                    append message "\n$checked"
                }
            }
        }
    } reason]} {set message "Payload verification failed — $reason"}
    report $message
}

proc ::GX::DatasetValidation::checkStorage {session id format} {
    set handle [::GX::datasetAccessOpen $session $id]
    try {
        set metadata [::GX::datasetAccessMetadata $handle]
        foreach variable [dict get $metadata variables] {
            if {![dict get $variable enabled]} continue
            set vid [dict get $variable variable_id]
            set shape [::GX::datasetSchemaV3SplitIds [dict get $variable shape]]
            if {$format eq {csv} && [dict get $metadata row_count] != 0} {
                ::GX::datasetAccessReadRange $handle [list $vid] 0 1
                return {GX-TXT read a sample from the canonical CSV.}
            }
            if {$format ne {csv} && [llength $shape] && 0 ni $shape} {
                set rank [llength $shape]
                ::GX::datasetAccessReadHyperslab $handle $vid [lrepeat $rank 0] [lrepeat $rank 1]
                return {GX-TXT read a sample from the canonical HDF5 Dataset.}
            }
        }
        return {GX-TXT opened the declared storage format.}
    } finally {::GX::datasetAccessClose $handle}
}

proc ::GX::DatasetValidation::openEditor {} {
    variable panel
    variable draft
    if {[catch {
        set id [current]
        if {![editable $id]} {error {Activate an editable, unlocked Dataset with variables.}}
        set state [::GX::datasetAuthorityTransaction $::GX::currentSession \
            ::GX::DatasetValidation::readRows $::GX::currentSession $id 1]
        set rows [dict get $state rows]
        set candidates [::GX::_datasetSchemaV3VariableIndex $rows]
        if {![dict size $candidates] || [dict size $candidates] != [llength $rows]} {
            error {A unique variable ID is required for every row. Use the original importer or producer to restore these identities.}
        }
        ::GX::datasetPageEditorBegin validation $id
        set draft [dict merge $state [dict create changes {} variable {} candidates $candidates]]
        set ids [dict keys $candidates]
        set editor $panel.editor
        $editor.variable configure -values [lmap vid $ids {
            format {%s — %s} $vid [dict get $candidates $vid canonical]
        }]
        foreach field {coordinate_variable_ids component_ids} {$editor.$field configure -values $ids}
        set issues [::GX::_datasetSchemaV3Review $id $rows]
        set first [expr {[llength $issues] ? [lindex $issues 0 0] : [lindex $ids 0]}]
        $editor.variable current [lsearch -exact $ids $first]
        showVariable
        $panel.actions.edit configure -state disabled
        pack $editor -before $panel.report -fill x -pady {0 6}
        validate
    } reason]} {report $reason}
}

proc ::GX::DatasetValidation::rememberVariable {} {
    variable draft
    variable form
    variable fields
    set vid [dict get $draft variable]
    if {$vid eq {}} return
    dict unset draft changes $vid
    foreach {field label} $fields {
        if {$form($field) ne [dict get $draft candidates $vid $field]} {
            dict set draft changes $vid $field $form($field)
        }
    }
}

proc ::GX::DatasetValidation::showVariable {} {
    variable panel
    variable draft
    variable form
    variable fields
    rememberVariable
    set index [$panel.editor.variable current]
    if {$index < 0} return
    set vid [lindex [dict keys [dict get $draft candidates]] $index]
    dict set draft variable $vid
    set values [dict get $draft candidates $vid]
    if {[dict exists $draft changes $vid]} {set values [dict merge $values [dict get $draft changes $vid]]}
    foreach {field label} $fields {set form($field) [dict get $values $field]}
}

proc ::GX::DatasetValidation::suggest {} {
    variable draft
    variable form
    rememberVariable
    set vid [dict get $draft variable]
    set variable [dict get $draft candidates $vid]
    if {[dict exists $draft changes $vid]} {set variable [dict merge $variable [dict get $draft changes $vid]]}
    set suggestions [::GX::_datasetSchemaV3SuggestReferences [dict get $draft rows] $variable]
    if {![dict size $suggestions]} {
        report {No dangling reference in this variable matches a unique variable name. Select IDs manually.}
        return
    }
    dict for {field value} $suggestions {set form($field) $value}
    validate
}

proc ::GX::DatasetValidation::dirty {} {
    variable draft
    if {$draft eq {}} {return 0}
    rememberVariable
    return [expr {[dict size [dict get $draft changes]] > 0}]
}

proc ::GX::DatasetValidation::closeEditor {} {
    variable panel
    variable draft
    set draft {}
    if {[winfo exists $panel.editor]} {pack forget $panel.editor}
    if {[dict exists $::GX::datasetPageEditors validation]} {
        dict unset ::GX::datasetPageEditors validation
        dict unset ::GX::datasetPageEditorBaselines validation
    }
}

proc ::GX::DatasetValidation::commit {session id revision changes} {
    if {$session ne $::GX::currentSession || [::GX::datasetRevisionToken $id $session] ne $revision || ![editable $id]} {
        error {The Dataset changed after editing began. Copy your draft or cancel and reopen the editor.}
    }
    return [::GX::datasetVariableSchemaUpdateCombined $id $changes]
}

proc ::GX::DatasetValidation::save {} {
    variable draft
    if {![dirty]} {report {Edit a schema field before applying a fix.};return}
    if {[catch {
        set id [current]
        if {$id ne [::GX::datasetPageEditorRequire validation]} {error {The active Dataset changed.}}
        set changes [dict get $draft changes]
        set rows [dict get $draft rows]
        set issues [::GX::_datasetSchemaV3Review $id $rows $changes]
        if {![llength $issues]} {
            ::GX::datasetAuthorityTransaction $::GX::currentSession ::GX::DatasetValidation::commit \
                $::GX::currentSession $id [dict get $draft revision] $changes
        }
    } reason]} {
        report "Fixes were not saved — $reason"
        return
    }
    if {[llength $issues]} {
        report [validationText $id $rows [dict get $draft version] $changes]
        return
    }
    ::GX::datasetPageEditorEnd validation
    validate
}
