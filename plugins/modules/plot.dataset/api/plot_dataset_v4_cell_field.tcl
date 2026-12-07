# Generic exact cell-associated triangular field adapter. Uses existing canonical
# Datasets, coordinate snapshots and Graph Metadata; no FEM solver or store.
# SPDX-License-Identifier: GPL-3.0-or-later
# Script Bridge operation policy: plot_dataset_v4_cell_field.script_bridge_policy.json (source evidence; runtime admission remains with shared registry).
proc ::GX::PlotDatasetAPIv4::validateSpec {spec} {
    _ready
    set presentation [_get $spec native_presentation {}]
    if {[dict exists $spec native_presentation] && [_get $presentation schema {}] ne {GXTXT_NATIVE_GRAPH_PRESENTATION_v1}} {
        error {Unsupported native graph presentation schema}
    }
    if {[dict exists $presentation camera]} {::GX::viewerCameraValidate [dict get $presentation camera]}
    foreach settings [concat [list [_get $presentation axes {}]] [dict values [_get $presentation panels {}]]] {
        foreach field {x_format y_format y2_format z_format} {
            if {[dict exists $settings $field]} {::GX::plotNumericTickFormatValidate [dict get $settings $field] $field}
        }
    }
    if {[dict exists $spec comparison]} {::GX::comparisonPlotValidate [dict get $spec comparison]}
    set result [::GX::PlotDatasetAPIv2::validateSpec $spec];_validateXLevels $spec;_validateNative2DAspect $spec;_cellFieldBindings $spec;return $result
}
proc ::GX::PlotDatasetAPIv4::cellFieldSpec {dataset xVariable yVariable binding {title {Cell-associated field}}} {
    set s [dict create id cell_field dataset_id $dataset x_variable_id $xVariable y_variable_id $yVariable kind scatter axis left label $title cell_field $binding]
    _cellFieldValidate $s
    set spec [newSpec -title $title];dict set spec panels [list [dict create id main axes {} annotations {} series [list $s]]]
    return $spec
}
proc ::GX::PlotDatasetAPIv4::cellFieldProfileSpec {fieldSpec} {
    # A profile of the actual stored samples, with no interpolation/centerline.
    # The same complete field admission authenticates its scalar and topology.
    cellFieldSourceIdentity $fieldSpec
    set field [lindex [dict get [lindex [dict get $fieldSpec panels] 0] series] 0]
    set sample [dict create id samples dataset_id [dict get $field dataset_id] x_variable_id [dict get $field x_variable_id] y_variable_id [dict get $field cell_field scalar_variable_id] kind scatter axis left label {Actual cell-centroid samples, all Y}]
    set spec [newSpec -title {Field magnitude versus X at actual cell centroids}]
    dict set spec panels [list [dict create id main axes {} annotations {} series [list $sample]]]
    validateSpec $spec
    return $spec
}
proc ::GX::PlotDatasetAPIv4::_cellFieldValidate {series} {
    set b [dict get $series cell_field]
    if {[_get $b schema {}] ne {GXTXT_CELL_FIELD_BINDING_v1}} {error {Unsupported cell-field binding schema}}
    foreach key {nodes_dataset_id node_id_variable_id x_variable_id y_variable_id cell_id_variable_id node_variable_ids scalar_variable_id} {if {![dict exists $b $key]||[dict get $b $key] eq {}} {error "Cell-field binding requires $key"}}
    foreach key [dict keys $b] {if {$key ni {schema nodes_dataset_id node_id_variable_id x_variable_id y_variable_id cell_id_variable_id node_variable_ids scalar_variable_id}} {error "Unknown cell-field binding field $key"}}
    if {[llength [dict get $b node_variable_ids]]!=3 || [llength [lsort -unique [dict get $b node_variable_ids]]]!=3} {error {Triangle connectivity requires exactly three stable node-reference variables}}
    foreach key {family_variable_id secondary_variable_id ordering_variable_id source_row_ordinals row_filters} {if {[_get $series $key {}] ne {}} {error {Cell-field topology is complete and unfiltered; publish an explicit canonical submesh before applying row/group transformations}}}
    set cell [dict get $series dataset_id];set nodes [dict get $b nodes_dataset_id]
    set cellIds [concat [list [dict get $b cell_id_variable_id]] [dict get $b node_variable_ids]]
    set nodeIds [list [dict get $b node_id_variable_id]]
    set cellVariables [concat $cellIds [dict get $b scalar_variable_id]]
    set nodeVariables [concat $nodeIds [list [dict get $b x_variable_id] [dict get $b y_variable_id]]]
    foreach ds [list $cell $nodes] ids [list $cellVariables $nodeVariables] integers [list $cellIds $nodeIds] {
        set schema {}
        foreach variable [::GX::datasetVariableSchemaV3 $ds] {dict set schema [dict get $variable variable_id] $variable}
        foreach id $ids {
            if {![dict exists $schema $id]} {error "Dataset $ds has no variable_id $id"}
            set v [dict get $schema $id]
            set dtype [dict get $v dtype]
            if {[dict get $v rank]!=1 || $dtype ni {float16 float32 float64 int8 int16 int32 int64 uint8 uint16 uint32 uint64}} {
                error {Cell-field roles require real numeric rank-one canonical variables}
            }
            if {$id in $integers && $dtype ni {int8 int16 int32 int64 uint8 uint16 uint32 uint64}} {
                error {Node/cell/connectivity identities require true integer variable types}
            }
        }
    }
    return $b
}
proc ::GX::PlotDatasetAPIv4::_cellFieldColumns {ds ids limit} {
    set token [::GX::tableStreamOpenDataset $::GX::currentSession $ds [lsort -unique $ids] 4096 {numeric_transport values}];set columns {};set count 0
    try {while {1} {set part [::GX::tableStreamNext $token];incr count [dict get $part row_count];if {$count>$limit} {error {Exact cell-field source exceeds native bounded topology capacity}}
        dict for {id values} [dict get $part values] {dict lappend columns $id {*}$values}
        if {[dict get $part eof]} break
    }} finally {::GX::tableStreamClose $token}
    return $columns
}
proc ::GX::PlotDatasetAPIv4::_cellFieldDescriptor {ds x y rows} {
    # The topology stream has already counted the actual rows. Use the
    # existing Curve Source identity/schema owners without opening a new stream.
    set session $::GX::currentSession
    set identities [list [::GX::curveSourceDatasetIdentity $session $ds]]
    set variables [::GX::_curveSourceSelectedVariables $ds $x $y]
    if {$x eq $y || $rows<1} {error {Cell-field source requires two variables and at least one row}}
    foreach variable $variables {
        if {[dict get $variable dtype] eq {string}} {error {Cell-field coordinates must be numeric}}
    }
    set request [dict create dataset_id $ds x_variable_id $x y_variable_id $y display_budget 16 start 0 count $rows]
    set sourceId "curve-source:[::GX::datasetStorageSha256Text $session [list $identities [dict remove $request display_budget]]]"
    return [dict create api_id CURVE_SOURCE_API_v1 api_version 1 source_id $sourceId source_kind dataset \
        row_identity_kind dataset_row request $request row_count $rows variables $variables \
        source_identities $identities display_budget 16 display_is_scientific_data 0]
}
proc ::GX::PlotDatasetAPIv4::cellFieldSourceIdentity {spec} {
    # The same complete canonical binding as the 2D owner; no renderer tokens.
    validateSpec $spec
    if {[llength [dict get $spec panels]]!=1} {error {A Native3D cell field requires exactly one panel}}
    set series [dict get [lindex [dict get $spec panels] 0] series]
    if {[llength $series]!=1 || ![dict exists [lindex $series 0] cell_field]} {error {Choose one complete cell-associated field}}
    set s [lindex $series 0]
    return [dict create spec $spec sources [_cellFieldSources $s [dict get $s cell_field]]]
}
proc ::GX::PlotDatasetAPIv4::_cellFieldSources {series binding} {
    set sources {}
    foreach ds [list [dict get $series dataset_id] [dict get $binding nodes_dataset_id]] {
        dict set sources $ds [dict create scientific_identity [::GX::datasetViewerScientificIdentity $ds] coordinates [::GX::datasetCoordinateRead $::GX::currentSession $ds]]
    }
    return $sources
}
proc ::GX::PlotDatasetAPIv4::_cellFieldColorRange {lo hi} {
    foreach value [list $lo $hi] {
        if {![string is double -strict $value] || [catch {expr {abs(double($value))<Inf}} finite] || !$finite} {error {Cell-field scalar range requires finite values}}
    }
    if {$hi<$lo} {error {Cell-field scalar range must be ordered}}
    set source [list $lo $hi]
    # Match the existing Native2D cell-field display policy. This changes only
    # color normalization, never canonical values, precision or uncertainty.
    set scale [expr {max(abs($lo),abs($hi),1e-300)}]
    set flat [expr {$hi-$lo<=1e-12*$scale}]
    if {$flat} {
        set center [expr {$lo/2.0+$hi/2.0}];set pad [expr {.05*$scale}]
        set lo [expr {max(-1.7976931348623157e308,$center-$pad)}]
        set hi [expr {min(1.7976931348623157e308,$center+$pad)}]
    }
    return [dict create source_scalar_range $source color_range [list $lo $hi] display_range_expanded $flat]
}
proc ::GX::PlotDatasetAPIv4::cellFieldNativeScene {spec} {
    set identity [cellFieldSourceIdentity $spec]
    set series [lindex [dict get [lindex [dict get $spec panels] 0] series] 0]
    set key [list native_planar_scene_v1 $identity]
    return [::GX::datasetPreviewDerivedCache $::GX::currentSession plot.dataset [dict get $series dataset_id] $key \
        [list _cellFieldNativeScenePrepare $spec $identity]]
}
proc ::GX::PlotDatasetAPIv4::_cellFieldNativeScenePrepare {spec identity} {
    set s [lindex [dict get [lindex [dict get $spec panels] 0] series] 0]
    set b [dict get $s cell_field];set nodes [dict get $b nodes_dataset_id]
    set unit [dict get [::GX::datasetVariableV3ById $nodes [dict get $b x_variable_id]] unit]
    # A planar spatial mesh has two length coordinates. Convert compatible Y
    # coordinates to X units; never turn field amplitude into geometric height.
    ::GX::unitRegistryConversionPlan $unit mm
    set axes [dict create x [dict create display_unit $unit] left [dict create display_unit $unit]]
    set field [_cellFieldSeries $s $axes [dict get $identity sources]]
    if {[cellFieldSourceIdentity $spec] ne $identity} {error {Cell-field source changed during preparation; rebind explicitly}}
    set lo Inf;set hi -Inf
    foreach cell [dict get $field mesh_cells] {set value [lindex $cell 4];set lo [expr {min($lo,$value)}];set hi [expr {max($hi,$value)}]}
    set scalarDisplay [_cellFieldColorRange $lo $hi]
    lassign [dict get $scalarDisplay color_range] colorLo colorHi
    set view [::GX::viewerSceneDefaults];dict set view lighting 0;dict set view initial_fit_scene 1
    set graphics [_get [_get $spec native_presentation {}] graphics {}]
    set background [_get $graphics background {}]
    if {$background ni {{} transparent}} {
        set rgb [_rgb $background]
        dict set view background_rgb $rgb;dict set view background_bottom_rgb $rgb
    }
    set edges [::GX::PlotDatasetAPIv2::_bool [_get $graphics cell_edges 1] cell_edges]
    set layer [dict create source_mode cell_field kind surface dataset_id [dict get $s dataset_id] source_dataset_id $nodes \
        mesh_nodes [dict get $field mesh_nodes] mesh_cells [dict get $field mesh_cells] \
        layer_order 0 visible 1 opacity 1 representation [expr {$edges ? {surface_edges} : {surface}}] base_color {0.7;0.8;0.9} \
        line_width 1 point_size 3 backface_culling 0 scalar_coloring 1 scalar_array cell_value \
        vector_array {} radius_array {} opacity_array {} color_array {} tube_radius 0 colormap viridis \
        scalar_unit [dict get $field scalar_unit] scalar_range "$colorLo;$colorHi" coordinate_unit $unit local_transform {} texture {} \
        provenance canonical_planar_cell_field embedding {XY plane; Z=0; no 3D physics or CAD volume}]
    set rangeCaption "cell values [format %.8g $lo]..[format %.8g $hi] [dict get $field scalar_unit]"
    if {[dict get $scalarDisplay display_range_expanded]} {append rangeCaption " · colors [format %.8g $colorLo]..[format %.8g $colorHi] (display scale)"}
    return [dict create layers [dict create canonical_cell_field $layer] view $view source_identity $identity scalar_display $scalarDisplay \
        caption "XY ($unit), Z=0 · $rangeCaption · exact cells; no interpolation"]
}
proc ::GX::PlotDatasetAPIv4::_cellFieldSeries {series axes {sources {}}} {
    if {{native_cell_field} ni [dict get [::GX::Native2D::core api_info] capabilities]} {error {The installed Native2D owner lacks exact cell-field support; no scatter fallback is allowed}}
    set b [_cellFieldValidate $series];set ds [dict get $series dataset_id];set nodes [dict get $b nodes_dataset_id]
    set ni [dict get $b node_id_variable_id];set nx [dict get $b x_variable_id];set ny [dict get $b y_variable_id]
    if {$sources eq {}} {set sources [_cellFieldSources $series $b]}
    # Store one numerical topology for both renderers. Conversion to a view's
    # axis units is a presentation step and cannot cause another source read.
    set key [list cell_field_topology_v1 $b [dict get $series x_variable_id] [dict get $series y_variable_id] $sources]
    set topology [::GX::datasetPreviewDerivedCache $::GX::currentSession plot.dataset $ds $key \
        [list _cellFieldReadTopology $series $b $sources]]
    set nd [dict get $topology nodes]
    set context [dict get $sources $nodes coordinates]
    set xtarget [_get [_get $axes x {}] display_unit [dict get [::GX::datasetVariableV3ById $nodes $nx] unit]];set ytarget [_get [_get $axes left {}] display_unit [dict get [::GX::datasetVariableV3ById $nodes $ny] unit]]
    set xs [_coordinate $context $nx [dict get $nd $nx] $xtarget];set ys [_coordinate $context $ny [dict get $nd $ny] $ytarget]
    set meshNodes {};foreach id [dict get $nd $ni] x $xs y $ys {lappend meshNodes [list $id $x $y]}
    set scalar [dict get $b scalar_variable_id]
    set cells [dict get $topology cells]
    return [dict merge $series [dict create kind cell_field mesh_nodes $meshNodes mesh_cells $cells mesh_dataset_id $nodes scalar_variable_id $scalar scalar_unit [dict get [::GX::datasetVariableV3ById $ds $scalar] unit] points {} source_points {} source_rows {} point_identity_kind source_cell row_count [llength $cells] coordinate_context [dict get $sources $ds coordinates] source_descriptors [dict get $topology descriptors]]]
}
proc ::GX::PlotDatasetAPIv4::_cellFieldReadTopology {series b sources} {
    set ds [dict get $series dataset_id];set nodes [dict get $b nodes_dataset_id]
    set ni [dict get $b node_id_variable_id];set nx [dict get $b x_variable_id];set ny [dict get $b y_variable_id]
    set ci [dict get $b cell_id_variable_id];set refs [dict get $b node_variable_ids];set scalar [dict get $b scalar_variable_id]
    set nd [_cellFieldColumns $nodes [list $ni $nx $ny] 60000];set cd [_cellFieldColumns $ds [concat [list $ci $scalar] $refs] 30000]
    lassign $refs a b c;set meshCells {};set row 0
    foreach id [dict get $cd $ci] a0 [dict get $cd $a] a1 [dict get $cd $b] a2 [dict get $cd $c] value [dict get $cd $scalar] {lappend meshCells [list $id $a0 $a1 $a2 $value $row];incr row}
    set descriptors [list [_cellFieldDescriptor $ds [dict get $series x_variable_id] [dict get $series y_variable_id] $row] \
        [_cellFieldDescriptor $nodes $nx $ny [llength [dict get $nd $ni]]]]
    if {[_cellFieldSources $series [dict get $series cell_field]] ne $sources} {error {Cell-field source changed during topology capture.}}
    return [dict create nodes $nd cells $meshCells descriptors $descriptors]
}
proc ::GX::PlotDatasetAPIv4::_cellFieldBindings {spec} {
    set bindings {};if {[dict get $spec graph_id] eq {plot.dataset.xyz}} {return $bindings}
    foreach p [dict get $spec panels] {foreach s [dict get $p series] {if {[dict exists $s cell_field]} {_cellFieldValidate $s;dict set bindings [dict get $s id] [dict get $s cell_field]}}}
    return $bindings
}
proc ::GX::PlotDatasetAPIv4::_cellFieldRestore {spec metadata} {
    if {[_get $metadata native_plot_v4_cell_field_required 0]&&(![dict exists $metadata native_plot_v4_cell_fields]||[dict get $metadata native_plot_v4_cell_fields] eq {})} {error {Required scientific cell-field binding is unavailable; refusing a centroid-scatter fallback}}
    if {![dict exists $metadata native_plot_v4_cell_fields]} {return $spec}
    set fields [dict get $metadata native_plot_v4_cell_fields];set panels {};set consumed {}
    foreach p [dict get $spec panels] {set series {};foreach s [dict get $p series] {set id [dict get $s id];if {[dict exists $fields $id]} {dict set s cell_field [dict get $fields $id];lappend consumed $id};lappend series $s};dict set p series $series;lappend panels $p}
    dict for {id binding} $fields {if {$id ni $consumed} {error {Persistent cell-field binding references a missing canonical series; reconcile explicitly before rendering}}}
    dict set spec panels $panels;return $spec
}
proc ::GX::PlotDatasetAPIv4::_specSourceVariables {spec} {
    set variables {};if {[dict get $spec graph_id] eq {plot.dataset.xyz}} {set series [list $spec]} else {set series {};foreach p [dict get $spec panels] {lappend series {*}[dict get $p series]}}
    foreach s $series {
        set ds [dict get $s dataset_id]
        foreach id [_snapshotVariableIds [expr {[dict get $spec graph_id] eq {plot.dataset.xyz}?$spec:[dict create graph_id plot.dataset.xy panels [list [dict create series [list $s]]]]}]] {dict set variables "$ds:$id" [dict create dataset_id $ds variable_id $id]}
        if {[dict exists $s cell_field]} {set b [dict get $s cell_field];set nodes [dict get $b nodes_dataset_id]
            foreach id [list [dict get $b node_id_variable_id] [dict get $b x_variable_id] [dict get $b y_variable_id]] {dict set variables "$nodes:$id" [dict create dataset_id $nodes variable_id $id]}
            foreach id [concat [list [dict get $b cell_id_variable_id] [dict get $b scalar_variable_id]] [dict get $b node_variable_ids]] {dict set variables "$ds:$id" [dict create dataset_id $ds variable_id $id]}
        }
    };return $variables
}

