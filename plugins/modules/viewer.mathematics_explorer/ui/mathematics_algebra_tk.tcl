# SPDX-License-Identifier: GPL-3.0-or-later
# The Explorer presents the original Job results through the native formula Canvas.
namespace eval ::GX::MathematicsAlgebra {
    variable pages
    variable jobs
    variable serial 0
    variable layoutHelpers {}
    variable closing 0
}
source [file join [file dirname [info script]] mathematics_notebook_tk.tcl]

proc ::GX::MathematicsAlgebra::attach {w} {
    variable pages
    set p $w.pages.algebra
    ttk::frame $p -padding 6
    $w.pages add $p -text Algebra -underline 0 -sticky nsew
    ttk::labelframe $w.algebraInspector -text {Algebra inspector} -padding 6
    text $w.algebraInspector.details -state disabled -wrap word -height 7 -width 22 -takefocus 1
    ttk::scrollbar $w.algebraInspector.scroll -orient vertical -command [list $w.algebraInspector.details yview]
    $w.algebraInspector.details configure -yscrollcommand [list $w.algebraInspector.scroll set]
    $w.algebraInspector.details tag configure heading -font TkHeadingFont
    $w.algebraInspector.details tag configure label -font TkHeadingFont
    pack $w.algebraInspector.scroll -side right -fill y
    pack $w.algebraInspector.details -fill both -expand 1
    ::GX::FunctionViewer::setText $w.algebraInspector.details {Select a Function Dataset to inspect its scientific definition.}
    set pages($w) [dict create operands {} operations {} steps {} shown {} context {} pending {} layout {} layoutToken {} carriers {} history {} views {} generation 0 reviewDepth 0]
    ttk::frame $p.inputs
    foreach {slot label column} {left {Operand A} 0 right {Operand B} 2} {
        ttk::label $p.inputs.${slot}Label -text $label
        ttk::combobox $p.inputs.$slot -state readonly -width 16 -postcommand [list ::GX::MathematicsAlgebra::choices $w]
        grid $p.inputs.${slot}Label -row 0 -column $column -sticky w -padx 3
        grid $p.inputs.$slot -row 0 -column [expr {$column+1}] -sticky ew -padx 3
        grid columnconfigure $p.inputs [expr {$column+1}] -weight 1
        bind $p.inputs.$slot <<ComboboxSelected>> [list ::GX::MathematicsAlgebra::selectOperand $w $slot]
    }
    pack $p.inputs -fill x
    ttk::frame $p.command
    ttk::label $p.command.label -text Operation
    ttk::combobox $p.command.operation -width 17 -state disabled
    ttk::button $p.command.apply -text Apply -command [list ::GX::MathematicsAlgebra::apply $w]
    ttk::button $p.command.cancel -text Cancel -command [list ::GX::MathematicsAlgebra::cancel $w]
    pack $p.command.label $p.command.operation $p.command.apply $p.command.cancel -side left -padx 3
    ttk::frame $p.command.arguments
    foreach {slot label value} {factor Factor 1 offset Offset 0 symbol_id {Symbol ID} x new_symbol_id {New ID} u label Label u} {
        ttk::label $p.command.arguments.${slot}Label -text $label
        ttk::entry $p.command.arguments.$slot -width 9
        $p.command.arguments.$slot insert 0 $value
    }
    bind $p.command.operation <<ComboboxSelected>> [list ::GX::MathematicsAlgebra::operationArguments $w]
    pack $p.command -fill x -pady 5
    ttk::frame $p.output
    ttk::label $p.output.label -text {View formula}
    ttk::combobox $p.output.choice -width 25 -state disabled
    bind $p.output.choice <<ComboboxSelected>> [list ::GX::MathematicsAlgebra::showChoice $w]
    ttk::button $p.output.publish -text {Publish result…} -command [list ::GX::MathematicsAlgebra::publishDialog $w]
    ttk::button $p.output.samples -text {Evaluate samples…} -command [list ::GX::MathematicsAlgebra::sampleDialog $w]
    pack $p.output.publish $p.output.samples -side right -padx 3
    pack $p.output.label -side left -padx 3
    pack $p.output.choice -side left -fill x -expand 1 -padx 3
    pack $p.output -fill x
    ttk::frame $p.formula
    ::GX::MathematicalCanvas::create $p.formula.canvas
    pack $p.formula.canvas -expand 1 -fill both
    pack $p.formula -expand 1 -fill both -pady 5
    ttk::frame $p.history
    ttk::label $p.history.summary -anchor w
    pack $p.history.summary -fill x
    text $p.history.steps -height 3 -width 20 -wrap word -state disabled -takefocus 1
    ttk::scrollbar $p.history.scroll -orient vertical -command [list $p.history.steps yview]
    $p.history.steps configure -yscrollcommand [list $p.history.scroll set]
    pack $p.history -fill x
    ttk::label $p.status -text {Select a Function Dataset for each operand.} -anchor w -wraplength 460
    pack $p.status -fill x
    ttk::label $p.publicationStatus -anchor w -wraplength 460
    bind $p.formula.canvas <<MathematicalCanvasLayoutRequested>> [list ::GX::MathematicsAlgebra::layout $w]
    foreach event {<<MathematicalCanvasSelectionChanged>> <<MathematicalCanvasHidden>>} {
        bind $p.formula.canvas $event [list ::GX::MathematicsAlgebra::updatePublishButton $w]
    }
    bind $p <Destroy> [list ::GX::MathematicsAlgebra::destroyed $w %W]
    trace add variable ::GX::currentSession write [list ::GX::MathematicsAlgebra::sessionChanged $w]
    trace add variable ::GX::SessionWorkspace::leaveReviewDepth write [list ::GX::MathematicsAlgebra::reviewChanged $w]
    bind $w <Control-z> +[list ::GX::MathematicsAlgebra::historyKey $w %W -1]
    bind $w <Control-y> +[list ::GX::MathematicsAlgebra::historyKey $w %W 1]
    controls $w
}

proc ::GX::MathematicsAlgebra::context {w} {
    set session [::GX::sessionInspectionCurrentSession]
    file lstat $session info
    if {$info(type) ne {directory}} {error {The selected Session is unavailable.}}
    return [list $session $info(dev) $info(ino) $info(uid) [::GX::interactiveDocumentSessionToken] \
        [winfo id $w.pages.algebra] [::GX::scriptJobRoot]]
}

proc ::GX::MathematicsAlgebra::sessionChanged {w args} {
    variable pages
    if {![info exists pages($w)] || [dict get $pages($w) context] eq {}} return
    after idle [list ::GX::MathematicsAlgebra::checkSession $w]
}

proc ::GX::MathematicsAlgebra::checkSession {w} {
    variable pages
    if {![info exists pages($w)]} return
    set original [dict get $pages($w) context]
    if {$original eq {} || (![catch {context $w} now] && $original eq $now)} return
    cancel $w
    if {[winfo exists $w.samples]} {destroy $w.samples}
    detachPublication $w
    pack forget $w.pages.algebra.publicationStatus
    retireLayout $w
    dict incr pages($w) generation
    foreach key {context shown rendered steps operands operations carriers history views} {dict set pages($w) $key {}}
    dict unset pages($w) restore
    dict unset pages($w) restoreError
    set p $w.pages.algebra
    foreach slot {left right} {$p.inputs.$slot set {}}
    ::GX::MathematicalCanvas::clear $p.formula.canvas
    ::GX::FunctionViewer::setText $w.algebraInspector.details {Select a Function Dataset in the current Session.}
    controls $w
    $p.status configure -text {Select Function Datasets in the current Session.}
}

proc ::GX::MathematicsAlgebra::choices {w} {
    checkSession $w
    set ids {}
    if {[catch {
        set snapshot [::GX::datasetCatalogSnapshot [::GX::sessionInspectionCurrentSession]]
        foreach row [dict get $snapshot datasets] {
            if {[dict exists $row kind] && [dict get $row kind] eq {mathematical.function}} {lappend ids [dict get $row dataset_id]}
        }
    } reason]} {$w.pages.algebra.status configure -text $reason}
    foreach slot {left right} {$w.pages.algebra.inputs.$slot configure -values [lsort -dictionary $ids]}
}

