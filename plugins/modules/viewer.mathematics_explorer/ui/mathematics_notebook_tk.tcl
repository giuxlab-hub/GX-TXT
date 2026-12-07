# SPDX-License-Identifier: GPL-3.0-or-later
# Private Workspace adapter for the Algebra page. Runtime Job and GUI identities
# never become part of the saved scientific notebook.
namespace eval ::GX::MathematicsAlgebra {
    variable entryShape {record {
        slot text provider text operation text version text unit text datasets {array text} inputs {array text}
        carrier_sha256 text carrier_byte_count int source_definition_sha256 text source_metadata_sha256 text
        source_view_sha256 text source_projection_id text object_schema_id text
    }}
    variable notebookShape [list record [dict create schema text entries [list array $entryShape] \
            carriers {map text} selected int]]
    variable savedEntryShape [list record [dict merge [lindex $entryShape 1] [dict create canvas_view \
        {record {schema text source_view_sha256 text pixel_size real x real y real selected_primary_source text occurrence_path {array int}}}]]]
    variable savedNotebookShape [list record [dict replace [lindex $notebookShape 1] entries [list array $savedEntryShape]]]
}

source [file join [file dirname [info script]] mathematics_history_tk.tcl]
source [file join [file dirname [info script]] mathematics_notebook_resources.tcl]

proc ::GX::MathematicsAlgebra::retained {id response} {
    variable jobs
    if {![info exists jobs($id)]} return
    if {[catch {
        if {![current $id]} {error {The Algebra selection changed during retention.}}
        if {![dict get $response ok]} {error [dict get $response error]}
        set result [dict get $response result]
        set proof [dict get $jobs($id) proof]
        foreach key {carrier_sha256 carrier_byte_count} {
            if {[dict get $result $key] ne [dict get $proof $key]} {error {The retained Function differs from the admitted result.}}
        }
        dict set jobs($id) carrier [dict get $result deflate_base64]
        verifyNext $id
    } reason]} {finish $id $reason}
}

proc ::GX::MathematicsAlgebra::notebookEntry {slot proof} {
    if {[dict exists $proof saved_entry]} {return [dict get $proof saved_entry]}
    if {$slot eq {result}} {
        set op [dict get $proof operation]
        set row [dict create slot result provider [dict get $op provider_id] operation [dict get $op operation_id] \
            version [dict get $proof operation_version] unit [dict get $op unit_context_sha256] datasets [dict get $op operand_datasets]]
    } else {
        set row [dict create slot $slot provider [dict get $proof provider_id] operation {} version {} \
            unit [dict get $proof unit_context_sha256] datasets [list [dict get $proof dataset_id]]]
    }
    dict set row inputs [dict get $proof notebook_inputs]
    foreach key {carrier_sha256 carrier_byte_count source_definition_sha256 source_metadata_sha256 source_view_sha256 source_projection_id object_schema_id} {
        dict set row $key [dict get $proof $key]
    }
    return $row
}

proc ::GX::MathematicsAlgebra::orderedProofs {page} {
    set proofs {}
    foreach slot {left right} {
        if {[dict exists $page operands $slot]} {
            lappend proofs [list $slot [dict get $page operands $slot]]
        }
    }
    foreach proof [dict get $page steps] {lappend proofs [list result $proof]}
    return $proofs
}

proc ::GX::MathematicsAlgebra::rememberCanvas {w} {
    variable pages
    set proof [dict get $pages($w) shown]
    if {$proof eq {} || ![dict exists $proof notebook_position]} return
    set view [::GX::MathematicalCanvas::authoredPresentation $w.pages.algebra.formula.canvas]
    if {$view eq {} || [dict get $view source_view_sha256] ne [dict get $proof source_view_sha256]} return
    set position [dict get $proof notebook_position]
    lassign $position slot index
    if {$slot eq {result}} {
        if {[lindex [dict get $pages($w) steps] $index] ne $proof} return
    } elseif {![dict exists $pages($w) operands $slot] || [dict get $pages($w) operands $slot] ne $proof} {
        return
    }
    dict set pages($w) views $position [list [notebookEntry $slot $proof] $view]
}

