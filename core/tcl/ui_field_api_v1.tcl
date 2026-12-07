# Script Bridge operation policy: ui_field_api_v1.script_bridge_policy.json (exact operation scope; no runtime registration).
# SPDX-License-Identifier: GPL-3.0-or-later
# Shared declarative value and widget authority. Scientific alpha is never
# inferred from presentation opacity; callers declare the field's semantics.
namespace eval ::GX::UiField {
    variable widgets {}
    variable errors
    variable alpha
    variable rgb
    variable forms {}
    variable formValues
    variable formStatus
    variable controlsTrailing {}
    variable controlsStacked {}
}
proc ::GX::uiFieldApiInfo {} {
    set info [dict create api_id UI_FIELD_API_v1 api_version 1 types {string integer double number boolean choice color path file command} color_format #RRGGBB alpha_format {rgb #RRGGBB alpha 0..1} host_operations {uiFieldComponentEnabled uiFieldChoicesSet uiFieldDialogCreate uiFieldDialogPresent uiFieldDialogClose uiFieldFocusWhenMapped uiFieldViewerSection uiFieldFormCreate uiFieldFormField uiFieldFormValue uiFieldFormNote uiFieldFormSectionEnabled uiFieldViewerShellCreate uiFieldSelectorWithinViewer uiFieldSelectorPost uiFieldSelectorClose uiMenuPopup uiMenuWorkarea uiMenuRowAttach uiMenuRowAppend uiFieldControlsAppend uiFieldInspectionColumnsFit uiFieldInspectionColumnsSchedule uiFieldIconApply uiFieldMenuIconApply uiFieldComponentCapabilities uiFieldComponentDescriptor uiFieldComponentCreate uiFieldComponentRead uiFieldComponentTableWidget uiFieldComponentTableRead uiFieldComponentTableCopy uiFieldComponentItemsSet uiFieldComponentLayout uiFieldTabOverflowAttach uiFieldScrollableCreate uiFieldScrollAreaAttach uiFieldViewerRegionsSet uiFieldDatasetChoices}]
    dict set info host_operation_contracts uiFieldFormNote [dict create command ::GX::uiFieldFormNote arguments {window text} parameters {window {type {owned form window} description {Actual current uiFieldFormCreate window and owner lifetime.}} text {type string description {Read-only explanatory prose; no scientific values or callbacks.}}} result {type {Tk label path} description {Appended wrapping note inside the original contained-scroll form. No declared input or Apply argument is added.}} context {Trusted owning GUI host only. Requires a live original form; no Script Bridge operation or scientific mutation is granted.}]
    dict set info host_operation_contracts uiFieldFormField [dict create command ::GX::uiFieldFormField arguments {window key} parameters {window {type {owned form window} description {Live original form.}} key {type {declared field name} description {Exact existing declared key.}}} result {type dictionary description {Original widget handle and field descriptor, for narrow GUI adapters.}} context {Trusted owning GUI host only; no callback or scientific/Script authority.}]
    dict set info host_operation_contracts uiFieldFormValue [dict create command ::GX::uiFieldFormValue arguments {window key args} parameters {window {type {owned form window} description {Live original form.}} key {type {declared field name} description {Exact existing declared key.}} args {type {optional value} description {Zero arguments reads; one normalizes and updates pending UI value only.}}} result {type {declared field value} description {Current pending form value. No Apply or callback is invoked.}} context {Trusted owning GUI host only; original typed normalization, no scientific/Script authority.}]
    return $info
}

# Viewer-bounded choice projection. The combobox remains the value/variable
# owner; a native listbox in its Viewer replaces only platform popdown placement.
proc ::GX::uiFieldSelectorWithinViewer {widget viewer} {
    if {[winfo class $widget] ne "TCombobox" || [winfo toplevel $widget] ne $viewer} {error {Expected a combobox inside its owning Viewer}}
    set tag GXBoundedSelector$widget
    if {$tag in [bindtags $widget]} {return $widget}
    bindtags $widget [linsert [bindtags $widget] 0 $tag]
    set resizeTag GXBoundedSelectorViewer$widget
    bindtags $viewer [linsert [bindtags $viewer] 0 $resizeTag]
    bind $resizeTag <Configure> [list ::GX::_uiFieldSelectorViewerChanged $widget $viewer %W]
    foreach sequence {<Button-1> <Key-Down> <Key-Up> <Key-space> <Key-Return>} {
        bind $tag $sequence [format {::GX::uiFieldSelectorPost %s %s; break} [list $widget] [list $viewer]]
    }
    bind $tag <Escape> [list ::GX::uiFieldSelectorClose $widget $viewer]
    bind $widget <Destroy> +[list ::GX::_uiFieldSelectorDestroyed $widget $viewer %W]
    return $widget
}
proc ::GX::_uiFieldSelectorPanel {widget viewer} {
    set prefix [expr {$viewer eq {.} ? {} : $viewer}]
    return $prefix.gxSelector_[binary encode hex [encoding convertto utf-8 $widget]]
}
proc ::GX::_uiFieldSelectorDestroyed {widget viewer destroyed} {
    if {$widget eq $destroyed} {
        catch {destroy [_uiFieldSelectorPanel $widget $viewer]}
        set resizeTag GXBoundedSelectorViewer$widget
        bind $resizeTag <Configure> {}
        if {[winfo exists $viewer]} {set tags [bindtags $viewer];set i [lsearch -exact $tags $resizeTag];if {$i>=0} {bindtags $viewer [lreplace $tags $i $i]}}
        bind GXBoundedSelector$widget <Button-1> {}
        foreach sequence {<Key-Down> <Key-Up> <Key-space> <Key-Return> <Escape>} {bind GXBoundedSelector$widget $sequence {}}
    }
}
proc ::GX::uiFieldSelectorClose {widget viewer {accept 0}} {
    set panel [_uiFieldSelectorPanel $widget $viewer]
    if {![winfo exists $panel]} return
    set selected [$panel.options curselection]
    set value [expr {$selected eq {}?{}:[$panel.options get [lindex $selected 0]]}]
    catch {grab release $panel};destroy $panel
    if {[winfo exists $widget]} {
        focus $widget
        if {$accept && $selected ne {}} {$widget set $value;event generate $widget <<ComboboxSelected>>}
    }
}
proc ::GX::_uiFieldSelectorClick {widget viewer x y} {
    set panel [_uiFieldSelectorPanel $widget $viewer]
    if {$x<0 || $y<0 || $x>=[winfo width $panel] || $y>=[winfo height $panel]} {uiFieldSelectorClose $widget $viewer}
}
proc ::GX::_uiFieldSelectorTab {widget viewer} {
    uiFieldSelectorClose $widget $viewer
    if {[winfo exists $widget]} {focus [tk_focusNext $widget]}
}
proc ::GX::uiFieldSelectorPost {widget viewer} {
    if {![winfo exists $widget] || ![winfo viewable $viewer] || [$widget instate disabled]} return
    set panel [_uiFieldSelectorPanel $widget $viewer]
    if {[winfo exists $panel]} {uiFieldSelectorClose $widget $viewer;return}
    set prepare [$widget cget -postcommand]
    if {$prepare ne {}} {uplevel #0 $prepare}
    if {![winfo exists $widget]} return
    set values [$widget cget -values]
    if {$values eq {}} return
    update idletasks
    set width [winfo width $viewer];set height [winfo height $viewer]
    if {$width<24 || $height<24} return
    set x [expr {[winfo rootx $widget]-[winfo rootx $viewer]}]
    set y [expr {[winfo rooty $widget]-[winfo rooty $viewer]}]
    set line [expr {[font metrics TkDefaultFont -linespace]+6}]
    set desired [expr {min(12,[llength $values])*$line+6}]
    set below [expr {max(0,$height-$y-[winfo height $widget]-4)}]
    set above [expr {max(0,$y-4)}]
    set ph [expr {min($desired,max($above,$below),$height-8)}]
    # A very short Viewer uses an interior scrollable projection over its body.
    if {$ph<$line+6} {set ph [expr {$height-8}];set py 4
    } elseif {$below>=$desired} {set py [expr {$y+[winfo height $widget]}]
    } elseif {$above>=$below} {set py [expr {$y-$ph}]
    } else {set py [expr {$y+[winfo height $widget]}]}
    set pw [expr {min($width-8,max(160,[winfo width $widget]))}]
    set px [expr {max(4,min($x,$width-$pw-4))}]
    set py [expr {max(4,min($py,$height-$ph-4))}]
    ttk::frame $panel -relief solid -borderwidth 1
    listbox $panel.options -exportselection 0 -activestyle dotbox -selectmode browse -height 1 -borderwidth 0 -yscrollcommand [list $panel.scroll set]
    ttk::scrollbar $panel.scroll -command [list $panel.options yview]
    pack $panel.scroll -side right -fill y;pack $panel.options -fill both -expand 1
    foreach value $values {$panel.options insert end $value}
    set selected [lsearch -exact $values [$widget get]]
    if {$selected<0} {set selected 0}
    $panel.options selection set $selected;$panel.options activate $selected;$panel.options see $selected
    place $panel -x $px -y $py -width $pw -height $ph
    raise $panel
    # Geometry management is deferred by Tk. Never acquire a grab until the
    # actual panel is mapped; a parent can be minimized/closed in the meantime.
    uiFieldFocusWhenMapped $panel $panel.options 1
    bind $panel <Button-1> [list ::GX::_uiFieldSelectorClick $widget $viewer %x %y]
    bind $panel.options <ButtonRelease-1> "[list ::GX::uiFieldSelectorClose $widget $viewer 1];break"
    bind $panel.options <Return> "[list ::GX::uiFieldSelectorClose $widget $viewer 1];break"
    bind $panel.options <Escape> "[list ::GX::uiFieldSelectorClose $widget $viewer];break"
    bind $panel.options <Tab> [format {::GX::_uiFieldSelectorTab %s %s; break} [list $widget] [list $viewer]]
    bind $panel <Configure> [list ::GX::_uiFieldSelectorResize $widget $viewer $width $height %W]
    bind $panel <<ViewerResized>> [list ::GX::_uiFieldSelectorResize $widget $viewer $width $height %W]
}
proc ::GX::_uiFieldSelectorResize {widget viewer width height changed} {
    set panel [_uiFieldSelectorPanel $widget $viewer]
    if {![winfo exists $viewer] || ![winfo exists $panel]} return
    set vw [winfo width $viewer];set vh [winfo height $viewer]
    if {$vw==$width && $vh==$height} return
    if {$vw<24 || $vh<24} {uiFieldSelectorClose $widget $viewer;return}
    set info [place info $panel];set pw [expr {min([dict get $info -width],$vw-8)}];set ph [expr {min([dict get $info -height],$vh-8)}]
    set px [expr {max(4,min([dict get $info -x],$vw-$pw-4))}];set py [expr {max(4,min([dict get $info -y],$vh-$ph-4))}]
    if {[dict get $info -x]!=$px || [dict get $info -y]!=$py || [dict get $info -width]!=$pw || [dict get $info -height]!=$ph} {place configure $panel -x $px -y $py -width $pw -height $ph}
}
proc ::GX::uiFieldColor {value {withAlpha 0}} {
    set opacity 1.0
    if {$withAlpha && ![catch {dict size $value}] && [dict exists $value rgb]} {
        foreach key [dict keys $value] {if {$key ni {rgb alpha}} {error "Unknown color field '$key'"}}
        set opacity [datasetPublicationV2DictDefault $value alpha 1.0]
        set value [dict get $value rgb]
    }
    set names [dict create white #FFFFFF black #000000 red #FF0000 blue #0000FF green #008000 yellow #FFFF00 cyan #00FFFF magenta #FF00FF gray #808080 grey #808080 orange #FFA500]
    set value [string trim $value]
    if {[dict exists $names [string tolower $value]]} {set value [dict get $names [string tolower $value]]}
    if {[regexp {^#([0-9a-fA-F])([0-9a-fA-F])([0-9a-fA-F])$} $value -> r g b]} {set value "#$r$r$g$g$b$b"}
    if {![regexp {^#[0-9a-fA-F]{6}$} $value]} {error "Enter an RGB color as #RRGGBB"}
    set value [string toupper $value]
    if {![string is double -strict $opacity] || $opacity != $opacity || abs($opacity)==Inf || $opacity<0 || $opacity>1} {error "Color opacity must be a finite number from 0 to 1"}
    if {$withAlpha} {return [dict create rgb $value alpha [format %.17g $opacity]]}
    return $value
}
# Optional declared byte bound belongs to UIField, equally for all callers.
# No property means the original unbounded string/choice semantics remain.
proc ::GX::_uiFieldTextByteBound {descriptor value} {
    if {![dict exists $descriptor max_utf8_bytes]} {return $value}
    set maximum [dict get $descriptor max_utf8_bytes]
    if {![string is entier -strict $maximum] || $maximum<0 || [string tolower [datasetPublicationV2DictDefault $descriptor type string]] ni {string choice}} {error {max_utf8_bytes requires a nonnegative integer on a string or choice field}}
    if {[string length [encoding convertto utf-8 $value]]>$maximum} {error {Value exceeds declared max_utf8_bytes}}
    return $value
}
proc ::GX::uiFieldNormalize {descriptor value} {
    set type [string tolower [datasetPublicationV2DictDefault $descriptor type string]]
    if {$type ni [dict get [uiFieldApiInfo] types]} {error "Unsupported UI field type '$type'"}
    _uiFieldTextByteBound $descriptor {}
    set required [datasetPublicationV2DictDefault $descriptor required 0]
    set inherit [datasetPublicationV2DictDefault $descriptor allow_inherit 0]
    if {[string trim $value] eq ""} {
        if {$inherit} {return ""}
        if {$required} {error "[datasetPublicationV2DictDefault $descriptor label Value] is required"}
        if {$type in {string path file command choice color}} {return ""}
    }
    switch -- $type {
        integer {
            if {![string is entier -strict $value]} {error "Enter an integer"}
            set value [expr {$value+0}]
        }
        double - number {
            if {![string is double -strict $value] || [catch {expr {double($value)}} number] || $number!=$number || abs($number)==Inf} {error "Enter a finite number"}
            # Tcl's double string is the shortest round-tripping decimal.
            # Keep all binary-double precision without exposing formatting
            # tails such as 0.040000000000000001 in editable numeric fields.
            set value [expr {double($number)}]
        }
        boolean {
            if {![string is boolean -strict $value]} {error "Enter a boolean value"}
            set value [expr {$value ? 1 : 0}]
        }
        choice {
            set choices [datasetPublicationV2DictDefault $descriptor values {}]
            if {$value ni $choices} {error "Choose one of: [join $choices {, }]"}
        }
        color {return [uiFieldColor $value [datasetPublicationV2DictDefault $descriptor alpha 0]]}
        path - file - command {
            set value [string trim $value]
            if {[regexp {[\r\n]} $value]} {error "Enter a single-line path or command"}
        }
        default {set value [string trim $value]}
    }
    if {$type in {integer double number}} {
        if {[dict exists $descriptor min] && $value < [dict get $descriptor min]} {error "Value must be at least [dict get $descriptor min]"}
        if {[dict exists $descriptor max] && $value > [dict get $descriptor max]} {error "Value must be at most [dict get $descriptor max]"}
    }
    return [_uiFieldTextByteBound $descriptor $value]
}
proc ::GX::uiFieldColorComponents {value} {
    if {![catch {dict size $value}] && [dict exists $value rgb]} {return [uiFieldColor $value 1]}
    return [dict create rgb [uiFieldColor $value] alpha 1.0]
}
proc ::GX::uiFieldColorToRGBA {value} {
    set color [uiFieldColorComponents $value]
    scan [string range [dict get $color rgb] 1 end] %2x%2x%2x r g b
    return [list [expr {$r/255.0}] [expr {$g/255.0}] [expr {$b/255.0}] [dict get $color alpha]]
}
proc ::GX::uiFieldColorFromRGBA {rgba} {
    if {[llength $rgba]!=4} {error "Expected normalized RGBA components"}
    foreach component $rgba {uiFieldNormalize {type number min 0 max 1 required 1} $component}
    lassign $rgba r g b alpha
    return [dict create rgb [format #%02X%02X%02X [expr {round($r*255)}] [expr {round($g*255)}] [expr {round($b*255)}]] alpha [format %.17g $alpha]]
}
proc ::GX::uiFieldColorComposite {foreground background} {
    lassign [uiFieldColorToRGBA $foreground] r g b alpha
    lassign [uiFieldColorToRGBA $background] br bg bb ba
    set outAlpha [expr {$alpha+$ba*(1-$alpha)}]
    if {$outAlpha==0} {return {rgb #000000 alpha 0}}
    return [uiFieldColorFromRGBA [list [expr {($r*$alpha+$br*$ba*(1-$alpha))/$outAlpha}] [expr {($g*$alpha+$bg*$ba*(1-$alpha))/$outAlpha}] [expr {($b*$alpha+$bb*$ba*(1-$alpha))/$outAlpha}] $outAlpha]]
}
proc ::GX::uiFieldCreate {widget descriptor variableName {changed ""}} {
    variable ::GX::UiField::widgets
    variable ::GX::UiField::errors
    variable ::GX::UiField::alpha
    upvar #0 $variableName value
    if {![info exists value]} {set value [datasetPublicationV2DictDefault $descriptor default ""]}
    set type [datasetPublicationV2DictDefault $descriptor type string]
    ttk::frame $widget
    grid columnconfigure $widget 0 -weight 1
    set initial $value
    if {![catch {uiFieldNormalize $descriptor $value} normalized]} {set initial $normalized}
    dict set widgets $widget [dict create descriptor $descriptor variable $variableName changed $changed committed $initial]
    set errors($widget) ""
    if {[dict exists $descriptor multiline_rows]} {
        text $widget.entry -height [dict get $descriptor multiline_rows] -width 36 -wrap word -undo 1
        $widget.entry insert 1.0 $value
        $widget.entry edit modified 0
        set watcher [list ::GX::_uiFieldMultilineReflect $widget]
        dict set widgets $widget multiline_trace $watcher
        trace add variable $variableName write $watcher
        bind $widget.entry <<Modified>> [list ::GX::_uiFieldMultilineChanged $widget]
        bind $widget.entry <FocusOut> [list ::GX::uiFieldCommit $widget]
    } else {
        switch -- $type {
            boolean {ttk::checkbutton $widget.entry -variable $variableName -command [list ::GX::uiFieldCommit $widget]}
            choice {
                ttk::combobox $widget.entry -textvariable $variableName -state readonly -width 24 -values [datasetPublicationV2DictDefault $descriptor values {}]
                bind $widget.entry <<ComboboxSelected>> [list ::GX::uiFieldCommit $widget]
            }
            default {
                ttk::entry $widget.entry -textvariable $variableName -width 24
                bind $widget.entry <Return> [list ::GX::uiFieldCommit $widget]
                bind $widget.entry <FocusOut> [list ::GX::uiFieldCommit $widget]
            }
        }
    }
    grid $widget.entry -row 0 -column 0 -sticky ew
    if {$type eq "color"} {
        set ::GX::UiField::rgb($widget) $value
        $widget.entry configure -textvariable ::GX::UiField::rgb($widget)
        # A named button supplies meaning and keyboard focus as well as a swatch.
        button $widget.swatch -text "Choose color…" -command [list ::GX::uiFieldChooseColor $widget] -takefocus 1 -padx 5
        grid $widget.swatch -row 0 -column 1 -padx {5 0}
        if {[datasetPublicationV2DictDefault $descriptor alpha 0]} {
            set alpha($widget) 1.0
            ttk::label $widget.opacityLabel -text "Opacity (0–1)"
            ttk::entry $widget.opacity -textvariable ::GX::UiField::alpha($widget) -width 8
            bind $widget.opacity <Return> [list ::GX::uiFieldCommitAlpha $widget]
            bind $widget.opacity <FocusOut> [list ::GX::uiFieldCommitAlpha $widget]
            grid $widget.opacityLabel -row 1 -column 0 -sticky e -pady 3
            grid $widget.opacity -row 1 -column 1 -sticky ew -pady 3
        }
        uiFieldRefreshColor $widget
    }
    if {[dict exists $descriptor default]} {
        ttk::button $widget.reset -text Reset -command [list ::GX::uiFieldReset $widget default]
        if {$type eq "color"} {grid $widget.reset -row 3 -column 0 -sticky w -pady 3} else {grid $widget.reset -row 0 -column 2 -padx 5}
    }
    if {[datasetPublicationV2DictDefault $descriptor allow_inherit 0]} {
        ttk::button $widget.inherit -text Inherit -command [list ::GX::uiFieldReset $widget inherit]
        if {$type eq "color"} {grid $widget.inherit -row 3 -column 1 -sticky w -pady 3} else {grid $widget.inherit -row 0 -column 3 -padx 5}
    }
    ttk::label $widget.error -textvariable ::GX::UiField::errors($widget) -wraplength 480
    grid $widget.error -row 2 -column 0 -columnspan 4 -sticky w
    if {[datasetPublicationV2DictDefault $descriptor compact 0]} {grid remove $widget.error}
    bind $widget <Destroy> [list ::GX::uiFieldDestroy $widget %W]
    if {$type eq "color"} {bind $widget <Configure> [list ::GX::uiFieldColorLayout $widget %w]
    } elseif {[datasetPublicationV2DictDefault $descriptor compact 0]} {
        bind $widget <Configure> [list ::GX::_uiFieldCompactLayout $widget %W %w]
        set parent [winfo parent $widget]
        while {$parent ne {}} {
            if {[winfo class $parent] eq {Canvas}} {
                set callback [list ::GX::_uiFieldCompactLayout $widget $widget %w]
                bind $parent <Configure> +$callback
                dict set widgets $widget compactViewport $parent
                dict set widgets $widget compactViewportCallback $callback
                break
            }
            set parent [winfo parent $parent]
        }
    }
    return $widget
}
proc ::GX::_uiFieldMultilineReflect {widget name index operation} {
    if {![winfo exists $widget.entry]} return
    upvar #0 [dict get $::GX::UiField::widgets $widget variable] value
    if {[$widget.entry get 1.0 end-1c] eq $value} return
    set state [$widget.entry cget -state]
    $widget.entry configure -state normal
    $widget.entry replace 1.0 end $value
    $widget.entry edit reset
    $widget.entry edit modified 0
    $widget.entry configure -state $state
}
proc ::GX::_uiFieldMultilineChanged {widget} {
    if {![winfo exists $widget.entry] || ![$widget.entry edit modified]} return
    upvar #0 [dict get $::GX::UiField::widgets $widget variable] value
    set value [$widget.entry get 1.0 end-1c]
    $widget.entry edit modified 0
}
proc ::GX::_uiFieldCompactLayout {widget actual width} {
    variable ::GX::UiField::widgets
    if {$actual ne $widget || $width<2 || ![dict exists $widgets $widget]} return
    set width [expr {min($width,[winfo width $widget])}]
    # A scrolling inspector may allocate its natural content wider than the
    # visible canvas. Reflow against what the user can actually see, rather
    # than treating that offscreen allocation as room for Reset/Inherit.
    if {[dict exists $widgets $widget compactViewport]} {
        set viewport [dict get $widgets $widget compactViewport]
        if {[winfo exists $viewport] && [winfo ismapped $viewport]} {
            set indent [expr {max(0,[winfo rootx $widget]-[winfo rootx $viewport])}]
            set width [expr {min($width,max(1,[winfo width $viewport]-$indent-4))}]
        }
    }
    set row [expr {[winfo exists $widget.caption] ? 1 : 0}]
    set buttons {};set required [winfo reqwidth $widget.entry]
    foreach name {reset inherit} {
        if {[winfo exists $widget.$name]} {lappend buttons $widget.$name;incr required [expr {[winfo reqwidth $widget.$name]+10}]}
    }
    set stacked [expr {[llength $buttons]>0 && $required>$width}]
    set layout [list $row $stacked]
    if {[dict exists $widgets $widget compactLayout] && [dict get $widgets $widget compactLayout] eq $layout} return
    dict set widgets $widget compactLayout $layout
    grid configure $widget.entry -row $row -column 0 -columnspan [expr {$stacked ? 4 : 1}] -sticky ew
    set buttonRow [expr {$row+1}];set col 2
    foreach button $buttons {
        if {$stacked} {
            grid configure $button -row $buttonRow -column 0 -columnspan 4 -sticky w -padx 0 -pady 2
            incr buttonRow
        } else {
            grid configure $button -row $row -column $col -columnspan 1 -sticky {} -padx 5 -pady 0
            incr col
        }
    }
    # Keep a removed validation message removed; reflow must not expose or
    # dismiss validation, invoke a callback, or replace a value widget.
    set visible [expr {[winfo manager $widget.error] ne {}}]
    grid configure $widget.error -row [expr {$stacked ? $buttonRow : $row+1}]
    if {!$visible} {grid remove $widget.error}
}
proc ::GX::uiFieldColorLayout {widget width} {
    variable ::GX::UiField::widgets
    if {![dict exists $widgets $widget]} return
    set portrait [expr {$width < [winfo reqwidth $widget.entry]+[winfo reqwidth $widget.swatch]+20}]
    if {[dict exists $widgets $widget portrait] && [dict get $widgets $widget portrait]==$portrait} return
    dict set widgets $widget portrait $portrait
    if {$portrait} {
        grid configure $widget.entry -columnspan 2
        grid configure $widget.swatch -row 1 -column 0 -columnspan 2 -sticky w -padx 0 -pady 4
        set row 2
    } else {
        grid configure $widget.entry -columnspan 1
        grid configure $widget.swatch -row 0 -column 1 -columnspan 1 -sticky ew -padx {5 0} -pady 0
        set row 1
    }
    if {[winfo exists $widget.opacity]} {
        grid configure $widget.opacityLabel -row $row
        grid configure $widget.opacity -row $row
    }
    grid configure $widget.error -row [expr {$row+1}]
    foreach child {reset inherit} {
        if {[winfo exists $widget.$child]} {grid configure $widget.$child -row [expr {$row+2}]}
    }
}
proc ::GX::uiFieldDestroy {widget actual} {
    if {$widget ne $actual} return
    variable ::GX::UiField::widgets
    if {[dict exists $widgets $widget compactViewport]} {
        set viewport [dict get $widgets $widget compactViewport]
        set callback [dict get $widgets $widget compactViewportCallback]
        if {[winfo exists $viewport]} {
            set keep {};foreach line [split [bind $viewport <Configure>] \n] {if {$line ne $callback} {lappend keep $line}}
            bind $viewport <Configure> [join $keep \n]
        }
    }
    if {[dict exists $widgets $widget multiline_trace]} {
        trace remove variable [dict get $widgets $widget variable] write [dict get $widgets $widget multiline_trace]
    }
    dict unset widgets $widget
    unset -nocomplain ::GX::UiField::errors($widget) ::GX::UiField::alpha($widget) ::GX::UiField::rgb($widget)
}
proc ::GX::uiFieldCommit {widget} {
    variable ::GX::UiField::widgets;variable ::GX::UiField::errors
    if {![dict exists $widgets $widget]} return
    set state [dict get $widgets $widget]
    upvar #0 [dict get $state variable] value
    set multiline [dict exists $state multiline_trace]
    set candidate [expr {$multiline ? [$widget.entry get 1.0 end-1c] : $value}]
    if {[dict get $state descriptor type] eq "color"} {
        set candidate $::GX::UiField::rgb($widget)
        if {$candidate ne "" && [datasetPublicationV2DictDefault [dict get $state descriptor] alpha 0]} {
            set candidate [dict create rgb $candidate alpha $::GX::UiField::alpha($widget)]
        }
    }
    if {[catch {uiFieldNormalize [dict get $state descriptor] $candidate} canonical]} {
        set errors($widget) $canonical
        if {[datasetPublicationV2DictDefault [dict get $state descriptor] compact 0]} {grid $widget.error}
        if {!$multiline} {$widget.entry state invalid}
        return 0
    }
    if {[datasetPublicationV2DictDefault [dict get $state descriptor] compact 0]} {grid remove $widget.error}
    set value $canonical
    set errors($widget) ""
    if {!$multiline} {$widget.entry state !invalid}
    if {[dict get $state descriptor type] eq "color"} {uiFieldRefreshColor $widget}
    dict set widgets $widget committed $canonical
    if {$canonical ne [dict get $state committed] && [dict get $state changed] ne ""} {uplevel #0 [list {*}[dict get $state changed] $value]}
    return 1
}
proc ::GX::uiFieldComponentEnabled {widget type enabled} {
    set enabled [uiFieldNormalize {type boolean} $enabled]
    if {![winfo exists $widget] || $type ni {field entry choice combobox toggle checkbutton dataset_selector}} {error {Choose an existing value component}}
    if {$type in {field choice toggle dataset_selector}} {
        set controls [list $widget.entry $widget.reset $widget.inherit $widget.clear]
    } else {set controls [list $widget]}
    foreach control $controls {
        if {![winfo exists $control]} continue
        if {[winfo class $control] eq {Text}} {
            $control configure -state [expr {$enabled ? {normal} : {disabled}}]
        } else {
            $control state [expr {$enabled ? {!disabled} : {disabled}}]
        }
    }
    return $enabled
}
proc ::GX::uiFieldChoicesSet {widget choices {presentation {}}} {
    variable ::GX::UiField::widgets
    if {![dict exists $widgets $widget] || [dict get $widgets $widget descriptor type] ne {choice}} {error {Select an existing typed choice field}}
    if {[llength $choices]>4096 || [string bytelength $choices]>1048576 || [string first \x00 $choices]>=0} {error {Choice projection exceeds bounded UI Field contract}}
    dict for {key setting} $presentation {
        switch -- $key {
            default {if {$setting ni $choices} {error {The choice default must be an available option}}}
            label {if {[string length $setting]>4096 || [regexp {[\x00\r\n]} $setting]} {error {The choice label must fit on a single line}}}
            default {error "Unknown choice presentation field '$key'"}
        }
    }
    dict for {key setting} $presentation {dict set widgets $widget descriptor $key $setting}
    if {[dict exists $presentation label] && [winfo exists $widget.caption]} {
        $widget.caption configure -text [dict get $presentation label]
    }
    dict set widgets $widget descriptor values $choices
    $widget.entry configure -values $choices
    upvar #0 [dict get $widgets $widget variable] value
    $widget.entry state [expr {$value in $choices ? {!invalid} : {invalid}}]
    return $choices
}
proc ::GX::uiFieldColorReadableText {background} {
    set color [dict get [uiFieldColorComposite $background #FFFFFF] rgb]
    scan [string range $color 1 end] %2x%2x%2x r g b
    set luminance 0.0
    foreach component [list $r $g $b] weight {.2126 .7152 .0722} {
        set normalized [expr {$component/255.0}]
        set linear [expr {$normalized<=.04045 ? $normalized/12.92 : pow(($normalized+.055)/1.055,2.4)}]
        set luminance [expr {$luminance+$weight*$linear}]
    }
    return [expr {$luminance>.179 ? "#000000" : "#FFFFFF"}]
}
proc ::GX::uiFieldRefreshColor {widget} {
    variable ::GX::UiField::widgets;variable ::GX::UiField::alpha
    set state [dict get $widgets $widget]
    upvar #0 [dict get $state variable] value
    if {$value eq ""} {set ::GX::UiField::rgb($widget) "";$widget.swatch configure -text "Choose color… (inherit)" -background #D9D9D9 -foreground #000000;return}
    if {[catch {uiFieldColorComponents $value} components]} return
    set rgb [dict get $components rgb]
    set ::GX::UiField::rgb($widget) $rgb
    set foreground [uiFieldColorReadableText $rgb]
    $widget.swatch configure -text "Choose color… $rgb" -background $rgb -foreground $foreground
    set alpha($widget) [dict get $components alpha]
}
proc ::GX::uiFieldChooseColor {widget} {
    variable ::GX::UiField::widgets
    set state [dict get $widgets $widget]
    upvar #0 [dict get $state variable] value
    set initial #FFFFFF;set opacity 1
    if {$value ne "" && ![catch {uiFieldColorComponents $value} components]} {set initial [dict get $components rgb];set opacity [dict get $components alpha]}
    set chosen [tk_chooseColor -parent [winfo toplevel $widget] -title "Choose RGB color" -initialcolor $initial]
    if {$chosen eq ""} return
    set value [expr {[datasetPublicationV2DictDefault [dict get $state descriptor] alpha 0] ? [dict create rgb $chosen alpha $opacity] : $chosen}]
    uiFieldRefreshColor $widget
    uiFieldCommit $widget
}
proc ::GX::uiFieldCommitAlpha {widget} {
    variable ::GX::UiField::widgets;variable ::GX::UiField::alpha;variable ::GX::UiField::errors
    set state [dict get $widgets $widget]
    upvar #0 [dict get $state variable] value
    if {[catch {uiFieldColorComponents $value} components]} {set errors($widget) $components;return 0}
    return [uiFieldCommit $widget]
}
proc ::GX::uiFieldReset {widget mode} {
    variable ::GX::UiField::widgets
    set state [dict get $widgets $widget]
    upvar #0 [dict get $state variable] value
    set value [expr {$mode eq "inherit" ? "" : [dict get $state descriptor default]}]
    if {[dict get $state descriptor type] eq "color"} {uiFieldRefreshColor $widget}
    uiFieldCommit $widget
}
proc ::GX::uiFieldFormCreate {window title fields initial apply {parent ""} {sections {}}} {
    variable ::GX::UiField::forms
    variable ::GX::UiField::formValues
    variable ::GX::UiField::formStatus
    if {[winfo exists $window]} {destroy $window}
    toplevel $window;wm title $window $title;wm geometry $window 650x620
    wm minsize $window 430 300
    if {$parent ne ""} {wm transient $window $parent}
    ttk::frame $window.actions
    ttk::button $window.actions.apply -text Apply -command [list ::GX::uiFieldFormApply $window]
    ttk::button $window.actions.close -text Close -command [list destroy $window]
    pack $window.actions.apply $window.actions.close -side left -padx 4
    pack $window.actions -side bottom -anchor e -padx 8 -pady 8
    set formStatus($window) ""
    ttk::label $window.status -textvariable ::GX::UiField::formStatus($window) -wraplength 580
    pack $window.status -side bottom -fill x -padx 8
    ttk::scrollbar $window.scroll -orient vertical -command [list $window.viewport yview]
    canvas $window.viewport -highlightthickness 0 -width 600
    $window.viewport configure -yscrollcommand [list $window.scroll set]
    ttk::frame $window.viewport.content -padding 8
    $window.viewport create window 0 0 -window $window.viewport.content -anchor nw -tags content
    bind $window.viewport <Configure> [list ::GX::uiFieldFormLayout $window %w]
    bind $window.viewport.content <Configure> [list $window.viewport configure -scrollregion [list 0 0 %w %h]]
    pack $window.scroll -side right -fill y
    pack $window.viewport -fill both -expand 1
    set mapping {};set row 0;set sectionRows {}
    if {$sections ne {}} {
        ttk::notebook $window.viewport.content.sections
        grid $window.viewport.content.sections -row 0 -column 0 -sticky nsew
        bind $window.viewport.content.sections <<NotebookTabChanged>> [list ::GX::uiFieldFormSectionLayout $window]
        dict for {section title} $sections {
            ttk::frame $window.viewport.content.sections.$section -padding 6
            $window.viewport.content.sections add $window.viewport.content.sections.$section -text $title
            grid columnconfigure $window.viewport.content.sections.$section 1 -weight 1
            dict set sectionRows $section 0
        }
    }
    dict for {key descriptor} $fields {
        set formValues($window,$key) [datasetPublicationV2DictDefault $initial $key [datasetPublicationV2DictDefault $descriptor default ""]]
        set frame $window.viewport.content
        set section [datasetPublicationV2DictDefault $descriptor section {}]
        if {$section ne {}&&$sections ne {}} {set frame $frame.sections.$section}
        ttk::label $frame.label$row -text [datasetPublicationV2DictDefault $descriptor label $key]
        if {$sections ne {}} {dict set descriptor compact 1}
        uiFieldCreate $frame.field$row $descriptor ::GX::UiField::formValues($window,$key)
        if {$sections ne {}&&$section ne {}} {
            set sr [dict get $sectionRows $section];dict incr sectionRows $section
            grid $frame.label$row -row $sr -column 0 -sticky nw -padx 4 -pady 2
            grid $frame.field$row -row $sr -column 1 -sticky ew -padx 4 -pady 2
        } else {
            grid $frame.label$row -row [expr {2*$row}] -column 0 -sticky nw -padx 5 -pady {6 1}
            grid $frame.field$row -row [expr {2*$row+1}] -column 0 -sticky ew -padx 5 -pady {1 6}
        }
        foreach child {entry opacity swatch reset inherit} {
            if {[winfo exists $frame.field$row.$child]} {bind $frame.field$row.$child <FocusIn> +[list ::GX::uiFieldFormSee $window $frame.field$row]}
        }
        dict set mapping $key $frame.field$row
        incr row
    }
    grid columnconfigure $window.viewport.content 0 -weight 1
    # Reuse the maintained contained-scroll owner for ordinary field forms,
    # including provider registration. Native editors keep their own wheel.
    uiFieldScrollAreaAttach $window.viewport $window.viewport.content
    dict set forms $window [dict create fields $fields widgets $mapping apply $apply]
    bind $window <Escape> [list destroy $window]
    bind $window <Destroy> [list ::GX::uiFieldFormDestroy $window %W]
    if {$sections ne {}} {after idle [list ::GX::uiFieldFormSectionLayout $window]}
    return $window
}
proc ::GX::uiFieldFormNote {window text} {
    variable ::GX::UiField::forms
    if {![dict exists $forms $window] || ![winfo exists $window.viewport.content]} {error {Explanatory notes require a live owned field form}}
    set content $window.viewport.content
    set row [lindex [grid size $content] 1]
    set label $content.labelNote$row
    ttk::label $label -text $text -width 1 -wraplength [expr {max(100,[winfo width $window.viewport]-26)}] -justify left
    grid $label -row $row -column 0 -sticky ew -padx 5 -pady 8
    return $label
}
proc ::GX::uiFieldFormField {window key} {
    variable ::GX::UiField::forms
    if {![dict exists $forms $window fields $key] || ![winfo exists $window]} {error {Choose a declared field in a live owned form}}
    return [dict create widget [dict get $forms $window widgets $key] descriptor [dict get $forms $window fields $key]]
}
proc ::GX::uiFieldFormValue {window key args} {
    variable ::GX::UiField::formValues
    set field [uiFieldFormField $window $key]
    if {[llength $args]>1} {error {Expected an optional declared field value}}
    if {[llength $args]} {
        set value [uiFieldNormalize [dict get $field descriptor] [lindex $args 0]]
        set formValues($window,$key) $value
        if {[dict get $field descriptor type] eq {color}} {uiFieldRefreshColor [dict get $field widget]}
    }
    return $formValues($window,$key)
}
proc ::GX::uiFieldFormLayout {window width} {
    if {![winfo exists $window.viewport]} return
    $window.viewport itemconfigure content -width $width
    set wrap [expr {max(100,$width-26)}]
    foreach child [winfo children $window.viewport.content] {
        if {[string match $window.viewport.content.label* $child]} {$child configure -wraplength $wrap}
        if {[winfo exists $child.error]} {$child.error configure -wraplength $wrap}
    }
    $window.status configure -wraplength $wrap
}
proc ::GX::uiFieldFormSectionEnabled {window section enabled} {
    variable ::GX::UiField::forms
    set enabled [uiFieldNormalize {type boolean} $enabled]
    set notebook $window.viewport.content.sections;set tab $notebook.$section
    if {![dict exists $forms $window]||![winfo exists $notebook]||$tab ni [$notebook tabs]} {error {Unknown form section}}
    $notebook tab $tab -state [expr {$enabled?"normal":"disabled"}]
    return $enabled
}
proc ::GX::uiFieldFormSee {window widget} {
    if {![winfo exists $window.viewport]} return
    set notebook $window.viewport.content.sections
    if {[winfo exists $notebook]} {foreach tab [$notebook tabs] {if {[string match ${tab}.* $widget]} {$notebook select $tab;break}}}
    uiFieldScrollSee $window.viewport $window.viewport.content $widget
}
proc ::GX::uiFieldVisibleBounds {widget} {
    if {![winfo exists $widget] || ![winfo ismapped $widget]} {return {x 0 y 0 width 0 height 0}}
    set left [winfo rootx $widget];set top [winfo rooty $widget]
    set right [expr {$left+[winfo width $widget]}];set bottom [expr {$top+[winfo height $widget]}]
    set window [winfo toplevel $widget];set parent $widget
    while {$parent ne $window} {
        set parent [winfo parent $parent]
        if {![winfo ismapped $parent]} {return {x 0 y 0 width 0 height 0}}
        set left [expr {max($left,[winfo rootx $parent])}];set top [expr {max($top,[winfo rooty $parent])}]
        set right [expr {min($right,[winfo rootx $parent]+[winfo width $parent])}]
        set bottom [expr {min($bottom,[winfo rooty $parent]+[winfo height $parent])}]
    }
    # A Toplevel's logical parent is not its native clipping parent.
    return [dict create x $left y $top width [expr {max(0,$right-$left)}] height [expr {max(0,$bottom-$top)}]]
}
proc ::GX::uiFieldViewportNotify {viewport scrollbar first last} {
    if {![winfo exists $viewport] || ![winfo exists $scrollbar]} return
    $scrollbar set $first $last
    if {[bind $viewport <<GXViewportChanged>>] ne {}} {event generate $viewport <<GXViewportChanged>> -when tail}
}
proc ::GX::uiFieldScrollSee {viewport content widget {alignment nearest}} {
    if {$alignment ni {nearest start}} {error {Unknown scroll alignment}}
    if {![winfo exists $viewport]||![winfo exists $widget]} return
    set total [winfo reqheight $content]
    # Root-coordinate differences also cover nested controls and widgets
    # packed into a different geometry parent, without depending on ancestry.
    set y [expr {[winfo rooty $widget]-[winfo rooty $content]}];set h [winfo height $widget]
    set top [$viewport canvasy 0];set bottom [$viewport canvasy [winfo height $viewport]]
    set room [winfo height $viewport]
    set increment [$viewport cget -yscrollincrement]
    set managed [expr {[llength [info commands ::GX::_uiFieldTabViewportFor]] && [_uiFieldTabViewportFor $widget] eq $viewport}]
    # The existing tab owner scrolls three24px units per wheel event. A tight
    # focus request may need pixel alignment, without changing that distance.
    set step [expr {$managed ? 24 : $increment}]
    set margin [expr {max(4,$step)+4}]
    if {$managed && $h<=$room} {set margin [expr {min($margin,($room-$h)/2)}]}
    set target {}
    if {$alignment eq {start} || $h>[winfo height $viewport] || $y<$top} {
        set target [expr {max(0,($y-$margin)/double(max(1,$total)))}]
    } elseif {$y+$h>$bottom} {
        set target [expr {max(0,($y+$h+$margin-$room)/double(max(1,$total)))}]
    }
    if {$target ne {}} {
        # Restoring24px here would quantize the origin again and can clip a
        # physically fitting control. Only the existing managed tab viewport
        # retains pixel precision; its wheel owner preserves the normal72px
        # movement. Other canvases retain their original increment/behavior.
        set precise [expr {$managed && $h<=$room && $room-$h<$step}]
        if {$precise} {$viewport configure -yscrollincrement 1}
        $viewport yview moveto $target
    }
}
proc ::GX::uiFieldFormApply {window} {
    variable ::GX::UiField::forms
    variable ::GX::UiField::formValues
    variable ::GX::UiField::formStatus
    set form [dict get $forms $window];set values {}
    if {[catch {
        dict for {key descriptor} [dict get $form fields] {
            set widget [dict get $form widgets $key]
            if {![uiFieldCommit $widget]} {focus $widget.entry;error "$key: $::GX::UiField::errors($widget)"}
            dict set values $key [uiFieldNormalize $descriptor $formValues($window,$key)]
        }
        uplevel #0 [list {*}[dict get $form apply] $values]
    } message]} {
        if {[dict exists $forms $window]&&[winfo exists $window]} {
            set formStatus($window) $message
        } elseif {![catch {winfo exists .} rootExists] && $rootExists} {
            # A normal callback may close its parent before a later operation
            # fails. Keep that error visible when its original form is gone.
            tk_messageBox -parent . -title {Action failed} -icon error -message $message
        }
        return 0
    }
    if {[dict exists $forms $window]&&[winfo exists $window]} {set formStatus($window) "Applied."}
    return 1
}
proc ::GX::uiFieldFormDestroy {window actual} {
    if {$window ne $actual} return
    variable ::GX::UiField::forms
    dict unset forms $window
    array unset ::GX::UiField::formValues "$window,*"
    unset -nocomplain ::GX::UiField::formStatus($window)
}

# Existing standard-module widget dispatch remains authoritative for special
# fields (Dataset, Selection, repeatable rows, units and scientific definitions).
rename ::GX::standardConfigWidget ::GX::standardConfigWidget_before_ui_field
proc ::GX::standardConfigWidget {parent id key row} {
    variable moduleCfg
    set type [string tolower [moduleConfigField $id $key type string]]
    if {$type ni {color double number} && !($id eq {plot.dataset} && $key eq {target_points} && $type eq {integer})} {tailcall ::GX::standardConfigWidget_before_ui_field $parent $id $key $row}
    set descriptor [dict create type $type label [moduleConfigField $id $key label $key] default [moduleConfigField $id $key default ""]]
    foreach option {required min max alpha allow_inherit} {
        set value [moduleConfigField $id $key $option ""]
        if {$value ne ""} {dict set descriptor $option $value}
    }
    ttk::label $parent.l$row -text [dict get $descriptor label]
    uiFieldCreate $parent.w$row $descriptor ::GX::moduleCfg($id,$key)
    grid $parent.l$row -row $row -column 0 -sticky e -padx 4 -pady 3
    grid $parent.w$row -row $row -column 1 -sticky ew -padx 4 -pady 3
}

# Validate pending typed input before constructing a standard-module runtime.
rename ::GX::writeStandardRuntimeConfig ::GX::writeStandardRuntimeConfig_before_ui_field
proc ::GX::writeStandardRuntimeConfig {id} {
    variable ::GX::UiField::widgets
    dict for {widget state} $widgets {
        # Match the complete module prefix; keys never contain comma/parenthesis.
        if {[string first "::GX::moduleCfg($id," [dict get $state variable]] != 0} continue
        set key [string range [dict get $state variable] [string length "::GX::moduleCfg($id,"] end-1]
        if {![moduleConfigFieldActive $id $key]} continue
        if {![uiFieldCommit $widget]} {error "$id: $::GX::UiField::errors($widget)"}
    }
    tailcall ::GX::writeStandardRuntimeConfig_before_ui_field $id
}

# Adaptive shared control rows; keep labels beside their inputs.
# UI-only placement: reserve room for native decorations/taskbars on forwarded
# displays, which do not expose the remote OS working-area API to Tk.
proc ::GX::uiFieldWindowFit {window {width {}} {height {}}} {
    if {![winfo exists $window]||[wm overrideredirect $window]||[winfo class $window] eq "ComboboxPopdown"} return
    # Tk text/error dialogs may own character-grid geometry. wm geometry and
    # minsize then use grid units, so applying pixel bounds makes them enormous.
    # Preserve that native size contract; the ordinary mapper is pixel-only.
    if {[wm grid $window] ne {}} return
    set availableWidth [expr {max(240,[winfo screenwidth $window]-40)}]
    set availableHeight [expr {max(180,[winfo screenheight $window]-100)}]
    if {$width eq {}} {
        set width [winfo width $window];set height [winfo height $window]
        # wm geometry locates the outer window. winfo x/y locate Tk's client,
        # including native-menu/decoration offsets, and caused repeated fits
        # and Preview rebuilds to walk down/right across the desktop.
        if {[regexp {^[0-9]+x[0-9]+([+-])([0-9]+)([+-])([0-9]+)$} [wm geometry $window] -> xs xv ys yv]} {
            set x [expr {$xs eq {+} ? $xv : [winfo screenwidth $window]-$width-$xv}]
            set y [expr {$ys eq {+} ? $yv : [winfo screenheight $window]-$height-$yv}]
        } else {set x [winfo x $window];set y [winfo y $window]}
    } else {set x 20;set y 20}
    # USPosition prevents forwarded multiwindow servers from auto-placing a
    # correctly sized client below the remote working area.
    set positionChanged [expr {[wm positionfrom $window] ne "user"}]
    wm positionfrom $window user
    lassign [wm minsize $window] minWidth minHeight
    wm minsize $window [expr {min($minWidth,$availableWidth)}] [expr {min($minHeight,$availableHeight)}]
    set width [expr {min($width,$availableWidth)}];set height [expr {min($height,$availableHeight)}]
    set x [expr {max(20,min($x,$availableWidth-$width+20))}]
    set y [expr {max(20,min($y,$availableHeight-$height+20))}]
    if {$width>1&&$height>1} {
        set geometry ${width}x${height}+${x}+${y}
        if {$positionChanged||[wm geometry $window] ne $geometry} {wm geometry $window $geometry}
    }
}
proc ::GX::uiFieldWindowMapped {widget} {
    if {[winfo exists $widget]&&[winfo toplevel $widget] eq $widget} {
        after idle [list ::GX::uiFieldWindowFit $widget]
    }
}
# Appearance is host presentation only. Persistent choices belong solely to
# CONFIGURATION_API_v1. Apply once before any theme-dependent widget construction:
# Tk theme switches discard custom styles, and live font changes invalidate native
# embed layout. System/default leaves all interpreter font/theme defaults intact.
proc ::GX::uiAppearanceInitialize {} {
    if {[info exists ::GX::ui(appearanceInitialized)]} return
    set ::GX::ui(appearanceInitialized) 1
    set ::GX::ui(appearanceWarning) {}
    set baselineTheme [ttk::style theme use]
    set theme [configurationGet ui.theme]
    if {$theme ne "system"} {
        if {$theme ni [ttk::style theme names] || [catch {ttk::style theme use $theme} reason]} {
            ttk::style theme use $baselineTheme
            set ::GX::ui(appearanceWarning) "Saved theme '$theme' is unavailable; using $baselineTheme. Choose an installed theme and Save."
        }
    }
    set family [configurationGet ui.font_family]
    set size [configurationGet ui.font_size]
    if {$family ne "system" && $family ni [font families]} {
        append ::GX::ui(appearanceWarning) " Saved font '$family' is unavailable; using interpreter fonts."
        set family system
    }
    set baselineSize [font actual TkDefaultFont -size]
    if {$baselineSize < 0} {set baselineSize [expr {abs($baselineSize)/[tk scaling]}]}
    set delta [expr {$size eq "system" ? 0 : $size-$baselineSize}]
    foreach name {TkDefaultFont TkTextFont TkMenuFont TkHeadingFont TkCaptionFont TkSmallCaptionFont TkIconFont TkTooltipFont TkFixedFont} {
        if {$name ni [font names]} continue
        if {$family ne "system" && $name ne "TkFixedFont"} {font configure $name -family $family}
        if {$size ne "system"} {
            set base [font actual $name -size]
            # Pixel-sized named fonts retain their unit rather than treating pixels
            # as points. The default size ratio preserves their relative sizing.
            set adjusted [expr {$base < 0 ? -max(8,int(abs($base)*double($size)/$baselineSize)) : int(max(8,$base+$delta))}]
            font configure $name -size $adjusted
        }
    }
}
proc ::GX::uiAppearanceEffective {} {
    return "ttk: [ttk::style theme use] | Tk [package present Tk] | GUI: [font actual TkDefaultFont -family] [font actual TkDefaultFont -size] | Heading: [font actual TkHeadingFont -family] [font actual TkHeadingFont -size] | Mono: [font actual TkFixedFont -family] [font actual TkFixedFont -size] | Tk scaling: [format %.3f [tk scaling]]"
}
# VcXsrv mirrors redirected pixmaps through root-shadow damage. Retain dev089's
# one complete-region notification after map paint, with configurable timing.
# The server gate remains mandatory; this never redraws other windows/pixels.
proc ::GX::uiFieldComboboxStatus {} {
    if {![configurationGet ui.x11_popup_repair_enabled]} {return {disabled by user}}
    if {[tk windowingsystem] ne "x11" || ![string match {*HC-Consult*} [winfo server .]]} {return {not applicable on this X server}}
    if {[info exists ::GX::ui(comboboxDamageUnavailable)]} {return "native helper unavailable: $::GX::ui(comboboxDamageUnavailable)"}
    return {active for recognized server}
}
proc ::GX::uiFieldComboboxInstall {} {
    if {![configurationGet ui.x11_popup_repair_enabled]} {
        if {[info exists ::GX::ui(comboboxDamageTimers)]} {
            dict for {popup timer} $::GX::ui(comboboxDamageTimers) {after cancel $timer}
            set ::GX::ui(comboboxDamageTimers) {}
        }
        return
    }
    if {[tk windowingsystem] ne "x11" || ![string match {*HC-Consult*} [winfo server .]]} return
    if {![llength [info commands ::GX::UiX11::popupDamage]]} {
        if {[catch {load [file join $::GX::scriptDir core nativegui libgxtxt_ui_x11.so] Gxtxtuix11} reason]} {
            set ::GX::ui(comboboxDamageUnavailable) $reason
            return
        }
    }
    unset -nocomplain ::GX::ui(comboboxDamageUnavailable)
    if {[info exists ::GX::ui(comboboxDamageInstalled)]} return
    set ::GX::ui(comboboxDamageInstalled) 1
    set ::GX::ui(comboboxDamageTimers) {}
    bind ComboboxPopdown <Map> +[list ::GX::uiFieldComboboxPopupMapped %W]
    bind ComboboxPopdown <Unmap> +[list ::GX::uiFieldComboboxPopupCancel %W]
    bind ComboboxPopdown <Destroy> +[list ::GX::uiFieldComboboxPopupCancel %W]
}
proc ::GX::uiFieldComboboxPopupCancel {popup} {
    if {[info exists ::GX::ui(comboboxDamageTimers)] && [dict exists $::GX::ui(comboboxDamageTimers) $popup]} {
        after cancel [dict get $::GX::ui(comboboxDamageTimers) $popup]
        dict unset ::GX::ui(comboboxDamageTimers) $popup
    }
}
proc ::GX::uiFieldComboboxPopupMapped {popup} {
    uiFieldComboboxPopupCancel $popup
    if {[uiFieldComboboxStatus] ne "active for recognized server"} return
    dict set ::GX::ui(comboboxDamageTimers) $popup [after [configurationGet ui.x11_popup_repair_delay_ms] [list ::GX::uiFieldComboboxPopupDamage $popup]]
}
proc ::GX::uiFieldComboboxPopupDamage {popup} {
    uiFieldComboboxPopupCancel $popup
    # Recheck policy and window lifecycle at execution, including pending timers
    # when the user disables repair or closes/reopens a popup rapidly.
    if {![winfo exists $popup] || ![winfo ismapped $popup] || [uiFieldComboboxStatus] ne "active for recognized server"} return
    if {[catch {::GX::UiX11::popupDamage $popup} reason]} {
        set ::GX::ui(comboboxDamageUnavailable) $reason
        if {[llength [info commands ::GX::configurationAppearanceRefresh]]} {configurationAppearanceRefresh}
    }
}
source [file join [file dirname [info script]] ui_field_controls_layout_v1.tcl]

namespace eval ::GX::UiField {variable tableLayoutAfter {}}
proc ::GX::_uiFieldTreeFontRows {tree style} {
    if {![winfo exists $tree]} return
    set height [expr {[font metrics TkDefaultFont -linespace]+8}]
    if {[ttk::style lookup $style -rowheight] ne $height || [ttk::style lookup $style -font] ne {TkDefaultFont}} {
        ttk::style configure $style -font TkDefaultFont -rowheight $height
    }
    if {[$tree cget -style] ne $style} {$tree configure -style $style}
    # Tk can retain an already computed row metric when a theme is selected
    # again even though its style lookup reports the new value. Refresh only
    # when an actual visible row proves that cache stale; avoid event loops.
    foreach item [$tree children {}] {
        set bounds [$tree bbox $item]
        if {[llength $bounds]!=4} continue
        if {[lindex $bounds 3]!=$height} {
            $tree configure -style Treeview
            $tree configure -style $style
        }
        break
    }
}
proc ::GX::uiFieldInspectionColumnsFit {tree {options {}}} {
    ttk::style configure GXInspection.Treeview -font TkDefaultFont -rowheight [expr {[font metrics TkDefaultFont -linespace]+8}]
    if {[$tree cget -style] ne "GXInspection.Treeview"} {$tree configure -style GXInspection.Treeview}
    set columns [$tree cget -columns]
    if {{tree} in [$tree cget -show]} {set columns [linsert $columns 0 #0]}
    set recursive [datasetPublicationV2DictDefault $options recursive 0]
    set fill [datasetPublicationV2DictDefault $options fill {}]
    foreach column $fill {if {$column ni $columns} {error {Inspection fill column is not declared}}}
    set rows [$tree children {}];set depths {}
    foreach id $rows {dict set depths $id 0}
    if {$recursive} {
        for {set index 0} {$index<[llength $rows] && $index<512} {incr index} {
            set id [lindex $rows $index]
            foreach child [$tree children $id] {
                if {[llength $rows]>=512} break
                lappend rows $child;dict set depths $child [expr {[dict get $depths $id]+1}]
            }
        }
    }
    foreach column $columns {
        # A not-yet-populated tree may have an intentionally blank #0 heading.
        # Preserve its declared initial width until real identity text exists.
        if {$column eq {#0} && ![llength $rows]} continue
        set width [expr {[font measure TkHeadingFont [$tree heading $column -text]]+22}]
        foreach id $rows {
            if {$column eq {#0}} {set text [$tree item $id -text]} else {set text [$tree set $id $column]}
            set indent [expr {$column eq {#0} && $recursive?20*([dict get $depths $id]+1):0}]
            set width [expr {max($width,[font measure TkDefaultFont $text]+22+$indent)}]
        }
        set width [expr {min(32767,$width)}]
        set stretch [expr {$column in $fill}]
        if {[$tree column $column -width]!=$width||[$tree column $column -stretch]!=$stretch} {$tree column $column -width $width -stretch $stretch}
        $tree column $column -minwidth [expr {[font measure TkHeadingFont [$tree heading $column -text]]+22}]
    }
}
proc ::GX::uiFieldInspectionColumnsSchedule {tree {options {}}} {
    variable ::GX::UiField::tableLayoutAfter
    if {[dict exists $tableLayoutAfter $tree]} {return}
    dict set tableLayoutAfter $tree [after idle [list ::GX::_uiFieldInspectionColumnsApply $tree $options]]
}
proc ::GX::_uiFieldInspectionColumnsApply {tree {options {}}} {
    variable ::GX::UiField::tableLayoutAfter
    dict unset tableLayoutAfter $tree
    if {[winfo exists $tree]} {uiFieldInspectionColumnsFit $tree $options}
}

source [file join [file dirname [info script]] ui_menu_api_v1.tcl]
source [file join [file dirname [info script]] ui_text_editing_v1.tcl]

proc ::GX::uiFieldFormSectionLayout {window} {
    set notebook $window.viewport.content.sections
    if {![winfo exists $notebook]} return
    set tab [$notebook select];if {$tab eq {} || ![winfo exists $tab]} return
    set windowId [winfo id $window];set notebookId [winfo id $notebook];set tabId [winfo id $tab]
    update idletasks
    # Idle lifecycle delivery may close or replace the entire form while this
    # callback yields. Never resize a retired widget or its reused pathname.
    foreach widget [list $window $notebook $tab] expected [list $windowId $notebookId $tabId] {
        if {![winfo exists $widget] || [winfo id $widget] ne $expected} return
    }
    if {[$notebook select] ne $tab || ![winfo exists $window.actions] || ![winfo exists $window.status] || ![winfo exists $window.viewport]} return
    $notebook configure -height [winfo reqheight $tab]
    lassign [uiMenuWorkarea $window [winfo rootx $window] [winfo rooty $window]] left top areaWidth areaHeight
    set chrome [expr {[font metrics TkDefaultFont -linespace]+54+[winfo reqheight $window.actions]+[winfo reqheight $window.status]}]
    set desired [expr {max(300,min($areaHeight-90,[winfo reqheight $tab]+$chrome))}]
    set width [winfo width $window];if {$width<430} {set width 760}
    wm geometry $window ${width}x$desired
    $window.viewport yview moveto 0
}

source [file join [file dirname [info script]] ui_field_viewer_regions_v1.tcl]

proc ::GX::_uiFieldSelectorViewerChanged {widget viewer changed} {
    set panel [_uiFieldSelectorPanel $widget $viewer]
    if {$changed eq $viewer && [winfo exists $panel]} {event generate $panel <<ViewerResized>>}
}