proc ::GX::MathematicsAlgebra::controls {w} {
    variable pages
    set p $w.pages.algebra
    set busy [expr {[dict get $pages($w) pending] ne {} || [dict exists $pages($w) restore]}]
    foreach slot {left right} {$p.inputs.$slot configure -state [expr {$busy ? "disabled" : "readonly"}]}
    set ops {}
    if {[dict exists $pages($w) operands left] && [dict exists $pages($w) operands right]} {
        set a [dict get $pages($w) operands left]
        set b [dict get $pages($w) operands right]
        if {[dict get $a unit_context_sha256] eq [dict get $b unit_context_sha256]} {
            set aProvider [dict get $a provider_id];set bProvider [dict get $b provider_id]
            set fittedAfterMath [expr {$aProvider eq {function.accepted_polynomial_v1} && $bProvider eq {function.quantity_real_ast_v1}}]
            set mixed [expr {$fittedAfterMath ||
                             ($bProvider eq {function.accepted_polynomial_v1} && $aProvider eq {function.quantity_real_ast_v1})}]
            foreach op [dict get $a operations] {
                if {$op ni [dict get $b operations] || [dict get $op operands] ne {left right}} continue
                if {$mixed && [dict exists $op provider_id] && [dict get $op provider_id] eq {function.quantity_pointwise_sum_v1}} {
                    lappend ops $op
                } elseif {$fittedAfterMath && [dict exists $op provider_id] &&
                          [dict get $op provider_id] eq {function.quantity_nested_polynomial_v1} &&
                          [dict get $op operation_id] eq {gxtxt.quantity.compose-fitted-polynomial.v1}} {
                    lappend ops $op
                } elseif {$aProvider eq $bProvider && ![dict exists $op provider_id]} {
                    lappend ops $op
                }
            }
        }
    }
    if {[dict exists $pages($w) operands left]} {
        set a [dict get $pages($w) operands left]
        foreach op [dict get $a operations] {
            set fields [dict get $op operands]
            if {[dict get $a provider_id] eq {function.finite_sum_v1} && $fields in {{source factor} {source factor offset}}} {lappend ops $op}
            if {[dict get $a provider_id] eq {function.piecewise_real_v1} &&
                [dict get $op operation_id] eq {gxtxt.piecewise.scale.v1} && $fields eq {source factor}} {lappend ops $op}
            if {[dict get $a provider_id] ni {function.scalar_real_ast_v1 function.finite_sum_v1}} continue
            if {$fields eq {source symbol_id new_symbol_id label}} {lappend ops $op}
            if {$fields eq {source replacement symbol_id} && [dict exists $pages($w) operands right]} {
                set b [dict get $pages($w) operands right]
                if {[dict get $b provider_id] eq {function.scalar_real_ast_v1} &&
                    [dict get $a unit_context_sha256] eq [dict get $b unit_context_sha256]} {lappend ops $op}
            }
        }
    }
    set labels {}
    foreach op $ops {lappend labels [dict get $op label]}
    dict set pages($w) operations $ops
    set old [$p.command.operation current]
    $p.command.operation configure -values $labels -state [expr {!$busy && [llength $ops] ? "readonly" : "disabled"}]
    if {[llength $ops]} {
        $p.command.operation current [expr {$old>=0 && $old<[llength $ops] ? $old : 0}]
    } else {$p.command.operation set {}}
    $p.command.apply configure -state [expr {!$busy && [llength $ops] ? "normal" : "disabled"}]
    $p.command.cancel configure -state [expr {$busy ? "normal" : "disabled"}]
    operationArguments $w
    set options {};set sources {}
    foreach {slot label} {left A right B} {
        if {[dict exists $pages($w) operands $slot]} {
            set proof [dict get $pages($w) operands $slot]
            lappend options "Operand $label — [dict get $proof dataset_id]";lappend sources $proof
        }
    }
    set number 0
    foreach proof [activeResults $pages($w)] {
        lappend options "Result [incr number] — [dict get $proof operation operation_id]";lappend sources $proof
    }
    $p.output.choice configure -values $options -state [expr {!$busy && [llength $sources] ? "readonly" : "disabled"}]
    set i [lsearch -exact $sources [dict get $pages($w) shown]]
    if {$i>=0} {$p.output.choice current $i} else {$p.output.choice set {}}
    dict set pages($w) sources $sources
    historyControls $w
    historyStrip $w
    updatePublishButton $w
}

proc ::GX::MathematicsAlgebra::operationArguments {w} {
    variable pages
    set command $w.pages.algebra.command
    set panel $command.arguments
    pack forget $panel
    foreach field {factor offset symbol_id new_symbol_id label} {pack forget $panel.${field}Label $panel.$field}
    set selection [$command.operation current]
    if {$selection<0} return
    set op [lindex [dict get $pages($w) operations] $selection]
    set operands [dict get $op operands]
    if {$operands ni {{source factor} {source factor offset} {source symbol_id new_symbol_id label} {source replacement symbol_id}}} return
    set state [expr {[$command.operation cget -state] eq {disabled} ? {disabled} : {normal}}]
    pack $panel -side left -before $command.apply
    foreach field $operands {
        if {$field in {source replacement}} continue
        $panel.$field configure -state $state
        pack $panel.${field}Label $panel.$field -side left -padx 2
    }
}

proc ::GX::MathematicsAlgebra::publishable {w} {
    variable pages
    set p $w.pages.algebra
    if {![info exists pages($w)] || ![winfo exists $p] || ![winfo ismapped $p] ||
        [$w.pages select] ne $p || [dict get $pages($w) pending] ne {} ||
        [dict exists $pages($w) publication] || ![dict exists $pages($w) rendered]} {return 0}
    set selected [dict get $pages($w) shown]
    if {$selected eq {} || [dict exists $selected from_workspace] || $selected ne [dict get $pages($w) rendered] ||
        $selected ni [activeResults $pages($w)]} {return 0}
    set view [::GX::MathematicalCanvas::view $p.formula.canvas]
    if {![dict get $view active] || [dict get $view pending] ne {}} {return 0}
    set presentation [::GX::MathematicalCanvas::presentation $p.formula.canvas]
    return [expr {[dict get $presentation source_view_sha256] eq [dict get $selected source_view_sha256]}]
}

proc ::GX::MathematicsAlgebra::updatePublishButton {w} {
    variable pages
    set p $w.pages.algebra
    if {![winfo exists $p.output.publish]} return
    set publishable [publishable $w]
    $p.output.publish configure -state [expr {$publishable ? "normal" : "disabled"}]
    set available [sampleEligible $w]
    $p.output.samples configure -state [expr {$available ? "normal" : "disabled"}]
    if {[winfo exists $w.samples.run]} {
        set busy [expr {[dict get $pages($w) pending] ne {}}]
        $w.samples.run configure -state [expr {$available ? "normal" : "disabled"}]
        if {[winfo exists $w.samples.slope]} {
            set slopeAvailable [expr {$available && [dict get $pages($w) shown provider_id] eq {function.accepted_polynomial_v1}}]
            $w.samples.slope configure -state [expr {$slopeAvailable ? "normal" : "disabled"}]
            $w.samples.tangent configure -state [expr {$slopeAvailable ? "normal" : "disabled"}]
        }
        if {[winfo exists $w.samples.ordinary]} {
            set enabled [expr {$available && [ordinaryDerivativeAvailable [dict get $pages($w) shown]]}]
            $w.samples.ordinary configure -state [expr {$enabled ? "normal" : "disabled"}]
        }
        $w.samples.query configure -state [expr {$busy ? "disabled" : "normal"}]
        $w.samples.cancel configure -state [expr {$busy ? "normal" : "disabled"}]
    }
}

proc ::GX::MathematicsAlgebra::sampleEligible {w} {
    variable pages
    set page $w.pages.algebra
    if {![info exists pages($w)] || [$w.pages select] ne $page ||
        [dict get $pages($w) pending] ne {} || [dict exists $pages($w) restore] ||
        ![dict exists $pages($w) rendered]} {return 0}
    set proof [dict get $pages($w) shown]
    return [expr {[dict exists $proof sample_evaluation_available] && [dict get $proof sample_evaluation_available] &&
        [dict get $pages($w) rendered] eq $proof && [dict exists $proof notebook_inputs] &&
        [llength [dict get $proof notebook_inputs]] == 1 && ![dict exists $proof from_workspace] &&
        $proof in [dict values [dict get $pages($w) operands]]}]
}

proc ::GX::MathematicsAlgebra::ordinaryDerivativeAvailable {proof} {
    return [expr {[dict exists $proof ordinary_first_derivative_available] &&
        [dict get $proof provider_id] eq {function.piecewise_real_v1} &&
        [dict get $proof ordinary_first_derivative_available]}]
}