proc ::GX::MathematicsAlgebra::savedEntry {page slot proof} {
    set row [notebookEntry $slot $proof]
    set position [dict get $proof notebook_position]
    if {[dict exists $page views $position]} {
        lassign [dict get $page views $position] binding view
        if {[::GX::MathematicalCanvas::_same $binding $row]} {dict set row canvas_view $view}
    }
    return $row
}

proc ::GX::MathematicsAlgebra::pruneCarriers {w} {
    variable pages
    set kept {}
    foreach entry [orderedProofs $pages($w)] {
        set hash [dict get [lindex $entry 1] carrier_sha256]
        dict set kept $hash [dict get $pages($w) carriers $hash]
    }
    dict set pages($w) carriers $kept
}

proc ::GX::MathematicsAlgebra::notebookValue {w} {
    variable pages
    variable savedNotebookShape
    if {![info exists pages($w)]} {return {}}
    rememberCanvas $w
    set page $pages($w)
    set entries {}
    set selected -1
    set hasViews 0
    foreach entry [orderedProofs $page] {
        lassign $entry slot proof
        if {$proof eq [dict get $page shown]} {set selected [llength $entries]}
        set row [savedEntry $page $slot $proof]
        if {[dict exists $row canvas_view]} {set hasViews 1}
        lappend entries $row
    }
    if {![llength $entries]} {return {}}
    set value [dict create schema gxtxt.mathematics.algebra-notebook.v1 entries $entries carriers [dict get $page carriers] selected $selected]
    validateNotebookEntries $value [dict get $page history]
    set typed [::GX::nativeWorkspaceEncode $savedNotebookShape $value]
    lassign $typed type fields
    if {[dict get $page history] ne {}} {
        dict set fields schema [list text gxtxt.mathematics.algebra-notebook.v2]
        dict set fields history [encodeHistory [dict get $page history]]
    }
    if {$hasViews} {dict set fields schema [list text gxtxt.mathematics.algebra-notebook.v4]}
    return [list $type $fields]
}

proc ::GX::MathematicsAlgebra::readNotebook {receipt} {
    variable notebookShape
    variable savedNotebookShape
    if {![dict exists $receipt typed_properties]} {return {}}
    set props [lindex [dict get $receipt typed_properties] 1]
    if {![dict exists $props mathematics.algebra_notebook]} {return {}}
    set typed [dict get $props mathematics.algebra_notebook]
    set schema [dict get [lindex $typed 1] schema]
    if {$schema in {{text gxtxt.mathematics.algebra-notebook.v3} {text gxtxt.mathematics.algebra-notebook.v5}}} {
        return [readResourceNotebook $typed]
    }
    set value [::GX::nativeWorkspaceDecode $typed]
    set history {}
    set shape $notebookShape
    set hasViews [expr {$schema eq {text gxtxt.mathematics.algebra-notebook.v4}}]
    if {$hasViews} {set shape $savedNotebookShape}
    if {[dict get $value schema] eq {gxtxt.mathematics.algebra-notebook.v2} || ($hasViews && [dict exists $value history])} {
        if {[lsort [dict keys $value]] ne {carriers entries history schema selected} ||
            [lindex [dict get [lindex $typed 1] history] 0] ne {object} ||
            [lindex [dict get [lindex $typed 1] schema] 0] ne {text}} {error {Invalid typed Algebra History.}}
        set wire [dict get [lindex $typed 1] history]
        set history [::GX::nativeWorkspaceHistoryDecode $wire ::GX::nativeWorkspaceDecode]
        if {![dict size $history] || ![::GX::workspaceNative typed_equivalent $wire [encodeHistory $history]]} {
            error {Invalid scientific History field types.}
        }
        dict unset value history
        if {!$hasViews} {dict set value schema gxtxt.mathematics.algebra-notebook.v1}
        set fields [dict remove [lindex $typed 1] history]
        dict set fields schema [list text [dict get $value schema]]
        set typed [list object $fields]
    }
    if {[lsort [dict keys $value]] ne {carriers entries schema selected} ||
        [dict get $value schema] ni {gxtxt.mathematics.algebra-notebook.v1 gxtxt.mathematics.algebra-notebook.v4} ||
        ![::GX::workspaceNative typed_equivalent $typed [::GX::nativeWorkspaceEncode $shape $value]]} {
        error {Unsupported Mathematics Algebra notebook format.}
    }
    return [validateNotebookEntries $value $history]
}

