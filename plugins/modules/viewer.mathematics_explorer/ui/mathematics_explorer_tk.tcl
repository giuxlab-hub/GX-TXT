# GX-TXT Mathematics Explorer — Tcl/Tk UI; no scientific algorithms or private renderers.
# Script Bridge operation policy: mathematics_explorer_tk.script_bridge_policy.json
# Exact exclusions below are source evidence, not a runtime capability registry.
# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::MathematicsExplorer {
    variable ui
    variable activeWindow .gx_mathematics_explorer
    variable switching 0
}
source [file join [file dirname [info script]] physical_function_graph.tcl]
source [file join [file dirname [info script]] formal_chart_dialog.tcl]
source [file join [file dirname [info script]] .. lib function_to_model_v2.tcl]

proc ::GX::MathematicsExplorer::_status {w message} {
    variable ui
    if {[winfo exists $w]} {set ui($w,status) $message}
}
proc ::GX::MathematicsExplorer::_notify {w message} {
    _status $w $message
    if {[winfo exists $w]} {
        tk_messageBox -parent $w -title {Mathematics Explorer} -icon error -type ok -message $message
    }
}
proc ::GX::MathematicsExplorer::_uiReadState {w} {
    variable ui
    set funcs {}
    for {set i 1} {$i <= 3} {incr i} {
        lappend funcs [dict create id f$i label $ui($w,label$i) preset $ui($w,preset$i) \
            enabled $ui($w,enabled$i) expression $ui($w,expr$i)]
    }
    set s [dict create schema 1 title $ui($w,title) xmin $ui($w,xmin) \
        xmax $ui($w,xmax) samples $ui($w,samples) \
        parameters [dict create a $ui($w,a) b $ui($w,b) c $ui($w,c)] \
        derivative $ui($w,derivative) functions $funcs \
        symbol_units [dict create x $ui($w,unit_x) a $ui($w,unit_a) b $ui($w,unit_b) c $ui($w,unit_c)] \
        output_unit $ui($w,unit_y) view_axes {}]
    if {[info exists ui($w,view_units)] && $ui($w,view_units) eq [list [dict get $s symbol_units] [dict get $s output_unit]]} {
        dict set s view_axes $ui($w,view_axes)
        if {[winfo exists $w.right.plot.native]} {
            set receipt [::GX::PlotDatasetAPIv4::widgetReceipt $w.right.plot.native]
            if {[dict exists $receipt axes]} {dict set s view_axes [dict get $receipt axes]}
        }
    }
    return [validateState $s]
}
proc ::GX::MathematicsExplorer::_uiSetState {w s} {
    variable ui
    set s [validateState $s]
    foreach key {x a b c} {set ui($w,unit_$key) [dict get $s symbol_units $key]}
    set ui($w,unit_y) [dict get $s output_unit]
    set ui($w,view_axes) [dict get $s view_axes];set ui($w,view_units) [list [dict get $s symbol_units] [dict get $s output_unit]]
    if {[winfo exists $w.right.plot.native]} {::GX::PlotDatasetAPIv4::widgetDestroy $w.right.plot.native;destroy $w.right.plot.native}
    set ui($w,updating) 1
    foreach k {title xmin xmax samples derivative} {set ui($w,$k) [dict get $s $k]}
    foreach k {a b c} {
        set ui($w,$k) [dict get $s parameters $k]
        set n [dict get $s parameters $k]
        if {$n >= -10 && $n <= 10} {$w.left.parameters.control.$k.scale set $n}
    }
    set i 0
    foreach fn [dict get $s functions] {
        incr i
        foreach {field key} {label label preset preset enabled enabled expr expression} {
            set ui($w,$field$i) [dict get $fn $key]
        }
    }
    set ui($w,updating) 0
    if {[info exists ui($w,photo)] && $ui($w,photo) ne ""} {
        catch {$w.right.plot.canvas itemconfigure figure -image ""}
        catch {image delete $ui($w,photo)}
        set ui($w,photo) ""
    }
    set ui($w,computed) ""
    set ui($w,computed_state) ""
    set ui($w,integral) {Integration not calculated}
    set ui($w,changed) 0
    _status $w {Model loaded. Plot to evaluate and inspect it.}
}
proc ::GX::MathematicsExplorer::_uiChanged {w} {
    variable ui
    if {![winfo exists $w]} return
    set ui($w,changed) 1
    _uiSchedule $w
}
proc ::GX::MathematicsExplorer::_uiEntryRemember {w entry} {
    variable ui
    if {[winfo exists $entry]} {set ui($w,entry_focus,$entry) [$entry get]}
}
proc ::GX::MathematicsExplorer::_uiEntryApply {w entry callback} {
    _uiEntryRemember $w $entry
    {*}$callback
}
proc ::GX::MathematicsExplorer::_uiEntryFocusOut {w entry callback} {
    variable ui
    if {![winfo exists $entry]} {return}
    # Traversing unchanged fields is presentation, not a model edit. Compare
    # exact entry text; do not normalize or validate away a genuine edit.
    if {[info exists ui($w,entry_focus,$entry)] && $ui($w,entry_focus,$entry) eq [$entry get]} {return}
    _uiEntryApply $w $entry $callback
}
# Modifier keys and menu navigation leave the model untouched. Use a separate
# text snapshot so the numeric-entry focus/validation guard keeps its own state.
proc ::GX::MathematicsExplorer::_uiRememberKeyText {w entry} {
    variable ui
    # A modifier or second key can be pressed before the first key is released.
    if {![info exists ui($w,key_text,$entry)]} {set ui($w,key_text,$entry) [$entry get]}
}
proc ::GX::MathematicsExplorer::_uiApplyKeyText {w entry callback} {
    variable ui
    if {![info exists ui($w,key_text,$entry)]} {return}
    set before $ui($w,key_text,$entry)
    unset ui($w,key_text,$entry)
    if {$before ne [$entry get]} {{*}$callback}
}
proc ::GX::MathematicsExplorer::_uiBindKeyText {w entry callback} {
    set remember [list ::GX::MathematicsExplorer::_uiRememberKeyText $w $entry]
    set apply [list ::GX::MathematicsExplorer::_uiApplyKeyText $w $entry $callback]
    bind $entry <KeyPress> $remember
    bind $entry <KeyRelease> $apply
    bind $entry <FocusOut> +$apply
}
proc ::GX::MathematicsExplorer::_uiEntryBind {w entry callback} {
    bind $entry <FocusIn> [list ::GX::MathematicsExplorer::_uiEntryRemember $w $entry]
    bind $entry <FocusOut> [list ::GX::MathematicsExplorer::_uiEntryFocusOut $w $entry $callback]
    # Explicit Return retains its original action and remembers the committed
    # text, preventing a following FocusOut from submitting it a second time.
    bind $entry <Return> [list ::GX::MathematicsExplorer::_uiEntryApply $w $entry $callback]
}
proc ::GX::MathematicsExplorer::_uiSchedule {w} {
    variable ui
    if {[info exists ui($w,staging)]} return
    if {[info exists ui($w,pending)] && $ui($w,pending) ne ""} {
        after cancel $ui($w,pending)
    }
    # Debounce avoids repeating Octave work for each keystroke.
    set ui($w,pending) [after 900 [list ::GX::MathematicsExplorer::_uiPlot $w]]
}
proc ::GX::MathematicsExplorer::_uiSlider {w parameter value} {
    variable ui
    if {![winfo exists $w] || ([info exists ui($w,updating)] && $ui($w,updating))} return
    set ui($w,$parameter) [format %.17g $value]
    _uiChanged $w
}
proc ::GX::MathematicsExplorer::_uiPreset {w i} {
    variable ui
    set preset $ui($w,preset$i)
    if {$preset ne "Custom"} {set ui($w,expr$i) [dict get [presets] $preset]}
    _uiChanged $w
}
proc ::GX::MathematicsExplorer::_uiExpressionEdited {w i} {
    variable ui
    if {![winfo exists $w]} return
    set preset $ui($w,preset$i)
    if {$preset ne "Custom" && $ui($w,expr$i) ne [dict get [presets] $preset]} {
        set ui($w,preset$i) Custom
    }
    _uiChanged $w
}
proc ::GX::MathematicsExplorer::_uiApplyPlotView {w state} {
    variable ui
    set plot $w.right.plot.native
    set axes [dict get $state view_axes]
    if {$axes ne {}} {
        ::GX::PlotDatasetAPIv4::widgetView $plot restore $axes
        return
    }
    ::GX::PlotDatasetAPIv4::widgetView $plot fit
    # The first automatic frame may arrive after a Workspace Save. Its fitted
    # limits establish the default view against which subsequent gestures compare.
    set receipt [::GX::PlotDatasetAPIv4::widgetDraw $plot]
    set fitted [_uiWorkspaceComparisonState [dict create view_axes [dict get $receipt axes]]]
    set ui($w,default_axes) [dict get $fitted view_axes]
}
proc ::GX::MathematicsExplorer::_uiPlot {w} {
    variable ui
    if {![winfo exists $w]} return
    set ui($w,pending) ""
    if {[catch {
        set state [_uiReadState $w]
        if {$ui($w,session_token) ne [sessionToken]} {error "The Session has changed: close and reopen the viewer."}
        _status $w {Evaluating with NUMERIC_API_v1; preparing native interactive graph...}
        update idletasks
        set result [calculate $state]
        ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v4
        set native [nativeModel $state $result]
        if {[winfo exists $w.right.plot.native]} {
            ::GX::PlotDatasetAPIv4::widgetConfigure $w.right.plot.native $native {prepared_model 1}
        } else {
            ::GX::PlotDatasetAPIv4::widgetCreate $w.right.plot.native $native {prepared_model 1}
            pack $w.right.plot.native -fill both -expand 1
            bind $w.right.plot.native <Button-1> [list [namespace current]::_uiPick $w %x %y]
        }
        _uiApplyPlotView $w $state
        set ui($w,view_units) [list [dict get $state symbol_units] [dict get $state output_unit]]
        set ui($w,computed) $result
        set ui($w,computed_state) $state
        _status $w "[llength [dict get $result series]] trace(s), [dict get $state samples] samples; explicit physical units; public Numeric and native graph."
    } message options]} {
        set ui($w,computed) ""
        set ui($w,computed_state) ""
        catch {$w.right.plot.canvas itemconfigure figure -image ""}
        if {$ui($w,photo) ne ""} {catch {image delete $ui($w,photo)}; set ui($w,photo) ""}
        _status $w "Not evaluated: $message. Previous valid graph, if present, is retained."
    }
}
proc ::GX::MathematicsExplorer::_uiPick {w x y} {
    variable ui
    if {[catch {
        if {$ui($w,session_token) ne [sessionToken]} {error {Point belongs to another Session}}
        set hit [::GX::PlotDatasetAPIv4::widgetHit $w.right.plot.native $x $y]
        if {[dict get $hit hit]&&[dict exists $hit source_row_ordinal]} {
            dict set hit document_id $ui($w,doc_id);set ui($w,last_pick) $hit
            _status $w "[dict get $hit series_id] sample [dict get $hit source_row_ordinal]: x=[dict get $hit x], y=[dict get $hit y]; declared graph units"
        }
    } message]} {_status $w $message}
}
proc ::GX::MathematicsExplorer::_uiEnsureCurrent {w} {
    variable ui
    set state [_uiReadState $w]
    if {$ui($w,computed) eq "" || [dict remove $ui($w,computed_state) view_axes] ne [dict remove $state view_axes]} {
        _uiPlot $w
    }
    if {$ui($w,computed) eq "" || [dict remove $ui($w,computed_state) view_axes] ne [dict remove $state view_axes]} {
        error "Evaluate the current model successfully before this operation."
    }
    return [list $state $ui($w,computed)]
}
proc ::GX::MathematicsExplorer::_uiPublishOnly {w} {variable ui;set ui($w,publish_graph) 0;_uiPublishDialog $w}
proc ::GX::MathematicsExplorer::_uiPublishGraph {w} {variable ui;set ui($w,publish_graph) 1;_uiPublishDialog $w}
proc ::GX::MathematicsExplorer::_uiAnalyze {w} {
    variable ui
    if {[catch {
        set state [_uiReadState $w];set mode $ui($w,analysis_mode)
        if {$mode ni {roots intersections extrema}} {error {Invalid mathematical analysis}}
        if {$ui($w,session_token) ne [sessionToken]} {error {Session changed; reopen this Viewer}}
        if {$ui($w,doc_id) eq {} || [dict remove $state view_axes] ne [dict remove $ui($w,saved_state) view_axes]} {error {Save the current model before managed analysis}}
        if {[info exists ui($w,analysis_job)] && [dict get [::GX::scriptJobDescribe [dict get $ui($w,analysis_job) job_id]] state] ni {COMPLETED FAILED CANCELLED INTERRUPTED}} {error {An analysis is already managed in Jobs; cancel it or wait}}
        set document [::GX::interactiveDocumentRead $ui($w,doc_id)]
        set encoded [binary encode base64 -maxlen 0 [encoding convertto utf-8 $state]]
        # Only inert bounded state is interpolated as Base64. The actual public
        # Numeric Bridge and existing durable Script Job own execution/cancel.
        set code [string map [list @STATE@ $encoded @MODE@ $mode] {
from gxtxt import gxtxt_api_call as call
import base64,json,tkinter,numpy as np
tcl=tkinter.Tcl()
def data_dict(value):
    pairs=tcl.splitlist(value)
    if len(pairs)%2: raise ValueError('Invalid inert state dictionary')
    return dict(zip(pairs[::2],pairs[1::2]))
s=data_dict(base64.b64decode('@STATE@').decode('utf-8'))
f=[data_dict(value) for value in tcl.splitlist(s['functions'])]
if f[0]['enabled']!='1': raise ValueError('Enable Function1 for analysis')
request={'expression':f[0]['expression'],'variable':'x','interval':[float(s['xmin']),float(s['xmax'])],
         'symbols':{k:float(v) for k,v in data_dict(s['parameters']).items()},'symbol_units':data_dict(s['symbol_units']),'mode':'@MODE@'}
if request['mode']=='intersections':
    if f[1]['enabled']!='1': raise ValueError('Enable Function2 for intersections')
    request['expression2']=f[1]['expression']
r=call('NUMERIC_API_v1','expression_analyze',[request,{'output_unit':s['output_unit']}])
def plain(value):
    if hasattr(value,'values'): return np.asarray(value.values).reshape(value.shape).tolist()
    return np.asarray(value).tolist()
text=json.dumps(r,indent=2,default=plain,ensure_ascii=False)
print('GXTXT_MATH_RESULT:'+base64.b64encode(text.encode('utf-8')).decode('ascii'),flush=True)
}]
        set id mathematical_analysis_[clock clicks]
        ::GX::scriptRegistrySave session $id {Mathematical expression analysis} $code [dict create language Python required_apis NUMERIC_API_v1]
        set job [::GX::scriptJobSubmit session:$id {}]
        set ui($w,analysis_job) [dict create job_id [dict get $job id] session_token [sessionToken] \
            document_id $ui($w,doc_id) generation [dict get $document generation] revision [dict get $document revision] source_state [dict remove $state view_axes]]
        $w.top.operations.menu entryconfigure {Cancel calculation} -state normal
        _status $w "Managed mathematical analysis: [dict get $job id]"
        set ui($w,analysis_pending) [after 150 [list [namespace current]::_uiPollAnalysis $w]]
    } message]} {_notify $w $message}
}
proc ::GX::MathematicsExplorer::_uiCancelAnalysis {w} {
    variable ui
    if {![info exists ui($w,analysis_job)]} return
    if {[catch {::GX::scriptJobCancel [dict get $ui($w,analysis_job) job_id]} message]} {_notify $w $message}
}
proc ::GX::MathematicsExplorer::_uiPollAnalysis {w} {
    variable ui
    if {![winfo exists $w]||![info exists ui($w,analysis_job)]} return
    set ui($w,analysis_pending) {}
    set code [catch {
        set ticket $ui($w,analysis_job);set state [::GX::scriptJobDescribe [dict get $ticket job_id]];set phase [dict get $state state]
        if {$phase ni {COMPLETED FAILED CANCELLED INTERRUPTED}} {
            _status $w "Mathematical analysis: $phase"
            set ui($w,analysis_pending) [after 150 [list [namespace current]::_uiPollAnalysis $w]];return
        }
        $w.top.operations.menu entryconfigure {Cancel calculation} -state disabled
        if {$phase ne {COMPLETED}} {_status $w "Mathematical analysis $phase; its actual log remains in Jobs";set ui($w,last_analysis) [dict create state $phase job_id [dict get $ticket job_id]];return}
        if {[sessionToken] ne [dict get $ticket session_token]||$ui($w,doc_id) ne [dict get $ticket document_id]||[dict remove [_uiReadState $w] view_axes] ne [dict get $ticket source_state]} {error {Model or Session changed; completed result remains in Jobs and is not adopted}}
        set document [::GX::interactiveDocumentRead $ui($w,doc_id)]
        if {[dict get $document generation] ne [dict get $ticket generation]||[dict get $document revision] ne [dict get $ticket revision]} {error {Saved model revision changed; completed result remains in Jobs}}
        set log {};set offset 0
        while {1} {
            set chunk [::GX::scriptJobLogRead [dict get $ticket job_id] $offset 65536]
            if {![dict get $chunk available]} {error [dict get $chunk diagnostic]}
            append log [dict get $chunk content];if {[string bytelength $log]>524288} {error {Mathematical result log exceeds bounded inspection size}}
            if {[dict get $chunk eof]} break
            set offset [dict get $chunk next_offset]
        }
        if {![regexp -line {^GXTXT_MATH_RESULT:([A-Za-z0-9+/=]+)$} $log unused encoded]} {error {Completed mathematical Job has no valid result receipt; inspect Jobs}}
        set text [encoding convertfrom utf-8 [binary decode base64 -strict $encoded]]
        set ui($w,last_analysis) [dict create state COMPLETED text $text job_id [dict get $ticket job_id]]
        set d $w.analysis;catch {destroy $d};toplevel $d;wm title $d {Mathematical analysis}
        text $d.value -width 75 -height 20 -wrap word;$d.value insert end $text;$d.value configure -state disabled;pack $d.value -fill both -expand 1
        ttk::button $d.close -text Close -command [list destroy $d];pack $d.close -side bottom
        _status $w {Analysis completed; finite sampling does not prove all solutions}
    } message options]
    if {$code==2} {return -options $options $message}
    if {$code} {
        catch {$w.top.operations.menu entryconfigure {Cancel calculation} -state disabled}
        _status $w $message
    }
}
proc ::GX::MathematicsExplorer::_uiIntegral {w} {
    variable ui
    if {[catch {
        lassign [_uiEnsureCurrent $w] state computed
        set i [integralOfFirst $computed]
        set plan [::GX::unitRegistryArithmeticPlan * [dict get $state symbol_units x] [dict get $state output_unit]]
        set i [expr {$i*[dict get $plan left_scale]*[dict get $plan right_scale]}]
        set ui($w,integral) [format {Integral F1 on [%.7g, %.7g] = %.10g %s (sampled trapezoidal result)} \
            [dict get $state xmin] [dict get $state xmax] $i [dict get $plan output_unit]]
        _status $w $ui($w,integral)
    } message]} {_notify $w $message}
}
proc ::GX::MathematicsExplorer::_uiSave {w} {
    variable ui
    if {[catch {
        set state [_uiReadState $w]
        set notebook [::GX::MathematicsAlgebra::notebookValue $w]
        set properties [::GX::MathematicsAlgebra::workspaceProperties $w $notebook $ui($w,doc_receipt)]
        set properties [::GX::MathematicsPresentation::withWorkspaceLayout $w $properties $ui($w,doc_receipt)]
        if {$ui($w,doc_receipt) eq {} && [info exists ui($w,function_origin)]} {
            set fields [lindex $properties 1]
            dict set fields mathematics.function_source $ui($w,function_origin)
            set properties [list object $fields]
        }
        set receipt [::GX::MathematicsAlgebra::saveNotebook $state $ui($w,doc_receipt) $ui($w,session_token) $ui($w,workspace_name) $properties $notebook]
        if {[info exists ui($w,switch_save)]} {set ui($w,switch_save) $receipt}
        set ui($w,doc_id) [dict get $receipt id]
        set ui($w,doc_receipt) $receipt
        set ui($w,saved_state) $state
        set ui($w,saved_algebra) [::GX::MathematicsAlgebra::authoredEntries $notebook]
        ::GX::MathematicsPresentation::layoutStatus $w 1
        _status $w "Saved Session document: $ui($w,doc_id)"
        if {[catch {::GX::MathematicsAlgebra::adoptSavedCarriers $w $receipt} warning]} {_notify $w "Workspace saved. Notebook Resource refresh needs attention: $warning"}
        if {[dict exists $receipt cleanup_warning]} {_notify $w "Workspace saved. Resource cleanup needs attention: [dict get $receipt cleanup_warning]"}
    } message]} {_notify $w $message; return 0}
    return 1
}
proc ::GX::MathematicsExplorer::_uiNew {w} {
    variable ui
    if {![_uiConfirmDiscard $w]} return
    set ui($w,doc_id) ""
    set ui($w,doc_receipt) {};set ui($w,workspace_name) {}
    _uiSetState $w [initialState]
    set ui($w,saved_state) [_uiReadState $w]
    _uiSchedule $w
}
proc ::GX::MathematicsExplorer::_uiConfirmDiscard {w} {
    variable ui
    if {[dict exists $::GX::SessionWorkspace::adapters $w]} {return [::GX::sessionWorkspaceHostPrepare [dict get $::GX::SessionWorkspace::adapters $w] continuing]}
    if {[catch {set now [_uiReadState $w]}]} {set now changed}
    if {$now eq $ui($w,saved_state)} {return 1}
    set decision [tk_messageBox -parent $w -title {Unsaved mathematics work} \
        -message {The current mathematical model has unsaved changes. Save before continuing?} \
        -icon question -type yesnocancel]
    if {$decision eq "cancel"} {return 0}
    if {$decision eq "yes"} {return [_uiSave $w]}
    return 1
}
proc ::GX::MathematicsExplorer::_uiOpenDialog {w} {
    variable ui
    if {[catch {set docs [listDocuments]} message]} {_notify $w $message; return}
    set d $w.documents
    catch {destroy $d}
    toplevel $d
    wm title $d {Session Mathematics Documents}
    wm geometry $d 510x340
    set caption [expr {[llength $docs] ? {Select a saved Mathematics Explorer document in this Session.} : {This session has no saved Mathematics documents. Use File → Save model to create the first one.}}]
    ttk::label $d.info -text $caption -wraplength 470 -padding 8
    pack $d.info -fill x
    listbox $d.list -exportselection 0 -height 12
    pack $d.list -fill both -expand 1 -padx 8
    set ui($w,document_ids) {}
    foreach doc $docs {
        set id [dict get $doc id]
        lappend ui($w,document_ids) $id
        $d.list insert end "$id     [dict get $doc updated_at]"
    }
    ttk::button $d.open -text Open -command [list ::GX::MathematicsExplorer::_uiOpenSelection $w $d]
    if {![llength $docs]} {$d.open state disabled}
    ttk::button $d.cancel -text Cancel -command [list destroy $d]
    pack $d.cancel $d.open -side right -padx 8 -pady 8
    bind $d.list <Double-1> [list ::GX::MathematicsExplorer::_uiOpenSelection $w $d]
}
proc ::GX::MathematicsExplorer::_uiOpenSelection {w d} {
    variable ui
    if {![winfo exists $d]} return
    set index [lindex [$d.list curselection] 0]
    if {$index eq ""} return
    set id [lindex $ui($w,document_ids) $index]
    if {[catch {_switchWindow [dict create document_id $id] {} 1} message]} {
        _notify $w $message
    }
}
proc ::GX::MathematicsExplorer::_uiPublishDialog {w} {
    variable ui
    if {[catch {_uiEnsureCurrent $w} message]} {_notify $w $message; return}
    set d $w.publish
    catch {destroy $d}
    toplevel $d
    wm title $d {Publish mathematical Dataset}
    set ui($w,output_id) mathematics.explorer.result
    if {![info exists ui($w,publish_graph)]} {set ui($w,publish_graph) 0}
    ttk::label $d.info -padding 8 -text {New Dataset ID (existing scientific data will not be overwritten):}
    ttk::entry $d.entry -textvariable ::GX::MathematicsExplorer::ui($w,output_id) -width 40
    ttk::label $d.hint -padding 8 -text {Variables: x, enabled f1/f2/f3, optional f1_derivative. Explicit checked physical units.}
    ttk::button $d.ok -text Publish -command [list ::GX::MathematicsExplorer::_uiPublishNow $w $d]
    ttk::button $d.cancel -text Cancel -command [list destroy $d]
    pack $d.info $d.entry $d.hint -fill x -padx 8
    pack $d.cancel $d.ok -side right -padx 8 -pady 8
    focus $d.entry
}
proc ::GX::MathematicsExplorer::_uiPublishNow {w d} {
    variable ui
    if {[catch {
        lassign [_uiEnsureCurrent $w] state computed
        if {$ui($w,doc_id) eq "" || $ui($w,saved_state) ne $state} {
            error "Save the current mathematical model before publishing."
        }
        if {$ui($w,publish_graph)} {
            set published [publishGraph $state $computed $ui($w,doc_id) $ui($w,session_token) $ui($w,output_id)]
        } else {set published [publishComputed $state $computed $ui($w,doc_id) $ui($w,session_token) $ui($w,output_id)]}
        set ui($w,last_publication) $published
        destroy $d
        _status $w "Published canonical Dataset: $ui($w,output_id)"
    } message]} {_notify $w $message}
}
proc ::GX::MathematicsExplorer::_uiClose {w} {
    variable ui
    if {![winfo exists $w]} return
    if {![_uiConfirmDiscard $w]} return
    _uiDispose $w
}
proc ::GX::MathematicsExplorer::_uiDispose {w} {
    variable ui
    if {[info exists ui($w,pending)] && $ui($w,pending) ne ""} {catch {after cancel $ui($w,pending)}}
    if {[info exists ui($w,photo)] && $ui($w,photo) ne ""} {catch {image delete $ui($w,photo)}}
    catch {::GX::PlotDatasetAPIv4::widgetDestroy $w.right.plot.native}
    destroy $w
    foreach key [array names ui "$w,*"] {unset ui($key)}
}
proc ::GX::MathematicsExplorer::_uiDestroyed {w actual} {
    variable ui
    if {$actual ne $w} return
    if {[info exists ui($w,pending)]&&$ui($w,pending) ne {}} {after cancel $ui($w,pending)}
    if {[info exists ui($w,analysis_pending)]&&$ui($w,analysis_pending) ne {}} {after cancel $ui($w,analysis_pending)}
    catch {::GX::PlotDatasetAPIv4::widgetDestroy $w.right.plot.native}
    array unset ui $w,*
}
proc ::GX::MathematicsExplorer::open {{context {}}} {
    return [dict get [_switchWindow $context {}] window]
}
proc ::GX::MathematicsExplorer::_switchWindow {context expected {reload 0}} {
    variable ui
    variable activeWindow
    variable switching
    package require Tk
    set token [sessionToken]
    set requested [::GX::datasetPublicationV2DictDefault $context workspace_id \
        [::GX::datasetPublicationV2DictDefault $context document_id {}]]
    set copying [dict exists $context function_copy]
    if {$copying} {
        if {$requested ne {new} || [llength [dict get $context function_copy]] != 2} {
            error {An editable Function copy requires a new Mathematics Workspace.}
        }
        lassign [dict get $context function_copy] sourceViewer sourceRead
    }
    set old {}
    if {[winfo exists $activeWindow]} {
        set old $activeWindow
        if {$ui($old,session_token) ne $token} {error {Existing Mathematics Explorer is bound to another Session. Close it first.}}
        if {!$reload && ($requested eq {} || $requested eq $ui($old,doc_id))} {
            raise $old; focus $old; return [dict create accepted 1 window $old]
        }
    }
    if {$switching} {error {A Mathematics Workspace transition is already in progress.}}
    set switching 1
    try {
        if {$old ne {}} {::GX::MathematicsAlgebra::workspaceReview $old 1}
        set state {};set receipt {};set notebook {}
        if {$copying} {
            lassign [::GX::FunctionViewer::editableCopySource $sourceViewer $sourceRead] source origin
            set state [projectFunctionToState2 $source]
        } elseif {$requested ni {{} new}} {
            set state [readDocument $requested $token receipt]
            set notebook [::GX::MathematicsAlgebra::readNotebook $receipt]
            if {$expected ne {}} {::GX::_workspaceHostValidateReceipt $expected}
        }
        if {$old ne {}} {
            set oldWindow [winfo id $old]
            if {$receipt ne {} && $requested eq $ui($old,doc_id)} {set ui($old,switch_save) {}}
            if {![_uiConfirmDiscard $old]} {
                if {$copying} {return -code error -errorcode {GXTXT MATHEMATICS CANCELLED} {Workspace copy cancelled.}}
                return [dict create accepted 0 window $old]
            }
            if {$token ne [sessionToken] || ![winfo exists $old] || [winfo id $old] ne $oldWindow} {
                error {The current Mathematics editor changed during Workspace review.}
            }
            # Only a Save acknowledged by this review may advance the selected revision.
            if {[info exists ui($old,switch_save)] && $ui($old,switch_save) ne {}} {
                set saved $ui($old,switch_save)
                if {[dict get $saved id] ne $requested || [dict get $saved generation] ne [dict get $receipt generation]} {
                    error {The selected Mathematics Workspace was replaced. Select it again.}
                }
                set state [readDocument $requested $token receipt]
                if {[dict get $saved revision] != [dict get $receipt revision] || [dict get $saved generation] ne [dict get $receipt generation]} {
                    error {The saved Mathematics Workspace changed during review. Select it again.}
                }
                set notebook [::GX::MathematicsAlgebra::readNotebook $receipt]
            }
        }
        if {$receipt ne {}} {
            set stamp [::GX::_workspaceHostReceipt $requested]
            foreach field {id generation revision provider_id} {
                if {[dict get $stamp $field] ne [dict get $receipt $field]} {error {The selected Mathematics Workspace changed. Select it again.}}
            }
        }
        # Keep the live editor, including invalid draft text and its pending
        # scientific work, until every synchronous step of restoration succeeds.
        set w .gx_mathematics_explorer
        if {$old eq $w} {set w .gx_mathematics_explorer_next}
        if {[winfo exists $w]} {error {The destination Mathematics window is already in use.}}
        set ui($w,staging) 1
        try {
            _buildWindow $w $context $token $state $receipt $notebook
            if {$copying} {
                set ui($w,function_origin) $origin
                _status $w {Editable copy of a published Function. Choose File → Save model to keep this Workspace.}
            }
            if {$token ne [sessionToken]} {error {Session changed during Mathematics Workspace restoration.}}
            if {$receipt ne {}} {::GX::_workspaceHostValidateReceipt $stamp}
            if {$old ne {} && [winfo ismapped $old]} {
                wm geometry $w [wm geometry $old]
                if {![catch {wm attributes $old -zoomed} zoomed] && $zoomed} {
                    wm attributes $w -zoomed 1
                }
            }
            if {$old ne {}} {
                ::GX::MathematicsAlgebra::workspaceReview $w 1
                _mUiDrainCalculations $old
                if {$token ne [sessionToken] || ![winfo exists $old] || [winfo id $old] ne $oldWindow} {
                    error {The original Mathematics editor changed during calculation retirement.}
                }
                if {$receipt ne {}} {::GX::_workspaceHostValidateReceipt $stamp}
            }
            if {$copying} {::GX::FunctionViewer::copyEntry $sourceViewer $sourceRead}
            wm deiconify $w
        } on error {reason options} {
            if {[winfo exists $w]} {_uiDispose $w}
            return -options $options $reason
        } finally {
            unset -nocomplain ui($w,staging)
        }
        set activeWindow $w
        if {$old ne {}} {
            _uiDisposeLegacy $old
            ::GX::MathematicsAlgebra::workspaceReview $w 0
        }
        _uiSchedule $w
        return [dict create accepted 1 window $w]
    } finally {
        set switching 0
        if {$old ne {}} {
            unset -nocomplain ui($old,switch_save)
            ::GX::MathematicsAlgebra::workspaceReview $old 0
        }
    }
}
proc ::GX::MathematicsExplorer::_buildWindow {w context token restored receipt notebook} {
    variable ui
    toplevel $w
    wm withdraw $w
    wm title $w {GX-TXT | Mathematics Explorer}
    wm geometry $w 1240x780
    wm minsize $w 1000 620
    set ui($w,session_token) $token
    set ui($w,doc_id) ""; set ui($w,photo) ""; set ui($w,pending) ""
    set ui($w,doc_receipt) {};set ui($w,workspace_name) [::GX::datasetPublicationV2DictDefault $context workspace_name {}]
    set ui($w,saved_state) [initialState]
    set ui($w,status) {Choose a function and parameters, then Plot.}
    set ui($w,integral) {Integral not calculated}

    ttk::frame $w.top -padding 8; pack $w.top -fill x
    _mUiToolbar $w
    $w.top.publish.menu add command -label {Create a formal chart Function…} -command [list ::GX::FormalChartDialog::open $w]
    ttk::panedwindow $w.pane -orient horizontal
    pack $w.pane -fill both -expand 1 -padx 8 -pady 4
    ttk::frame $w.left -padding 4
    ttk::frame $w.right -padding 4
    $w.pane add $w.left -weight 2
    $w.pane add $w.right -weight 3

    _uiBuildLegacyControls $w

    ttk::frame $w.right.title
    pack $w.right.title -fill x -pady {0 5}
    ttk::label $w.right.title.label -text {Plot title:}
    ttk::entry $w.right.title.entry -textvariable ::GX::MathematicsExplorer::ui($w,title)
    pack $w.right.title.label -side left
    pack $w.right.title.entry -fill x -expand 1 -side left -padx 4
    _uiBindKeyText $w $w.right.title.entry [list ::GX::MathematicsExplorer::_uiChanged $w]
    ttk::labelframe $w.right.plot -text {Interactive native mathematical graph} -padding 6
    pack $w.right.plot -fill both -expand 1
    ttk::label $w.right.caption -text {Wheel zooms, middle drag pans, double-click fits. Save model retains the exact viewport. Publication freezes a separate canonical Dataset and Graph.} -wraplength 680
    pack $w.right.caption -fill x -pady 6
    bind $w.right.caption <Configure> {
        set wrap [expr {max(1, %w - 8)}]
        if {[%W cget -wraplength] != $wrap} {%W configure -wraplength $wrap}
    }
    ttk::label $w.status -textvariable ::GX::MathematicsExplorer::ui($w,status) -anchor w -padding 8
    pack $w.status -fill x
    wm protocol $w WM_DELETE_WINDOW [list ::GX::MathematicsExplorer::_uiClose $w]
    bind $w <Destroy> [list ::GX::MathematicsExplorer::_uiDestroyed $w %W]

    _uiSetState $w [initialState2]
    set ui($w,saved_algebra) {}
    set ui($w,saved_state) [_uiReadState $w]
    if {$restored ne {}} {_uiSetState $w $restored}
    if {$receipt ne {}} {
        set ui($w,doc_id) [dict get $receipt id]
        set ui($w,doc_receipt) $receipt;set ui($w,workspace_name) [dict get $receipt name]
        set ui($w,saved_state) $restored
    }
    ttk::menubutton $w.top.workspace -text Workspace -underline 0 -menu $w.top.workspace.menu
    menu $w.top.workspace.menu -tearoff 0
    pack $w.top.workspace -side left -padx 3
    _mUiWorkspaceMenu $w
    ::GX::MathematicsPresentation::graphAttach $w
    set study $w.pages.study
    ttk::button $study.piecewise -text {Study a piecewise Function…} -command [list ::GX::PiecewiseStudy::openStudy $w]
    pack $study.piecewise -anchor w -pady {5 0}
    if {[winfo manager $study.report] eq {pack}} {pack configure $study.piecewise -before $study.report}
    ttk::button $study.acceptedFit -text {Study a fitted polynomial…} -command [list ::GX::PiecewiseStudy::openStudy $w accepted_fit]
    pack $study.acceptedFit -after $study.piecewise -anchor w -pady {5 0}
    ttk::button $study.physicalFunctionGraph -text {Graph a saved physical Function…} -command [list ::GX::PhysicalFunctionGraph::open $w]
    pack $study.physicalFunctionGraph -after $study.piecewise -anchor w -pady {5 0}
    ttk::button $study.surface -text {Study a physical surface…} -command [list ::GX::PiecewiseStudy::openStudy $w surface]
    pack $study.surface -after $study.piecewise -anchor w -pady {5 0}
    ttk::button $study.rlc -text {Series RLC frequency response…} -command [list ::GX::PiecewiseStudy::openStudy $w rlc]
    pack $study.rlc -after $study.surface -anchor w -pady {5 0}
    ttk::button $study.parallelRlc -text {Parallel RLC current response…} -command [list ::GX::PiecewiseStudy::openStudy $w rlc parallel_rlc]
    pack $study.parallelRlc -after $study.rlc -anchor w -pady {5 0}
    ttk::button $study.continuousTransfer -text {Continuous transfer response…} -command [list ::GX::PiecewiseStudy::openStudy $w rlc continuous_tf]
    pack $study.continuousTransfer -after $study.parallelRlc -anchor w -pady {5 0}
    ttk::button $study.trigonometry -text {Trigonometry and plane geometry…} -command [list ::GX::PiecewiseStudy::openStudy $w trigonometry]
    pack $study.trigonometry -after $study.continuousTransfer -anchor w -pady {5 0}
    ttk::button $study.fourier -text {Fourier partial sums…} -command [list ::GX::PiecewiseStudy::openStudy $w fourier]
    pack $study.fourier -after $study.trigonometry -anchor w -pady {5 0}
    ttk::button $study.variational -text {Lagrangian action and residual…} -command [list ::GX::PiecewiseStudy::openStudy $w variational]
    pack $study.variational -after $study.fourier -anchor w -pady {5 0}
    ttk::button $study.laplace -text {Unilateral Laplace transform…} -command [list ::GX::PiecewiseStudy::openStudy $w laplace]
    ttk::button $study.legendre -text {Legendre transform at one state…} -command [list ::GX::PiecewiseStudy::openStudy $w legendre]
    pack $study.legendre -after $study.variational -anchor w -pady {5 0}
    ttk::button $study.variationalFormal -text {Declare quadratic Lagrangian or Hamiltonian…} -command [list ::GX::PiecewiseStudy::openStudy $w variational_formal]
    pack $study.variationalFormal -after $study.legendre -anchor w -pady {5 0}
    pack $study.laplace -after $study.variationalFormal -anchor w -pady {5 0}
    if {$notebook ne {}} {
        ::GX::MathematicsAlgebra::restoreNotebook $w $notebook
        set ui($w,saved_algebra) [::GX::MathematicsAlgebra::currentAuthoredEntries $w]
    }
    ::GX::documentationBrowserAttachViewerHelp viewer.mathematics_explorer mathematics_explorer $w
    if {[winfo exists $w.top.gxHelp]} {$w.top.gxHelp configure -underline 0}
    ::GX::sessionWorkspaceViewerTitle $w {Mathematics Explorer} [list set ::GX::MathematicsExplorer::ui($w,doc_id)]
    return $w
}
proc ::GX::MathematicsExplorer::_workspaceDirty {w} {
    variable ui
    if {[info exists ui($w,function_origin)] && $ui($w,doc_receipt) eq {}} {return 1}
    if {[catch {
        set state [_uiWorkspaceComparisonState [_uiReadState $w]]
        set saved [_uiWorkspaceComparisonState $ui($w,saved_state)]
        if {[dict get $saved view_axes] eq {} && [info exists ui($w,default_axes)] &&
            [dict get $state view_axes] eq $ui($w,default_axes)} {
            dict set state view_axes {}
        }
    }]} {return 1}
    # Workspace records have named fields. A restored record may enumerate
    # those fields differently from the widgets while preserving every value.
    if {$state ne $saved} {
        if {[dict size $state] != [dict size $saved]} {return 1}
        dict for {key value} $state {
            if {![dict exists $saved $key] || $value ne [dict get $saved $key]} {return 1}
        }
    }
    set now [::GX::MathematicsAlgebra::currentAuthoredEntries $w]
    if {$now eq {} || $ui($w,saved_algebra) eq {}} {return [expr {$now ne $ui($w,saved_algebra)}]}
    return [expr {![::GX::workspaceNative typed_equivalent $now $ui($w,saved_algebra)]}]
}
proc ::GX::MathematicsExplorer::_uiWorkspaceComparisonState {state} {
    if {![dict exists $state view_axes]} {return $state}
    set axes {}
    foreach axis [dict get $state view_axes] {
        # Mathematics supplies no custom tick inputs. These fields are native
        # draw receipts, regenerated from the current device rectangle.
        set axis [dict remove $axis plot_rect ticks]
        if {![dict exists $axis requested_limits]} {
            dict set axis requested_limits [dict get $axis limits]
        }
        # The original native restore uses requested limits. Equal-aspect
        # effective bounds can expand with device size without a new intent.
        if {[dict exists $axis aspect] && [dict get $axis aspect] eq {xy_equal}} {
            dict set axis limits [dict get $axis requested_limits]
        }
        set ordered {}
        foreach key [lsort [dict keys $axis]] {dict set ordered $key [dict get $axis $key]}
        lappend axes $ordered
    }
    return [dict replace $state view_axes $axes]
}
proc ::GX::MathematicsExplorer::_workspaceSave {w} {if {![_uiSave $w]} {error {Mathematics Workspace was not saved}}}
proc ::GX::MathematicsExplorer::_workspacePrepare {w action} {variable ui;if {$ui($w,session_token) ne [sessionToken]} {error {Session changed; reopen Mathematics Explorer}}}
proc ::GX::MathematicsExplorer::_workspaceMetadataAdvanced {w before after} {
    variable ui;set held $ui($w,doc_receipt)
    if {$held eq {}} return
    foreach field {id generation revision} {if {[dict get $held $field] ne [dict get $before $field]} return}
    set ui($w,doc_receipt) $after;set ui($w,workspace_name) [dict get $after name]
}
proc ::GX::MathematicsExplorer::_workspaceCallbacks {w} {
    return [dict create current [list set ::GX::MathematicsExplorer::ui($w,doc_id)] \
        save [list ::GX::MathematicsExplorer::_workspaceSave $w] \
        close [list ::GX::MathematicsExplorer::_uiClose $w] \
        discard [list ::GX::MathematicsExplorer::_uiDispose $w] \
        open ::GX::MathematicsExplorer::open switch_workspace ::GX::MathematicsExplorer::_switchWindow \
        dirty [list ::GX::MathematicsExplorer::_workspaceDirty $w] \
        prepare [list ::GX::MathematicsExplorer::_workspacePrepare $w] \
        review [list ::GX::MathematicsAlgebra::workspaceReview $w] \
        metadata_advanced [list ::GX::MathematicsExplorer::_workspaceMetadataAdvanced $w]]
}
proc ::GX::MathematicsExplorer::viewerDispatch {action scene} {
    if {$action ni {open rerender}} {error "Unsupported viewer dispatch '$action'."}
    set context [expr {[dict exists $scene open_context] ? [dict get $scene open_context] : [dict create]}]
    return [open $context]
}