proc ::GX::MathematicsAlgebra::sampleDialog {w} {
    variable pages
    checkSession $w
    if {![sampleEligible $w]} return
    set d $w.samples
    if {[winfo exists $d]} {raise $d;focus $d.query;return}
    set proof [dict get $pages($w) shown]
    toplevel $d
    wm title $d {Evaluate Function samples}
    wm transient $d $w
    if {[dict get $proof provider_id] eq {function.quantity_pointwise_sum_v1}} {wm minsize $d 680 260}
    ttk::label $d.dataset -text "Dataset: [dict get $proof dataset_id]"
    ttk::label $d.label -text {Coordinates (separated by spaces or commas)}
    ttk::entry $d.query -width 40
    ttk::button $d.run -text Evaluate -command [list ::GX::MathematicsAlgebra::runSamples $w]
    ttk::button $d.cancel -text Cancel -state disabled -command [list ::GX::MathematicsAlgebra::cancel $w]
    if {[dict get $proof provider_id] eq {function.accepted_polynomial_v1}} {
        ttk::button $d.slope -text {Evaluate sampled slopes} -command [list ::GX::MathematicsAlgebra::runSamples $w sampled_slopes]
        ttk::button $d.tangent -text {Evaluate model tangents} -command [list ::GX::MathematicsAlgebra::runSamples $w model_tangents]
        ttk::label $d.slopeHint -anchor w -justify left -wraplength 440 -text {Sampled slopes use neighbor secants and require at least two strictly increasing coordinates. Model tangents are analytic derivatives of the fitted model; coordinates may repeat or be unordered.}
        ttk::label $d.lastResult -anchor w -justify left -wraplength 440 -text {No completed result.}
    } elseif {[ordinaryDerivativeAvailable $proof]} {
        ttk::button $d.ordinary -text {Evaluate ordinary derivative} \
            -command [list ::GX::MathematicsAlgebra::runSamples $w ordinary_first_derivative]
        ttk::label $d.lastResult -anchor w -justify left -wraplength 440 -text {No completed result.}
    }
    ttk::frame $d.results
    ttk::treeview $d.table -columns {x y} -show headings -height 7 -selectmode browse
    foreach {field label} {x Coordinate y Value} {
        $d.table heading $field -text $label
        $d.table column $field -anchor e -width 150
    }
    ttk::scrollbar $d.scroll -command [list $d.table yview]
    $d.table configure -yscrollcommand [list $d.scroll set]
    ttk::scrollbar $d.horizontal -orient horizontal -command [list $d.table xview]
    $d.table configure -xscrollcommand [list $d.horizontal set]
    ttk::label $d.boundScope -anchor w -justify left -wraplength 440
    ttk::label $d.status -wraplength 440 -anchor w
    ttk::button $d.close -text Close -command [list destroy $d]
    grid $d.dataset -row 0 -column 0 -columnspan 3 -sticky w -padx 8 -pady 5
    grid $d.label -row 1 -column 0 -columnspan 3 -sticky w -padx 8
    grid $d.query -row 2 -column 0 -sticky ew -padx 8
    grid $d.run -row 2 -column 1 -padx 3
    grid $d.cancel -row 2 -column 2 -padx 3
    if {[winfo exists $d.slope]} {
        ttk::frame $d.derivativeActions
        grid $d.derivativeActions -row 3 -column 0 -columnspan 3 -sticky w -padx 8 -pady {3 0}
        pack $d.slope -in $d.derivativeActions -side left
        pack $d.tangent -in $d.derivativeActions -side left -padx {6 0}
        raise $d.slope $d.derivativeActions
        raise $d.tangent $d.derivativeActions
        grid $d.slopeHint -row 4 -column 0 -columnspan 3 -sticky ew -padx 8
    } elseif {[winfo exists $d.ordinary]} {
        grid $d.ordinary -row 3 -column 0 -columnspan 3 -sticky w -padx 8 -pady {3 0}
    }
    grid $d.results -row 5 -column 0 -columnspan 3 -sticky nsew -padx 8
    grid $d.table -in $d.results -row 0 -column 0 -sticky nsew -pady 8
    grid $d.scroll -in $d.results -row 0 -column 1 -sticky ns -pady 8
    grid $d.horizontal -in $d.results -row 1 -column 0 -sticky ew
    grid columnconfigure $d.results 0 -weight 1
    grid rowconfigure $d.results 0 -weight 1
    grid $d.boundScope -row 6 -column 0 -columnspan 3 -sticky ew -padx 8
    grid remove $d.boundScope
    if {[winfo exists $d.lastResult]} {grid $d.lastResult -row 7 -column 0 -columnspan 3 -sticky ew -padx 8}
    grid $d.status -row 8 -column 0 -columnspan 2 -sticky ew -padx 8 -pady 5
    grid $d.close -row 8 -column 2 -padx 3 -pady 5
    bind $d <Configure> [list ::GX::MathematicsAlgebra::sampleWrap $d %W %w]
    grid columnconfigure $d 0 -weight 1
    grid rowconfigure $d 5 -weight 1
    bind $d.query <Return> [list $d.run invoke]
    bind $d <Escape> [list destroy $d]
    bind $d <Destroy> [list ::GX::MathematicsAlgebra::sampleDialogClosed $w %W]
    if {[dict get $proof provider_id] in {function.accepted_polynomial_v1 function.functional_series_v1} ||
        [ordinaryDerivativeAvailable $proof]} {
        # Keep sample rows and result columns visible when display space permits.
        set width [expr {max(1, min(1000, [winfo screenwidth $d] - 40))}]
        set height [expr {max(1, min(580, [winfo screenheight $d] - 80))}]
        wm geometry $d ${width}x${height}
    }
    focus $d.query
}

# Keep the scope readable on resize without consuming the action row.
proc ::GX::MathematicsAlgebra::sampleWrap {d widget width} {
    if {$widget ne $d || ![winfo exists $d.boundScope]} return
    set width [expr {max(80, $width - 20)}]
    $d.boundScope configure -wraplength $width
    if {[winfo exists $d.lastResult]} {$d.lastResult configure -wraplength $width}
    if {[winfo exists $d.slopeHint]} {$d.slopeHint configure -wraplength $width}
    $d.status configure -wraplength [expr {max(80, $width - 110)}]
}

# Present only the already verified managed receipt. Validate the optional group
# before replacing existing rows so a bad receipt leaves the last result visible.
proc ::GX::MathematicsAlgebra::sampleDisplay {d proof} {
    set xs [dict get $proof x]; set ys [dict get $proof y]
    if {[llength $xs] != [llength $ys]} {error {The sample result has inconsistent row counts.}}
    set fields {bound bound_unit bound_scope bound_values_sha256}; set found 0
    foreach field $fields {if {[dict exists $proof $field]} {incr found}}
    if {$found != 0 && $found != [llength $fields]} {error {The sample bound receipt is incomplete.}}
    set bounded [expr {$found != 0}]
    set extrapolated [dict exists $proof is_extrapolated]
    set fourier [expr {[dict exists $proof provider_id] && [dict get $proof provider_id] eq {function.fourier_partial_sum_v1}}]
    set mixedFlags [dict exists $proof fit_extrapolated_positions]
    if {$mixedFlags && $extrapolated} {error {The training-domain flag sources conflict.}}
    if {$mixedFlags} {
        set positions [dict get $proof fit_extrapolated_positions]
        set flags {};set previous -1
        foreach index $positions {
            if {![string is integer -strict $index] || $index <= $previous || $index >= [llength $xs]} {
                error {The fitted-source training positions are invalid.}
            }
            set previous $index
        }
        for {set index 0} {$index < [llength $xs]} {incr index} {lappend flags [expr {$index in $positions}]}
        set extrapolated 1
    } elseif {$extrapolated} {
        set flags [dict get $proof is_extrapolated]
        if {[llength $flags] != [llength $xs]} {error {The training-domain flags have inconsistent row counts.}}
        foreach flag $flags {if {![string is boolean -strict $flag]} {error {The training-domain flag is invalid.}}}
    }
    if {$bounded} {
        set bounds [dict get $proof bound]
        if {[llength $bounds] != [llength $xs] || [dict get $proof bound_unit] eq {} ||
            [dict get $proof bound_scope] ne {ordered_additions_of_delivered_terms_before_output_conversion} ||
            ![regexp {^[0-9a-f]{64}$} [dict get $proof bound_values_sha256]]} {
            error {The sample bound receipt is invalid or has an unsupported scope.}
        }
        foreach bound $bounds {
            if {![string is double -strict $bound] || [catch {expr {double($bound) >= 0.0 && double($bound) < Inf}} valid] || !$valid} {
                error {The sample bound receipt contains an invalid value.}
            }
        }
    }
    $d.table delete [$d.table children {}]
    set columns [expr {$bounded ? {x y bound} : {x y}}]
    if {$extrapolated} {lappend columns extrapolated}
    if {[dict exists $proof sample_operation] && [dict get $proof sample_operation] eq {sampled_slopes}} {lappend columns slope slope_outside}
    if {[dict exists $proof sample_operation] && [dict get $proof sample_operation] eq {model_tangents}} {lappend columns tangent}
    $d.table configure -columns $columns
    foreach {column label} [list x "Coordinate ([dict get $proof input_unit])" y "Value ([dict get $proof output_unit])"] {
        $d.table heading $column -text $label
        set width [expr {max(130, [font measure TkHeadingFont $label] + 24)}]
        foreach value [expr {$column eq {x} ? $xs : $ys}] {
            set width [expr {max($width, [font measure TkDefaultFont $value] + 16)}]
        }
        $d.table column $column -anchor e -width $width -minwidth $width
    }
    if {$bounded} {
        set label "Addition bound ([dict get $proof bound_unit])"
        $d.table heading bound -text $label
        set width [expr {max(160, [font measure TkHeadingFont $label] + 24)}]
        foreach value $bounds {set width [expr {max($width, [font measure TkDefaultFont $value] + 16)}]}
        $d.table column bound -anchor e -width $width -minwidth $width
        foreach x $xs y $ys bound $bounds {$d.table insert {} end -values [list $x $y $bound]}
        $d.boundScope configure -text "Absolute roundoff bound for ordered additions of delivered terms, before output conversion ([dict get $proof bound_unit])."
        grid $d.boundScope
    } else {
        foreach x $xs y $ys {$d.table insert {} end -values [list $x $y]}
        grid remove $d.boundScope
    }
    if {$fourier} {
        set scope {Model estimates. Observation and reconstruction intervals are unavailable for this historical result.}
        if {$extrapolated} {
            set unit [dict get $proof input_unit]
            lassign [dict get $proof observation_bounds] first last
            lassign [dict get $proof reconstruction_bounds] start end
            set scope [format {Model estimates. Observed interval [%s, %s] %s. Reconstruction interval [%s, %s] %s.} $first $last $unit $start $end $unit]
        }
        $d.boundScope configure -text $scope
        grid $d.boundScope
    }
    if {$extrapolated} {
        set heading [expr {$mixedFlags ? {Fitted source outside training} : {Outside training}}]
        if {$fourier} {set heading {Outside observed interval}}
        set width [expr {max(140, [font measure TkHeadingFont $heading] + 24)}]
        $d.table heading extrapolated -text $heading
        $d.table column extrapolated -anchor center -width $width -minwidth $width
        foreach item [$d.table children {}] flag $flags {
            $d.table item $item -values [concat [$d.table item $item -values] [expr {$flag ? {Yes} : {No}}]]
        }
    }
    $d.table xview moveto 0
}