proc ::GX::MathematicsAlgebra::validateNotebookOperands {row} {
    set datasets [dict get $row datasets]
    set inputs [dict get $row inputs]
    set count 1
    set carrier [dict get $row carrier_sha256]
    if {[dict get $row slot] eq {result}} {
        set count [operationOperandCount [dict get $row provider] [dict get $row operation]]
        set carrier {}
    }
    if {[llength $datasets] != $count || [llength $inputs] != $count} {
        error {Invalid Algebra notebook operand count.}
    }
    foreach dataset $datasets token $inputs {
        ::GX::datasetPublicationV2ValidateId dataset $dataset
        if {![::GX::_datasetRevisionPortableIdentifies $token $dataset $carrier]} {
            error {A saved Algebra input revision differs from its Dataset.}
        }
    }
}

proc ::GX::MathematicsAlgebra::validateNotebookEntries {value history} {
    variable entryShape
    set entries [dict get $value entries];set selected [dict get $value selected];set slots {};set hashes {}
    if {$selected < -1 || $selected >= [llength $entries]} {error {Invalid saved Algebra selection.}}
    foreach row $entries {
        if {[dict exists $row canvas_view]} {
            set view [dict get $row canvas_view]
            if {[dict get $view schema] ne {gxtxt.mathematics.canvas_view.v2}} {error {Unsupported Algebra occurrence view.}}
            ::GX::MathematicalCanvas::validatePresentation [dict get $row source_view_sha256] $view
            dict unset row canvas_view
        }
        if {[lsort [dict keys $row]] ne [lsort [dict keys [lindex $entryShape 1]]]} {
            error {Incomplete Algebra notebook entry.}
        }
        set slot [dict get $row slot]
        set hash [dict get $row carrier_sha256]
        if {$slot ni {left right result} || ($slot ne {result} && ($slot in $slots || {result} in $slots)) ||
            ($slot eq {left} && {right} in $slots) ||
            [dict get $row provider] eq {} || [dict get $row source_projection_id] eq {} ||
            [dict get $row object_schema_id] eq {} ||
            ([dict get $row operation] ne {}) != ($slot eq {result}) ||
            ([dict get $row version] ne {}) != ($slot eq {result}) ||
            [dict get $row carrier_byte_count]<1 || [dict get $row carrier_byte_count]>16777280 ||
            ![dict exists $value carriers $hash]} {error {Invalid Algebra notebook entry.}}
        foreach key {carrier_sha256 source_definition_sha256 source_metadata_sha256 source_view_sha256 unit} {
            if {![regexp {^[a-f0-9]{64}$} [dict get $row $key]]} {error {Invalid saved Algebra source digest.}}
        }
        validateNotebookOperands $row
        lappend slots $slot;dict set hashes $hash 1
    }
    if {[lsort [dict keys [dict get $value carriers]]] ne [lsort [dict keys $hashes]]} {
        error {The saved notebook carrier list differs from its entries.}
    }
    if {$history ne {}} {
        checkHistoryEntries $history $entries $selected
        dict set value history $history
    }
    return $value
}

proc ::GX::MathematicsAlgebra::workspaceProperties {w notebook receipt} {
    if {$notebook eq {} && ($receipt eq {} || ![dict exists $receipt typed_properties] ||
        ![dict exists [lindex [dict get $receipt typed_properties] 1] mathematics.algebra_notebook])} {return {}}
    set props {}
    if {$receipt ne {}} {set props [lindex [::GX::nativeWorkspaceProperties [dict get $receipt id]] 1]}
    if {$notebook eq {}} {dict unset props mathematics.algebra_notebook} else {dict set props mathematics.algebra_notebook $notebook}
    return [list object $props]
}

proc ::GX::MathematicsAlgebra::authoredEntries {typed} {
    if {$typed eq {}} {return {}}
    set fields [lindex $typed 1]
    if {[dict exists $fields history]} {return [list object [dict remove $fields schema carriers selected]]}
    return [dict get $fields entries]
}

