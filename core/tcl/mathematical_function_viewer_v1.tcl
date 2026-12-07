# SPDX-License-Identifier: GPL-3.0-or-later
# Registered read-only Function Viewer; the existing editor remains separate.
namespace eval ::GX::FunctionViewer {variable windows {};variable serial 0}
proc ::GX::FunctionViewer::current {token} {expr {![catch {::GX::FunctionGUIRead::current $token}]}}
proc ::GX::FunctionViewer::backend {operation scene} {
    variable windows;variable serial
    if {$operation ne {open}} {error {Reopen the canonical Function Dataset to refresh this read-only view}}
    set task [info coroutine]
    if {![dict exists $::GX::ScientificRead::openTasks $task function_intent]} {error {Open Function Datasets through their canonical Dataset Open action}}
    set token [dict get $::GX::ScientificRead::openTasks $task function_intent]
    set entry [::GX::FunctionGUIRead::current $token]
    if {[dict get $scene open_context dataset_id] ne [dict get $entry id] || [dict size $windows]>=8} {error {Close a Function Viewer before opening another}}
    set revision [dict get $entry revision]
    set w .functionDataset[incr serial]
    toplevel $w;wm title $w {Mathematical function};wm geometry $w 1050x760;wm minsize $w 640 480
    dict set windows $w [dict create token $token phase loading layout_request {}]
    try {
        ttk::frame $w.header -padding 10
        ttk::label $w.header.title -text {Mathematical function} -font TkHeadingFont
        ttk::label $w.header.status -text {Reading the canonical function…} -anchor w -justify left -wraplength 440
        ::bind $w.header.status <Configure> {
            if {[%W cget -wraplength] != max(1, %w - 4)} {
                %W configure -wraplength [expr {max(1, %w - 4)}]
            }
        }
        ttk::button $w.header.close -text Close -command [list destroy $w]
        ttk::button $w.header.editCopy -text {Create editable Workspace…} -state disabled \
            -command [list ::GX::FunctionViewer::requestEditableCopy $w]
        pack $w.header.close -side right
        pack $w.header.editCopy -side right -padx 6
        pack $w.header.title -anchor w
        pack $w.header.status -fill x
        pack $w.header -fill x
        ttk::notebook $w.pages
        ttk::frame $w.pages.formula
        ::GX::MathematicalCanvas::create $w.pages.formula.canvas
        ::GX::FunctionSnippet::mount $w
        pack $w.pages.formula.canvas -fill both -expand 1
        $w.pages add $w.pages.formula -text Formula
        foreach {page title} {details {Scientific details} latex LaTeX provenance Provenance technical {Technical data}} {
            ttk::frame $w.pages.$page
            if {$page eq {latex}} {
                # The geometry container must be below the sibling button it manages.
                ttk::frame $w.pages.latex.actions
                ttk::button $w.pages.latex.copy -text "Copy $title" -state disabled \
                    -command [list ::GX::FunctionSnippet::fromViewer $w copy]
                ttk::button $w.pages.latex.actions.export -text {Export LaTeX snippet…} -state disabled \
                    -command [list ::GX::FunctionSnippet::fromViewer $w export]
                pack $w.pages.latex.copy $w.pages.latex.actions.export -in $w.pages.latex.actions -side left -padx 3
                pack $w.pages.latex.actions -side bottom -anchor w -padx 6 -pady 5
            } else {
                ttk::button $w.pages.$page.copy -text "Copy $title" -state disabled \
                    -command [list ::GX::FunctionViewer::copyPage $w $page]
                pack $w.pages.$page.copy -side bottom -anchor w -padx 8 -pady 6
            }
            text $w.pages.$page.text -wrap word -font TkTextFont -state disabled -takefocus 1 \
                -padx 12 -pady 10 \
                -yscrollcommand [list $w.pages.$page.scroll set]
            $w.pages.$page.text tag configure heading -font TkHeadingFont -spacing1 10 -spacing3 5
            $w.pages.$page.text tag configure label -font TkTextFont -spacing1 4
            ::bind $w.pages.$page.text <Control-a> [list ::GX::FunctionViewer::selectAll $w.pages.$page.text]
            ttk::scrollbar $w.pages.$page.scroll -command [list $w.pages.$page.text yview]
            if {$page eq {technical}} {
                $w.pages.$page.text configure -wrap none -font TkFixedFont -xscrollcommand [list $w.pages.$page.x set]
                ttk::scrollbar $w.pages.$page.x -orient horizontal -command [list $w.pages.$page.text xview]
                pack $w.pages.$page.x -side bottom -fill x
            }
            pack $w.pages.$page.scroll -side right -fill y
            pack $w.pages.$page.text -fill both -expand 1
            $w.pages add $w.pages.$page -text $title
        }
        pack $w.pages -fill both -expand 1 -padx 10 -pady {0 10}
        ::bind $w.pages <<NotebookTabChanged>> [list ::GX::FunctionViewer::technical $w]
        ::bind $w.pages.formula.canvas <<MathematicalCanvasLayoutRequested>> [list ::GX::FunctionViewer::requestLayout $w]
        ::bind $w <Destroy> +[list ::GX::FunctionViewer::destroyed $w %W]
        ::bind $w <Escape> [list destroy $w]
        wm protocol $w WM_DELETE_WINDOW [list destroy $w]
        ::GX::FunctionGUIRead::bind $token $w $revision
        # Return through the original Module context before managed readiness.
        after 0 [list ::GX::FunctionViewer::start $w $token $revision]
    } on error {message options} {
        destroy $w
        return -options $options $message
    }
    return $w
}
proc ::GX::FunctionViewer::start {w token revision} {
    if {[catch {::GX::FunctionGUIRead::start $token $w $revision [list ::GX::FunctionViewer::completed $w]} reason]} {
        failed $w $token $reason
    }
}
proc ::GX::FunctionViewer::failed {w token reason} {
    variable windows
    if {[dict exists $windows $w] && [winfo exists $w] &&
        [dict get $windows $w token] eq $token && [dict get $windows $w phase] ne {retired}} {
        dict set windows $w phase refused
        $w.header.status configure -text $reason
    }
    ::GX::FunctionGUIRead::finishPresentation $token
}
proc ::GX::FunctionViewer::completed {w token response} {
    variable windows
    if {![dict get $response ok]} {failed $w $token [dict get $response error];return}
    if {[catch {
        set entry [::GX::FunctionGUIRead::current $token]
        dict set windows $w proof [dict get $response function_read_result]
        dict set windows $w job [dict get $response job_id]
        set read [::GX::ScientificRead::request revision [dict get $entry context session] [list [dict get $entry id]] \
            [list ::GX::FunctionViewer::current $token] [list ::GX::FunctionViewer::revisionReady $w $token]]
        dict set windows $w revision_request $read
        dict set ::GX::FunctionGUIRead::intents $token presentation_reads [list $read]
    } reason]} {failed $w $token $reason}
}
proc ::GX::FunctionViewer::setText {widget value} {
    $widget configure -state normal;$widget delete 1.0 end;$widget insert 1.0 $value;$widget configure -state disabled
}
proc ::GX::FunctionViewer::selectAll {widget} {
    $widget tag add sel 1.0 end-1c
    return -code break
}
proc ::GX::FunctionViewer::copyPage {w page} {
    variable windows
    if {![dict exists $windows $w] || ![winfo exists $w.pages.$page.text]} return
    clipboard clear -displayof $w
    clipboard append -displayof $w [$w.pages.$page.text get 1.0 end-1c]
}
proc ::GX::FunctionViewer::sections {widget sections} {
    if {[llength $sections]>32} {error {Readable Function section count exceeds its profile}}
    # Validate all bounded literal rows before changing the visible document.
    set count 0;set bytes 0
    foreach section $sections {
        set title [dict get $section title]
        if {[string length $title]>256} {error {Invalid readable section title}}
        foreach row [dict get $section rows] {
            incr count
            incr bytes [string bytelength [dict get $row label]]
            incr bytes [string bytelength [dict get $row value]]
            if {$count>512 || $bytes>1048576 || [string bytelength [dict get $row value]]>16384} {error {Readable Function rows exceed their profile}}
        }
    }
    $widget configure -state normal;$widget delete 1.0 end
    foreach section $sections {
        $widget insert end "[dict get $section title]\n" heading
        foreach row [dict get $section rows] {
            $widget insert end "[dict get $row label]: " label
            $widget insert end "[dict get $row value]\n"
        }
        $widget insert end \n
    }
    $widget configure -state disabled;$widget yview moveto 0
}
proc ::GX::FunctionViewer::technical {w} {
    variable windows
    if {![dict exists $windows $w typed] || ![winfo exists $w] ||
        [$w.pages select] ne "${w}.pages.technical" || [dict exists $windows $w technical_loaded]} return
    set token [dict get $windows $w token]
    if {![current $token]} return
    set data [::GX::nativeWorkspaceJsonEncode [dict get $windows $w typed]]
    dict set windows $w technical_loaded 1;dict set windows $w technical_data $data
    setText $w.pages.technical.text {}
    dict set windows $w technical_after [after 0 [list ::GX::FunctionViewer::technicalChunk $w 0]]
}
proc ::GX::FunctionViewer::technicalChunk {w offset} {
    variable windows
    if {![dict exists $windows $w] || ![winfo exists $w]} return
    if {![current [dict get $windows $w token]]} {dict unset windows $w technical_data;return}
    set data [dict get $windows $w technical_data]
    $w.pages.technical.text configure -state normal
    $w.pages.technical.text insert end [string range $data $offset [expr {$offset+8191}]]
    $w.pages.technical.text configure -state disabled
    incr offset 8192
    if {$offset<[string length $data]} {
        dict set windows $w technical_after [after 1 [list ::GX::FunctionViewer::technicalChunk $w $offset]]
    } else {
        dict unset windows $w technical_data;dict unset windows $w technical_after
        $w.pages.technical.copy configure -state normal
    }
}
proc ::GX::FunctionViewer::admittedArtifact {token job proof} {
    set entry [::GX::FunctionGUIRead::current $token]
    if {[dict get $entry job] ne $job || [dict get $entry terminal state] ne {COMPLETED} ||
        [dict get $entry terminal function_read_validation] ne {verified} ||
        [dict get $entry terminal function_read_result] ne $proof} {error {The Function read does not match its verified Job receipt}}
    foreach {key value} [list request_id $token dataset_id [dict get $entry id] dataset_revision [dict get $entry revision] \
        unit_context_sha256 [dict get $entry context unit fingerprint_sha256]] {
        if {[dict get $proof $key] ne $value} {error {The original Function read receipt changed}}
    }
    set profile [::GX::FunctionGUIRead::profilePath [dict get $proof provider_id]]
    if {[dict get $proof profile_sha256] ne [::GX::sha256File $profile]} {error {The Function profile changed before presentation}}
    set path [file join [dict get $entry context session] analysis scripts $job function.gxmf]
    set captured [::GX::_datasetBinaryObjectCapture $path 16777280]
    set bytes [dict get $captured bytes]
    if {[string length $bytes]!=[dict get $proof carrier_byte_count] ||
        [::GX::NativeDocument::snapshotCache digest $bytes] ne [dict get $proof carrier_sha256]} {error {Consumed Function bytes differ from the original admitted Job artifact}}
    # No second pathname read becomes this held-byte proof. Both the native
    # decoder and off-Tk layout receive exactly these freshly hashed bytes.
    set typed [::GX::nativeWorkspaceJsonDecode [::GX::workspaceNative mathematical_carrier_decode $bytes]]
    set source [::GX::nativeWorkspaceDecode $typed]
    if {[dict get $source provider provider_id] ne [dict get $proof provider_id]} {error {Consumed Function provider differs from its original admitted receipt}}
    ::GX::FunctionGUIRead::current $token
    return [list $bytes $typed $source]
}
proc ::GX::FunctionViewer::revisionReady {w token request response} {
    variable windows
    if {[catch {
        set entry [::GX::FunctionGUIRead::current $token]
        if {![dict get $response ok] || [dict get $response result] ne [dict get $entry revision]} {error {The first canonical Function revision is no longer current}}
        set proof [dict get $windows $w proof]
        lassign [::GX::FunctionViewer::admittedArtifact $token [dict get $windows $w job] $proof] bytes typed source
        dict set windows $w bytes $bytes;dict set windows $w source $source;dict set windows $w typed $typed
        # Native JSON decoding preserves the literal Boolean spelling. Keep
        # this view-only identity field equal across that exact boundary.
        set identities [dict create mathematical_admission false]
        foreach key {source_definition_sha256 source_metadata_sha256 source_view_sha256 source_projection_id object_schema_id} {
            dict set identities $key [dict get $proof $key]
        }
        dict set windows $w identities $identities;dict set windows $w phase layout
        ::GX::MathematicalCanvas::setSource $w.pages.formula.canvas $identities
        requestLayout $w
    } reason]} {failed $w $token $reason}
}
proc ::GX::FunctionViewer::requestLayout {w} {
    variable windows
    if {![dict exists $windows $w bytes] || ![winfo exists $w] || [dict get $windows $w phase] eq {retired}} return
    set token [dict get $windows $w token]
    if {[catch {
        ::GX::FunctionGUIRead::current $token
        set pending [::GX::MathematicalCanvas::requestInfo $w.pages.formula.canvas]
    } reason]} {failed $w $token $reason;return}
    if {$pending eq {} || [dict get $windows $w layout_request] eq [dict get $pending token]} return
    if {[catch {
        if {[dict exists $windows $w layout_helper]} {::GX::scriptJobRequestCancel [dict get $windows $w layout_helper] cancelled}
        dict set windows $w layout_request [dict get $pending token]
        set fields [dict create schema [list text gxtxt.function_canvas_request.v1] \
            carrier_base64 [list text [binary encode base64 -maxlen 0 [dict get $windows $w bytes]]] \
            source_identities [::GX::nativeWorkspaceEncode {record {source_definition_sha256 text source_metadata_sha256 text source_view_sha256 text source_projection_id text object_schema_id text mathematical_admission bool}} [dict get $windows $w identities]] \
            pixel_size [list real [dict get $pending pixel_size]] reading_width [list real [dict get $pending reading_width]]]
        if {[dict exists $pending fit_floor]} {
            dict set fields fit_floor [list real [dict get $pending fit_floor]]
        }
        set command [list [::GX::runtimeToolRequired python] -I -B [file join $::GX::scriptDir core python gxtxt_function_layout_worker_v1.py]]
        set helper [::GX::scriptJobAsync $command [::GX::nativeWorkspaceJsonEncode [list object $fields]] \
            [list ::GX::FunctionViewer::layoutReady $w $token [dict get $pending token]] \
            {timeout_ms 60000 max_bytes 20971520 ui_lifetime 0 process_group 0 separate_stderr 1 label {Native Function formula layout}}]
        dict set windows $w layout_helper $helper
        set helpers [::GX::datasetPublicationV2DictDefault [::GX::FunctionGUIRead::_entry $token] presentation_helpers {}]
        lappend helpers $helper;dict set ::GX::FunctionGUIRead::intents $token presentation_helpers $helpers
    } reason]} {failed $w $token $reason}
}
proc ::GX::FunctionViewer::layoutReady {w token layoutToken response} {
    variable windows
    if {![dict exists $windows $w]} {::GX::FunctionGUIRead::finishPresentation $token;return}
    if {[dict get $windows $w layout_request] ne $layoutToken} return
    if {[catch {
        ::GX::FunctionGUIRead::current $token
        if {![dict get $response ok]} {error [dict get $response error]}
        if {[dict get $response result carrier_sha256] ne [dict get $windows $w proof carrier_sha256]} {error {Formula layout used another Function carrier}}
        set layout [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [dict get $response result layout_json]]]
        set source [dict get $windows $w source]
        set inspection [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [dict get $response result inspection_json]]]
        if {[dict get $inspection schema] ne {gxtxt.function_inspection_presentation.v1} ||
            ![string is false -strict [dict get $inspection mathematical_admission]] ||
            ![::GX::MathematicalCanvas::_same [dict get $inspection source_identities] [dict get $windows $w identities]]} {error {Readable inspection differs from the admitted source}}
        ::GX::MathematicalCanvas::present $w.pages.formula.canvas $layoutToken $layout [dict get $source notation latex display]
        $w.header.title configure -text [dict get $source metadata title]
        $w.header.status configure -text {Canonical Function Dataset · read only}
        if {![dict exists $windows $w inspection]} {
            sections $w.pages.details.text [dict get $inspection sections]
            setText $w.pages.latex.text [dict get $source notation latex display]
            sections $w.pages.provenance.text [dict get $inspection provenance_sections]
            ::GX::FunctionSnippet::available $w 1
            foreach page {details latex provenance} {$w.pages.$page.copy configure -state normal}
        }
        dict set windows $w inspection $inspection
        dict set windows $w phase ready
        if {![dict exists $windows $w copy_read]} {$w.header.editCopy state !disabled}
        technical $w
    } reason]} {failed $w $token $reason;return}
    ::GX::FunctionGUIRead::finishPresentation $token
}
proc ::GX::FunctionViewer::requestEditableCopy {w} {
    variable windows
    if {![dict exists $windows $w] || [dict get $windows $w phase] ne {ready} ||
        [dict exists $windows $w copy_read]} return
    set token [dict get $windows $w token]
    try {
        set entry [::GX::FunctionGUIRead::current $token]
        if {![::GX::viewerProviderEnabled viewer.mathematics_explorer mathematics_explorer]} {
            error {Enable Mathematics Explorer in Configuration to create an editable Workspace.}
        }
        set read [::GX::ScientificRead::request revision [dict get $entry context session] [list [dict get $entry id]] \
            [list winfo exists $w] [list ::GX::FunctionViewer::copyRevisionReady $w $token]]
        dict set windows $w copy_read $read
        $w.header.editCopy state disabled
        $w.header.status configure -text {Checking the published revision for the editable copy…}
    } on error {message options} {
        if {[winfo exists $w]} {$w.header.status configure -text $message}
    }
}
proc ::GX::FunctionViewer::copyEntry {w read} {
    variable windows
    if {![dict exists $windows $w copy_dispatch] || [dict get $windows $w copy_dispatch] ne $read ||
        [dict get $windows $w phase] ne {ready}} {error {The original Workspace copy request is no longer current.}}
    return [::GX::FunctionGUIRead::current [dict get $windows $w token]]
}
proc ::GX::FunctionViewer::editableCopySource {w read} {
    variable windows
    set entry [copyEntry $w $read]
    set proof [dict get $windows $w proof]
    lassign [admittedArtifact [dict get $windows $w token] [dict get $windows $w job] $proof] bytes typed source
    set origin [dict create schema gxtxt.mathematics.workspace-function-source.v1 dataset_id [dict get $entry id] \
        dataset_revision [dict get $entry revision] revision_sha256 [dict get $entry owner revision_sha256] \
        carrier_sha256 [dict get $proof carrier_sha256] unit_context_sha256 [dict get $proof unit_context_sha256] \
        provider_id [dict get $proof provider_id] function_identity [dict get $source identity] \
        references [dict get $source metadata references]]
    set originShape {record {
        schema text dataset_id text dataset_revision text revision_sha256 text carrier_sha256 text
        unit_context_sha256 text provider_id text function_identity {record {instance_id text scientific_revision int}}
        references {array {record {label text identifier text}}}
    }}
    return [list $source [::GX::nativeWorkspaceEncode $originShape $origin]]
}
proc ::GX::FunctionViewer::copyRevisionReady {w token read response} {
    variable windows
    if {![dict exists $windows $w copy_read] || [dict get $windows $w copy_read] ne $read} return
    try {
        set entry [::GX::FunctionGUIRead::current $token]
        if {![dict get $response ok]} {error [dict get $response error]}
        if {[dict get $response result] ne [dict get $entry revision]} {
            error {The published Function changed. Reopen it before making an editable copy.}
        }
        dict set windows $w copy_dispatch $read
        ::GX::viewerOpen viewer.mathematics_explorer mathematics_explorer \
            [dict create workspace_id new function_copy [list $w $read]]
        set message "Opened an editable copy of [dict get $entry id]."
    } on error {message options} {
        # Report the owner's refusal on the source window.
    } finally {
        if {[dict exists $windows $w]} {
            dict unset windows $w copy_read
            dict unset windows $w copy_dispatch
            if {[dict get $windows $w phase] eq {ready}} {
                $w.header.editCopy state !disabled
                $w.header.status configure -text $message
            }
        }
    }
}
proc ::GX::FunctionViewer::destroyed {w actual} {
    variable windows
    if {$w ne $actual || ![dict exists $windows $w]} return
    set entry [dict get $windows $w];set token [dict get $entry token]
    if {[dict exists $entry revision_request]} {::GX::ScientificRead::cancel [dict get $entry revision_request]}
    if {[dict exists $entry copy_read]} {::GX::ScientificRead::cancel [dict get $entry copy_read]}
    if {[dict exists $entry layout_helper]} {::GX::scriptJobRequestCancel [dict get $entry layout_helper] closed}
    if {[dict exists $entry technical_after]} {after cancel [dict get $entry technical_after]}
    ::GX::FunctionGUIRead::retire $token {The original Function Viewer closed}
    ::GX::FunctionGUIRead::finishPresentation $token
    dict unset windows $w
}
proc ::GX::FunctionViewer::retired {token reason} {
    variable windows
    dict for {w entry} $windows {
        if {[dict get $entry token] ne $token} continue
        if {[winfo exists $w] && [dict get $entry phase] ne {retired}} {
            set label [expr {[dict get $entry phase] eq {ready}?{Displayed source is no longer current.}:{Function read stopped.}}]
            ::GX::FunctionSnippet::available $w 0
            $w.header.editCopy state disabled
            dict set windows $w phase retired
            $w.header.status configure -text "$label $reason. Reopen the Dataset to refresh this view."
        }
        if {[dict exists $entry revision_request]} {::GX::ScientificRead::cancel [dict get $entry revision_request]}
        if {[dict exists $entry copy_read]} {::GX::ScientificRead::cancel [dict get $entry copy_read]}
        if {[dict exists $entry layout_helper]} {::GX::scriptJobRequestCancel [dict get $entry layout_helper] closed}
        if {[dict exists $entry technical_after]} {after cancel [dict get $entry technical_after]}
    }
}
source [file join [file dirname [info script]] mathematical_function_snippet_v1.tcl]
::GX::viewerBackendRegister mathematical_function_tk ::GX::FunctionViewer::backend