# Prototype presentation for a service-validated retained-fit slope receipt.
# The service must authenticate identities, values, digest, units and orientation.
proc ::GX::MathematicsAlgebra::sampleSlopeValidate {proof} {
    foreach key {sample_operation sampled_slopes sampled_slopes_sha256 slope_method slope_kernel fit_orientation is_extrapolated input_unit output_unit x y} {
        if {![dict exists $proof $key]} {error {The sampled-slope receipt is incomplete.}}
    }
    if {[dict get $proof sample_operation] ne {sampled_slopes} ||
        [dict get $proof slope_method] ne {centered_secant_with_endpoint_secants} ||
        [dict get $proof slope_kernel] ne {octave.gradient} ||
        [dict get $proof fit_orientation] ni {y_of_x x_of_y} ||
        ![regexp {^[0-9a-f]{64}$} [dict get $proof sampled_slopes_sha256]] ||
        [dict get $proof input_unit] eq {} || [dict get $proof output_unit] eq {}} {
        error {The sampled-slope method, orientation or units are unavailable.}
    }
    set n [llength [dict get $proof x]]
    if {$n < 2 || $n > 4096 || [llength [dict get $proof y]] != $n ||
        [llength [dict get $proof sampled_slopes]] != $n || [llength [dict get $proof is_extrapolated]] != $n} {
        error {The sampled-slope result has inconsistent rows.}
    }
    foreach value [dict get $proof sampled_slopes] flag [dict get $proof is_extrapolated] {
        if {![string is double -strict $value] || [catch {expr {abs(double($value)) < Inf}} finite] || !$finite || ![string is boolean -strict $flag]} {
            error {The sampled-slope result contains an invalid value or flag.}
        }
    }
}
proc ::GX::MathematicsAlgebra::sampleSlopeDisplay {d proof} {
    set table $d.table;set rows [$table children {}];set slopes [dict get $proof sampled_slopes];set flags [dict get $proof is_extrapolated];set n [llength $rows]
    set orientation [dict get $proof fit_orientation]
    set axis [expr {$orientation eq {y_of_x} ? {X} : {Y}}]
    set response [expr {$orientation eq {y_of_x} ? {Y} : {X}}]
    set numerator [dict get $proof output_unit];set denominator [dict get $proof input_unit]
    if {[regexp {[*/[:space:]]} $numerator]} {set numerator "($numerator)"}
    if {[regexp {[*/[:space:]]} $denominator]} {set denominator "($denominator)"}
    set unit "$numerator / $denominator"
    foreach {column label} [list slope "Sampled slope ($unit)" slope_outside {Secant outside}] {
        $table heading $column -text $label
        set width [expr {max(130, [font measure TkHeadingFont $label] + 24)}]
        if {$column eq {slope}} {foreach value $slopes {set width [expr {max($width, [font measure TkDefaultFont $value] + 16)}]}}
        $table column $column -anchor [expr {$column eq {slope} ? {e} : {center}}] -width $width -minwidth $width
    }
    for {set i 0} {$i < $n} {incr i} {
        set lo [expr {max(0, $i-1)}];set hi [expr {min($n-1, $i+1)}]
        set outside [expr {[lindex $flags $lo] || [lindex $flags $hi]}]
        set row [lindex $rows $i]
        $table item $row -values [concat [$table item $row -values] [lindex $slopes $i] [expr {$outside ? {Yes} : {No}}]]
    }
    $d.boundScope configure -text "Independent $axis ([dict get $proof input_unit]); response $response ([dict get $proof output_unit]). Sampled $response per $axis ($unit): neighbor secants; endpoints use one-sided secants. ‘Secant outside’: Yes means either point used by the secant is outside the training interval."
    grid $d.boundScope
}

# Presentation checks do not replace the service's authenticated receipt checks.
proc ::GX::MathematicsAlgebra::sampleTangentValidate {proof} {
    foreach key {sample_operation model_tangents model_tangents_sha256 tangent_method fit_orientation is_extrapolated input_unit output_unit x y} {
        if {![dict exists $proof $key]} {error {The model-tangent result is incomplete.}}
    }
    if {[dict get $proof sample_operation] ne {model_tangents} ||
        [dict get $proof tangent_method] ne {analytic_scaled_polynomial} ||
        [dict get $proof fit_orientation] ni {y_of_x x_of_y} ||
        ![regexp {^[0-9a-f]{64}$} [dict get $proof model_tangents_sha256]] ||
        [dict get $proof input_unit] eq {} || [dict get $proof output_unit] eq {}} {
        error {The model-tangent method, orientation or units are unavailable.}
    }
    set n [llength [dict get $proof x]]
    if {$n < 1 || $n > 4096 || [llength [dict get $proof y]] != $n ||
        [llength [dict get $proof model_tangents]] != $n || [llength [dict get $proof is_extrapolated]] != $n} {
        error {The model-tangent result has inconsistent rows.}
    }
    foreach value [dict get $proof model_tangents] flag [dict get $proof is_extrapolated] {
        if {![string is double -strict $value] || [catch {expr {abs(double($value)) < Inf}} finite] || !$finite || ![string is boolean -strict $flag]} {
            error {The model-tangent result contains an invalid value or flag.}
        }
    }
}
proc ::GX::MathematicsAlgebra::sampleTangentDisplay {d proof} {
    set table $d.table;set tangents [dict get $proof model_tangents]
    set orientation [dict get $proof fit_orientation]
    set axis [expr {$orientation eq {y_of_x} ? {X} : {Y}}]
    set response [expr {$orientation eq {y_of_x} ? {Y} : {X}}]
    set numerator [dict get $proof output_unit];set denominator [dict get $proof input_unit]
    if {[regexp {[*/[:space:]]} $numerator]} {set numerator "($numerator)"}
    if {[regexp {[*/[:space:]]} $denominator]} {set denominator "($denominator)"}
    set unit "$numerator / $denominator"
    set label "Model tangent ($unit)"
    $table heading tangent -text $label
    set width [expr {max(130, [font measure TkHeadingFont $label] + 24)}]
    foreach value $tangents {set width [expr {max($width, [font measure TkDefaultFont $value] + 16)}]}
    $table column tangent -anchor e -width $width -minwidth $width
    foreach item [$table children {}] value $tangents {$table item $item -values [concat [$table item $item -values] $value]}
    $d.boundScope configure -text "Independent $axis ([dict get $proof input_unit]); response $response ([dict get $proof output_unit]). Model tangent: analytic derivative of fitted $response with respect to $axis ($unit). ‘Outside training’ refers to the query coordinate."
    grid $d.boundScope
}

proc ::GX::MathematicsAlgebra::sampleOrdinaryDerivativeDisplay {d proof} {
    set columns {x derivative error branch status}
    set unit [dict get $proof derivative_result unit]
    set inputUnit [dict get $proof input_unit]
    set messages [dict create outside_definition {Outside definition domain} \
        outside_evaluation_or_query {Outside permitted query domain} \
        no_two_sided_definition_neighborhood {No two-sided neighborhood} \
        discontinuous {Undefined at a discontinuity} \
        unequal_one_sided_slopes {Undefined at a corner}]
    set displayRows {}
    foreach row [dict get $proof derivative_result rows] {
        set status [dict get $row status]
        set branch {}
        if {[dict exists $row branch_id]} {set branch [dict get $row branch_id]}
        set value {}
        set bound {}
        switch -- $status {
            evaluated {
                set value [dict get $row value]
                if {[dict get $row error_bound_status] eq {bounded}} {
                    set bound [dict get $row absolute_error_bound]
                } else {
                    set bound {Exceeds numeric range}
                }
                set label [expr {[dict get $row rounded_reference_match] ?
                    {Matches rounded derivative} : {Differs from rounded derivative}}]
            }
            unavailable {
                set label "Unavailable — [string map {_ { }} [dict get $row reason]]"
            }
            default {
                set label [dict get $messages $status]
            }
        }
        lappend displayRows [list [dict get $row coordinate] $value $bound $branch $label]
    }
    set table $d.table
    $table delete [$table children {}]
    $table configure -columns $columns
    set index 0
    foreach column $columns label [list "Coordinate ($inputUnit)" "Derivative ($unit)" \
        "Absolute error bound ($unit)" {Selected branch} {Qualification}] minimum {100 120 148 120 260} {
        $table heading $column -text $label
        set width [expr {max($minimum, [font measure TkHeadingFont $label] + 24)}]
        foreach cells $displayRows {
            set width [expr {max($width, [font measure TkDefaultFont [lindex $cells $index]] + 16)}]
        }
        $table column $column -minwidth $width -width $width -anchor [expr {$column in {branch status} ? "w" : "e"}]
        incr index
    }
    foreach cells $displayRows {
        $table insert {} end -values $cells
    }
    $d.boundScope configure -text "Two-sided first derivative. An absolute error bound, when available, bounds the difference between the numerical derivative and the exact source derivative in $unit."
    grid $d.boundScope
}