# Existing public removal owners remain authoritative. Reconcile only this
# optional binding after an explicit canonical series/panel removal.
proc ::GX::PlotDatasetAPIv4::_cellFieldReconcile {ref} {
    set md [::GX::graphMetadataRead [_graphRef $ref]]
    if {![dict exists $md native_plot_v4_cell_fields]} return
    set spec [::GX::PlotDatasetAPIv2::loadSpec $ref];set ids {}
    foreach panel [dict get $spec panels] {foreach series [dict get $panel series] {lappend ids [dict get $series id]}}
    set fields {};dict for {id binding} [dict get $md native_plot_v4_cell_fields] {if {$id in $ids} {dict set fields $id $binding}}
    ::GX::graphMetadataUpdate [_graphRef $ref] [dict create native_plot_v4_cell_fields $fields native_plot_v4_cell_field_required [expr {[dict size $fields]>0}]]
}
proc ::GX::PlotDatasetAPIv4::removeSeries {ref seriesId} {
    _ready;set result [::GX::PlotDatasetAPIv1::removeSeries $ref $seriesId];_cellFieldReconcile $ref;return $result
}
proc ::GX::PlotDatasetAPIv4::removePanel {ref panelId} {
    _ready;set result [::GX::PlotDatasetAPIv2::removePanel $ref $panelId];_cellFieldReconcile $ref;return $result
}