proc ::GX::MathematicsAlgebra::currentAuthoredEntries {w} {
    variable pages
    variable savedEntryShape
    if {![info exists pages($w)]} {return {}}
    rememberCanvas $w
    set rows {}
    foreach entry [orderedProofs $pages($w)] {
        lassign $entry slot proof
        lappend rows [savedEntry $pages($w) $slot $proof]
    }
    if {![llength $rows]} {return {}}
    set typed [::GX::nativeWorkspaceEncode [list array $savedEntryShape] $rows]
    if {[dict get $pages($w) history] ne {}} {
        return [list object [dict create entries $typed history [encodeHistory [dict get $pages($w) history]]]]
    }
    return $typed
}

proc ::GX::MathematicsAlgebra::restoreNotebook {w value} {
    variable pages
    if {![info exists pages($w)]} return
    cancel $w
    detachPublication $w
    retireLayout $w
    dict incr pages($w) generation
    foreach key {operands steps shown rendered context pending carriers history views} {dict set pages($w) $key {}}
    dict unset pages($w) restore
    dict unset pages($w) restoreError
    dict unset pages($w) displayTitle
    set p $w.pages.algebra
    foreach slot {left right} {$p.inputs.$slot set {}}
    ::GX::MathematicalCanvas::clear $p.formula.canvas
    ::GX::FunctionViewer::setText $w.algebraInspector.details {Select a Function Dataset to inspect its scientific definition.}
    if {$value eq {}} {
        controls $w
        $p.status configure -text {Select a Function Dataset for each operand.}
        return
    }
    dict set pages($w) context [context $w]
    dict set pages($w) carriers [dict get $value carriers]
    if {[dict exists $value history]} {dict set pages($w) history [dict get $value history]}
    set proofs {};set queue {}
    foreach row [dict get $value entries] {
        set slot [dict get $row slot]
        set view {}
        if {[dict exists $row canvas_view]} {
            set view [dict get $row canvas_view]
            dict unset row canvas_view
        }
        set proof [dict create from_workspace 1 saved_entry $row]
        foreach key {carrier_sha256 carrier_byte_count source_definition_sha256 source_metadata_sha256 source_view_sha256 source_projection_id object_schema_id} {
            dict set proof $key [dict get $row $key]
        }
        dict set proof notebook_position $slot
        if {$slot eq {result}} {
            dict set proof notebook_position [list result [llength [dict get $pages($w) steps]]]
            dict set proof operation [dict create operation_id [dict get $row operation] provider_id [dict get $row provider] \
                operand_datasets [dict get $row datasets] unit_context_sha256 [dict get $row unit]]
            dict lappend pages($w) steps $proof
        } else {
            set id [lindex [dict get $row datasets] 0]
            dict set proof dataset_id $id;dict set proof unit_context_sha256 [dict get $row unit]
            dict set proof provider_id [dict get $row provider];dict set proof operations {}
            dict set pages($w) operands $slot $proof
            $p.inputs.$slot set $id
            lappend queue $slot
        }
        if {$view ne {}} {dict set pages($w) views [dict get $proof notebook_position] [list $row $view]}
        lappend proofs $proof
    }
    set index [dict get $value selected]
    if {$index>=0} {show $w [lindex $proofs $index]} else {controls $w}
    if {[llength $queue]} {
        variable serial
        set generation [incr serial]
        set document $::GX::MathematicsExplorer::ui($w,doc_id)
        set scope [dict get $pages($w) context]
        dict set pages($w) restore [dict create queue $queue slot {} generation $generation scope $scope document $document]
        queueRestore $w
        controls $w
    }
}

proc ::GX::MathematicsAlgebra::cancelQueuedRestore {w} {
    variable pages
    if {[dict exists $pages($w) restore timer]} {
        after cancel [dict get $pages($w) restore timer]
    }
    dict unset pages($w) restore
}

proc ::GX::MathematicsAlgebra::queueRestore {w {delay idle}} {
    variable pages
    set state [dict get $pages($w) restore]
    if {[dict exists $state timer]} return
    if {[reviewHeld $w]} {
        dict set pages($w) restore waiting 1
        return
    }
    dict unset pages($w) restore waiting
    set callback [list ::GX::MathematicsAlgebra::beginRestore $w [dict get $state generation] \
        [dict get $state scope] [dict get $state document]]
    dict set pages($w) restore timer [after $delay $callback]
}