proc ::GX::MathematicsAlgebra::sampleDialogClosed {w widget} {
    variable pages;variable jobs
    if {$widget ne "$w.samples" || ![info exists pages($w)]} return
    set id [dict get $pages($w) pending]
    if {[info exists jobs($id)] && [dict get $jobs($id) slot] eq {samples}} {cancel $w}
}

proc ::GX::MathematicsAlgebra::runSamples {w {operation values}} {
    variable pages
    checkSession $w
    set d $w.samples
    if {![winfo exists $d] || ![sampleEligible $w]} return
    set query [string trim [$d.query get]]
    if {$query eq {}} {$d.status configure -text {Enter one or more coordinates.};focus $d.query;return}
    set proof [dict get $pages($w) shown]
    set request [dict create action samples query_text $query]
    if {$operation in {sampled_slopes model_tangents}} {
        if {[dict get $proof provider_id] ne {function.accepted_polynomial_v1}} {$d.status configure -text {This operation is available only for stored accepted polynomial fits.};return}
        dict set request sample_operation $operation
    } elseif {$operation eq {ordinary_first_derivative}} {
        if {![ordinaryDerivativeAvailable $proof]} {
            $d.status configure -text {This Function does not declare an ordinary derivative.}
            return
        }
        dict set request sample_operation $operation
    } elseif {$operation ne {values}} {error {Unknown sample operation.}}
    foreach key {dataset_id provider_id unit_context_sha256 carrier_sha256 source_definition_sha256 revision_sha256} {
        dict set request $key [dict get $proof $key]
    }
    dict set request portable_revision_sha256 [::GX::NativeDocument::snapshotCache digest \
        [encoding convertto utf-8 [lindex [dict get $proof notebook_inputs] 0]]]
    switch -- $operation {
        sampled_slopes {$d.status configure -text {Evaluating sampled slopes…}}
        model_tangents {$d.status configure -text {Evaluating model tangents…}}
        ordinary_first_derivative {$d.status configure -text {Evaluating the ordinary first derivative…}}
        default {$d.status configure -text {Evaluating the selected Function…}}
    }
    start $w samples $request
}

proc ::GX::MathematicsAlgebra::publicationContext {w} {
    set original [context $w]
    set host [dict get $::GX::SessionWorkspace::adapters $w]
    ::GX::_workspaceHostCheck $host
    if {$::GX::MathematicsExplorer::ui($w,session_token) ne [::GX::MathematicsExplorer::sessionToken]} {
        error {Reopen Mathematics Explorer in the current Session.}
    }
    set receipt $::GX::MathematicsExplorer::ui($w,doc_receipt)
    set generation [::GX::datasetPublicationV2DictDefault $receipt generation {}]
    return [list $original [dict get $host window_id] $::GX::MathematicsExplorer::ui($w,doc_id) \
        $generation $::GX::MathematicsExplorer::ui($w,session_token)]
}

proc ::GX::MathematicsAlgebra::publishDialog {w} {
    variable pages
    checkSession $w
    set p $w.pages.algebra
    set proof [dict get $pages($w) shown]
    set index [lsearch -exact [activeResults $pages($w)] $proof]
    if {$index < 0 || ![publishable $w]} return
    if {[catch {publicationContext $w} scope]} {$p.status configure -text $scope;return}
    set d $w.publishAlgebra
    if {[winfo exists $d]} {raise $d;return}
    toplevel $d
    wm title $d {Publish Algebra result}
    wm transient $d $w
    set number [expr {$index+1}]
    ttk::label $d.result -text "Result $number — [dict get $proof operation operation_id]" -wraplength 420
    ttk::label $d.idLabel -text {New Dataset ID}
    ttk::entry $d.id -width 36
    $d.id insert 0 "algebra.result.$number"
    ttk::label $d.labelLabel -text {Dataset label}
    ttk::entry $d.label -width 36
    $d.label insert 0 "Algebra result $number"
    ttk::label $d.message -wraplength 420 -anchor w
    ttk::frame $d.actions
    ttk::button $d.actions.cancel -text Cancel -command [list destroy $d]
    ttk::button $d.actions.publish -text Publish -command [list ::GX::MathematicsAlgebra::confirmPublication $w $d $scope $proof]
    grid $d.result -row 0 -column 0 -columnspan 2 -sticky w -padx 8 -pady 8
    grid $d.idLabel $d.id -sticky ew -padx 8 -pady 3
    grid $d.labelLabel $d.label -sticky ew -padx 8 -pady 3
    grid $d.message -columnspan 2 -sticky ew -padx 8
    grid $d.actions -columnspan 2 -sticky e -padx 8 -pady 8
    grid columnconfigure $d 1 -weight 1
    pack $d.actions.cancel $d.actions.publish -side left -padx 3
    bind $d <Escape> [list destroy $d]
    bind $d <Return> [list $d.actions.publish invoke]
    focus $d.id
    $d.id selection range 0 end
}

proc ::GX::MathematicsAlgebra::confirmPublication {w d scope proof} {
    variable pages;variable serial
    if {[catch {
        if {![publishable $w] || [publicationContext $w] ne $scope ||
            [dict get $pages($w) context] ne [lindex $scope 0] || [dict get $pages($w) shown] ne $proof} {
            error {The selected result or Workspace changed. Reopen Publish for the current result.}
        }
        set target [string trim [$d.id get]]
        if {$target eq {} || [string length $target]>128} {error {Enter a new Dataset ID of up to 128 characters.}}
        ::GX::datasetPublicationV2ValidateId dataset $target
        if {$target in [dict get $proof operation operand_datasets]} {error {Choose a new Dataset ID distinct from both operands.}}
        set label [string trim [$d.label get]]
        if {$label eq {} || [string length $label]>256 || [regexp {[[:cntrl:]]} $label]} {error {Enter a single-line Dataset label of up to 256 characters.}}
        set fields [dict create schema [list text gxtxt.mathematics.publish-selected-result.v1] \
            dataset_id [list text $target] label [list text $label]]
        foreach key {run_id request_id carrier_sha256} {dict set fields $key [list text [dict get $proof $key]]}
        set request [::GX::nativeWorkspaceJsonEncode [list object $fields]]
        set token [incr serial]
        dict set pages($w) publication [dict create token $token scope $scope target $target listener {}]
        set session [lindex $scope 0 0]
        if {[catch {::GX::_scriptJobSubmitCore algebra-publication [dict create request $request] [dict create session $session] \
                [list ::GX::MathematicsAlgebra::publicationSubmitted $w $token]} reason]} {
            dict unset pages($w) publication
            error $reason
        }
    } reason]} {$d.message configure -text $reason;return}
    destroy $d
    controls $w
    publicationMessage $w "Submitting publication of $target…"
}

proc ::GX::MathematicsAlgebra::publicationMessage {w message} {
    set label $w.pages.algebra.publicationStatus
    $label configure -text $message
    pack $label -fill x
}

proc ::GX::MathematicsAlgebra::detachPublication {w} {
    variable pages
    if {[winfo exists $w.publishAlgebra]} {destroy $w.publishAlgebra}
    if {![dict exists $pages($w) publication]} return
    set ticket [dict get $pages($w) publication]
    if {[dict get $ticket listener] ne {}} {::GX::scriptJobUnsubscribe [dict get $ticket listener]}
    dict unset pages($w) publication
}

proc ::GX::MathematicsAlgebra::publicationCurrent {w token} {
    variable pages
    if {![info exists pages($w)] || ![dict exists $pages($w) publication] ||
        [dict get $pages($w) publication token] ne $token} {return 0}
    if {[catch {publicationContext $w} scope] || $scope ne [dict get $pages($w) publication scope]} {
        detachPublication $w
        controls $w
        return 0
    }
    return 1
}

proc ::GX::MathematicsAlgebra::publicationSubmitted {w token response} {
    variable pages
    if {![publicationCurrent $w $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set job [dict get $response result id]
        dict set pages($w) publication job $job
        set listener [::GX::_scriptJobSubscribeAdmitted $job [list ::GX::MathematicsAlgebra::publicationEvent $w $token]]
        dict set pages($w) publication listener $listener
        publicationMessage $w "Publishing [dict get $pages($w) publication target] in Job $job."
    } reason]} {
        detachPublication $w
        controls $w
        publicationMessage $w "Check Jobs for the publication outcome. $reason"
    }
}

proc ::GX::MathematicsAlgebra::publicationEvent {w token event} {
    variable pages
    if {![publicationCurrent $w $token] || ![dict get $event terminal]} return
    set job [dict get $pages($w) publication job]
    if {[dict get $event job_id] ne $job} return
    ::GX::scriptJobUnsubscribe [dict get $pages($w) publication listener]
    dict set pages($w) publication listener {}
    if {[catch {::GX::scriptJobAsync [::GX::scriptJobCommand inspect $job] {} \
            [list ::GX::MathematicsAlgebra::publicationInspected $w $token] {timeout_ms 30000}} reason]} {
        publicationInspected $w $token [dict create ok 0 error $reason]
    }
}