proc ::GX::MathematicsExplorer::_uiBuildLegacyControls {w} {
    variable ui
    ttk::labelframe $w.left.functions -text {Functions — select, then edit expression} -padding 8
    pack $w.left.functions -fill x -pady {0 6}
    for {set i 1} {$i <= 3} {incr i} {
        ttk::frame $w.left.functions.f$i
        pack $w.left.functions.f$i -fill x -pady 5
        set row $w.left.functions.f$i
        ttk::checkbutton $row.on -text F$i -variable ::GX::MathematicsExplorer::ui($w,enabled$i) \
            -command [list ::GX::MathematicsExplorer::_uiChanged $w]
        ttk::entry $row.label -width 18 -textvariable ::GX::MathematicsExplorer::ui($w,label$i)
        ttk::combobox $row.preset -state readonly -width 12 -values [dict keys [presets]] \
            -textvariable ::GX::MathematicsExplorer::ui($w,preset$i)
        ttk::entry $row.expr -textvariable ::GX::MathematicsExplorer::ui($w,expr$i)
        pack $row.on -side left
        pack $row.label -side left -padx 3
        pack $row.preset -side left -padx 3
        pack $row.expr -fill x -expand 1 -padx 3
        bind $row.preset <<ComboboxSelected>> [list ::GX::MathematicsExplorer::_uiPreset $w $i]
        _uiBindKeyText $w $row.expr [list ::GX::MathematicsExplorer::_uiExpressionEdited $w $i]
        _uiBindKeyText $w $row.label [list ::GX::MathematicsExplorer::_uiChanged $w]
    }
    ttk::label $w.left.syntax -text {Supported: x, a/b/c, pi; + - * / ^; sin cos tan exp log log10 sqrt abs. Real results only.} -wraplength 480
    pack $w.left.syntax -fill x -pady {0 8}

    ttk::labelframe $w.left.parameters -text {Parameters — numeric field or slider [-10, 10]} -padding 8
    pack $w.left.parameters -fill x -pady {0 6}
    ttk::frame $w.left.parameters.control
    pack $w.left.parameters.control -fill x
    foreach p {a b c} {
        ttk::frame $w.left.parameters.control.$p
        set row $w.left.parameters.control.$p
        pack $row -fill x -pady 3
        ttk::label $row.name -text $p -width 3
        ttk::entry $row.entry -width 10 -textvariable ::GX::MathematicsExplorer::ui($w,$p)
        ttk::scale $row.scale -from -10 -to 10 -orient horizontal \
            -command [list ::GX::MathematicsExplorer::_uiSlider $w $p]
        pack $row.name $row.entry -side left -padx 2
        pack $row.scale -side left -fill x -expand 1 -padx 6
        _uiEntryBind $w $row.entry [list ::GX::MathematicsExplorer::_uiChanged $w]
    }
    ttk::labelframe $w.left.domain -text {Domain and numerical sampling} -padding 8
    pack $w.left.domain -fill x -pady {0 6}
    ttk::labelframe $w.left.units -text {Explicit units (1 = dimensionless)} -padding 6
    pack $w.left.units -fill x -pady 4
    foreach key {x a b c y} {
        ttk::frame $w.left.units.$key
        ttk::label $w.left.units.$key.label -text $key
        ttk::entry $w.left.units.$key.entry -width 8 -textvariable ::GX::MathematicsExplorer::ui($w,unit_$key)
        pack $w.left.units.$key -side left -padx 3
        pack $w.left.units.$key.label $w.left.units.$key.entry -side left
        bind $w.left.units.$key.entry <Return> [list ::GX::MathematicsExplorer::_uiChanged $w]
    }
    set ui($w,analysis_mode) roots
    ttk::combobox $w.left.mode -state readonly -values {roots intersections extrema} -textvariable ::GX::MathematicsExplorer::ui($w,analysis_mode)
    pack $w.left.mode -fill x -pady 3
    foreach {field caption} {xmin {X min} xmax {X max} samples Samples} {
        ttk::frame $w.left.domain.$field
        set row $w.left.domain.$field
        pack $row -side left -padx 8
        ttk::label $row.label -text $caption
        ttk::entry $row.value -textvariable ::GX::MathematicsExplorer::ui($w,$field) -width 10
        pack $row.label $row.value -side left -padx 2
        _uiEntryBind $w $row.value [list ::GX::MathematicsExplorer::_uiChanged $w]
    }
    ttk::checkbutton $w.left.derivative -text {Show sampled derivative of F1} \
        -variable ::GX::MathematicsExplorer::ui($w,derivative) \
        -command [list ::GX::MathematicsExplorer::_uiChanged $w]
    pack $w.left.derivative -anchor w -pady 8
    ttk::label $w.left.scope -text {Real functions with explicit units; Analyze uses F1 (and F2 for intersections). Roots/extrema use bounded sampling and public solvers; completeness and uncertainty are not guaranteed.} -wraplength 490
    pack $w.left.scope -fill x -pady 7
    ttk::label $w.left.integral -textvariable ::GX::MathematicsExplorer::ui($w,integral) -wraplength 500
    pack $w.left.integral -fill x -pady 7

}

source [file join [file dirname [info script]] mathematics_model_tk.tcl]
source [file join [file dirname [info script]] mathematics_presentation_tk.tcl]
source [file join [file dirname [info script]] mathematics_graph_presentation_tk.tcl]