proc ::GX::MathematicsAlgebra::reviewHeld {w} {
    variable pages
    return [expr {$::GX::SessionWorkspace::leaveReviewDepth ||
        ([info exists pages($w)] && [dict get $pages($w) reviewDepth] > 0)}]
}

proc ::GX::MathematicsAlgebra::workspaceReview {w entering} {
    variable pages
    if {![info exists pages($w)]} return
    dict incr pages($w) reviewDepth [expr {$entering ? 1 : -1}]
    if {!$entering} {reviewChanged $w}
}

proc ::GX::MathematicsAlgebra::reviewChanged {w args} {
    variable pages;variable jobs
    if {![info exists pages($w)] || [reviewHeld $w]} return
    if {[dict exists $pages($w) verificationWaiting]} {
        set id [dict get $pages($w) verificationWaiting]
        dict unset pages($w) verificationWaiting
        if {[info exists jobs($id)]} {
            dict set jobs($id) resumeTimer [after idle [list ::GX::MathematicsAlgebra::resumeVerification $id]]
        }
    }
    if {[dict exists $pages($w) layoutReply]} {
        lassign [dict get $pages($w) layoutReply] token response
        dict unset pages($w) layoutReply
        after idle [list ::GX::MathematicsAlgebra::layoutReady $w $token $response]
    }
    if {[dict exists $pages($w) restore waiting]} {queueRestore $w}
    if {[dict exists $pages($w) layoutWaiting]} {
        dict unset pages($w) layoutWaiting
        after idle [list ::GX::MathematicsAlgebra::layout $w]
    }
}

proc ::GX::MathematicsAlgebra::beginRestore {w generation scope document} {
    variable pages
    variable closing
    if {![info exists pages($w)] || ![dict exists $pages($w) restore generation] ||
        [dict get $pages($w) restore generation] != $generation} return
    dict unset pages($w) restore timer
    if {$closing || $::GX::FunctionGUIRead::closePending || ![winfo exists $w.pages.algebra] ||
        ![info exists ::GX::MathematicsExplorer::ui($w,doc_id)] ||
        $document ne $::GX::MathematicsExplorer::ui($w,doc_id) ||
        [catch {context $w} current] || $scope ne $current} {
        cancelQueuedRestore $w
        return
    }
    if {[reviewHeld $w]} {
        dict set pages($w) restore waiting 1
        return
    }
    if {[catch {::GX::ScientificRead::actorEligible}]} {
        # A nested Tk update can run idle work before the opening actor returns.
        # Keep this same window-owned request pending with its normal Cancel control.
        queueRestore $w 100
        return
    }
    restoreNext $w
}

proc ::GX::MathematicsAlgebra::restoreNext {w} {
    variable pages
    set queue [dict get $pages($w) restore queue]
    if {![llength $queue]} {
        dict unset pages($w) restore
        controls $w
        if {[dict exists $pages($w) displayTitle]} {
            $w.pages.algebra.status configure -text [dict get $pages($w) displayTitle]
        }
        return
    }
    set slot [lindex $queue 0]
    dict set pages($w) restore queue [lrange $queue 1 end]
    dict set pages($w) restore slot $slot
    set proof [dict get $pages($w) operands $slot]
    start $w $slot [dict create action operand dataset_id [dict get $proof dataset_id]]
}

proc ::GX::MathematicsAlgebra::acceptRestoredOperand {w slot proof} {
    variable pages
    if {![dict exists $pages($w) restore]} {return 1}
    set original [dict get $pages($w) operands $slot]
    set row [dict get $original saved_entry]
    if {[dict get $row carrier_sha256] ne [dict get $proof carrier_sha256] ||
        [dict get $row unit] ne [dict get $proof unit_context_sha256] ||
        [dict get $row inputs] ne [dict get $proof notebook_inputs] ||
        [dict get $row provider] ne [dict get $proof provider_id]} {return 0}
    if {[dict get $pages($w) shown] eq $original} {dict set pages($w) shown $proof}
    return 1
}