proc ::GX::MathematicsAlgebra::publicationInspected {w token response} {
    variable pages
    if {![publicationCurrent $w $token]} return
    set ticket [dict get $pages($w) publication]
    set job [dict get $ticket job]
    set target [dict get $ticket target]
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set record [dict get $response result]
        if {[dict get $record id] ne $job || [dict get $record origin] ne {dataset_publication} ||
            [dict get $record snapshot_validation] ne {verified} || [dict get $record session] ne [lindex [dict get $ticket scope] 0 0]} {
            error {The publication receipt belongs to a different Job or Session.}
        }
        if {[dict get $record published_datasets] ne [list $target]} {
            error "Job state [dict get $record state]. Check its execution log and the Dataset catalog."
        }
        set message "Published Dataset $target."
    } reason]} {set message "Publication of $target in $job. $reason"}
    detachPublication $w
    controls $w
    publicationMessage $w $message
}

proc ::GX::MathematicsAlgebra::selectOperand {w slot} {
    variable pages
    if {[winfo exists $w.samples]} {destroy $w.samples}
    checkSession $w
    if {[dict get $pages($w) pending] ne {}} return
    set id [$w.pages.algebra.inputs.$slot get]
    if {$id eq {}} return
    dict unset pages($w) restoreError
    if {[dict exists $pages($w) operands $slot] &&
        [dict get $pages($w) shown] eq [dict get $pages($w) operands $slot]} {
        rememberCanvas $w
        retireLayout $w
        dict set pages($w) shown {}
        dict unset pages($w) rendered
        ::GX::MathematicalCanvas::clear $w.pages.algebra.formula.canvas
        ::GX::FunctionViewer::setText $w.algebraInspector.details {Reading the selected Function Dataset…}
    }
    dict unset pages($w) operands $slot
    pruneCarriers $w
    controls $w
    start $w $slot [dict create action operand dataset_id $id]
}

proc ::GX::MathematicsAlgebra::apply {w} {
    variable pages
    checkSession $w
    if {[dict get $pages($w) pending] ne {}} return
    set command $w.pages.algebra.command
    set selection [$command.operation current]
    if {$selection<0} return
    set op [lindex [dict get $pages($w) operations] $selection]
    set operands [dict get $op operands]
    set unary [expr {$operands in {{source factor} {source factor offset} {source symbol_id new_symbol_id label} {source replacement symbol_id}}}]
    set lexical [expr {$operands in {{source symbol_id new_symbol_id label} {source replacement symbol_id}}}]
    set arguments {}
    if {$unary} {
        foreach field [lrange $operands 1 end] {
            if {$field eq {replacement}} continue
            set value [$command.arguments.$field get]
            if {$lexical} {
                if {($field eq {label} && ([string trim $value] eq {} || [string length $value]>256)) ||
                    ($field ne {label} && ![regexp {^[A-Za-z][A-Za-z0-9_.:-]{0,127}$} $value])} {
                    $w.pages.algebra.status configure -text {Enter an exact Symbol ID and a label of one to 256 characters.}
                    return
                }
                dict set arguments $field $value
                continue
            }
            set value [string trim $value]
            set grammar {(?:0|-?[1-9][0-9]{0,15})}
            if {$operands eq {source factor}} {
                set grammar {(?:0|-?[1-9][0-9]{0,15}|-?(?:0|[1-9][0-9]{0,15})\.[0-9]{1,16})}
            }
            if {![regexp -- "^$grammar\$" $value]} {
                $w.pages.algebra.status configure -text {Enter a bounded decimal Scale factor or integer Reindex values.}
                return
            }
            dict set arguments $field $value
        }
    }
    if {[catch {prepareHistoryApply $w} ticket]} {$w.pages.algebra.status configure -text $ticket;return}
    if {$ticket eq {}} return
    set fields [dict merge [dict create action apply operation_id [dict get $op operation_id]] $arguments]
    set slots [expr {$operands eq {source replacement symbol_id} ? {source replacement} : ($unary ? {source} : {left right})}]
    set ids {}
    foreach slot $slots {
        set proof [dict get $pages($w) operands [dict get {source left replacement right left left right right} $slot]]
        dict set fields $slot [dict get $proof dataset_id]
        dict set fields ${slot}_revision_sha256 [dict get $proof revision_sha256]
        lappend ids [dict get $proof dataset_id]
    }
    dict set fields title "[dict get $op label] — [join $ids {, }]"
    if {[dict exists $op provider_id]} {
        dict set fields provider_id [dict get $op provider_id]
    } else {
        dict set fields provider_id [dict get $pages($w) operands left provider_id]
    }
    dict set fields unit_context_sha256 [dict get $pages($w) operands left unit_context_sha256]
    start $w result $fields $ticket
}

proc ::GX::MathematicsAlgebra::start {w slot fields {ticket {}}} {
    variable pages;variable jobs;variable serial
    set p $w.pages.algebra
    set id algebra-[pid]-[clock clicks]-[incr serial]
    if {[catch {
        set scope [context $w]
        ::GX::documentNativeEnsure
        dict set pages($w) context $scope
        dict set fields schema gxtxt.mathematics.algebra-request.v1
        dict set fields request_id $id
        set data {}
        dict for {key value} $fields {dict set data $key [list text $value]}
        set request [::GX::nativeWorkspaceJsonEncode [list object $data]]
        set jobs($id) [dict create w $w context $scope slot $slot fields $fields history_ticket $ticket job {} check {} retired 0 \
            prefix [lrange [::GX::scriptJobCommand describe] 0 end-1]]
        dict set pages($w) pending $id
        controls $w
        set message [dict get {result {Applying the selected operation…} samples {Evaluating the selected Function…} left {Reading the selected Function Dataset…} right {Reading the selected Function Dataset…}} $slot]
        $p.status configure -text $message
        ::GX::FunctionGUIRead::startAlgebra $id $w $request ::GX::MathematicsAlgebra::completed
    } reason]} {finish $id $reason; $p.status configure -text $reason}
}

proc ::GX::MathematicsAlgebra::current {id} {
    variable jobs;variable pages;variable closing
    if {$closing || $::GX::FunctionGUIRead::closePending || ![info exists jobs($id)] || [dict get $jobs($id) retired]} {return 0}
    if {[dict exists $::GX::FunctionGUIRead::intents $id eligible] && ![dict get $::GX::FunctionGUIRead::intents $id eligible]} {return 0}
    set w [dict get $jobs($id) w]
    if {[dict get $jobs($id) slot] eq {samples} && ![winfo exists $w.samples]} {return 0}
    return [expr {[info exists pages($w)] && [dict get $pages($w) pending] eq $id &&
        ![catch {context $w} scope] && $scope eq [dict get $jobs($id) context]}]
}

proc ::GX::MathematicsAlgebra::waitingForResource {id} {
    variable jobs
    if {![current $id]} return
    set w [dict get $jobs($id) w]
    set message {Job finished. Waiting for Resource cleanup. Choose Cancel to stop waiting here.}
    $w.pages.algebra.status configure -text $message
    if {[dict get $jobs($id) slot] eq {samples}} {
        $w.samples.status configure -text $message
    }
}

proc ::GX::MathematicsAlgebra::finish {id reason} {
    variable jobs;variable pages
    if {![info exists jobs($id)]} return
    set w [dict get $jobs($id) w]
    set samples [expr {[dict get $jobs($id) slot] eq {samples}}]
    if {[dict exists $jobs($id) resumeTimer]} {after cancel [dict get $jobs($id) resumeTimer]}
    ::GX::FunctionGUIRead::finishPresentation $id
    unset jobs($id)
    if {[info exists pages($w)] && [dict get $pages($w) pending] eq $id} {
        dict set pages($w) pending {}
        if {$reason ne {} && [dict exists $pages($w) restore]} {
            dict unset pages($w) restore
            dict set pages($w) restoreError "Saved Algebra input verification did not complete. $reason"
            set reason [dict get $pages($w) restoreError]
        }
        controls $w
        if {$reason ne {}} {
            $w.pages.algebra.status configure -text $reason
            if {$samples && [winfo exists $w.samples.status]} {$w.samples.status configure -text $reason}
        }
    }
}

proc ::GX::MathematicsAlgebra::completed {id response} {
    variable jobs
    if {![info exists jobs($id)]} {::GX::FunctionGUIRead::finishPresentation $id;return}
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        if {![current $id]} {error {The original Algebra selection changed.}}
        set job [dict get $response job_id]
        dict set jobs($id) job $job
        dict set jobs($id) tracked_proof [dict get $response algebra_result]
        set cmd [list {*}[dict get $jobs($id) prefix] inspect $job]
        set helper [::GX::scriptJobAsync $cmd {} [list ::GX::MathematicsAlgebra::inspected $id] {timeout_ms 30000}]
        dict set ::GX::FunctionGUIRead::intents $id presentation_helpers [list $helper]
    } reason]} {finish $id $reason}
}

