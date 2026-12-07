# SPDX-License-Identifier: GPL-3.0-or-later
# Declarative Viewer adapters. These encode declared GUI contracts, never infer
# scientific types from Tcl parseability or a Tcl object's current cache type.
namespace eval ::GX::ViewerWorkspaceCodec {variable bindings {};variable domains {}}
proc ::GX::viewerGuiWorkspaceProviderEnsure {module provider design mode handlers context} {
    set enabled 0;foreach component [dict get $design components] {if {[dict get $component type] eq {workspace}} {set enabled 1;break}}
    if {!$enabled} {return {}}
    set wp [datasetPublicationV2DictDefault $context workspace_provider [string map {. _ - _} $module]_${provider}_interface_state]
    set open [datasetPublicationV2DictDefault $context workspace_open [list ::GX::viewerGuiDesignWorkspaceOpen $module $provider $design $mode $handlers]]
    sessionWorkspaceProviderRegister $wp [dict create module_id $module viewer_provider $provider type {Designed Viewer state} schema gxtxt.viewer_interface_state.v1 version 1 validate ::GX::viewerGuiDesignStateValidate open $open native_contract NATIVE_WORKSPACE_API_v1 encode ::GX::viewerGuiWorkspaceEncode decode ::GX::viewerGuiWorkspaceDecode native_required_fields {schema text values object bindings object choices object visibility object domain_state object design object}]
    return [dict create provider $wp open $open]
}
proc ::GX::viewerWorkspaceCodecRegister {kind key callback {decode {}}} {
    if {$kind ni {bindings domains} || ![llength $callback]} {error {Invalid Viewer Workspace codec contribution}}
    if {[dict exists [set ::GX::ViewerWorkspaceCodec::$kind] $key] && [dict get [set ::GX::ViewerWorkspaceCodec::$kind] $key] ne $callback} {error {Viewer Workspace codec owner cannot be replaced in this process}}
    dict set ::GX::ViewerWorkspaceCodec::$kind $key $callback
    if {$decode ne {}} {nativeWorkspaceCodecDecodeRegister $callback $decode}
}
proc ::GX::_viewerWorkspaceDesignEncode {design} {
    set fields {};set capabilities [viewerGuiComponentCapabilities]
    dict for {key value} $design {
        switch -- $key {
            extensions {dict set fields $key [nativeWorkspaceEncode {map text} $value]}
            components {
                set items {}
                foreach component $value {
                    set encoded {};set type [dict get $component type]
                    dict for {field data} $component {
                        if {$field eq {properties}} {
                            set properties {}
                            dict for {property setting} $data {
                                set datatype [dict get $capabilities $type properties $property]
                                set shape [dict get {dictionary {map text} list {array text} boolean bool number real string text choice text identifier text} $datatype]
                                if {$property eq {command_icons}} {set shape {map {record {icon text icon_disabled text icon_hover text icon_selected text presentation text icon_position text icon_size int icon_spacing int tooltip text tooltip_selected text}}}}
                                if {$property eq {scientific_sweep_axes}} {set shape {map {map text}}}
                                if {$type eq {cad_sketch} && $property eq {plane}} {set shape {record {origin {array real} normal {array real} u_axis {array real}}}}
                                dict set properties $property [nativeWorkspaceEncode $shape $setting]
                            }
                            dict set encoded $field [list object $properties]
                        } else {dict set encoded $field [nativeWorkspaceEncode [expr {$field eq {layout}?{map text}:{text}}] $data]}
                    }
                    lappend items [list object $encoded]
                }
                dict set fields $key [list array $items]
            }
            requirements {dict set fields $key [nativeWorkspaceEncode {map int} $value]}
            session_default_enabled {dict set fields $key [nativeWorkspaceEncode bool $value]}
            shell {dict set fields $key [nativeWorkspaceEncode {record {inspector_width int inspector_side text status text}} $value]}
            origin {dict set fields $key [nativeWorkspaceEncode {map text} $value]}
            handlers {dict set fields $key [nativeWorkspaceEncode {map {record {arguments {array text} effect text label text default text available bool}}} $value]}
            catalog - contract_visualizer {dict set fields $key [nativeWorkspaceEncode {map text} $value]}
            icons {dict set fields $key [nativeWorkspaceEncode {map {record {title text category text license text source_format text source_data text sha256 text png text png_sha256 text width int height int alpha bool}}} $value]}
            schema - title - module_id - provider_id - version - geometry - initial_action - target {dict set fields $key [list text $value]}
            default {error "Undeclared Viewer design field '$key'"}
        }
    }
    return [list object $fields]
}
proc ::GX::_viewerWorkspaceValuesEncode {design values} {
    set components {};foreach component [dict get $design components] {dict set components [dict get $component id] $component}
    set fields {}
    dict for {id value} $values {
        if {![dict exists $components $id]} {error "Saved GUI property '$id' is undeclared"}
        set component [dict get $components $id];set type [dict get $component type];set shape text
        if {$type in {checkbutton toggle}} {set shape bool}
        if {$type eq {list}} {set shape {array int}}
        if {$type eq {api_catalog}} {set shape {record {query text surface text offset int selectedRecord text}}}
        if {$type eq {progress}} {set shape real}
        if {$type eq {field}} {
            set datatype [datasetPublicationV2DictDefault [dict get $component properties] datatype string]
            if {$datatype in {integer double number boolean}} {set shape [dict get {integer int double real number real boolean bool} $datatype]}
        }
        dict set fields $id [nativeWorkspaceEncode $shape $value]
    }
    return [list object $fields]
}
proc ::GX::viewerGuiWorkspaceEncode {payload {template {}}} {
    if {[dict exists $payload design]} {set template [dict get $payload design]}
    if {$template eq {}} {error {A typed Viewer Workspace requires its declared interface schema}}
    set fields {}
    dict for {key value} $payload {
        switch -- $key {
            schema {dict set fields $key [list text $value]}
            values {dict set fields $key [_viewerWorkspaceValuesEncode $template $value]}
            design {dict set fields $key [_viewerWorkspaceDesignEncode $value]}
            choices {dict set fields $key [nativeWorkspaceEncode {map {array text}} $value]}
            visibility {dict set fields $key [nativeWorkspaceEncode {map bool} $value]}
            gui_properties {dict set fields $key [nativeWorkspaceEncode {record {geometry text}} $value]}
            custom_state {dict set fields $key $value}
            bindings - domain_state {
                set result {};set kind [expr {$key eq {bindings}?{bindings}:{domains}}]
                dict for {id record} $value {
                    set codec [expr {$kind eq {bindings}?[dict get $record kind]:$id}]
                    if {![dict exists [set ::GX::ViewerWorkspaceCodec::$kind] $codec]} {error "Native Viewer Workspace codec '$codec' is unavailable"}
                    dict set result $id [uplevel #0 [list {*}[dict get [set ::GX::ViewerWorkspaceCodec::$kind] $codec] $record]]
                }
                dict set fields $key [list object $result]
            }
            history {dict set fields $key [_viewerWorkspaceHistoryStorageEncode $value $template]}
            default {error "Undeclared Viewer Workspace field '$key'"}
        }
    }
    return [list object $fields]
}
proc ::GX::viewerGuiWorkspaceEncodeState {design state} {
    # History patches may remove an optional field with the published sentinel.
    set fields {};dict for {key value} $state {
        if {$value eq {@gxtxt.recipe.delete}} {dict set fields $key [list text $value]} else {
            dict set fields $key [dict get [lindex [viewerGuiWorkspaceEncode [dict create $key $value] $design] 1] $key]
        }
    }
    return [list object $fields]
}
proc ::GX::viewerGuiWorkspaceDecode {typed} {
    set result {}
    dict for {key value} [lindex $typed 1] {
        if {$key eq {custom_state}} {dict set result $key $value} elseif {$key eq {bindings}} {dict set result $key [_viewerWorkspaceBindingsDecode $value]} elseif {$key eq {domain_state}} {dict set result $key [_viewerWorkspaceDomainsDecode $value]} elseif {$key eq {history}} {
            dict set result $key [nativeWorkspaceHistoryDecode $value ::GX::viewerGuiWorkspaceDecode]
        } else {dict set result $key [nativeWorkspaceDecode $value]}
    }
    return $result
}
proc ::GX::nativeWorkspaceHistoryDecode {typed decodeState} {
    set typed [_viewerWorkspaceHistoryStorageDecode $typed]
    set record {}
    dict for {key value} [lindex $typed 1] {
        if {$key eq {base}} {dict set record $key [uplevel #0 [list {*}$decodeState $value]]} elseif {$key eq {steps}} {
            set steps {};foreach step [lindex $value 1] {
                set decoded {};dict for {field data} [lindex $step 1] {
                    if {$field eq {patch}} {dict set decoded $field [uplevel #0 [list {*}$decodeState $data]]} else {dict set decoded $field [nativeWorkspaceDecode $data]}
                };lappend steps $decoded
            };dict set record $key $steps
        } else {dict set record $key [nativeWorkspaceDecode $value]}
    }
    return $record
}
proc ::GX::nativeWorkspaceHistoryEncode {record encodeState} {
    set fields {}
    dict for {key value} $record {
        switch -- $key {
            base {dict set fields $key [uplevel #0 [list {*}$encodeState $value]]}
            steps {
                set steps {}
                foreach step $value {
                    set item {};dict for {field data} $step {
                        switch -- $field {
                            patch {set encoded [uplevel #0 [list {*}$encodeState $data]]}
                            api_version - timestamp {set encoded [list int $data]}
                            parameters {set encoded [nativeWorkspaceEncode {map text} $data]}
                            targets - result_ids {set encoded [nativeWorkspaceEncode {array text} $data]}
                            default {set encoded [list text $data]}
                        }
                        dict set item $field $encoded
                    }
                    lappend steps [list object $item]
                }
                dict set fields $key [list array $steps]
            }
            cursor - legacy_import {dict set fields $key [list int $value]}
            required_apis {dict set fields $key [nativeWorkspaceEncode {array text} $value]}
            sources {dict set fields $key [nativeWorkspaceEncode {array {record {source_kind text dataset_id text fingerprint text request {named curve_request}}}} $value]}
            plugin_versions {dict set fields $key [nativeWorkspaceEncode {map text} $value]}
            default {dict set fields $key [list text $value]}
        }
    }
    return [list object $fields]
}
proc ::GX::_viewerWorkspaceCppEncode {record} {
    return [nativeWorkspaceEncode {record {snapshot {map text} callback_contract text state {record {values {array real} counter int}}}} $record]
}
::GX::viewerWorkspaceCodecRegister domains restricted_cpp ::GX::_viewerWorkspaceCppEncode
proc ::GX::_viewerWorkspaceMarkdownAssetMetadataEncode {metadata} {
    # Existing resource fields retain their public typed semantics. Managed
    # Resource metadata extensions remain explicitly inert text, never inferred
    # objects, callbacks or additional scientific/resource authority.
    lassign [dict get $::GX::WorkspaceScientificCodec::shapes resource_metadata] kind declared
    set fields {}
    dict for {key value} $metadata {
        set shape [datasetPublicationV2DictDefault $declared $key text]
        dict set fields $key [nativeWorkspaceEncode $shape $value]
    }
    return [list object $fields]
}
proc ::GX::_viewerWorkspaceMarkdownEncode {drafts} {
    set resource {resource {codec ::GX::_viewerWorkspaceMarkdownAssetMetadataEncode}}
    set baseline [list record [dict create dataset_id text kind text contract text format text media_type text producer text immutable bool sha256 text revision text assets [list map $resource]]]
    set shape [list record [dict create schema text text text baseline $baseline baseline_text text \
        assets [list map $resource] view {record {source bool rendered bool outline bool properties bool resources bool}} \
        cursor text selection {array text} splitters {map {array real}} yview {array real} xview {array real} zoom real destination_id text]]
    set fields {}
    dict for {component draft} $drafts {
        if {[dict get $draft schema] ne {gxtxt.markdown_draft.v1}} {error {Unsupported Markdown Workspace draft}}
        foreach key {text baseline_text} {
            set value [dict get $draft $key]
            if {[string length [encoding convertto utf-8 $value]]>4194304 || [string first \x00 $value]>=0} {error {Markdown Workspace text exceeds its UTF-8 bound}}
        }
        _documentAssetsValidate [dict get $draft assets]
        if {[dict exists $draft baseline assets]} {_documentAssetsValidate [dict get $draft baseline assets]}
        foreach key {xview yview} {if {[dict exists $draft $key] && [llength [dict get $draft $key]] ni {1 2}} {error {Markdown scroll state requires one anchor or a legacy pair of finite fractions}}}
        if {[dict exists $draft selection] && [llength [dict get $draft selection]] ni {0 2}} {error {Markdown selection requires zero or two source indices}}
        dict for {splitter positions} [datasetPublicationV2DictDefault $draft splitters {}] {
            if {![regexp {^[a-z][a-z0-9_]{0,127}$} $splitter] || [llength $positions]>16} {error {Invalid Markdown splitter state}}
            foreach fraction $positions {if {![string is double -strict $fraction] || !($fraction>=0 && $fraction<=1)} {error {Markdown splitter fractions must be between zero and one}}}
        }
        dict set fields $component [nativeWorkspaceEncode $shape $draft]
    }
    return [list object $fields]
}
::GX::viewerWorkspaceCodecRegister domains markdown_drafts ::GX::_viewerWorkspaceMarkdownEncode
proc ::GX::_viewerWorkspaceUmlEncode {drafts} {
    if {[dict size $drafts]>64 || [string bytelength $drafts]>16777216} {error {UML draft domain exceeds its 64-document/16 MiB bound}}
    set baseline {record {dataset_id text kind text contract text format text media_type text producer text immutable bool sha256 text revision text declared_profile text}}
    set shape [list record [dict create schema text text text baseline $baseline baseline_text text last_valid_source text selected text \
        view {record {source bool diagram bool outline bool properties bool diagnostics bool}} splitters {array real} \
        viewport {record {mode text zoom real pan {array real} selected text}} cursor text selection {array text} xview {array real} yview {array real} destination_id text]]
    set fields {}
    dict for {component draft} $drafts {
        if {![regexp {^[A-Za-z_][A-Za-z0-9_]{0,63}$} $component]} {error {Invalid UML draft component identity}}
        _umlEditorDraftValidate $draft
        dict set fields $component [nativeWorkspaceEncode $shape $draft]
    }
    return [list object $fields]
}
::GX::viewerWorkspaceCodecRegister domains uml_drafts ::GX::_viewerWorkspaceUmlEncode


# This versioned typed storage envelope shares
# immutable repeated subtrees; its decoded complete recipe is unchanged. It
# contains no Tcl serialization, new Resource grant or scientific admission.
proc ::GX::_viewerWorkspaceHistoryStorageEncode {record template} {
    return [_nativeWorkspaceHistoryCompactTyped [nativeWorkspaceHistoryEncode $record [list ::GX::viewerGuiWorkspaceEncodeState $template]]]
}
proc ::GX::_nativeWorkspaceHistoryCompactTyped {typed} {
    # Preserve the original representation for ordinary small histories.
    if {[string bytelength $typed]<=1048576} {return $typed}
    set original [_viewerWorkspaceHistoryGraphMeasure $typed]
    if {[catch {_viewerWorkspaceHistoryGraphPack $typed} graph options]} {
        if {[dict get $options -errorcode] eq {GX WORKSPACE HISTORY_GRAPH LIMIT}} {return $typed}
        return -options $options $graph
    }
    # This weight mirrors the existing native persistence accounting only to
    # choose a smaller representation. Native Workspace remains the authority
    # for CAS, owner/currentness, aggregate and persisted-size admission.
    if {[lindex [_viewerWorkspaceHistoryGraphMeasure $graph] 0]>=[lindex $original 0]} {return $typed}
    return $graph
}
# A Fitter History step can replace the complete list of sources even when only
# visibility changed. Keep the first complete typed Preview and share an exact
# repeat only with the same source in the preceding source list.
proc ::GX::_workspaceFitterPreviewPatch {patch previousName budgetName decode} {
    upvar 1 $previousName previous $budgetName budget
    lassign $patch kind fields
    if {$kind ne {object} || ![dict exists $fields workspace_sources]} {return $patch}
    set sources [dict get $fields workspace_sources]
    if {$sources eq {text @gxtxt.recipe.delete}} {set previous {};return $patch}
    if {[lindex $sources 0] ne {array}} {error {Invalid Curve Fitter History sources}}
    set next {};set entries {};set ids {}
    foreach source [lindex $sources 1] {
        lassign $source kind entry
        if {$kind ne {object} || [lindex [dict get $entry id] 0] ne {text}} {error {Invalid Curve Fitter History source}}
        set id [lindex [dict get $entry id] 1]
        if {[dict exists $ids $id]} {error {Duplicate Curve Fitter History source}}
        dict set ids $id 1
        lassign [dict get $entry state] stateKind state
        if {$stateKind ne {object}} {error {Invalid Curve Fitter History source state}}
        if {[dict exists $state preview_receipt]} {
            set preview [dict get $state preview_receipt]
            set binding [list $id]
            foreach field {sourceKind dataset sourceSha x y sourceIdentities loadedBinding filters sourceTransformManifest} {
                lappend binding [expr {[dict exists $state $field] ? [dict get $state $field] : {}}]
            }
            if {$decode && $preview eq {null {}}} {
                if {![dict exists $previous $binding]} {error {Curve Fitter History references an unavailable source Preview}}
                lassign [dict get $previous $binding] preview cost
                incr budget -$cost
                if {$budget<0} {error {Repeated Previews exceed the scientific History record budget}}
                dict set state preview_receipt $preview
            } else {
                if {[lindex $preview 0] ne {object}} {error {Invalid typed Curve Fitter Preview}}
                if {!$decode && [dict exists $previous $binding] && [lindex [dict get $previous $binding] 0] eq $preview} {
                    dict set state preview_receipt {null {}}
                }
                # The original History owner bounds its complete untyped record
                # at 8 MiB plus the existing legacy envelope allowance. Charge
                # every restored reference for its actual scientific content.
                set cost 0
                if {$decode} {set cost [expr {1+[string bytelength [nativeWorkspaceScientificDecode $preview]]}]}
            }
            dict set next $binding [list $preview $cost]
            dict set entry state [list object $state]
        }
        lappend entries [list object $entry]
    }
    set previous $next
    dict set fields workspace_sources [list array $entries]
    return [list object $fields]
}
proc ::GX::_workspaceFitterPreviewHistory {typed decode} {
    lassign $typed kind fields
    if {$kind ne {object} || [dict get $fields workbench_id] ne {text viewer.dataset_curve_fit} ||
        [dict get $fields format] ne {text gxtxt.scientific_recipe.v1}} {error {Invalid Curve Fitter History owner or format}}
    set marker {text gxtxt.fitter_history_previews.v1}
    if {$decode} {
        if {[dict get $fields preview_storage] ne $marker} {error {Unknown Curve Fitter History storage format}}
        dict unset fields preview_storage
    } else {
        if {[dict exists $fields preview_storage]} {error {Unexpected nested Curve Fitter History storage marker}}
        dict set fields preview_storage $marker
    }
    set previous {};set budget 8392704
    dict set fields base [_workspaceFitterPreviewPatch [dict get $fields base] previous budget $decode]
    lassign [dict get $fields steps] stepsKind steps
    if {$stepsKind ne {array} || [llength $steps]>4096} {error {Invalid Curve Fitter History step list}}
    set out {}
    foreach step $steps {
        lassign $step stepKind item
        if {$stepKind ne {object}} {error {Invalid Curve Fitter History step}}
        dict set item patch [_workspaceFitterPreviewPatch [dict get $item patch] previous budget $decode]
        lappend out [list object $item]
    }
    dict set fields steps [list array $out]
    return [list object $fields]
}

proc ::GX::_viewerWorkspaceHistoryStorageDecode {typed} {
    if {[lindex $typed 0] eq {object} && [dict exists [lindex $typed 1] format] &&
        [dict get [lindex $typed 1] format] eq {text gxtxt.viewer_history_graph.v2}} {
        set typed [_viewerWorkspaceHistoryGraphUnpack $typed]
    }
    if {[lindex $typed 0] eq {object} && [dict exists [lindex $typed 1] preview_storage] &&
        [dict exists [lindex $typed 1] workbench_id] && [dict get [lindex $typed 1] workbench_id] eq {text viewer.dataset_curve_fit}} {
        return [_workspaceFitterPreviewHistory $typed 1]
    }
    return $typed
}

# Packed object-key strings remain subject to the original native key rule.
proc ::GX::_viewerWorkspaceHistoryGraphKeyBytes {key} {
 set bytes [string length [encoding convertto utf-8 $key]]
 if {$bytes>4096 || [string first "\u0000" $key]>=0} {
  return -code error -errorcode {GX WORKSPACE HISTORY_GRAPH KEY} {Invalid expanded History property key}
 }
 return $bytes
}
proc ::GX::_viewerWorkspaceHistoryGraphMeasure {typed {depth 0}} {
 if {$depth>64 || [llength $typed]!=2} {error {Invalid typed history depth/value}}
 lassign $typed kind value
 set bytes 48;set nodes 1;set height 0
 switch -- $kind {
  object - resource {
   dict for {key child} $value {
    lassign [_viewerWorkspaceHistoryGraphMeasure $child [expr {$depth+1}]] size count childHeight
    incr bytes [expr {[_viewerWorkspaceHistoryGraphKeyBytes $key]+$size}];incr nodes $count
    set height [expr {max($height,$childHeight+1)}]
   }
  }
  array {
   foreach child $value {
    lassign [_viewerWorkspaceHistoryGraphMeasure $child [expr {$depth+1}]] size count childHeight
    incr bytes $size;incr nodes $count;set height [expr {max($height,$childHeight+1)}]
   }
  }
  text - int - bool - real {incr bytes [string length [encoding convertto utf-8 $value]]}
  null {if {$value ne {}} {error {Invalid typed history null}}}
  default {error {Unknown typed history kind}}
 }
 if {$bytes>16777216 || $nodes>262144} {return -code error -errorcode {GX WORKSPACE HISTORY_GRAPH LIMIT} {Expanded typed history exceeds original bound}}
 return [list $bytes $nodes $height]
}
proc ::GX::_viewerWorkspaceHistoryGraphIntern {typed memoName poolName} {
 upvar 1 $memoName memo $poolName pool
 if {[dict exists $memo $typed]} {return [dict get $memo $typed]}
 lassign $typed kind value
 switch -- $kind {
  object {
   set keys {};set refs {}
   dict for {key child} $value {lappend keys [list text $key];lappend refs [list int [_viewerWorkspaceHistoryGraphIntern $child memo pool]]}
   set item [list object [dict create kind {text object} keys [list array $keys] children [list array $refs]]]
  }
  array {
   set refs {};foreach child $value {lappend refs [list int [_viewerWorkspaceHistoryGraphIntern $child memo pool]]}
   set item [list object [dict create kind {text array} children [list array $refs]]]
  }
  default {set item [list object [dict create kind {text atom} value $typed]]}
 }
 set index [llength $pool];lappend pool $item;dict set memo $typed $index;return $index
}
proc ::GX::_viewerWorkspaceHistoryGraphPack {typed} {
 _viewerWorkspaceHistoryGraphMeasure $typed
 set memo {};set pool {};set root [_viewerWorkspaceHistoryGraphIntern $typed memo pool]
 set stepCount -1;set cursor {int -1}
 if {[lindex $typed 0] eq {object} && [dict exists [lindex $typed 1] steps] && [dict exists [lindex $typed 1] cursor] &&
     [lindex [dict get [lindex $typed 1] steps] 0] eq {array} && [lindex [dict get [lindex $typed 1] cursor] 0] eq {int}} {
  set stepCount [llength [lindex [dict get [lindex $typed 1] steps] 1]];set cursor [dict get [lindex $typed 1] cursor]
 }
 set result [list object [dict create format {text gxtxt.viewer_history_graph.v2} root [list int $root] nodes [list array $pool] step_count [list int $stepCount] cursor $cursor]]
 _viewerWorkspaceHistoryGraphMeasure $result
 return $result
}
proc ::GX::_viewerWorkspaceHistoryGraphReference {typed limit} {
 if {[llength $typed]!=2 || [lindex $typed 0] ne {int} || ![string is entier -strict [lindex $typed 1]] || [lindex $typed 1]<0 || [lindex $typed 1]>=$limit} {error {History graph requires a backward node reference}}
 return [lindex $typed 1]
}
proc ::GX::_viewerWorkspaceHistoryGraphUnpack {graph} {
 _viewerWorkspaceHistoryGraphMeasure $graph
 if {[llength $graph]!=2 || [lindex $graph 0] ne {object}} {error {Invalid typed history graph envelope}}
 set fields [lindex $graph 1]
 if {[dict keys $fields] ne {format root nodes step_count cursor} || [dict get $fields format] ne {text gxtxt.viewer_history_graph.v2} || [lindex [dict get $fields nodes] 0] ne {array}} {error {Invalid typed history graph schema}}
 set pool [lindex [dict get $fields nodes] 1]
 if {![llength $pool] || [llength $pool]>262144} {error {Invalid typed history graph pool}}
 set root [_viewerWorkspaceHistoryGraphReference [dict get $fields root] [llength $pool]]
 if {$root!=[llength $pool]-1} {error {History graph root must be its final node}}
 set decoded {};set sizes {};set counts {};set heights {};set dependencies {};set i 0
 foreach node $pool {
  if {[llength $node]!=2 || [lindex $node 0] ne {object}} {error {Invalid history graph node}}
  set n [lindex $node 1];set indexes {}
  if {![dict exists $n kind] || [lindex [dict get $n kind] 0] ne {text}} {error {Invalid history graph node kind}}
  set kind [lindex [dict get $n kind] 1]
  if {$kind eq {atom}} {
   if {[dict keys $n] ne {kind value} || [lindex [dict get $n value] 0] ni {null text int bool real resource}} {error {Invalid history graph atom}}
   set value [dict get $n value];lassign [_viewerWorkspaceHistoryGraphMeasure $value] bytes count height
  } elseif {$kind in {object array}} {
   set expected [expr {$kind eq {object}?{kind keys children}:{kind children}}]
   if {[dict keys $n] ne $expected || [lindex [dict get $n children] 0] ne {array}} {error {Invalid history graph container}}
   set refs [lindex [dict get $n children] 1];set keys {}
   if {$kind eq {object}} {
    if {[lindex [dict get $n keys] 0] ne {array}} {error {Invalid history graph keys}}
    foreach key [lindex [dict get $n keys] 1] {if {[lindex $key 0] ne {text}} {error {Invalid history graph key}};_viewerWorkspaceHistoryGraphKeyBytes [lindex $key 1];lappend keys [lindex $key 1]}
    if {[llength $keys]!=[llength $refs] || [llength [lsort -unique $keys]]!=[llength $keys]} {error {Duplicate/mismatched history graph keys}}
   }
   # Charge every expanded use BEFORE constructing a Tcl container. A tiny
   # shared graph cannot bypass the original expanded graph/node/depth bounds.
   set bytes 48;set count 1;set height 0;set indexes {}
   foreach ref $refs {
    set index [_viewerWorkspaceHistoryGraphReference $ref $i];lappend indexes $index
    incr bytes [lindex $sizes $index];incr count [lindex $counts $index]
    set height [expr {max($height,1+[lindex $heights $index])}]
   }
   foreach key $keys {incr bytes [string length [encoding convertto utf-8 $key]]}
   if {$bytes>16777216 || $count>262144 || $height>64} {return -code error -errorcode {GX WORKSPACE HISTORY_GRAPH LIMIT} {Expanded history graph exceeds original bound}}
   set contents {}
   if {$kind eq {object}} {foreach key $keys index $indexes {dict set contents $key [lindex $decoded $index]}} else {foreach index $indexes {lappend contents [lindex $decoded $index]}}
   set value [list $kind $contents]
  } else {error {Unknown history graph node kind}}
  lappend decoded $value;lappend sizes $bytes;lappend counts $count;lappend heights $height;lappend dependencies $indexes;incr i
 }
 set seen {};set work [list $root]
 while {[llength $work]} {set index [lindex $work end];set work [lrange $work 0 end-1];if {[dict exists $seen $index]} continue;dict set seen $index 1;lappend work {*}[lindex $dependencies $index]}
 if {[dict size $seen]!=[llength $pool]} {error {Unreachable typed History graph nodes}}
 set result [lindex $decoded $root];set stepCount -1;set cursor {int -1}
 if {[lindex $result 0] eq {object} && [dict exists [lindex $result 1] steps] && [dict exists [lindex $result 1] cursor] &&
     [lindex [dict get [lindex $result 1] steps] 0] eq {array} && [lindex [dict get [lindex $result 1] cursor] 0] eq {int}} {
  set stepCount [llength [lindex [dict get [lindex $result 1] steps] 1]];set cursor [dict get [lindex $result 1] cursor]
 }
 if {[dict get $fields step_count] ne [list int $stepCount] || [dict get $fields cursor] ne $cursor} {error {History graph listing headers differ from expanded recipe}}
 return $result
}