proc ::GX::MathematicsAlgebra::inspected {id response} {
    variable jobs;variable pages
    if {![info exists jobs($id)]} return
    if {![current $id]} {finish $id {The original Algebra selection changed.};return}
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set job $jobs($id);set inspection [dict get $response result]
        set proof [dict get $inspection algebra_result];set req [dict get $job fields]
        if {![::GX::MathematicalCanvas::_same $proof [dict get $job tracked_proof]] || [dict get $inspection state] ne {COMPLETED} || [dict get $inspection algebra_validation] ne {verified} ||
            [dict get $inspection session] ne [lindex [dict get $job context] 0] || [dict get $inspection origin] ne {core_service} ||
            [dict get $inspection id] ne [dict get $job job] || [dict get $proof run_id] ne [dict get $job job] ||
            [dict get $proof request_id] ne $id || [dict get $proof action] ne [dict get $req action]} {
            error {The completed Algebra Job belongs to another request.}
        }
        if {[dict get $req action] in {operand samples}} {
            if {[dict get $proof dataset_id] ne [dict get $req dataset_id]} {error {The selected Function Dataset changed.}}
            set revisions [list [list [dict get $proof dataset_id] [dict get $proof revision_sha256]]]
            set unit [dict get $proof unit_context_sha256]
        } else {
            set op [dict get $proof operation];set revisions {}
            set slots [expr {[dict exists $req replacement] ? {source replacement} : ([dict exists $req source] ? {source} : {left right})}]
            if {[llength [dict get $op operand_datasets]] != [llength $slots] ||
                [llength [dict get $op operand_revision_sha256]] != [llength $slots]} {
                error {The result differs from the selected operand count.}
            }
            foreach slot $slots ds [dict get $op operand_datasets] rev [dict get $op operand_revision_sha256] {
                if {$ds ne [dict get $req $slot] || $rev ne [dict get $req ${slot}_revision_sha256]} {error {The operand revision differs from the selected Function.}}
                lappend revisions [list $ds $rev]
            }
            set unit [dict get $op unit_context_sha256]
            foreach key {provider_id operation_id unit_context_sha256} {
                if {[dict get $op $key] ne [dict get $req $key]} {error {The result differs from the selected operation or Units.}}
            }
            set operationVersion {}
            foreach advertised [dict get $pages([dict get $job w]) operations] {
                if {[dict get $advertised operation_id] eq [dict get $op operation_id]} {
                    set operationVersion [dict get $advertised version]
                    break
                }
            }
            if {$operationVersion eq {}} {error {The installed Algebra operation changed.}}
            dict set proof operation_version $operationVersion
        }
        dict set jobs($id) unit $unit
        dict set jobs($id) proof $proof
        dict set jobs($id) required_revisions $revisions
        dict set jobs($id) revisions $revisions
        dict set jobs($id) catalog [::GX::datasetCatalogRevision [lindex [dict get $job context] 0]]
        if {[dict get $req action] eq {samples}} {
            verifyNext $id
        } else {
            set fields {}
            dict set fields session [list text [lindex [dict get $job context] 0]]
            foreach key {run_id request_id carrier_sha256} {dict set fields $key [list text [dict get $proof $key]]}
            set command [list [::GX::runtimeToolRequired python] -I -B [file join $::GX::scriptDir core python gxtxt_algebra_notebook_v1.py]]
            set helper [::GX::scriptJobAsync $command [::GX::nativeWorkspaceJsonEncode [list object $fields]] \
                    [list ::GX::MathematicsAlgebra::retained $id] {timeout_ms 60000 max_bytes 23000000 separate_stderr 1}]
            dict set ::GX::FunctionGUIRead::intents $id presentation_helpers [list $helper]
        }
    } reason]} {finish $id $reason}
}

proc ::GX::MathematicsAlgebra::resumeVerification {id} {
    variable jobs;variable pages
    if {![info exists jobs($id)]} return
    dict unset jobs($id) resumeTimer
    if {![current $id]} {finish $id {The original Algebra selection changed.};return}
    set w [dict get $jobs($id) w]
    if {[reviewHeld $w]} {
        dict set pages($w) verificationWaiting $id
        return
    }
    if {[catch {::GX::ScientificRead::actorEligible}]} {
        dict set jobs($id) resumeTimer [after 100 [list ::GX::MathematicsAlgebra::resumeVerification $id]]
        return
    }
    # Recheck the original inputs after the user has left the modal dialog.
    dict set jobs($id) revisions [dict get $jobs($id) required_revisions]
    if {[catch {verifyNext $id} reason]} {finish $id $reason}
}

proc ::GX::MathematicsAlgebra::verifyNext {id} {
    variable jobs;variable pages
    set job $jobs($id); set w [dict get $job w]
    if {[reviewHeld $w]} {
        dict set pages($w) verificationWaiting $id
        return
    }
    set session [lindex [dict get $job context] 0]
    set revisions [dict get $job revisions]
    if {[llength $revisions]} {
        set ids {}; set expected {}
        foreach pair $revisions {lassign $pair dataset revision;lappend ids $dataset;lappend expected $revision}
        set operation [expr {[llength $ids]==2 ? {revision_pair} : {revision}}]
        set read [::GX::ScientificRead::request $operation $session $ids [list ::GX::MathematicsAlgebra::current $id] \
            [list ::GX::MathematicsAlgebra::revisionReady $id $expected]]
        dict set jobs($id) check $read
        dict set ::GX::FunctionGUIRead::intents $id presentation_reads [list $read]
        dict set jobs($id) revisions {}
        return
    }
    if {[dict get [::GX::unitRegistryContextCapture] fingerprint_sha256] ne [dict get $job unit] ||
        [::GX::datasetCatalogRevision $session] ne [dict get $job catalog]} {error {The Dataset catalog or Units changed during operand verification.}}
    set proof [dict get $job proof];set slot [dict get $job slot]
    if {$slot eq {samples}} {
        set d $w.samples
        set portable [lindex [dict get $job notebook_inputs] 0]
        if {[::GX::NativeDocument::snapshotCache digest [encoding convertto utf-8 $portable]] ne [dict get $proof portable_revision_sha256]} {
            error {The sampled Dataset revision has changed.}
        }
        set request [dict get $job fields]
        set operation [expr {[dict exists $request sample_operation] ? [dict get $request sample_operation] : {values}}]
        switch -- $operation {
            sampled_slopes {sampleSlopeValidate $proof;set mode {Sampled slopes}}
            model_tangents {sampleTangentValidate $proof;set mode {Model tangents}}
            ordinary_first_derivative {
                if {![dict exists $proof sample_operation] || [dict get $proof sample_operation] ne $operation} {
                    error {The Job returned a different sample operation.}
                }
                set mode {Ordinary derivative}
            }
            values {
                if {[dict exists $proof sample_operation]} {error {A derivative result was returned for an ordinary value request.}}
                set mode Values
            }
            default {error {Unknown sample operation.}}
        }
        if {$operation eq {ordinary_first_derivative}} {
            sampleOrdinaryDerivativeDisplay $d $proof
            set count [llength [dict get $proof derivative_result rows]]
        } else {
            sampleDisplay $d $proof
            switch -- $operation {
                sampled_slopes {sampleSlopeDisplay $d $proof}
                model_tangents {sampleTangentDisplay $d $proof}
            }
            set count [llength [dict get $proof y]]
        }
        if {[winfo exists $d.lastResult]} {$d.lastResult configure -text "Last result: $mode — $count coordinates — Job [dict get $proof run_id]. Changing coordinates does not change these rows."}
        set message "$count samples — Job [dict get $proof run_id]"
        $d.status configure -text $message
        $w.pages.algebra.status configure -text $message
        finish $id {}
        return
    }
    dict set proof notebook_inputs [dict get $job notebook_inputs]
    if {$slot eq {result}} {
        set proof [commitResult $w $proof [dict get $job carrier] [dict get $job history_ticket]]
    } else {
        dict set proof notebook_position $slot
        if {![acceptRestoredOperand $w $slot $proof]} {error {The saved operand has changed. Select its current revision to use it.}}
        dict set pages($w) carriers [dict get $proof carrier_sha256] [dict get $job carrier]
        dict set pages($w) operands $slot $proof
    }
    pruneCarriers $w
    set restoring [dict exists $pages($w) restore]
    finish $id {}
    if {$restoring} {queueRestore $w} else {show $w $proof}
}

proc ::GX::MathematicsAlgebra::revisionReady {id expected request response} {
    variable jobs
    if {![info exists jobs($id)]} return
    if {![current $id]} {finish $id {The original Algebra selection changed.};return}
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set values [dict get $response result]
        if {[llength $expected]==1} {set values [list $values]}
        if {[llength $values]!=[llength $expected]} {error {The revision response has the wrong operand count.}}
        set portable {}
        foreach value $values revision $expected {
            set actual [::GX::NativeDocument::snapshotCache digest [encoding convertto utf-8 $value]]
            if {$actual ne $revision} {error {The selected Function Dataset has changed. Select it again.}}
            lappend portable [::GX::_datasetRevisionPortableFromToken $value]
        }
        dict set jobs($id) notebook_inputs $portable
        dict set jobs($id) check {}
        verifyNext $id
    } reason]} {finish $id $reason}
}

proc ::GX::MathematicsAlgebra::cancel {w} {
    variable jobs;variable pages
    set id [dict get $pages($w) pending]
    if {[dict exists $pages($w) restore timer] || [dict exists $pages($w) restore waiting]} {
        cancelQueuedRestore $w
        controls $w
        $w.pages.algebra.status configure -text {Saved operand verification cancelled.}
    }
    if {$id eq {} || ![info exists jobs($id)]} return
    dict set jobs($id) retired 1
    $w.pages.algebra.status configure -text {Cancelling the original Algebra request…}
    ::GX::FunctionGUIRead::retire $id {Calculation cancelled.}
}

proc ::GX::MathematicsAlgebra::retired {id reason} {
    variable jobs
    if {![info exists jobs($id)]} return
    dict set jobs($id) retired 1
    set check [dict get $jobs($id) check]
    if {$check ne {}} {::GX::ScientificRead::cancel $check}
    if {[dict exists $::GX::FunctionGUIRead::intents $id presentation_helpers]} {
        foreach helper [dict get $::GX::FunctionGUIRead::intents $id presentation_helpers] {
            if {[dict exists $::GX::scriptJobRequests $helper]} {::GX::scriptJobRequestCancel $helper cancelled}
        }
    }
    finish $id $reason
}

proc ::GX::MathematicsAlgebra::showChoice {w} {
    variable pages
    checkSession $w
    set index [$w.pages.algebra.output.choice current]
    if {$index>=0} {show $w [lindex [dict get $pages($w) sources] $index]}
}

proc ::GX::MathematicsAlgebra::retireLayout {w} {
    variable pages
    set helper [dict get $pages($w) layout]
    dict set pages($w) layoutToken {}
    dict unset pages($w) layoutReply
    dict set pages($w) layout {}
    if {$helper ne {}} {::GX::scriptJobRequestCancel $helper cancelled}
}

proc ::GX::MathematicsAlgebra::show {w proof} {
    variable pages
    rememberCanvas $w
    if {[winfo exists $w.samples] && $proof ne [dict get $pages($w) shown]} {destroy $w.samples}
    retireLayout $w
    dict unset pages($w) rendered
    dict unset pages($w) displayTitle
    dict set pages($w) shown $proof
    controls $w
    set identities [dict create mathematical_admission false]
    foreach k {source_definition_sha256 source_metadata_sha256 source_view_sha256 source_projection_id object_schema_id} {
        dict set identities $k [dict get $proof $k]
    }
    $w.pages.algebra.status configure -text {Preparing the native formula…}
    ::GX::FunctionViewer::setText $w.algebraInspector.details {Loading the selected formula and scientific details…}
    set row [savedEntry $pages($w) [lindex [dict get $proof notebook_position] 0] $proof]
    set view [expr {[dict exists $row canvas_view] ? [dict get $row canvas_view] : {}}]
    ::GX::MathematicalCanvas::setSource $w.pages.algebra.formula.canvas $identities $view
}

proc ::GX::MathematicsAlgebra::layout {w} {
    variable pages;variable closing;variable layoutHelpers
    if {$closing || $::GX::FunctionGUIRead::closePending || ![info exists pages($w)] || [dict get $pages($w) shown] eq {}} return
    if {[reviewHeld $w]} {
        dict set pages($w) layoutWaiting 1
        return
    }
    set p $w.pages.algebra
    if {[catch {
        if {[context $w] ne [dict get $pages($w) context]} {checkSession $w;return}
        set pending [::GX::MathematicalCanvas::requestInfo $p.formula.canvas]
        if {$pending eq {} || [dict get $pending token] eq [dict get $pages($w) layoutToken]} return
        retireLayout $w
        set token [dict get $pending token]; set proof [dict get $pages($w) shown]
        dict set pages($w) layoutToken $token
        if {[dict exists $proof from_workspace]} {
            variable entryShape
            set hash [dict get $proof carrier_sha256]
            set fields [dict create schema [list text gxtxt.mathematics.notebook-layout.v1] carrier_sha256 [list text $hash] \
                entry [::GX::nativeWorkspaceEncode $entryShape [dict get $proof saved_entry]] \
                carrier_byte_count [list int [dict get $proof carrier_byte_count]] deflate_base64 [list text [layoutCarrier [dict get $pages($w) carriers $hash] $proof]]]
        } else {
            set fields [dict create schema [list text gxtxt.mathematics.algebra-job-layout.v1] session [list text [lindex [dict get $pages($w) context] 0]]]
            foreach k {run_id request_id carrier_sha256} {dict set fields $k [list text [dict get $proof $k]]}
        }
        set type {record {source_definition_sha256 text source_metadata_sha256 text source_view_sha256 text source_projection_id text object_schema_id text mathematical_admission bool}}
        dict set fields source_identities [::GX::nativeWorkspaceEncode $type [dict get $pending source_identities]]
        foreach k {pixel_size reading_width} {dict set fields $k [list real [dict get $pending $k]]}
        if {[dict exists $pending fit_floor]} {
            dict set fields fit_floor [list real [dict get $pending fit_floor]]
        }
        set command [list [::GX::runtimeToolRequired python] -I -B [file join $::GX::scriptDir core python gxtxt_function_layout_worker_v1.py]]
        set handle [::GX::scriptJobAsync $command [layoutRequest $fields] \
            [list ::GX::MathematicsAlgebra::layoutReady $w $token] \
            {timeout_ms 60000 max_bytes 20971520 ui_lifetime 0 separate_stderr 1 label {Native Algebra formula layout}}]
        dict set pages($w) layout $handle
        dict set layoutHelpers $handle $w
        reapLayouts
    } reason options]} {
        if {[dict get $options -code] == 1} {$p.status configure -text $reason}
    }
}

proc ::GX::MathematicsAlgebra::layoutReady {w token response} {
    variable pages;variable closing
    if {$closing || $::GX::FunctionGUIRead::closePending || ![info exists pages($w)] || [dict get $pages($w) layoutToken] ne $token} return
    dict set pages($w) layout {}
    if {[reviewHeld $w]} {
        dict set pages($w) layoutReply [list $token $response]
        return
    }
    set p $w.pages.algebra
    if {[catch {
        if {[context $w] ne [dict get $pages($w) context]} {checkSession $w;return}
        if {![dict get $response ok]} {error [dict get $response error]}
        set result [dict get $response result]
        if {[dict get $result carrier_sha256] ne [dict get $pages($w) shown carrier_sha256]} {error {The formula belongs to another Algebra result.}}
        set layout [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [dict get $result layout_json]]]
        set details [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [dict get $result inspection_json]]]
        if {[dict get $details schema] ne {gxtxt.function_inspection_presentation.v1} ||
            ![string is false -strict [dict get $details mathematical_admission]] ||
            ![::GX::MathematicalCanvas::_same [dict get $details source_identities] [dict get $layout source_identities]]} {
            error {The scientific details do not match the selected formula.}
        }
        ::GX::MathematicalCanvas::present $p.formula.canvas $token $layout [dict get $result latex]
        ::GX::FunctionViewer::sections $w.algebraInspector.details [concat [dict get $details sections] [dict get $details provenance_sections]]
        dict set pages($w) rendered [dict get $pages($w) shown]
        updatePublishButton $w
        set title [dict get $result title]
        if {[dict exists $pages($w) shown from_workspace]} {set title "Saved formula — $title"}
        dict set pages($w) displayTitle $title
        if {[dict exists $pages($w) restoreError]} {set title [dict get $pages($w) restoreError]}
        $p.status configure -text $title
    } reason options]} {
        if {[dict get $options -code] == 1} {$p.status configure -text $reason}
    }
}

proc ::GX::MathematicsAlgebra::reapLayouts {} {
    variable layoutHelpers
    foreach helper [dict keys $layoutHelpers] {
        if {![dict exists $::GX::scriptJobRequests $helper]} {dict unset layoutHelpers $helper}
    }
}

proc ::GX::MathematicsAlgebra::beginApplicationClose {} {
    variable pages;variable layoutHelpers;variable closing
    if {$closing} {return 1}
    reapLayouts
    if {![dict size $layoutHelpers]} {return 0}
    set closing 1
    foreach w [array names pages] {retireLayout $w}
    foreach helper [dict keys $layoutHelpers] {::GX::scriptJobRequestCancel $helper cancelled}
    after 50 ::GX::MathematicsAlgebra::closeAfterLayouts
    return 1
}

proc ::GX::MathematicsAlgebra::closeAfterLayouts {} {
    variable closing;variable layoutHelpers
    reapLayouts
    if {[dict size $layoutHelpers]} {after 100 ::GX::MathematicsAlgebra::closeAfterLayouts;return}
    set closing 0
    ::GX::sessionWorkspaceApplicationClose
}

proc ::GX::MathematicsAlgebra::destroyed {w widget} {
    variable pages;variable jobs
    if {$widget ne "$w.pages.algebra" || ![info exists pages($w)]} return
    trace remove variable ::GX::currentSession write [list ::GX::MathematicsAlgebra::sessionChanged $w]
    trace remove variable ::GX::SessionWorkspace::leaveReviewDepth write [list ::GX::MathematicsAlgebra::reviewChanged $w]
    cancelQueuedRestore $w
    detachPublication $w
    retireLayout $w
    set id [dict get $pages($w) pending]
    if {$id ne {} && [info exists jobs($id)]} {
        dict set jobs($id) retired 1
        ::GX::FunctionGUIRead::retire $id {The Algebra page closed.}
    }
    unset pages($w)
    if {[catch {releaseDeferred} message]} {puts stderr "Algebra Workspace Resource cleanup: $message"}
}
