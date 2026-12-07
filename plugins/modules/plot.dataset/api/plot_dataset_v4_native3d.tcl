# Script Bridge operation policy: plot_dataset_v4_native3d.script_bridge_policy.json (source evidence; runtime admission remains with shared registry).
# Genuine Native3D geometry and persistent representations. The existing CORE
# Viewer Scene/Layer and Interactive Document stores own all durable identity.
proc ::GX::PlotDatasetAPIv4::_3dReady {} {
    _ready
    # CORE owns scientific geometry/rendering independently of UI launchers.
    # Reuse installed capabilities and the original loader; never enable a Viewer.
    ::GX::graphNative3DServiceRequire
    if {![llength [info commands ::GX::Native3D::plotV4Geometry]]} {set path [file join $::GX::scriptDir core native3d bin libgx3de_plot_v4.so];if {[info exists ::env(GX3D_PLOT_V4_LIBRARY)]} {set path $::env(GX3D_PLOT_V4_LIBRARY)};load $path Gx3deplotv4}
}
# Resolve the existing per-variant/module display budget without persisting a
# second configuration. This is the same inheritance used by pd_3d_options.
proc ::GX::PlotDatasetAPIv4::_3dDisplayConfig {spec} {
    set config [dict merge [_get $spec config {}] [_get [_get $spec native_presentation {}] plot_config {}]]
    foreach {field fallback} {reduction_mode auto target_points 6000 auto_reduce_threshold 12000} {
        set value [_get $config $field inherit]
        set inherited [expr {$value in {{} inherit}}]
        if {$inherited} {set value [expr {[info exists ::GX::moduleCfg(plot.dataset,$field)]?$::GX::moduleCfg(plot.dataset,$field):$fallback}]}
        if {$field eq {reduction_mode}} {
            set value [string tolower [string trim $value]]
            if {$value ni {auto none stride minmax}} {error {Invalid 3D reduction mode}}
        } else {
            if {![string is double -strict $value]||![expr {abs($value)<Inf && $value==floor($value) && $value>=100}]} {error "3D $field must be a finite integer of at least 100"}
            if {$field eq {target_points}&&!$inherited&&$value>8000000} {error {3D target_points must be 100..8000000}}
        }
        dict set config $field $value
    }
    # Capture the declared/inherited preference without replacing it with an
    # internal read budget. Historical finite preferences have no upper bound.
    set rows [_get $config chunk_rows inherit]
    if {$rows in {{} inherit}} {set rows [expr {[info exists ::GX::moduleCfg(plot.dataset,chunk_rows)]?$::GX::moduleCfg(plot.dataset,chunk_rows):5000}]}
    if {![string is double -strict $rows] || [catch {expr {abs($rows)<Inf}} finite] || !$finite} {
        error {3D chunk_rows must be finite and numeric}
    }
    dict set config chunk_rows $rows
    if {[_get $spec family_variable_id {}] ne {}} {
        set unit [_get $config family_display_unit inherit]
        if {$unit in {{} inherit}} {set unit [expr {[info exists ::GX::moduleCfg(plot.dataset,family_display_unit)]?$::GX::moduleCfg(plot.dataset,family_display_unit):{auto}}]}
        dict set config family_display_unit $unit
        set family [dict get $spec family_variable_id]
        set variable [::GX::datasetVariableV3ById [dict get $spec dataset_id] $family]
        if {[dict get $variable dtype] ne {string}} {
            set context [::GX::datasetCoordinateRead $::GX::currentSession [dict get $spec dataset_id]]
            if {![dict exists $config family_auto_display_unit]} {dict set config family_auto_display_unit [dict get $context variables $family display_unit]}
            if {![dict exists $config family_coordinate_revision]} {dict set config family_coordinate_revision [dict get $context revision]}
        }
    }
    return $config
}
# Match the established numeric preparer's round/minimum policy while keeping
# each native worker read within its independent memory budget. Clamp before
# integer conversion so very large finite historical preferences remain valid.
proc ::GX::PlotDatasetAPIv4::_3dEffectiveChunkRows {rows} {
    if {![string is double -strict $rows] || [catch {expr {abs($rows)<Inf}} finite] || !$finite} {error {3D chunk_rows must be finite and numeric}}
    if {$rows<=100} {return 100}
    if {$rows>=65536} {return 65536}
    return [expr {int(round($rows))}]
}
# Capture resolved inherited preferences in disposable transport/snapshot data.
# The worker read budget is applied only when preparing geometry.
proc ::GX::PlotDatasetAPIv4::_3dCapturedSpec {spec} {
    set effective [_3dDisplayConfig $spec]
    foreach field {reduction_mode target_points auto_reduce_threshold chunk_rows family_display_unit family_auto_display_unit family_coordinate_revision} {
        if {[dict exists $effective $field]} {dict set spec native_presentation plot_config $field [dict get $effective $field]}
    }
    return $spec
}
proc ::GX::PlotDatasetAPIv4::_3dGeometry {spec directory} {
    _3dReady;validateSpec $spec;file mkdir $directory
    if {[dict exists $spec xyz_series]} {
        set number 0
        foreach series [dict get $spec xyz_series] {
            # Prepare each source separately so filters, grid completeness,
            # topology and original row ordinals stay local to the series.
            set input [dict merge [dict remove $spec xyz_series] $series]
            set index [incr number]
            if {[catch {_3dGeometry $input [file join $directory series_$index]} part options]} {
                return -options $options "3D series '[dict get $series series_id]': $part"
            }
            set label [_get $series label {}]
            if {$label eq {}} {set label [dict get $series series_id]}
            set layers {}
            foreach layer [dict get $part layers] {
                set caption $label
                if {[llength [dict get $part layers]]>1} {append caption " · [dict get $layer family_identity]"}
                dict set layer family_identity $caption
                dict set layer dataset_id [dict get $series dataset_id]
                lappend layers $layer
            }
            dict set part layers $layers
            if {$number==1} {set result $part;continue}
            dict lappend result layers {*}$layers
            dict incr result source_rows [dict get $part source_rows]
            foreach key {bounds scalar_range} {
                set limits {};set i 0
                foreach previous [dict get $result $key] value [dict get $part $key] {
                    lappend limits [expr {[incr i]%2 ? min($previous,$value) : max($previous,$value)}]
                }
                dict set result $key $limits
            }
        }
        return $result
    }
    dict set spec config [_3dDisplayConfig $spec]
    set dataset [dict get $spec dataset_id];set ids {};foreach role {x y z family color} {set id [_get $spec ${role}_variable_id {}];if {$id ne {}} {dict set ids $role $id}}
    if {[dict exists $ids color]&&[_get [_get $spec config {}] plot_type line3] in {line3 contour3}} {error {Color C is not supported by line3 or contour3; clear the binding or choose another scientific kind}}
    set filters [_get $spec row_filters {}]
    set selection [_get $spec source_row_ordinals {}]
    set ordering [_get $spec ordering_variable_id {}]
    set cols [dict values $ids]
    foreach filter $filters {lappend cols [dict get $filter filter_variable_id]}
    if {$ordering ne {}} {lappend cols $ordering}
    set sortRows [expr {$ordering ni [list {} [dict get $ids x]] && [_get [dict get $spec config] plot_type line3] eq "line3"}]
    if {$sortRows} {set ordered {}}
    set path [file join $directory .xyz_source_[pid].tsv];set fd {};set stream {}
    try {
        set fd [open $path w];fconfigure $fd -encoding utf-8 -translation lf
        set context [::GX::datasetCoordinateRead $::GX::currentSession $dataset];set np [_get $spec native_presentation {}];set graphics [_get $np graphics {}];set zLevel [_get [_axisPresentation $np] z_level_scale [::GX::levelScaleDefaults]]
        set canonicalGrid [expr {[dict get [::GX::datasetVariableV3ById $dataset [dict get $ids z]] rank]==2}]
        if {$canonicalGrid && ($filters ne {} || $selection ne {})} {error {Row filters require tabular XYZ data; this Z variable is a rank-two grid}}
        set selected {}
        foreach row $selection {dict set selected $row 1}
        if {!$canonicalGrid} {set stream [::GX::tableStreamOpenDataset $::GX::currentSession $dataset [lsort -unique $cols] [_3dEffectiveChunkRows [dict get $spec config chunk_rows]] {numeric_transport values}]}
        if {$canonicalGrid} {_3dCanonicalGridWrite $spec $ids $context $graphics $zLevel $fd} else {
        while {1} {
            set chunk [::GX::tableStreamNext $stream];set columns [dict get $chunk values];set n [dict get $chunk row_count]
            set offset [dict get $chunk offset]
            set colorId [_get $ids color [dict get $ids z]];set target [_get $graphics color_unit auto]
            if {$target in {auto inherit {}}} {set target [expr {[dict exists $ids color]?{source}:[_get [_get [_get $spec axes {}] z {}] display_unit source]}]}
            set finite {};set indices {};set i 0;foreach value [dict get $columns $colorId] {if {[string is double -strict $value]&&[expr {abs($value)<Inf}]} {lappend finite $value;lappend indices $i};incr i}
            set colorValues [lrepeat $n NaN];foreach i $indices value [_coordinate $context $colorId $finite $target] {lset colorValues $i $value}
            foreach axis {x y z} {
                set target [_get [_get [_get $spec axes {}] $axis {}] display_unit source]
                set original [dict get $columns [dict get $ids $axis]];set finite {};set indices {};set i 0
                foreach value $original {if {[string is double -strict $value]&&[expr {abs($value)<Inf}]} {lappend finite $value;lappend indices $i};incr i}
                set converted [_coordinate $context [dict get $ids $axis] $finite $target];if {$axis eq {z}} {set converted [_levelValues $context [dict get $ids z] $converted $target $zLevel]};set result [lrepeat $n NaN];foreach i $indices value $converted {lset result $i $value};dict set axisValues $axis $result
            }
            for {set i 0} {$i<$n} {incr i} {
                set row [expr {$offset+$i}]
                if {$selection ne {} && ![dict exists $selected $row]} continue
                set eligible 1
                foreach filter $filters {
                    set value [lindex [dict get $columns [dict get $filter filter_variable_id]] $i]
                    if {![::GX::graphSeriesFilterRowMatch $filter $value]} {set eligible 0;break}
                }
                if {!$eligible} continue
                set values {};foreach axis {x y z} {lappend values [lindex [dict get $axisValues $axis] $i]}
                set family _;if {[dict exists $ids family]} {set family [lindex [dict get $columns [dict get $ids family]] $i];if {$family ne {}} {set family [::GX::graphSeriesCanonicalMember [dict get [::GX::datasetVariableV3ById $dataset [dict get $ids family]] dtype] $family]};if {$family eq {}} {set family _missing;set values {NaN NaN NaN}}}
                set color [lindex $colorValues $i]
                set line [join [concat [list $row] $values [list [binary encode base64 -maxlen 0 [encoding convertto utf-8 $family]] $color]] \t]
                if {$sortRows} {
                    set key [lindex [dict get $columns $ordering] $i]
                    if {![_finiteCoordinate $key]} {set key Inf}
                    lappend ordered [list $key $line]
                } else {
                    puts $fd $line
                }
            }
            if {[dict get $chunk eof]} break
        }
        if {$sortRows} {foreach entry [lsort -real -index 0 $ordered] {puts $fd [lindex $entry 1]}}
        }
        close $fd;set fd {}
        set config [_get $spec config {}]
        set request [dict merge $config [dict create kind [_get $config plot_type line3] input $path]]
        if {$ordering ne {} && [dict get $request kind] eq "line3"} {
            dict set request point_order [expr {$ordering eq [dict get $ids x] ? "sort_x" : "dataset_order"}]
        }
        dict set request source_layout [expr {$canonicalGrid?{canonical_grid_yx}:{xyz_table}}]
        dict set request palette [_palette [_get $graphics colormap viridis]];foreach key {color_min color_max} {if {[_get $graphics $key {}] ne {}} {dict set request $key [dict get $graphics $key]}}
        foreach axis {x y z} {dict set request ${axis}_scale [_get [_get [_get $spec axes {}] $axis {}] scale linear]}
        set result [::GX::Native3D::plotV4Geometry $request $directory];set layers {};foreach item [dict get $result layers] {dict set item family_identity [encoding convertfrom utf-8 [binary decode base64 [dict get $item family_identity]]];lappend layers $item};dict set result layers $layers;return $result
    } finally {if {$fd ne {}} {catch {close $fd}};if {$stream ne {}} {catch {::GX::tableStreamClose $stream}};file delete -force -- $path}
}
# Match the accepted canonical Y/X grid contract exactly. Public Dataset Access
# supplies typed bounded hyperslabs; the logical identity remains column-major
# y+x*ny even though the provider transports each slab in C order.
proc ::GX::PlotDatasetAPIv4::_gridValues {handle id starts counts context target} {
    set block [::GX::datasetAccessReadHyperslab $handle $id $starts $counts]
    set values [dict get $block values]
    foreach v $values {
        if {![string is double -strict $v]||![expr {abs($v)<Inf}]} {error {Canonical grid contains a nonfinite coordinate or cell; no hole filling is performed}}
        if {[dict get $block dtype] in {int64 uint64}&&($v>9007199254740992||$v< -9007199254740992)} {error {Canonical grid coordinate cannot be narrowed exactly to native display precision}}
    }
    return [_coordinate $context $id $values $target]
}
proc ::GX::PlotDatasetAPIv4::_3dCanonicalGridWrite {spec ids context graphics zLevel fd} {
    set dataset [dict get $spec dataset_id]
    if {[dict exists $ids family]} {error {A rank-two canonical grid has one surface; publish separate grids for families}}
    set config [_get $spec config {}]
    set chunkRows [_3dEffectiveChunkRows [dict get $config chunk_rows]]
    if {[_get $config plot_type surface] ni {surface mesh contour3 heatmap}} {error {Canonical rank-two grids require a gridded scientific plot kind}}
    if {[_get $config reduction_mode auto] eq {minmax}} {error {Canonical grids do not move cell values to different physical coordinates for display reduction}}
    set before [::GX::curveSourceDatasetIdentity $::GX::currentSession $dataset]
    set h [::GX::datasetAccessOpen $::GX::currentSession $dataset]
    try {
        set variables {};foreach v [dict get [::GX::datasetAccessMetadata $h] variables] {dict set variables [dict get $v variable_id] $v}
        foreach axis {x y z} {set meta($axis) [dict get $variables [dict get $ids $axis]];set shape($axis) [::GX::datasetSchemaV3SplitIds [dict get $meta($axis) shape]]}
        if {[llength $shape(x)]!=1||[llength $shape(y)]!=1||[llength $shape(z)]!=2||$shape(z) ne [list {*}$shape(y) {*}$shape(x)]||[dict get $meta(x) dimension_ids] eq [dict get $meta(y) dimension_ids]||[::GX::datasetSchemaV3SplitIds [dict get $meta(z) dimension_ids]] ne [list {*}[::GX::datasetSchemaV3SplitIds [dict get $meta(y) dimension_ids]] {*}[::GX::datasetSchemaV3SplitIds [dict get $meta(x) dimension_ids]]]} {error {Canonical Z must have the exact Y/X axis dimensions; no transposition is inferred}}
        set nx [lindex $shape(x) 0];set ny [lindex $shape(y) 0]
        if {$nx<2||$ny<2||$nx>100000||$ny>100000||$nx*$ny>100000000} {error {Canonical grid exceeds the public scientific geometry limits}}
        foreach axis {x y} {
            set values {};set target [_get [_get [_get $spec axes {}] $axis {}] display_unit source]
            for {set start 0} {$start<[set n [expr {$axis eq {x}?$nx:$ny}]]} {incr start $chunkRows} {lappend values {*}[_gridValues $h [dict get $ids $axis] [list $start] [list [expr {min($chunkRows,$n-$start)}]] $context $target]}
            set sign 0;set prior [lindex $values 0];foreach v [lrange $values 1 end] {set d [expr {$v>$prior?1:$v<$prior?-1:0}];if {!$d||($sign&&$sign!=$d)} {error {Canonical grid axes must be strictly monotonic; no sorting is inferred}};set sign $d;set prior $v};set coordinates($axis) $values
        }
        set colorId [_get $ids color [dict get $ids z]]
        if {[dict exists $ids color]} {set c [dict get $variables $colorId];if {[::GX::datasetSchemaV3SplitIds [dict get $c shape]] ne $shape(z)||[dict get $c dimension_ids] ne [dict get $meta(z) dimension_ids]} {error {Canonical color must share the exact Z dimensions}}}
        set zTarget [_get [_get [_get $spec axes {}] z {}] display_unit source];set cTarget [_get $graphics color_unit source];if {$cTarget in {auto inherit {}}} {set cTarget [expr {[dict exists $ids color]?{source}:$zTarget}]}
        for {set y 0} {$y<$ny} {incr y} {
            for {set x 0} {$x<$nx} {incr x $chunkRows} {
                set count [expr {min($chunkRows,$nx-$x)}];set zz [_gridValues $h [dict get $ids z] [list $y $x] [list 1 $count] $context $zTarget]
                set cc [_gridValues $h $colorId [list $y $x] [list 1 $count] $context $cTarget]
                set zz [_levelValues $context [dict get $ids z] $zz $zTarget $zLevel]
                for {set i 0} {$i<$count} {incr i} {set ix [expr {$x+$i}];puts $fd [join [list [expr {$y+$ix*$ny}] [lindex $coordinates(x) $ix] [lindex $coordinates(y) $y] [lindex $zz $i] Xw== [lindex $cc $i]] \t]}
            }
        }
        if {$before ne [::GX::curveSourceDatasetIdentity $::GX::currentSession $dataset]} {error {Canonical grid source changed during preparation}}
    } finally {::GX::datasetAccessClose $h}
}
proc ::GX::PlotDatasetAPIv4::_3dLayers {spec geometry {persistent 0}} {
    set layers {};set index 0;set type [_get [_get $spec config {}] plot_type line3]
    set np [_get $spec native_presentation {}];set graphics [_get $np graphics {}]
    set config [dict merge [_get $spec config {}] [_get $np plot_config {}]];set styles {}
    foreach {field setting fallback} {line_width line_width 1.5 point_size marker_size 5} {
        set value [_get $config $setting inherit]
        if {$value in {{} auto inherit}} {set value [_get $graphics $setting $fallback]}
        if {$value in {{} auto inherit}} {set value $fallback}
        dict set styles $field $value
    }
    set identities {}
    foreach item [dict get $geometry layers] {
        set id plot_v4_[incr index];set path [dict get $item path]
        set dataset [_get $item dataset_id [_get $spec dataset_id {}]]
        set sha {}
        if {$dataset ne {}} {
            if {![dict exists $identities $dataset]} {
                dict set identities $dataset [dict get [::GX::sessionInspectionDatasetPayload $dataset] sha256]
            }
            set sha [dict get $identities $dataset]
        }
        if {$persistent} {set artifact [::GX::viewerArtifactRegister [string range [file normalize $path] [expr {[string length [file normalize $::GX::currentSession]]+1}] end]];set context {}} else {set artifact [dict create resource_path $path sha256 [::GX::sha256File $path]];set context [dict create temporary_root [file dirname $path]]}
        set fields [dict merge [dict create kind [expr {$type eq {scatter3}?{points}:$type in {line3 contour3}?{trajectory}:{surface}}] source_mode artifact format vtp format_version 1 layer_order $index representation [expr {$type eq {mesh}?{wireframe}:{surface}}] scalar_array [expr {$type in {line3}?{}:{scientific_scalar}}] source_dataset_id $dataset source_dataset_sha256 $sha source_update_policy snapshot] $artifact $styles]
        # Scientific axes can carry different units and are normalized
        # independently. Screen-sized native points avoid turning scatter
        # markers into stretched geometric spheres under that transform.
        if {$type eq {scatter3}} {dict set fields sphere_glyphs 0;dict set fields representation points}
        # Validate and normalize using the existing layer authority, then retain
        # a disposable scene snapshot without changing another Viewer layer.
        set layer [::GX::viewerLayerPrepare viewer.engine_3d engine_3d $id $fields $context]
        dict set layer absolute_path $path;dict set layer attributes {};dict set layers $id $layer
    }
    return $layers
}
# Compare spellings only inside a terminal unit annotation. The Dataset and
# coordinate conversion owners validate the actual source and display units.
proc ::GX::PlotDatasetAPIv4::_3dUnitLabel {label unit {sourceUnit {}}} {
    if {$unit eq {}} {return $label}
    set trimmed [string trimright $label]
    set last [expr {[string length $trimmed]-1}]
    set close [string index $trimmed end]
    switch -- $close {
        ")" {set open "("}
        "]" {set open "\["}
        default {return "$label ($unit)"}
    }
    # Find the opening delimiter even when the unit itself contains parentheses.
    set depth 1
    for {set start [expr {$last-1}]} {$start >= 0} {incr start -1} {
        set char [string index $trimmed $start]
        if {$char eq $close} {incr depth}
        if {$char eq $open && [incr depth -1] == 0} {
            set spelling [list °C degC µ u μ u]
            set suffix [string map $spelling [string range $trimmed $start+1 $last-1]]
            if {$suffix eq [string map $spelling $unit]} {return $label}
            if {$sourceUnit ne {} && $suffix eq [string map $spelling $sourceUnit]} {
                return [string replace $label $start $last "($unit)"]
            }
            break
        }
    }
    return "$label ($unit)"
}
# All captions use the same bound Dataset schema for this inspection.
proc ::GX::PlotDatasetAPIv4::_3dTitleVariables {spec} {
    set variables [dict create x {} y {} z {} color {}]
    if {![dict exists $spec dataset_id]} {return $variables}
    set dataset [dict get $spec dataset_id]
    set schema {}
    foreach variable [::GX::datasetVariableSchemaV3 $dataset] {
        dict set schema [dict get $variable variable_id] $variable
    }
    foreach role {x y z color} {
        if {$role eq {color} && [_get $spec color_variable_id {}] eq {}} {
            dict set variables color [dict get $variables z]
            continue
        }
        set id [_get $spec ${role}_variable_id $role]
        if {![dict exists $schema $id]} {error "Dataset $dataset has no variable_id $id"}
        dict set variables $role [dict get $schema $id]
    }
    return $variables
}
proc ::GX::PlotDatasetAPIv4::_3dAxisTitle {spec axis axisConfig variable} {
    set settings [_get [_get $spec axes {}] $axis {}]
    set sourceUnit [_get $variable unit {}]
    set unit [_get $settings display_unit source]
    if {$unit in {source auto inherit {}}} {set unit $sourceUnit}
    set label [_3dUnitLabel [_get $settings label [_get $spec ${axis}_variable_id $axis]] $unit $sourceUnit]
    if {$axis eq {z}} {
        set level [_get $axisConfig z_level_scale [::GX::levelScaleDefaults]]
        if {[dict get $level scale] ne {linear}} {
            append label " ([dict get $level scale] re [dict get $level reference_value] [dict get $level reference_unit])"
        }
    }
    return [list $label $unit]
}
# C (or the untransformed Z fallback) has its own unit and label.
proc ::GX::PlotDatasetAPIv4::_3dScalarLabel {spec {resolvedName {}} {variables {}}} {
    set zId [_get $spec z_variable_id z]
    set colorId [_get $spec color_variable_id {}]
    set hasColor [expr {$colorId ne {}}]
    if {!$hasColor} {set colorId $zId}
    if {$variables eq {}} {set variables [_3dTitleVariables $spec]}
    set variable [dict get $variables color]
    set zVariable [dict get $variables z]
    set axes [_get $spec axes {}];set zAxis [_get $axes z {}]
    if {!$hasColor} {set label [_get $zAxis label $zId]} else {
        set label [_get $variable display_label {}]
        if {$label eq {}} {set label [_get $variable canonical $colorId]}
        if {$label eq {}} {set label $colorId}
    }
    set graphics [_get [_get $spec native_presentation {}] graphics {}]
    # Preserve the current preparation defaults (rank-two grids default to
    # source; streamed tables default to auto). Do not change scalar values.
    set default [expr {[_get $zVariable rank 1]==2?{source}:{auto}}]
    set target [_get $graphics color_unit $default]
    if {$target in {auto inherit {}}} {set target [expr {$hasColor?{source}:[_get $zAxis display_unit source]}]}
    set unit [_get $variable unit {}];set sourceUnit $unit
    if {$target ni {source auto inherit {}}} {set unit $target}
    set label [_3dUnitLabel $label $unit $sourceUnit]
    if {$resolvedName ne {}} {upvar 1 $resolvedName resolved;set resolved [dict create target $target]}
    return $label
}
# A historical XYZ Source keeps the original displayed-unit step contract.
# The current native calibration admits uniform logarithmic (decade) spacing,
# not arbitrary arithmetic tick positions after a nonlinear coordinate map.
proc ::GX::PlotDatasetAPIv4::_3dStepCompatibility {ref spec} {
    if {[_get $spec graph_id {}] ne {plot.dataset.xyz} || [isOwned $ref]} {return}
    set unsupported {}
    foreach axis {x y z} {
        set settings [_get [_get $spec axes {}] $axis {}]
        set scale [string tolower [string trim [_get $settings scale linear]]]
        set step [string tolower [string trim [_get $settings major_step {}]]]
        if {$scale eq {log} && $step ni {{} auto inherit}} {lappend unsupported [string toupper $axis]}
    }
    if {[llength $unsupported]} {
        return -code error -errorcode {GX PLOT LEGACY_LOG_STEP} "Historical 3D [join $unsupported /] logarithmic Step uses displayed units. Native consultation cannot preserve that explicit tick layout. Clear Step on [join $unsupported /] for automatic interactive 3D; the historical Source PNG remains available."
    }
}
proc ::GX::PlotDatasetAPIv4::_3dNativeSourceSpec {ref} {
    set spec [loadSpec $ref]
    _3dStepCompatibility $ref $spec
    return [_3dSourceColourbar $ref $spec]
}
proc ::GX::PlotDatasetAPIv4::_3dSourceColourbar {ref spec} {
    # The original effective-spec owner has already resolved presentation
    # precedence. Keep explicit zero/one for legacy and native Source plots;
    # an inherited axis is not permission to discard that resolved choice.
    return $spec
}
# Original prepared Source legend metadata is display-only transport. Never
# infer display labels from canonical grouping keys or change the Source graph.
proc ::GX::PlotDatasetAPIv4::_3dNeedsPreparedLegend {ref spec} {
    if {[_get $spec family_variable_id {}] eq {} ||
        [dict exists $spec native_presentation legend prepared_source] || [isOwned $ref]} {return 0}
    set settings [_get [_get $spec native_presentation {}] legend {}]
    return [expr {[_3dLegendContent $spec [_3dDisplayConfig $spec] 1] ne {none} && [_get $settings placement inside] ne {none}}]
}
proc ::GX::PlotDatasetAPIv4::_3dWithPreparedLegend {ref spec {directory {}} {guardedCommand {}}} {
    if {$guardedCommand eq {} && ![_3dNeedsPreparedLegend $ref $spec]} {return $spec}
    set settings [_get [_get $spec native_presentation {}] legend {}]
    set temporary [expr {$directory eq {}}]
    if {$temporary} {set directory [file join [::GX::configurationCacheDirectory] plot_source_legend_[pid]_[clock clicks]]}
    file mkdir $directory
    try {
        if {$guardedCommand eq {}} {
            ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_3D_API_v1
            set guardedCommand [::GX::PlotDataset3DAPIv1::_legendMetadataExportCommand $ref $directory]
        }
        exec {*}$guardedCommand 2>@1
        set path [file join $directory plot presentation.json]
        if {![file isfile $path] || [file size $path]>8388608} {error {Original Source legend metadata is unavailable}}
        set fd [open $path r];try {fconfigure $fd -encoding utf-8;set json [read $fd 8388609]} finally {close $fd}
        set meta [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $json]]
        if {![_get $meta metadata_only 0]} {error {Original Source legend metadata has an invalid mode}}
        set legend [dict get $meta prepared_presentation legend]
        foreach field {visible position_explicit} {if {![string is boolean -strict [dict get $legend $field]]} {error {Original Source legend metadata has an invalid flag}}}
        set projection [dict create version 1 labels [dict get $meta legend] family_keys [dict get $meta family_keys] legend $legend requested $settings]
        dict set spec native_presentation legend prepared_source $projection
        return $spec
    } finally {if {$temporary} {file delete -force -- $directory}}
}
# Share original Source legend admission between projection and stale-view
# checks, without adding a persistent setting or another legend owner.
# Native-owned Family labels use the existing public coordinate/unit owner.
# Automatic native presentation follows the Dataset's captured display unit;
# the legacy Source's separate automatic policy is carried by prepared_source.
proc ::GX::PlotDatasetAPIv4::_3dNativeFamilyLabels {spec identities} {
    set id [_get $spec family_variable_id {}]
    if {$id eq {}} {return $identities}
    set dataset [dict get $spec dataset_id];set variable [::GX::datasetVariableV3ById $dataset $id]
    set config [_3dDisplayConfig $spec];set prefix [string trim [_get $config family_label_prefix auto]]
    if {$prefix eq {} || [string equal -nocase $prefix auto]} {set prefix [string map {_ { }} [dict get $variable canonical]]}
    set values $identities;set unit {}
    if {[dict get $variable dtype] ne {string}} {
        set context [::GX::datasetCoordinateRead $::GX::currentSession $dataset]
        set target [string trim [_get $config family_display_unit auto]]
        if {[string tolower $target] in {auto inherit {}}} {set target [_get $config family_auto_display_unit display]} elseif {[string tolower $target] in {source none}} {set target source}
        set unit $target
        if {$unit eq {display}} {set unit [dict get $context variables $id display_unit]} elseif {$unit eq {source}} {set unit [dict get $variable unit]}
        # Grouping identities are not spatial coordinates. An identity unit
        # needs no binary64 conversion and preserves exact int64/uint64 keys.
        if {$unit ne [dict get $variable unit]} {
            set converted [::GX::datasetCoordinateSnapshotValues $context $id $identities [dict create mode canonical unit $unit]]
            set values [dict get $converted values];set unit [dict get $converted unit]
        }
    }
    set labels {};foreach value $values {
        if {$unit ne {}} {append value " $unit"}
        if {$prefix ne {}} {set value "$prefix=$value"}
        lappend labels $value
    }
    return $labels
}
proc ::GX::PlotDatasetAPIv4::_3dPreparedLegendApplicable {settings} {
    set source [_get $settings prepared_source {}]
    if {$source eq {} || [_get $source version 0]!=1 || ![dict get $source legend visible]} {return 0}
    set requested [dict get $source requested]
    if {!![_get $settings source_override_enabled 0] != !![_get $requested source_override_enabled 0]} {return 0}
    foreach field {placement layout columns inside_preset font_size font_unit} {
        set current [_get $settings $field {}];set captured [_get $requested $field {}]
        if {$field in {columns font_size} && [string is double -strict $current] && [string is double -strict $captured]} {
            if {$current!=$captured} {return 0}
        } elseif {$current ne $captured} {return 0}
    }
    return 1
}
proc ::GX::PlotDatasetAPIv4::_3dLegendContent {spec config hasFamily} {
    set type [_get $config plot_type line3]
    set content [string tolower [string trim [_get $config legend_content auto]]]
    if {$content eq {auto}} {set content [expr {$hasFamily?{family}:$type in {surface mesh contour3 trisurf heatmap}?{none}:{series}}]}
    set legend [_get [_get $spec native_presentation {}] legend {}]
    if {$content eq {none} && [_get $legend source_override_enabled 0]} {set content series}
    return $content
}
proc ::GX::PlotDatasetAPIv4::_3dDescriptor {spec geometry {persistent 0} {resolvedSettingsName {}}} {
    set np [_get $spec native_presentation {}];set graphics [_get $np graphics {}];set legendConfig [::GX::plotPresentationLegendResolve $graphics [_get $np legend {}]];set layout [_get $np layout {}];set axisConfig [_axisPresentation $np]
    set titleVariables [_3dTitleVariables $spec]
    set layers [_3dLayers $spec $geometry $persistent];set bounds [dict get $geometry bounds]
    set lows {};set highs {};set labels {};set names {};set tickLabels {};set tickStyle {};set physicalRanges {};set resolvedAxisUnits {};set matrix {0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1};set index 0
    foreach axis {x y z} {
        set low [lindex $bounds [expr {$index*2}]];set high [lindex $bounds [expr {$index*2+1}]]
        set a [_get [_get $spec axes {}] $axis {}];set logarithmic [expr {[_get $a scale linear] eq {log}}]
        set pad [expr {$high>$low?($high-$low)*.045:max(1.,abs($low)*.05)}]
        set low [expr {$low-$pad}];set high [expr {$high+$pad}]
        foreach {field name} {min low max high} {set v [_get $a $field auto];if {$v ni {auto {} inherit}} {if {$logarithmic} {if {$v<=0} {error {Logarithmic axis limits must be positive}};set v [expr {log10($v)}]};set $name $v}}
        if {$high<=$low} {error {Invalid Native3D scientific axis limits}}
        set sign [expr {[_get $a direction normal] eq {reverse}?-1.:1.}]
        set scale [expr {$sign/($high-$low)}];set offset [expr {-$sign*(double($low)/($high-$low)+.5)}]
        lset matrix [expr {$index*5}] $scale;lset matrix [expr {12+$index}] $offset
        set format [_get $axisConfig ${axis}_format auto]
        if {$format in {auto inherit {}}} {set format %.7g}
        if {![regexp {^%[-+ #0]*[0-9]*([.][0-9]+)?[eEfFgG]$} $format]} {error {Native3D tick format must be a single numeric format}}
        set step [_get $a major_step {}];set intervals 2
        if {$step ni {{} auto inherit}} {
            if {![string is double -strict $step] || ![expr {$step>0 && $step<Inf}]} {error {Native3D major step must be finite and positive}}
            set count [expr {($high-$low)/$step+1e-10}]
            if {$count>=64} {error {Native3D major step exceeds the existing 64-label presentation budget}}
            set intervals [expr {int(floor($count))}]
            set normalizedStep [expr {double($step)/($high-$low)}]
            if {![expr {$normalizedStep>0 && $normalizedStep<Inf}]} {error {The Native3D major step cannot be represented in the selected axis range}}
            dict set tickStyle ${axis}_tick_start 0
            dict set tickStyle ${axis}_tick_step $normalizedStep
        } else {set step [expr {($high-$low)/2.}]}
        set values {}
        for {set i 0} {$i<=$intervals} {incr i} {
            set value [expr {$sign>0?$low+$step*$i:$high-$step*$i}]
            if {$logarithmic} {set value [expr {pow(10.,$value)}]}
            if {!$logarithmic && abs($value)<1e-14*abs($high-$low)} {set value 0}
            lappend values [format $format $value]
        }
        lappend tickLabels $values
        lappend physicalRanges [list [expr {$logarithmic?pow(10.,$low):$low}] [expr {$logarithmic?pow(10.,$high):$high}]]
        lappend lows 0;lappend highs 1
        set id [_get $spec ${axis}_variable_id $axis]
        set variable [dict get $titleVariables $axis]
        lappend names [string map {_ { }} [_get $variable canonical $id]]
        lassign [_3dAxisTitle $spec $axis $axisConfig $variable] label unit
        lappend labels $label
        dict set resolvedAxisUnits $axis $unit
        incr index
    }
    set displayConfig [_3dDisplayConfig $spec]
    set type [_get $displayConfig plot_type line3]
    set spans {};foreach range $physicalRanges axis {x y z} {lassign $range lo hi;if {[_get [_get [_get $spec axes {}] $axis {}] scale linear] eq {log}} {lappend spans [expr {log10($hi)-log10($lo)}]} else {lappend spans [expr {double($hi)-$lo}]}}
    set mode [_get $graphics aspect_mode auto];if {$mode in {inherit {}}} {set mode auto};set box {1 1 1}
    if {$mode eq {xy_equal}} {set h [expr {max([lindex $spans 0],[lindex $spans 1])}];set box [list [expr {[lindex $spans 0]/$h}] [expr {[lindex $spans 1]/$h}] 1]} elseif {$mode in {data_equal manual}} {
        set ratio {1 1 1};if {$mode eq {manual}} {set ratio [regexp -all -inline {[^,;[:space:]]+} [_get $graphics aspect_ratio {}]];if {[llength $ratio]!=3} {error {Manual 3D aspect requires three finite positive ratios}};foreach value $ratio {if {![string is double -strict $value]||$value<=0||![expr {abs($value)<Inf}]} {error {Invalid manual 3D aspect ratio}}}}
        set horizontal [expr {max([lindex $spans 0]/[lindex $ratio 0],[lindex $spans 1]/[lindex $ratio 1])}]
        lset ratio 2 [expr {max([lindex $ratio 2],[lindex $spans 2]/(1.5*$horizontal))}]
        set box {};foreach extent $spans value $ratio {lappend box [expr {$extent/$value}]};set largest [tcl::mathfunc::max {*}$box];set box [lmap v $box {expr {$v/$largest}}]
    } elseif {$mode ne {auto}} {error {Unknown Native3D aspect policy}}
    set boxMin {};set boxMax {};for {set i 0} {$i<3} {incr i} {set size [lindex $box $i];lset matrix [expr {$i*5}] [expr {[lindex $matrix [expr {$i*5}]]*$size}];lset matrix [expr {12+$i}] [expr {[lindex $matrix [expr {12+$i}]]*$size}];lappend boxMin [expr {-$size/2.}];lappend boxMax [expr {$size/2.}]}
    dict for {id layer} $layers {dict set layer local_transform [join $matrix {;}];dict set layers $id $layer}
    set view [dict replace [::GX::viewerSceneDefaults] background_rgb {1;1;1} background_bottom_rgb {1;1;1} background_gradient 0 lighting 0 scene_mode scientific axes_world 0 camera_position {2;2;2} camera_target {0;0;0} camera_up {0;0;1} projection orthographic orthographic_height 2 near_clip .001 far_clip 100 clip_box {-.5;-.5;-.5;.5;.5;.5}]
    lassign [dict get $geometry scalar_range] scalarLo scalarHi
    if {$scalarLo==$scalarHi} {set scalarLo [expr {$scalarLo-.5}];set scalarHi [expr {$scalarHi+.5}]}
    set colorbar [expr {$type in {surface mesh contour3 trisurf heatmap}||($type eq {scatter3}&&[dict exists $spec color_variable_id])}]
    set legend {};foreach layer [dict get $geometry layers] {set family [dict get $layer family_identity];if {$family ne {_}} {lappend legend $family}}
    set sourceLegend [_get $legendConfig prepared_source {}]
    set useSourceLayout 0
    if {$sourceLegend ne {}} {
        if {[_get $sourceLegend version 0]!=1} {error {Unsupported original Source legend metadata}}
        set keys [dict get $sourceLegend family_keys];set texts [dict get $sourceLegend labels]
        if {[llength $keys]!=[llength $texts] || [llength $keys]!=[llength $legend]} {error {Original Source legend groups differ from native canonical geometry; rerender the Source}}
        set familyVariable [::GX::datasetVariableV3ById [dict get $spec dataset_id] [dict get $spec family_variable_id]]
        set dtype [dict get $familyVariable dtype];set canonicalKeys {}
        foreach key $keys {
            if {[catch {::GX::graphSeriesCanonicalMember $dtype $key} canonical]} {error {Original Source has no exact Family identity in its declared dtype; rerender with exact identities or use native authoring}}
            lappend canonicalKeys $canonical
        }
        set display {};set used {}
        foreach identity $legend {
            set identity [::GX::graphSeriesCanonicalMember $dtype $identity]
            set found -1;set index 0
            foreach key $canonicalKeys {
                if {$key eq $identity && $index ni $used} {set found $index;break};incr index
            }
            if {$found<0} {error {Original Source legend identity differs from native canonical geometry; rerender the Source}}
            lappend used $found;lappend display [lindex $texts $found]
        }
        set legend $display
        set useSourceLayout [_3dPreparedLegendApplicable $legendConfig]
    }
    set content [_3dLegendContent $spec $displayConfig [expr {[llength $legend]>0}]]
    if {$content ne {none} && $sourceLegend eq {} && [llength $legend]} {set legend [_3dNativeFamilyLabels $spec $legend]}
    if {$content eq {none}} {set legend {}} elseif {![llength $legend]} {
        set name [lindex $names 2]
        if {$unit ne {}} {
            set suffix " $unit"
            if {[string length $name]>[string length $suffix] && [string equal -nocase [string range $name end-[expr {[string length $suffix]-1}] end] $suffix]} {set name [string trimright [string range $name 0 end-[string length $suffix]]]}
            append name " \[$unit\]"
        }
        set legend [list $name]
    }
    set title [_get $spec title {}]
    # Match the original 3D Plot's automatic title from bound canonical names.
    # Blank/custom titles and transient curves without Dataset bindings retain
    # their existing presentation; display units do not rename source variables.
    if {[dict exists $spec dataset_id] && [string equal -nocase [string trim $title] auto]} {
        set title [format {%s vs %s / %s} [lindex $names 2] [lindex $names 0] [lindex $names 1]]
    }
    set figure [dict create tick_labels $tickLabels physical_axis_ranges $physicalRanges axes_grid_visible 1 colorbar_visible $colorbar bounds_min {-.5;-.5;-.5} bounds_max {.5;.5;.5} axis_min [join $lows {;}] axis_max [join $highs {;}] x_label [lindex $labels 0] y_label [lindex $labels 1] z_label [lindex $labels 2] title $title legend [join $legend { · }] scalar_label [_3dScalarLabel $spec scalarSettings $titleVariables] scalar_min $scalarLo scalar_max $scalarHi palette {{0.267;0.004;0.329} {0.282;0.14;0.458} {0.253;0.265;0.53} {0.164;0.471;0.558} {0.135;0.659;0.518} {0.478;0.821;0.318} {0.993;0.906;0.144}}]
    dict set view clip_box [join [concat $boxMin $boxMax] {;}];dict set figure bounds_min [join $boxMin {;}];dict set figure bounds_max [join $boxMax {;}];dict set figure aspect_policy [dict create mode $mode normalized_box $box]
    set background [_get $graphics background #FFFFFF];if {$background ne {transparent}} {set rgb [_rgb $background];dict set view background_rgb $rgb;dict set view background_bottom_rgb $rgb}
    set projection [_get $graphics projection {}]
    if {$projection ni {{} inherit}} {dict set view projection $projection}
    set az [_number $graphics view_azimuth -37.5];set el [_number $graphics view_elevation 30];set pi [expr {acos(-1)}]
    dict set view camera_position [join [list [expr {3*cos($el*$pi/180)*cos($az*$pi/180)}] [expr {3*cos($el*$pi/180)*sin($az*$pi/180)}] [expr {3*sin($el*$pi/180)}]] {;}]
    if {[dict exists $np camera]} {set view [dict merge $view [::GX::viewerCameraValidate [dict get $np camera]]]}
    set style $tickStyle;set dpi [_number $graphics dpi 100];set factor [expr {[_get $graphics font_unit px] in {pt points}?$dpi/72.:1.}]
    set rawFonts {}
    foreach key {font_size axis_label_font_size title_font_size} fallback {12 14 18} {
        dict set rawFonts $key [_number $graphics $key $fallback]
        dict set style $key [expr {[dict get $rawFonts $key]*$factor}]
    }
    set lf [expr {[_get $legendConfig font_unit inherit] in {pt points}?$dpi/72.:[_get $legendConfig font_unit inherit] eq {inherit}?$factor:1.}]
    set rawLegendFont [_number $legendConfig font_size 12]
    dict set style legend_font_size [expr {$rawLegendFont*$lf}]
    set placement [_get $legendConfig placement inside]
    if {$useSourceLayout && [dict get $sourceLegend legend visible]} {
        set placement [dict get $sourceLegend legend effective_placement]
    }
    if {$placement eq {none}} {dict set figure legend {}} else {set content {};set columns [expr {max(1,int([_number $legendConfig columns 1]))}];set orientation [string tolower [string trim [_get $legendConfig layout auto]]];if {$orientation in {{} inherit}} {set orientation [string tolower [string trim [_get $graphics legend_layout auto]]]};switch -- $orientation {vertical {set orientation stacked} horizontal {set orientation row} grid {set orientation wrapped}};if {$orientation ni {row stacked wrapped}} {set orientation [expr {$placement in {above below}?{row}:$placement in {left right}?{stacked}:{wrapped}}]};if {$orientation eq {stacked}} {set content [join $legend \n]} elseif {$orientation in {grid wrapped}} {set rows {};for {set i 0} {$i<[llength $legend]} {incr i $columns} {lappend rows [join [lrange $legend $i [expr {$i+$columns-1}]] { · }]};set content [join $rows \n]} else {set content [join $legend { · }]};dict set figure legend $content}
    if {$useSourceLayout && [dict get $sourceLegend legend visible] && $placement ne {none}} {
        # The original prepared owner sorts its real text entries by row/X.
        # Consume those resolved rows, never recompute Source formatting/fit.
        set rows {};set row {};set previousY {}
        foreach entry [dict get $sourceLegend legend entries] {
            set y [lindex [dict get $entry position] 1]
            if {$previousY ne {} && abs($y-$previousY)>1e-9} {lappend rows [join $row { · }];set row {}}
            lappend row [dict get $entry text];set previousY $y
        }
        if {[llength $row]} {lappend rows [join $row { · }]}
        dict set figure legend [join $rows \n]
    }
    set lx .45;set ly .035
    switch -- $placement {above {set ly .90} right {set lx .89;set ly .5} left {set lx .1;set ly .5} manual {set lx [_number $legendConfig manual_x .8];set ly [_number $legendConfig manual_y .8]} inside {set preset [_get $legendConfig inside_preset northeast];set lx [expr {[string match *west $preset]?.2:[string match *east $preset]?.8:.5}];set ly [expr {[string match north* $preset]?.8:[string match south* $preset]?.2:.5}]}}
    dict set style legend_x $lx;dict set style legend_y $ly
    if {[dict get $figure legend] ne {}} {
        set placements [dict create inside 1 below 2 above 3 left 4 right 5 manual 6]
        if {![dict exists $placements $placement]} {error {Invalid scientific legend placement}}
        dict set style legend_placement [dict get $placements $placement]
        set alignment [_get $legendConfig alignment center]
        dict set style legend_external_alignment [expr {$alignment in {start left top}?0:$alignment in {end right bottom}?2:1}]
        dict set style legend_margin_px [expr {max(0,min(100,[_number $legendConfig margin_px 12]))}]
        if {[llength $legend]>1} {dict set style legend_wrap 1}
    }
    # Source alignment places the whole external box; it is not text justification.
    dict set style legend_alignment 1
    set fill [_get $legendConfig background none]
    dict set style legend_background [expr {$fill ni {none transparent off 0 {}}}]
    dict set style legend_border [_get $legendConfig border 0]
    foreach key {background border} {set color [_get $legendConfig [expr {$key eq {border}?{border_color}:$key}] #FFFFFF];if {[catch {_rgb $color} rgb]} {set rgb {1;1;1}};foreach channel {r g b} value [split $rgb {;}] {dict set style legend_${key}_$channel $value}}
    if {![_number $layout layout_auto 1]} {foreach key {left right top bottom} {dict set style margin_$key [expr {[_number $layout layout_margin_$key 10]/100.}]}}
    # GX3DE draws one set of major tick grid lines per axis. Retain the
    # historical enabled modes, including minor/both, as the same geometry.
    set gridMode [_get $graphics grid_mode major]
    if {$gridMode in {{} inherit auto}} {set gridMode major}
    foreach key {xgrid ygrid zgrid} {
        set value [_get $axisConfig $key inherit]
        if {$value in {{} inherit auto}} {set value $gridMode}
        if {[string is boolean -strict $value]} {
            set visible [expr {!!$value}]
        } elseif {$value in {major minor both horizontal vertical none}} {
            set visible [expr {$value ne {none}}]
        } else {
            error "Invalid scientific grid setting for $key"
        }
        dict set style $key $visible
    }
    set grid [_get $axisConfig grid_color [_get $graphics grid_color #B0B0B0]];if {$grid eq {}} {set grid #B0B0B0};foreach channel {r g b} value [split [_rgb $grid] {;}] {dict set style grid_$channel $value}
    dict set figure native_style $style
    set visibility [_get $graphics colorbar_visible inherit]
    if {$visibility ni {{} inherit auto}} {
        if {![string is boolean -strict $visibility]} {error {Colorbar visibility must be a boolean or inherit}}
        dict set figure colorbar_visible [expr {!!$visibility}]
    }
    if {[_get $graphics colorbar_label {}] ne {}} {dict set figure scalar_label [dict get $graphics colorbar_label]}
    set map [_get $graphics colormap viridis];dict set figure palette [_palette $map]
    if {$map in {gray grey grayscale}} {dict set figure palette {{0;0;0} {1;1;1}};set map grayscale} elseif {$map in {cool_warm coolwarm}} {dict set figure palette {{.230;.299;.754} {.554;.690;.996} {.865;.865;.865} {.956;.598;.477} {.706;.016;.150}};set map cool_warm}
    foreach {field target} {color_min scalar_min color_max scalar_max} {set v [_get $graphics $field {}];if {$v ne {}} {dict set figure $target $v}}
    dict for {id layer} $layers {dict set layer color_array plot_v4_rgb;dict set layer colormap viridis;dict set layer scalar_range "[dict get $figure scalar_min];[dict get $figure scalar_max]";dict set layers $id $layer}
    if {$resolvedSettingsName ne {}} {upvar 1 $resolvedSettingsName resolvedSettings;set resolvedSettings [dict create axis_units $resolvedAxisUnits]}
    # Capture only the current original owner's resolved presentation metadata.
    # This is ephemeral preparation output, not a new Scene or Dataset store.
    # Explicit auto/inherit/none/zero fields in the source remain untouched.
    # Preserve explicit axis grid switches from the spec and capture the
    # Graphics fallback once so inherited axes remain editable after reopen.
    set publication $np
    dict set publication schema GXTXT_NATIVE_GRAPH_PRESENTATION_v1
    set visual [dict create graphics [dict merge $rawFonts [dict create dpi $dpi font_unit [_get $graphics font_unit px] background $background projection [dict get $view projection] view_azimuth $az view_elevation $el aspect_mode $mode grid_mode $gridMode colorbar_visible [dict get $figure colorbar_visible] colorbar_label [dict get $figure scalar_label] color_unit [dict get $scalarSettings target] color_min {} color_max {} colormap $map]] \
        legend [dict create font_size $rawLegendFont font_unit [_get $legendConfig font_unit inherit] placement $placement inside_preset [_get $legendConfig inside_preset northeast] layout [_get $legendConfig layout [_get $graphics legend_layout auto]] columns [_number $legendConfig columns 1] alignment [_get $legendConfig alignment center] margin_px [_number $legendConfig margin_px 12] background [expr {[dict get $style legend_background] ? [_get $legendConfig background #FFFFFF] : {none}}] border [dict get $style legend_border] border_color [_get $legendConfig border_color #FFFFFF]] \
        axes [dict create grid_color $grid] layout [dict create layout_auto [expr {![dict exists $style margin_left]}]]]
    foreach axis {x y z} {
        dict set visual axes ${axis}_unit [dict get $resolvedAxisUnits $axis]
        foreach field {scale min max major_step} target {scale min max step} default {linear auto auto auto} {
            dict set visual axes ${axis}_$target [_get [_get [_get $spec axes {}] $axis {}] $field $default]
        }
    }
    dict for {section fields} $visual {
        dict for {field value} $fields {if {![dict exists $publication $section $field]} {dict set publication $section $field $value}}
    }
    set publicationConfig {}
    if {[dict size $layers]} {
        set firstLayer [dict get $layers [lindex [dict keys $layers] 0]]
        set publicationConfig [dict create line_width [dict get $firstLayer line_width] marker_size [dict get $firstLayer point_size]]
    }
    return [dict create view $view layers $layers scientific_figure $figure native_presentation $np publication_presentation $publication publication_config $publicationConfig preparation_geometry $geometry presentation [dict create plot_type $type source_owner PLOT_DATASET_API_v4] caption "$title · Native3D C++/VTK"]
}
proc ::GX::PlotDatasetAPIv4::_nativeExportReceiptValidate {typed format} {
    if {$format ni {pdf svg} || [llength $typed]!=2 || [lindex $typed 0] ne {object}} {error {Invalid native export receipt}}
    set nodes [lindex $typed 1]
    foreach {type keys} {
        text {schema requested_format actual_class scientific_geometry annotations colour_qualification fallback_reason source_frame_sha256 output_sha256}
        int {model_actor_count captured_vertices frame_width_px frame_height_px}
        bool {pure_vector all_visible_model_props_accounted}
    } {
        foreach key $keys {
            if {![dict exists $nodes $key] || [llength [dict get $nodes $key]]!=2 || [lindex [dict get $nodes $key] 0] ne $type} {error {Invalid native export receipt field type}}
        }
    }
    set value [::GX::nativeWorkspaceDecode $typed]
    if {[dict get $value schema] ne {gxtxt.native3d.export_receipt.v1} || [dict get $value requested_format] ne $format ||
        [dict get $value annotations] ne {original_raster_or_stock_vector}} {error {Unsupported native export receipt}}
    foreach key {source_frame_sha256 output_sha256} {if {![regexp {^[0-9a-f]{64}$} [dict get $value $key]]} {error {Invalid native export digest}}}
    foreach key {model_actor_count captured_vertices frame_width_px frame_height_px} {
        set number [dict get $value $key]
        if {![string is entier -strict $number] || $number<0} {error {Invalid native export count}}
    }
    foreach key {pure_vector all_visible_model_props_accounted} {
        if {[dict get $value $key] ni {0 1 true false}} {error {Invalid native export flag}}
    }
    set width [dict get $value frame_width_px];set height [dict get $value frame_height_px]
    if {$width<1 || $height<1 || $width>16384 || $height>16384 || $width*$height*4>268435456 || [dict get $value pure_vector]} {error {Invalid native export frame profile}}
    set reason [dict get $value fallback_reason]
    if {[string length $reason]>128 || ![regexp {^[a-z0-9_]*$} $reason]} {error {Invalid native export reason}}
    if {$format eq {svg} && $reason ne {svg_complete_frame}} {error {Inconsistent SVG export receipt}}
    switch -- [dict get $value actual_class] {
        hybrid {
            if {$format ne {pdf} || [dict get $value scientific_geometry] ne {vector} || ![dict get $value all_visible_model_props_accounted] ||
                [dict get $value model_actor_count]<1 || [dict get $value captured_vertices]<1 || $reason ne {} ||
                [dict get $value colour_qualification] ne {original_base_colours_without_fragment_lighting}} {error {Inconsistent hybrid export receipt}}
        }
        raster_frame {
            if {[dict get $value scientific_geometry] ne {raster} || [dict get $value all_visible_model_props_accounted] ||
                [dict get $value captured_vertices]!=0 || $reason eq {} || [dict get $value colour_qualification] ne {complete_native_frame}} {error {Inconsistent raster export receipt}}
        }
        default {error {Unsupported native export class}}
    }
    return $value
}
proc ::GX::PlotDatasetAPIv4::_nativeExportReceipt {format width height} {
    set json [::GX::Engine3D::rpc [list export_receipt]]
    if {[string bytelength $json]>65536} {error {Native export receipt exceeds 64 KiB}}
    set typed [::GX::nativeWorkspaceJsonDecode $json]
    set value [_nativeExportReceiptValidate $typed $format]
    if {[dict get $value frame_width_px]!=$width || [dict get $value frame_height_px]!=$height} {error {Native export receipt frame mismatch}}
    return $typed
}
proc ::GX::PlotDatasetAPIv4::_render3DDescriptor {descriptor destination {receiptName {}}} {
    dict set descriptor graphics_policy [::GX::native3dGraphicsPolicy]
    dict set descriptor cache_root [file join [::GX::configurationCacheDirectory] gx3de_viewer derived]
    dict set descriptor session_namespace [file normalize $::GX::currentSession]
    set vector [string range [string tolower [file extension $destination]] 1 end]
    set png [expr {$vector in {pdf svg}?"$destination.native.png":$destination}]
    set graphics [_get [_get $descriptor native_presentation {}] graphics {}]
    if {$vector ni {pdf svg} && [_get $graphics background {}] eq {transparent}} {
        # Opt in on the native PNG render only. Keep the saved figure and
        # interactive canvas on their existing presentation contracts.
        dict set descriptor scientific_figure native_style transparent_background 1
    }
    try {
        set receipt [::GX::Engine3D::rpc [list render [::GX::Engine3D::preparedScene $descriptor] $png [_get $graphics width_px 1000] [_get $graphics height_px 720] full]]
        if {$vector in {pdf svg}} {
            ::GX::Engine3D::rpc [list export_vector $destination $vector]
            if {$receiptName ne {}} {
                dict set receipt native_export [_nativeExportReceipt $vector [_get $graphics width_px 1000] [_get $graphics height_px 720]]
            }
        }
        if {$receiptName ne {}} {upvar 1 $receiptName acceptedReceipt;set acceptedReceipt $receipt}
    } finally {if {$vector in {pdf svg}} {catch {file delete -- $png}}}
    if {![file isfile $destination]} {error {Native3D produced no scientific graph}};return $destination
}
proc ::GX::PlotDatasetAPIv4::render3DSpec {spec destination {settingsName {}}} {
    set directory [file join [file dirname $destination] .native_xyz_[pid]_[clock clicks]];file mkdir $directory
    try {
        set geometry [_3dGeometry $spec $directory]
        set descriptor [_3dDescriptor $spec $geometry 0 resolvedMetadata]
        # Detached exports keep their original path-return contract. A saved
        # Graph requests the receipt before its atomic bundle is published.
        set result [_render3DDescriptor $descriptor $destination [expr {$settingsName eq {}?{}:{receipt}}]]
        if {$settingsName ne {}} {upvar 1 $settingsName settings;set settings [_renderSettingsPresentation $spec {} $descriptor $receipt $resolvedMetadata]}
        if {$settingsName ne {} && [dict exists $receipt native_export]} {
            set fields [lindex $settings 1]
            set extensions [lindex [dict get $fields renderer_extensions] 1]
            dict set extensions native_export [dict get $receipt native_export]
            dict set fields renderer_extensions [list object $extensions]
            set settings [list object $fields]
        }
        return $result
    } finally {file delete -force -- $directory}
}
proc ::GX::PlotDatasetAPIv4::render3D {ref {admittedFingerprint {}}} {
    set spec [_3dNativeSourceSpec $ref];set artifacts [artifacts $ref];set output [dict get $artifacts graph_artifact]
    file mkdir [file dirname $output]
    set stage [file join [file dirname $output] .render_v4_[pid]_[clock clicks]];file mkdir $stage
    set temp [file join $stage [file tail $output]]
    try {
        set extra [_get [_get $spec output {}] extra_format [_get [_get $spec config {}] extra_format none]]
        if {$extra in {svg pdf}} {set fingerprint [sourceFingerprint $ref]}
        render3DSpec $spec $temp presentation
        set additional {};set extensions {object {}}
        if {$extra in {svg pdf}} {
            set vector [file rootname $temp].$extra;render3DSpec $spec $vector vectorPresentation
            set artifact [_renderSettingsFileArtifact vector $vector [file rootname $output].$extra]
            set typed [dict get [lindex [dict get [lindex $vectorPresentation 1] renderer_extensions] 1] native_export]
            set value [_nativeExportReceiptValidate $typed $extra]
            # Reuse the publication owner's digest and checked copy writer;
            # bind the same exact sidecar in the original atomic PNG bundle.
            set digest [lindex [dict get $artifact writer] 2]
            if {$digest ne [dict get $value output_sha256]} {error {Native export artifact does not match its receipt}}
            dict set artifact expected_sha256 $digest
            if {[sourceFingerprint $ref] ne $fingerprint} {error {Native Graph source changed while preparing its export bundle}}
            set binding [list object [dict create filename [list text [file tail [dict get $artifact destination]]] \
                byte_count [list int [file size $vector]] sha256 [list text $digest] source_fingerprint [list text $fingerprint] receipt $typed]]
            set extensions [list object [dict create native_exports [list object [dict create $extra $binding]]]]
            lappend additional $artifact
        }
        _checkRenderAdmission $ref $admittedFingerprint
        ::GX::plotRenderSettingsPublish [_graphRef $ref] $temp $presentation PLOT_DATASET_API_v4 Native3D $additional $extensions [_renderSettingsCompleteness $presentation]
    } finally {file delete -force -- $stage}
    markOwned $ref
    return [dict create execution native renderer_owner PLOT_DATASET_API_v4 artifacts $artifacts]
}
proc ::GX::PlotDatasetAPIv4::export3D {ref destination} {render3DSpec [_3dNativeSourceSpec $ref] $destination}
proc ::GX::PlotDatasetAPIv4::_nativePdfExportInfo {reference} {
    # Explicit Graph info consultation only. Never hash a sidecar on selection,
    # preview refresh or an idle timer, and never infer its class from its suffix.
    set unavailable {PDF export details unavailable}
    if {[catch {
        set session $::GX::currentSession
        set reference [::GX::graphResourceRef $reference]
        if {[dict get $reference kind] ne {provider} || [dict get $reference module_id] ne {plot.dataset} || [dict get $reference graph_id] ne {plot.dataset.xyz}} {error {Not a native Plot Graph}}
        set result [::GX::_plotRenderSettingsReadTyped $reference]
        if {[dict get $result status] ni {available partial}} {error {No matching completed render}}
        set fields [lindex [dict get $result snapshot] 1]
        set snapshot [::GX::nativeWorkspaceDecode [dict get $result snapshot]]
        if {[dict get $snapshot renderer_api] ne {PLOT_DATASET_API_v4} || [dict get $snapshot backend] ne {Native3D}} {error {Different render owner}}
        set exports [dict get [lindex [dict get $fields renderer_extensions] 1] native_exports]
        if {[lindex $exports 0] ne {object}} {error {Invalid native export bindings}}
        set bindings [lindex $exports 1]
        if {[dict size $bindings]!=1 || [lindex [dict keys $bindings] 0] ni {pdf svg}} {error {Unsupported native export bindings}}
        set format [lindex [dict keys $bindings] 0]
        set binding [dict get $bindings $format]
        if {[lindex $binding 0] ne {object}} {error {Invalid PDF binding}}
        set nodes [lindex $binding 1]
        foreach {key type} {filename text sha256 text byte_count int source_fingerprint text receipt object} {
            if {[llength [dict get $nodes $key]]!=2 || [lindex [dict get $nodes $key] 0] ne $type} {error {Invalid PDF binding field}}
        }
        set value [::GX::nativeWorkspaceDecode $binding]
        if {![regexp {^[0-9a-f]{64}$} [dict get $value source_fingerprint]]} {error {Invalid Graph source fingerprint}}
        set receipt [_nativeExportReceiptValidate [dict get $nodes receipt] $format]
        set fingerprint [sourceFingerprint $reference]
        if {[dict get $value source_fingerprint] ne $fingerprint} {error {Native export belongs to a different Graph source state}}
        set output [::GX::_plotRenderSettingsArtifact $reference]
        set sidecar [file rootname $output].$format
        set count [dict get $value byte_count]
        if {[dict get $value filename] ne [file tail $sidecar] || ![string is entier -strict $count] || $count<1 ||
            [dict get $value sha256] ne [dict get $receipt output_sha256] || ![file isfile $sidecar] ||
            [file size $sidecar]!=$count || [::GX::sha256File $sidecar] ne [dict get $value sha256]} {error {Native export identity changed}}
        if {$format eq {svg}} {
            set line {PDF not produced by this render}
        } elseif {[dict get $receipt actual_class] eq {hybrid}} {
            set line {PDF: vector geometry with original annotations}
        } else {
            set reason {some scene features require a raster frame}
            switch -- [dict get $receipt fallback_reason] {
                perspective_interpolated_colour {set reason {perspective colour interpolation is preserved}}
                texture_or_transparency - point_colour_transparency {set reason {textures or transparency are preserved}}
                volume_or_texture {set reason {volume or texture rendering is preserved}}
                multiple_viewports {set reason {multiple viewports are preserved}}
                overlapping_navigation_annotation {set reason {overlapping navigation annotations are preserved}}
                custom_shader - unsupported_fragment_or_edge_effect {set reason {original shading effects are preserved}}
                mapper_clipping - camera_eye_clipping - frustum_clipping {set reason {original clipping is preserved}}
                input_vertex_budget - feedback_vertex_budget {set reason {the scene exceeds vector export limits}}
                texture_or_cell_scalar_colour {set reason {original scalar colouring is preserved}}
            }
            set line "PDF: complete raster frame — $reason"
        }
        if {$session ne $::GX::currentSession || $fingerprint ne [sourceFingerprint $reference]} {
            error {Graph source changed during Graph info consultation}
        }
    }]} {return $unavailable}
    return $line
}
proc ::GX::PlotDatasetAPIv4::interactiveSources {} {
    _ready;set result {};foreach id [::GX::plotVariantIds plot.dataset plot.dataset.xyz] {set ref [openPlot plot.dataset.xyz $id];if {[isOwned $ref]&&![catch {interactiveSourceInfo $ref}]} {lappend result $ref}};return $result
}
proc ::GX::PlotDatasetAPIv4::interactiveSourceInfo {ref} {
    set spec [loadSpec $ref];set id [dict get $spec dataset_id];set bindings {}
    foreach role {x y z family color} {
        set variable [_get $spec ${role}_variable_id {}]
        if {$variable eq {}} continue
        set v [::GX::datasetVariableById $id $variable]
        set binding [dict create dataset_id $id variable_id $variable name [dict get $v canonical] unit [dict get $v unit] path [::GX::datasetResolvePath $::GX::currentSession $id]]
        dict set bindings $role $binding
    }
    return [dict create plot_ref $ref graph [readPlot $ref] bindings $bindings source_dataset_id $id source_sha256 [dict get [::GX::sessionInspectionDatasetPayload $id] sha256] fingerprint [sourceFingerprint $ref]]
}
proc ::GX::PlotDatasetAPIv4::sourceFingerprint {ref} {set spec [loadSpec $ref];if {[dict get $spec graph_id] eq {plot.dataset.xyz}} {set spec [_3dSourceColourbar $ref $spec];dict set spec config [_3dDisplayConfig $spec]};set identities {};if {[dict get $spec graph_id] eq {plot.dataset.xyz}} {set ids [list [dict get $spec dataset_id]];foreach series [_get $spec xyz_series {}] {lappend ids [dict get $series dataset_id]}} else {set ids {};foreach p [dict get $spec panels] {foreach s [dict get $p series] {lappend ids [dict get $s dataset_id]}}};foreach id [lsort -unique $ids] {lappend identities [::GX::curveSourceDatasetIdentity $::GX::currentSession $id]};return [::GX::datasetStorageSha256Text $::GX::currentSession [list $spec $identities]]}
proc ::GX::PlotDatasetAPIv4::_representation {id} {set item [::GX::PlotWorkspace3D::read $id];if {[dict get $item module_id] ne {plot.dataset}||[dict get $item provider_id] ne {plot_dataset_3d_v4}||[dict get $item format] ne {gxtxt.plot_dataset.native_v4_scene}||[_get [dict get $item payload] renderer_owner {}] ne {PLOT_DATASET_API_v4}} {error {Representation is not owned by native Plot v4}};return [dict get $item payload]}
proc ::GX::PlotDatasetAPIv4::interactiveRepresentations {} {set result {};foreach item [::GX::_nativeWorkspaceQueryIfPresent plot_dataset_3d_v4 plot.dataset] {if {[dict get $item format] eq {gxtxt.plot_dataset.native_v4_scene}} {lappend result [dict create id [dict get $item id] plot_ref [dict get [_representation [dict get $item id]] source_plot_reference] status [interactiveStatus [dict get $item id]]]}};return $result}
proc ::GX::PlotDatasetAPIv4::interactiveStatus {id} {
    set state [_representation $id];set ref [dict get $state source_plot_reference]
    if {[catch {
        set fingerprint [sourceFingerprint $ref]
        set spec [loadSpec $ref]
        set titleVariables [_3dTitleVariables $spec]
        set axisConfig [_axisPresentation [_get $spec native_presentation {}]]
        set expected [_3dScalarLabel $spec {} $titleVariables]
        set manual [_get [_get [_get $spec native_presentation {}] graphics {}] colorbar_label {}]
        if {$manual ne {}} {set expected $manual}
    }]} {return {SOURCE MISSING}}
    if {[catch {_3dStepCompatibility $ref $spec}]} {return {OUT OF SYNC}}
    if {$fingerprint ne [dict get $state last_successful_sync_fingerprint]} {return {OUT OF SYNC}}
    # Explicit Sync replaces retained captions generated by an older formatter.
    set figure [_get $state scientific_figure {}]
    if {![dict exists $figure scalar_label] || [dict get $figure scalar_label] ne $expected} {return {OUT OF SYNC}}
    foreach axis {x y z} {
        lassign [_3dAxisTitle $spec $axis $axisConfig [dict get $titleVariables $axis]] label
        if {![dict exists $figure ${axis}_label] || [dict get $figure ${axis}_label] ne $label} {return {OUT OF SYNC}}
    }
    set legendConfig [_get [_get $spec native_presentation {}] legend {}]
    set content [_3dLegendContent $spec [_3dDisplayConfig $spec] [expr {[_get $spec family_variable_id {}] ne {}}]]
    if {$content ne {none} && [_get $legendConfig placement inside] ne {none}} {
        # Older adapters could omit a required legend at the same fingerprint.
        # Status inspection preserves that payload; explicit Sync repairs it.
        if {[_get [_get $state scientific_figure {}] legend {}] eq {} ||
            ![dict exists $state scientific_figure native_style legend_placement]} {return {OUT OF SYNC}}
    }
    return SYNCED
}
# Representation activation replaces the shared Viewer layers. Do not change
# that authority while a previous native callback still owns an in-flight frame.
proc ::GX::PlotDatasetAPIv4::_interactiveIdle {} {
    set busy 0
    foreach field {workerBusy gizmoActive gestureStarting} {
        if {[info exists ::GX::Engine3D::$field] && [set ::GX::Engine3D::$field]} {set busy 1}
    }
    foreach field {cameraQueue pendingBackend pendingDragEnd} {
        if {[info exists ::GX::Engine3D::$field] && [set ::GX::Engine3D::$field] ne {}} {set busy 1}
    }
    if {$busy} {error {Finish or cancel the active Native3D request before changing or saving a scientific Plot representation}}
}
proc ::GX::PlotDatasetAPIv4::_sourceLayerPresentation {layers} {
    set result {}
    dict for {id fields} $layers {
        foreach key {visible opacity representation colormap scalar_range point_size line_width sphere_glyphs} {
            if {[dict exists $fields $key]} {dict set result $id $key [dict get $fields $key]}
        }
    }
    return $result
}
proc ::GX::PlotDatasetAPIv4::_sourceLayerPresentationEqual {key before after} {
    if {$key in {visible opacity point_size line_width sphere_glyphs} &&
        [string is double -strict $before] && [string is double -strict $after]} {
        return [expr {$before == $after}]
    }
    return [expr {$before eq $after}]
}
proc ::GX::PlotDatasetAPIv4::buildScene {ref {id {}}} {
    set spec [_3dNativeSourceSpec $ref]
    _interactiveIdle
    _3dReady;set fingerprint [sourceFingerprint $ref];set dir [file join $::GX::currentSession resources viewer.engine_3d plot_v4 native_[clock clicks]]
    _saveActiveNativeRepresentation
    set previous {};if {$id ne {}} {set previous [_representation $id]}
    set spec [_3dWithPreparedLegend $ref $spec]
    set geometry [_3dGeometry $spec $dir];set descriptor [_3dDescriptor $spec $geometry 1];set layers [dict get $descriptor layers]
    if {[sourceFingerprint $ref] ne $fingerprint} {error {Scientific Source changed during native preparation; Sync again after completing the Source edit}}
    set scene [dict get $descriptor view]
    set sourceLayerPresentation [_sourceLayerPresentation $layers]
    if {$previous ne {}} {
        # Keep user navigation when source graphics did not change; changed source
        # presentation fields (notably projection/background) must reach Sync.
        set sourceView $scene
        set scene [dict get $previous viewer_scene]
        dict for {key value} $sourceView {
            if {[dict exists $previous source_view $key]} {
                if {[dict get $previous source_view $key] ne $value} {dict set scene $key $value}
            } elseif {$key in {projection background_rgb background_bottom_rgb background_gradient lighting clip_box}} {
                # Old representations have no generated-view receipt. Preserve
                # their camera while admitting explicit source graphics on Sync.
                dict set scene $key $value
            }
        }
        set old [dict get $previous layers]
        dict for {layer fields} $layers {
            if {[dict exists $old $layer]} {
                foreach key {visible opacity representation colormap scalar_range point_size line_width sphere_glyphs} {
                    if {![dict exists $old $layer $key]} continue
                    if {$key eq {sphere_glyphs} && [dict get $old $layer $key] eq {}} continue
                    set retain 1
                    if {[dict exists $previous source_layer_presentation $layer $key]} {
                        set retain [_sourceLayerPresentationEqual $key [dict get $previous source_layer_presentation $layer $key] [dict get $fields $key]]
                    } elseif {$fingerprint ne [dict get $previous last_successful_sync_fingerprint] &&
                        $key in {representation colormap scalar_range point_size line_width sphere_glyphs}} {
                        # An old document has no source-style receipt. Explicit
                        # Sync admits changed source styles while retaining its
                        # local visibility/opacity and navigation preferences.
                        set retain 0
                    }
                    if {$retain} {dict set fields $key [dict get $old $layer $key]}
                }
                dict set layers $layer $fields
            }
        }
    }
    dict set scene scene_mode scientific
    set payload [dict create source_plot_reference $ref last_successful_sync_fingerprint $fingerprint viewer_scene $scene source_view [dict get $descriptor view] layers $layers source_layer_presentation $sourceLayerPresentation scientific_figure [dict get $descriptor scientific_figure] presentation [dict get $descriptor presentation] caption [dict get $descriptor caption] renderer_owner PLOT_DATASET_API_v4]
    if {$id eq {}} {set item [::GX::PlotWorkspace3D::create plot_dataset_3d_v4 $payload];set id [dict get $item id]} else {::GX::PlotWorkspace3D::save $id $payload}
    # The previous live view was saved before preparation. Do not save it over
    # the new payload during activation when geometry bytes stayed identical
    # but an axis/aspect transform or source presentation changed.
    # Retain the original transient alias ownership through Sync. The new
    # payload is already saved, so activation must not save an old frame back.
    _activateInteractive $id 0
    return [dict create plot_ref $ref representation_id $id source_fingerprint $fingerprint layer_ids [dict values [_activeLayerMap $id]] scene_dir $dir status SYNCED renderer_owner PLOT_DATASET_API_v4]
}
proc ::GX::PlotDatasetAPIv4::_presentationFieldsEqual {a b} {
    if {[lsort [dict keys $a]] ne [lsort [dict keys $b]]} {return 0}
    dict for {key value} $a {if {$value ne [dict get $b $key]} {return 0}}
    return 1
}
# Runtime aliases are derived presentation identities in the existing public
# Scene/Layer registry. Durable Document layer identities remain unchanged.
proc ::GX::PlotDatasetAPIv4::_activeLayerMap {id} {
    variable activeRepresentation
    if {![info exists activeRepresentation] || [lindex $activeRepresentation 0] ne [::GX::interactiveDocumentSessionToken] || [lindex $activeRepresentation 1] ne $id || [llength $activeRepresentation]<3} {
        error {Open this scientific representation before consulting its active scene}
    }
    return [lindex $activeRepresentation 2]
}
proc ::GX::PlotDatasetAPIv4::interactiveScene {id} {
    _3dReady
    set payload [_representation $id];set mapping [_activeLayerMap $id]
    set scene [::GX::viewerSceneResolve viewer.engine_3d engine_3d [dict create presentation_layer_ids [dict values $mapping]]]
    dict set scene scientific_figure [dict get $payload scientific_figure]
    dict set scene open_context [dict create scene_only 1 scientific_document_id $id presentation_layer_ids [dict values $mapping]]
    dict set scene dataset_private_context {}
    return $scene
}
proc ::GX::PlotDatasetAPIv4::_saveActiveNativeRepresentation {} {
    variable activeRepresentation
    if {![info exists activeRepresentation] || [lindex $activeRepresentation 0] ne [::GX::interactiveDocumentSessionToken]} {return {}}
    set id [lindex $activeRepresentation 1]
    # Opening another modern presentation must not save its camera into this
    # scientific Document. Managed headless clients have no desktop binding.
    if {[info exists ::GX::Engine3D::scientificDocumentId] && $::GX::Engine3D::scientificDocumentId ne $id} {return {}}
    if {[catch {set payload [_representation $id];set mapping [_activeLayerMap $id]}]} {return {}}
    if {[lsort [dict keys $mapping]] ne [lsort [dict keys [dict get $payload layers]]]} {return {}}
    set layers {};set changed 0
    dict for {layer runtimeId} $mapping {
        if {[catch {set current [::GX::viewerLayerGet viewer.engine_3d engine_3d $runtimeId]}]} {return {}}
        set retained [dict get $payload layers $layer]
        if {[dict get $current sha256] ne [dict get $retained sha256]} {return {}}
        if {[_presentationFieldsEqual [dict remove $current absolute_path attributes] [dict remove $retained absolute_path attributes]]} {
            dict set layers $layer $retained
        } else {dict set layers $layer $current;set changed 1}
    }
    set view [::GX::viewerSceneGet viewer.engine_3d engine_3d]
    if {!$changed && [_presentationFieldsEqual $view [dict get $payload viewer_scene]]} {return $id}
    dict set payload layers $layers;dict set payload viewer_scene $view
    ::GX::PlotWorkspace3D::save $id $payload;return $id
}
proc ::GX::PlotDatasetAPIv4::saveInteractivePresentation {id} {
    _interactiveIdle;_representation $id;_activeLayerMap $id
    return [_saveActiveNativeRepresentation]
}
# The public CORE registry retains unrelated engine layers, including a user
# layer named plot_v4_1. Allocate collision-checked aliases for this one active
# Document; no secondary Scene/Layer store or durable format is introduced.
proc ::GX::PlotDatasetAPIv4::activateInteractive {id} {_activateInteractive $id 1}
proc ::GX::PlotDatasetAPIv4::_activateInteractive {id savePrevious} {
    variable activeRepresentation
    _3dReady;_interactiveIdle
    if {$savePrevious} {_saveActiveNativeRepresentation}
    set payload [_representation $id]
    set scene [::GX::viewerSceneValidate viewer.engine_3d engine_3d [dict get $payload viewer_scene]]
    set previousActive [expr {[info exists activeRepresentation] ? $activeRepresentation : {}}]
    set previousId [::GX::PlotWorkspace3D::active]
    set previousView [::GX::viewerSceneGet viewer.engine_3d engine_3d]
    set owned {}
    if {$previousActive ne {} && [lindex $previousActive 0] eq [::GX::interactiveDocumentSessionToken] && [llength $previousActive]>=3 && ![catch {set previous [_representation [lindex $previousActive 1]]}]} {
        dict for {logical runtimeId} [lindex $previousActive 2] {
            if {[catch {set layer [::GX::viewerLayerGet viewer.engine_3d engine_3d $runtimeId]}]} continue
            set expected {}
            if {[llength $previousActive]>=4 && [dict exists [lindex $previousActive 3] $runtimeId]} {
                set expected [dict get [lindex $previousActive 3] $runtimeId]
            } elseif {[dict exists $previous layers $logical]} {set expected [dict get $previous layers $logical sha256]}
            if {$expected ne {} && [dict get $layer sha256] eq $expected} {dict set owned $runtimeId $layer}
        }
    }
    set used [::GX::viewerLayerIds viewer.engine_3d engine_3d]
    set prepared {};set mapping {}
    dict for {logical fields} [dict get $payload layers] {
        set digest [::GX::datasetStorageSha256Text $::GX::currentSession [list PLOT_DATASET_API_v4.runtime_layer $id $logical]]
        set base pv4_[string range $digest 0 23];set runtimeId $base;set serial 0
        while {$runtimeId in $used && ![dict exists $owned $runtimeId]} {
            # A cold-opened original CORE registry can retain this Document's
            # same stable alias. Reuse only exact normalized fields without
            # foreign attributes; a genuinely different collision stays intact.
            set current [::GX::viewerLayerGet viewer.engine_3d engine_3d $runtimeId]
            if {[::GX::viewerAttributeIds viewer.engine_3d engine_3d $runtimeId] eq {} && [_presentationFieldsEqual [dict remove $current absolute_path attributes] [dict remove $fields absolute_path attributes]]} {
                dict set owned $runtimeId $current
                break
            }
            set runtimeId ${base}_[incr serial]
        }
        lappend used $runtimeId
        dict set mapping $logical $runtimeId
        dict set prepared $runtimeId [::GX::viewerLayerPrepare viewer.engine_3d engine_3d $runtimeId [dict remove $fields absolute_path attributes]]
    }
    set installed {}
    if {[catch {
        dict for {runtimeId fields} $prepared {
            ::GX::viewerLayerSet viewer.engine_3d engine_3d $runtimeId $fields
            lappend installed $runtimeId
        }
        foreach runtimeId [dict keys $owned] {
            if {$runtimeId ni [dict values $mapping]} {::GX::viewerLayerRemove viewer.engine_3d engine_3d $runtimeId}
        }
        ::GX::viewerSceneSet viewer.engine_3d engine_3d $scene
        ::GX::PlotWorkspace3D::activate $id
        set ownedHashes {};dict for {runtimeId fields} $prepared {dict set ownedHashes $runtimeId [dict get $fields sha256]}
        set activeRepresentation [list [::GX::interactiveDocumentSessionToken] $id $mapping $ownedHashes]
        ::GX::sessionPersistenceCommit
    } message options]} {
        foreach runtimeId $installed {catch {::GX::viewerLayerRemove viewer.engine_3d engine_3d $runtimeId}}
        dict for {runtimeId fields} $owned {catch {::GX::viewerLayerSet viewer.engine_3d engine_3d $runtimeId $fields}}
        catch {::GX::viewerSceneSet viewer.engine_3d engine_3d $previousView}
        ::GX::PlotWorkspace3D::activate $previousId
        if {$previousActive eq {}} {unset -nocomplain activeRepresentation} else {set activeRepresentation $previousActive}
        return -options $options $message
    }
    return [dict create representation_id $id status [interactiveStatus $id] plot_ref [dict get $payload source_plot_reference] layer_ids [dict values $mapping]]
}
proc ::GX::PlotDatasetAPIv4::refreshInteractive {ref} {foreach item [interactiveRepresentations] {if {[dict get $item plot_ref] eq $ref} {return [syncInteractive [dict get $item id]]}};openInteractive $ref}
proc ::GX::PlotDatasetAPIv4::renderTransientCurve3D {xs ys zs label destination} {
    _3dReady;set n [llength $xs];if {$n<2||$n!=[llength $ys]||$n!=[llength $zs]||[regexp {[\r\n]} $label]} {error {Invalid transient XYZ curve}}
    file mkdir $destination;set source [file join $destination native_transient_xyz.tsv];set f [open $source w]
    try {set row 0;foreach x $xs y $ys z $zs {foreach v [list $x $y $z] {if {![string is double -strict $v]||![expr {abs($v)<Inf}]} {error {Transient coordinates must be finite}}};puts $f "[incr row]\t$x\t$y\t$z\t_\t$z"}} finally {close $f}
    try {set geometry [::GX::Native3D::plotV4Geometry [dict create input $source kind line3 palette [_palette viridis]] $destination];set spec [dict create title $label config {plot_type line3}];set descriptor [_3dDescriptor $spec $geometry];set artifact [_render3DDescriptor $descriptor [file join $destination graph.png]]} finally {file delete -- $source}
    return [dict create artifact $artifact graph_id plot.dataset.xyz transient 1 renderer_owner PLOT_DATASET_API_v4]
}
# Grid PlotSpec state is held by the existing public Variant binding/config
# authority. v4 reuses its canonical XYZ resolver and adds native presentation.
proc ::GX::PlotDatasetAPIv4::loadSpec {ref {deriveIfMissing 1}} {
    _ready
    if {[dict get $ref graph_id] ne {plot.dataset.xyz}} {set spec [::GX::PlotDatasetAPIv2::loadSpec $ref $deriveIfMissing]} else {
        set spec [::GX::PlotDatasetAPIv2::_deriveGridSpec $ref]
        set metadata [::GX::graphMetadataRead [_graphRef $ref]]
        if {[dict exists $metadata native_plot_v4_axes]} {dict set spec axes [dict get $metadata native_plot_v4_axes]}
    }
    set metadata [::GX::graphMetadataRead [_graphRef $ref]];if {[dict exists $metadata native_plot_v4_presentation]} {dict set spec native_presentation [dict get $metadata native_plot_v4_presentation]}
    if {[dict get $spec graph_id] ne {plot.dataset.xyz}} {set spec [_cellFieldRestore $spec $metadata]}
    if {[llength [info commands ::GX::graphRendererEffectiveSpec]]} {set spec [::GX::graphRendererEffectiveSpec $ref $spec]}
    if {[dict exists $spec xyz_series]} {
        # Native geometry is in display units. Resolve a common target on
        # every axis before staging any independently selected source.
        set id [dict get $spec dataset_id]
        set context [::GX::datasetCoordinateRead $::GX::currentSession $id]
        foreach axis {x y z} {
            set target [_get [_get [_get $spec axes {}] $axis {}] display_unit source]
            set coordinate [dict get $context variables [dict get $spec ${axis}_variable_id]]
            if {$target in {{} inherit auto source}} {
                if {$target eq "source"} {set target [dict get $coordinate source unit]} else {set target [dict get $coordinate display_unit]}
            }
            foreach series [dict get $spec xyz_series] {
                set source [::GX::datasetVariableById [dict get $series dataset_id] [dict get $series ${axis}_variable_id]]
                if {($target eq {}) != ([dict get $source unit] eq {})} {error "Incompatible units on the [string toupper $axis] axis"}
            }
            if {$target ne {}} {dict set spec axes $axis display_unit $target}
            set settings [_get [_get $spec axes {}] $axis {}]
            if {[_get $settings label {}] in {{} auto inherit}} {
                set variable [::GX::datasetVariableV3ById $id [dict get $spec ${axis}_variable_id]]
                set label [_get $variable display_label {}]
                if {$label eq {}} {set label [dict get $variable canonical]}
                dict set spec axes $axis label $label
            }
        }
        # Z is the default scalar for surfaces. Use the same physical unit
        # across the selected series when no Color display unit was supplied.
        if {[_get [_get [_get $spec native_presentation {}] graphics {}] color_unit auto] in {{} auto inherit source}} {
            set target [_get [_get [_get $spec axes {}] z {}] display_unit {}]
            if {$target ne {}} {dict set spec native_presentation graphics color_unit $target}
        }
    }
    return $spec
}
proc ::GX::PlotDatasetAPIv4::deriveSpec {ref} {if {[dict get $ref graph_id] eq {plot.dataset.xyz}} {return [loadSpec $ref]};return [::GX::PlotDatasetAPIv2::deriveSpec $ref]}

proc ::GX::PlotDatasetAPIv4::prepare3DPreview {ref directory} {
    return [_prepare3DPreviewSpec [_3dNativeSourceSpec $ref] $directory $ref]
}
proc ::GX::PlotDatasetAPIv4::_prepare3DPreviewSpec {spec directory {ref {}} {guardedCommand {}}} {
    if {$guardedCommand ne {}} {set spec [_3dWithPreparedLegend $ref $spec [file join $directory source_legend] $guardedCommand]} elseif {$ref ne {}} {set spec [_3dWithPreparedLegend $ref $spec [file join $directory source_legend]]}
    set geometry [_3dGeometry $spec $directory];set descriptor [_3dDescriptor $spec $geometry]
    set f [open [file join $directory scene.tcldict] w];try {fconfigure $f -encoding utf-8;puts $f $descriptor} finally {close $f}
    return $descriptor
}
proc ::GX::PlotDatasetAPIv4::previewExportCommand {ref directory} {
    if {[dict get $ref graph_id] ne {plot.dataset.xyz}} {return [list ::GX::PlotDatasetAPIv4::_exportRef $ref $directory]}
    variable apiDir
    # Original axis/graphics Save can precede an explicit Session manifest save.
    # Capture the existing effective PlotSpec in the caller's disposable output;
    # a headless worker must not silently replace it with older manifest state.
    set spec [_3dCapturedSpec [_3dNativeSourceSpec $ref]]
    validateSpec $spec
    if {[string bytelength $spec]>8388608} {error {Native Plot preparation input exceeds the existing 8 MiB scene budget}}
    file mkdir $directory
    set channel [file tempfile snapshot [file join $directory .native_v4_input_XXXXXX]]
    try {fconfigure $channel -encoding utf-8 -translation lf;puts -nonewline $channel $spec} finally {close $channel}
    set legendInput {};set legendSha {}
    if {[_3dNeedsPreparedLegend $ref $spec]} {
        ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_3D_API_v1
        set command [::GX::PlotDataset3DAPIv1::_legendMetadataExportCommand $ref [file join $directory source_legend]]
        # This trusted command is private job intake, never a PlotSpec field or
        # persistent presentation. Resolve authority before crossing processes;
        # a newly created live Variant need not be saved to reload its Registry.
        set channel [file tempfile legendInput [file join $directory .source_legend_input_XXXXXX]]
        try {fconfigure $channel -encoding utf-8 -translation lf;puts -nonewline $channel $command} finally {close $channel}
        set legendSha [::GX::sha256File $legendInput]
    }
    return [list [auto_execok tclsh] [file join [file dirname $apiDir] runtime native_v4_preview.tcl] $::GX::scriptDir $::GX::currentSession $ref $directory $snapshot [::GX::sha256File $snapshot] $legendInput $legendSha]
}
proc ::GX::PlotDatasetAPIv4::_previewReady {ref w} {
    variable ::GX::DatasetViewer::state
    set descriptor [prepare3DPreview $ref $state($w,temp)]
    set state($w,compactLayers) [dict get $descriptor layers];set state($w,view) [dict get $descriptor view]
    set state($w,caption) [dict get $descriptor caption];set state($w,scientificFigure) [dict get $descriptor scientific_figure];set state($w,presentation) [dict get $descriptor presentation]
    set state($w,sourceInfo) [interactiveSourceInfo $ref]
    $state($w,compactCanvas).tools.axes configure -state normal
    ::GX::meshDatasetWorkerStart $w
}
proc ::GX::PlotDatasetAPIv4::_sourceCheck {ref fingerprint} {if {[sourceFingerprint $ref] ne $fingerprint} {error {Native Plot scientific source changed; refresh the representation explicitly}};return [list PLOT_DATASET_API_v4 $ref $fingerprint]}
proc ::GX::PlotDatasetAPIv4::_openNativeConsultation {ref} {
    set spec [_3dNativeSourceSpec $ref];set id [dict get $spec dataset_id];set fingerprint [sourceFingerprint $ref]
    set w .gxNativePlotV4;if {![winfo exists $w]} {toplevel $w;wm title $w {Native scientific Plot Dataset v4};wm geometry $w 1050x760;ttk::frame $w.view;pack $w.view -fill both -expand 1}
    raise $w
    return [::GX::native3DPreviewAcquire $w.view $id [list PLOT_DATASET_API_v4 $ref $fingerprint] [list ::GX::PlotDatasetAPIv4::_sourceCheck $ref $fingerprint] [list ::GX::PlotDatasetAPIv4::_previewReady $ref]]
}
proc ::GX::PlotDatasetAPIv4::openInteractive {ref} {
    _3dNativeSourceSpec $ref
    _interactiveIdle
    set scene {}
    foreach item [interactiveRepresentations] {
        if {[dict get $item plot_ref] eq $ref && [dict get $item status] eq {SYNCED}} {
            set scene [dict create plot_ref $ref representation_id [dict get $item id] status SYNCED]
            break
        }
    }
    if {$scene eq {}} {set scene [buildScene $ref]}
    dict set scene window [::GX::native3DOpenScientificDocument [dict get $scene representation_id]]
    return $scene
}
proc ::GX::PlotDatasetAPIv4::syncInteractive {id} {
    set state [_representation $id]
    set result [buildScene [dict get $state source_plot_reference] $id]
    # Managed headless clients synchronize through the same scientific and
    # Workspace owners. Opening a desktop belongs only to a real Tk host.
    dict set result window {}
    if {[llength [info commands ::winfo]]} {dict set result window [::GX::native3DOpenScientificDocument $id]}
    return $result
}

proc ::GX::PlotDatasetAPIv4::_number {d key default} {set v [_get $d $key $default];if {![string is double -strict $v]||![expr {abs($v)<Inf}]} {return $default};return $v}
proc ::GX::PlotDatasetAPIv4::_rgb {color} {
 if {[regexp {^#([[:xdigit:]]{2})([[:xdigit:]]{2})([[:xdigit:]]{2})$} $color -> r g b]} {scan $r %x r;scan $g %x g;scan $b %x b;return [join [list [expr {$r/255.}] [expr {$g/255.}] [expr {$b/255.}]] {;}]}
 if {$color eq {white}} {return {1;1;1}};if {$color eq {black}} {return {0;0;0}}
 set parts [split $color {;}];if {[llength $parts]==3} {foreach value $parts {if {![string is double -strict $value]||$value<0||$value>1} {error {Invalid RGB color}}};return $color};error {Native scientific color must be #RRGGBB or R;G;B}
}

proc ::GX::PlotDatasetAPIv4::openRepresentation {id} {_3dReady;_representation $id;return [dict create representation_id $id renderer_owner PLOT_DATASET_API_v4 window [::GX::native3DOpenScientificDocument $id]]}

proc ::GX::PlotDatasetAPIv4::_palette {name} {
    variable apiDir;variable paletteCache
    if {![info exists paletteCache]} {set paletteCache {}}
    set name [string trim $name];if {$name in {{} auto inherit}} {set name viridis}
    if {[dict exists $paletteCache $name]} {return [dict get $paletteCache $name]}
    if {$name in {cool_warm coolwarm}} {return {{.230;.299;.754} {.554;.690;.996} {.865;.865;.865} {.956;.598;.477} {.706;.016;.150}}}
    if {$name eq {grayscale}} {set name gray}
    if {![regexp {^[A-Za-z][A-Za-z0-9_]*$} $name]} {error {Colormap must name a mathematical RGB palette}}
    set script [file join [file dirname $apiDir] runtime native_v4_palette.m]
    set output [exec -- [::GX::runtimeToolRequired octave] --quiet --no-gui --no-window-system $script $name 64 2>@1]
    set palette {};foreach line [split $output \n] {
        if {[string match {# Unknown colormap:*} $line]} {error "Mathematical colormap '$name' is unavailable. Choose an installed palette such as viridis or jet."}
        if {[string match #* $line]||[string trim $line] eq {}} continue;set values [split [string trim $line]];if {[llength $values]!=3} {error "Invalid native RGB palette response: $line"};foreach value $values {if {![string is double -strict $value]||$value<0||$value>1} {error {Invalid mathematical RGB palette}}};lappend palette [join $values {;}]}
    if {[llength $palette]<2||[llength $palette]>256} {error {Mathematical color palette is unavailable}}
    dict set paletteCache $name $palette;return $palette
}

# Scientific consultation is a public v4 construction boundary. Provider graph
# identities stay with Graph Workflow; no synthetic plot.dataset Variant is made.
proc ::GX::PlotDatasetAPIv4::consultationSource {reference} {
    set ref [::GX::graphResourceRef $reference]
    if {[dict get $ref kind] ne {provider}} {error {Scientific 3D consultation requires a canonical provider graph}}
    if {[dict get $ref module_id] eq {plot.dataset} && [dict get $ref graph_id] eq {plot.dataset.xyz}} {
        previewCompatibility $ref
        set info [interactiveSourceInfo $ref]
        set resolved [dict create original_reference $ref representation_reference $ref source_info $info fingerprint [dict get $info fingerprint]]
    } else {
        # This owner validates actual producer bindings, units, retained runtime/
        # cache hashes and coordinate receipts. It does not invent a Plot ID.
        set resolved [::GX::graphWorkflowScientific3DSource $ref]
        if {![dict exists $resolved prepared_source]} {error {The provider has no admitted scientific 3D preparation}}
    }
    set info [dict get $resolved source_info]
    if {[dict get $info plot_ref] ne $ref || [dict get $resolved original_reference] ne $ref} {error {Scientific 3D source changed its original graph identity}}
    set context [::GX::datasetCoordinateRead $::GX::currentSession [dict get $info source_dataset_id]]
    set key [list [::GX::interactiveDocumentSessionToken] PLOT_DATASET_API_v4 $ref [dict get $resolved fingerprint] $context]
    dict set resolved owner ::GX::PlotDatasetAPIv4
    dict set resolved renderer_owner PLOT_DATASET_API_v4
    dict set resolved source_key $key
    dict set resolved coordinate_context $context
    return $resolved
}
proc ::GX::PlotDatasetAPIv4::consultationExportCommand {reference directory} {
    set source [consultationSource $reference]
    if {[dict exists $source prepared_source]} {
        # Reuse the existing immutable-producer exporter and its expectation
        # verification/native converter inside this v4 admission boundary.
        ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_3D_API_v1
        return [::GX::PlotDataset3DAPIv1::previewGraphExportCommand [dict get $source original_reference] $directory]
    }
    return [previewExportCommand [dict get $source original_reference] $directory]
}
proc ::GX::PlotDatasetAPIv4::_consultationLayers {layers directory} {
    set directory [file normalize $directory]
    if {![dict size $layers]} {error {Scientific 3D scene has invalid native layers}}
    dict for {id layer} $layers {
        set artifact [file normalize [dict get $layer absolute_path]]
        if {[string first "$directory/" $artifact]!=0 || ![file isfile $artifact] ||
            [dict get $layer source_mode] ne {artifact} || [dict get $layer format] ne {vtp} ||
            [::GX::sha256File $artifact] ne [dict get $layer sha256]} {error {Scientific 3D native layer is outside its preparation or changed}}
    }
    return $layers
}
proc ::GX::PlotDatasetAPIv4::consultationScene {reference expectedSourceKey directory} {
    set source [consultationSource $reference]
    if {[dict get $source source_key] ne $expectedSourceKey} {error {Scientific 3D source changed during native preparation; activate again}}
    set directory [file normalize $directory]
    set path [file join $directory scene.tcldict]
    if {![file isfile $path] || [file size $path]>8388608} {error {Scientific 3D scene is missing or exceeds its existing intake budget}}
    set fd [open $path r]
    try {fconfigure $fd -encoding utf-8;set descriptor [read $fd 8388609]} finally {close $fd}
    if {[string bytelength $descriptor]>8388608} {error {Scientific 3D scene exceeds its existing intake budget}}
    foreach key {layers view caption scientific_figure presentation} {if {![dict exists $descriptor $key]} {error "Scientific 3D scene lacks $key"}}
    _consultationLayers [dict get $descriptor layers] $directory
    # The native descriptor/view/units are not rewritten. Ownership and original
    # canonical source identities are additional receipts, not another renderer.
    dict set descriptor renderer_owner PLOT_DATASET_API_v4
    dict set descriptor source_info [dict get $source source_info]
    dict set descriptor source_key $expectedSourceKey
    return $descriptor
}
proc ::GX::PlotDatasetAPIv4::xyzConsultationSource {datasetId axes} {
    if {[llength $axes]!=3 || {} in $axes || [llength [lsort -unique $axes]]!=3} {error {XYZ requires three explicit distinct canonical Variable IDs}}
    set variables {}
    foreach id $axes {
        set variable [::GX::datasetVariableV3ById $datasetId $id]
        if {![dict get $variable enabled] || [dict get $variable rank]!=1 || [dict get $variable value_kind] eq {text}} {error "Variable $id is not an enabled rank-one numerical variable."}
        lappend variables $variable
    }
    set context [::GX::datasetCoordinateRead $::GX::currentSession $datasetId]
    if {[dict get $context dataset_id] ne $datasetId} {error {XYZ coordinate context belongs to another Dataset}}
    set identity [::GX::curveSourceDatasetIdentity $::GX::currentSession $datasetId]
    if {[dict get $identity dataset_id] ne $datasetId || [dict get $identity sha256] ne [dict get $context source_sha256]} {error {XYZ coordinate/source identity changed}}
    set key [list [::GX::interactiveDocumentSessionToken] PLOT_DATASET_API_v4 $datasetId $axes $identity $context $variables]
    return [dict create renderer_owner PLOT_DATASET_API_v4 dataset_id $datasetId variable_ids $axes variables $variables coordinate_context $context source_identity $identity source_key $key]
}

# Existing bounded XYZ construction, now admitted and owned by the public v4 facade.
proc ::GX::PlotDatasetAPIv4::xyzConsultationPrepare {id axes w} {
    variable ::GX::DatasetViewer::state
    ::GX::datasetViewerCheck $w
    if {$state($w,id) ne $id} {error {XYZ host belongs to another Dataset}}
    set source [xyzConsultationSource $id $axes]
    set state($w,plotV4XYZSource) $source
    set state($w,coordinateContext) [dict get $source coordinate_context]
    set labels {}
    foreach axis {X Y Z} vid $axes {
        set v [::GX::datasetVariableV3ById $id $vid]
        if {![dict get $v enabled] || [dict get $v rank]!=1 || [dict get $v value_kind] eq "text"} {error "Variable $vid is not an enabled rank-one numerical variable."}
        lappend labels "$axis: $vid — [dict get $v canonical] ([dict get $v unit])"
    }
    set access [::GX::datasetAccessOpen $::GX::currentSession $id]
    try {set rows [dict get [::GX::datasetAccessMetadata $access] row_count]} finally {::GX::datasetAccessClose $access}
    set limit [expr {$rows<0?100000:min(100000,$rows)}]
    set stream [::GX::tableStreamOpenDataset $::GX::currentSession $id $axes 2048 [dict create count $limit]]
    set total [dict get [::GX::tableStreamMetadata $stream] row_count]
    set state($w,xyzStream) $stream;set state($w,xyzAxes) $axes
    set state($w,xyzTotal) $total;set state($w,xyzRows) 0;set state($w,xyzPoints) {};set state($w,xyzSourceRows) {}
    set state($w,xyzStride) [expr {max(1,int(ceil(($total<0?100000:min(100000,$total))/12000.0)))}]
    set state($w,caption) "$id · read-only 3D scatter\n[join $labels { · }]"
    set state($w,prepareAfter) [after idle [list ::GX::PlotDatasetAPIv4::xyzConsultationChunk $w]]
}
proc ::GX::PlotDatasetAPIv4::xyzConsultationChunk {w} {
    variable ::GX::DatasetViewer::state
    if {![info exists state($w,xyzStream)]} return
    if {[catch {
        ::GX::datasetViewerCheck $w
        set source [xyzConsultationSource $state($w,id) $state($w,xyzAxes)]
        if {[dict get $source source_key] ne [dict get $state($w,plotV4XYZSource) source_key]} {error {XYZ scientific source changed during preparation}}
        set chunk [::GX::tableStreamNext $state($w,xyzStream)]
        lassign $state($w,xyzAxes) x y z
        set n 0
        foreach xv [dict get $chunk values $x] yv [dict get $chunk values $y] zv [dict get $chunk values $z] {
            set row [expr {[dict get $chunk offset]+$n}];incr n
            if {$row%$state($w,xyzStride) || [llength $state($w,xyzPoints)]>=12000} continue
            if {[catch {expr {abs(double($xv))<Inf && abs(double($yv))<Inf && abs(double($zv))<Inf}} finite] || !$finite} continue
            lappend state($w,xyzPoints) [list $xv $yv $zv]
            lappend state($w,xyzSourceRows) [expr {$row+1}]
        }
        incr state($w,xyzRows) [dict get $chunk nrows]
        if {![dict get $chunk eof]} {
            set state($w,prepareAfter) [after 1 [list ::GX::PlotDatasetAPIv4::xyzConsultationChunk $w]]
            return
        }
        ::GX::tableStreamClose $state($w,xyzStream);unset state($w,xyzStream)
        set state($w,xyzCanonicalPoints) $state($w,xyzPoints)
        set presentation [xyzCoordinatePresentation $state($w,coordinateContext) $state($w,xyzAxes) $state($w,xyzCanonicalPoints)]
        set points [dict get $presentation points];set count [llength $points]
        if {!$count} {error {No finite XYZ triples in the bounded display selection.}}
        set path [file join $state($w,temp) xyz.vtp]
        set f [open $path w]
        try {
            puts $f "<?xml version=\"1.0\"?><VTKFile type=\"PolyData\" version=\"0.1\" byte_order=\"LittleEndian\"><PolyData><Piece NumberOfPoints=\"$count\" NumberOfVerts=\"$count\" NumberOfLines=\"0\" NumberOfStrips=\"0\" NumberOfPolys=\"0\">"
            puts $f {<PointData><DataArray type="Int64" Name="source_row" format="ascii">}
            puts $f $state($w,xyzSourceRows);puts $f {</DataArray></PointData><Points><DataArray type="Float64" NumberOfComponents="3" format="ascii">}
            foreach point $points {puts $f $point}
            puts $f {</DataArray></Points><Verts><DataArray type="Int64" Name="connectivity" format="ascii">}
            for {set i 0} {$i<$count} {incr i} {puts -nonewline $f "$i "}
            puts $f {</DataArray><DataArray type="Int64" Name="offsets" format="ascii">}
            for {set i 1} {$i<=$count} {incr i} {puts -nonewline $f "$i "}
            puts $f {</DataArray></Verts></Piece></PolyData></VTKFile>}
        } finally {close $f}
        set layer [dict merge [::GX::native3DPreviewLayer] [dict create absolute_path $path resource_path $path sha256 [::GX::sha256File $path] kind points representation points local_transform [dict get $presentation local_transform]]]
        set state($w,compactLayers) [dict create scatter $layer]
        set state($w,view) [dict get $presentation view]
        set state($w,scientificFigure) [dict get $presentation scientific_figure]
        set state($w,presentation) [dict remove $presentation points]
        $state($w,compactCanvas).tools.axes configure -state normal
        set state($w,caption) [dict get $presentation caption]
        append state($w,caption) "\n$count finite points; [expr {$state($w,xyzTotal)<0?{unknown}:$state($w,xyzTotal)}] canonical rows. Display scan: first $state($w,xyzRows) rows (limit 100000); stride $state($w,xyzStride), point limit 12000. No connectivity or interpolation."
        dict append state($w,scientificFigure) legend " · $count pts / $state($w,xyzRows) scanned; stride $state($w,xyzStride)"
        set state($w,xyzDisplayReceipt) [dict create dataset_id $state($w,id) variable_ids $state($w,xyzAxes) total_rows $state($w,xyzTotal) scanned_rows $state($w,xyzRows) displayed_points $count stride $state($w,xyzStride) source_rows $state($w,xyzSourceRows) coordinate_presentation [dict remove $presentation points]]
        unset state($w,xyzPoints) state($w,xyzSourceRows)
        set state($w,plotV4Receipt) [dict create renderer_owner PLOT_DATASET_API_v4 source_key [dict get $source source_key] dataset_id $state($w,id) variable_ids $state($w,xyzAxes) source_identity [dict get $source source_identity] coordinate_context [dict get $source coordinate_context] display_receipt $state($w,xyzDisplayReceipt)]
        ::GX::datasetViewerCheck $w
        ::GX::meshDatasetWorkerStart $w
    } message]==1} {::GX::native3DPreviewFailure $w $message}
}

# A view-owned normalized frame keeps independent scientific axis magnification
# visible. The fixed camera never refits it away; VTP values remain display-unit
# coordinates and the retained source triples are never transformed in place.
proc ::GX::PlotDatasetAPIv4::xyzCoordinatePresentation {context axes canonicalPoints} {
    if {[llength $axes]!=3||[llength [lsort -unique $axes]]!=3} {error {XYZ presentation requires three distinct Variables}}
    if {![llength $canonicalPoints]||[llength $canonicalPoints]>12000} {error {XYZ presentation requires 1..12000 finite source triples}}
    foreach point $canonicalPoints {
        if {[llength $point]!=3} {error {XYZ source samples must be triples}}
        foreach value $point {if {![string is double -strict $value]||[catch {expr {abs(double($value))<Inf}} finite]||!$finite} {error {XYZ source samples must be finite}}}
    }
    set columns {};set labels {};set lows {};set highs {};set ranges {};set policies {};set notices {}
    set transform {0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1}
    foreach index {0 1 2} axis {X Y Z} vid $axes {
        set settings [::GX::scientificDatasetCoordinateSettings $context $vid]
        set values [lmap p $canonicalPoints {lindex $p $index}];set shown {}
        if {[dict exists $context variables $vid]} {
            # Canonical Dataset readers expose HMS values in seconds. Return
            # only the presentation buffer to the declared source frame before
            # using the shared source-pivot coordinate policy.
            set source [dict get $settings source]
            if {[dict get $source value_kind] eq "elapsed_time"&&[dict get $source value_format] eq "hms"} {set values [::GX::elapsedTimeConvert $values [dict get $source unit]]}
            for {set start 0} {$start<[llength $values]} {incr start 4096} {
                set result [::GX::datasetCoordinateSnapshotValues $context $vid [lrange $values $start [expr {$start+4095}]] {mode canonical}]
                lappend shown {*}[dict get $result values]
            }
        } else {set shown $values}
        set sorted [lsort -real $shown];set lo [lindex $sorted 0];set hi [lindex $sorted end]
        set pad [expr {$lo==$hi?max(1.0,abs($lo)*.05):($hi-$lo)*.05}]
        set reference [list [expr {$lo-$pad}] [expr {$hi+$pad}]];set displayed $reference
        if {[dict get $settings view_factor]!=1} {
            set sourceRange [lsort -real [dict get [::GX::datasetCoordinateSnapshotValues $context $vid $reference {direction inverse}] values]]
            set range [::GX::datasetCoordinateSnapshotViewRange $context $vid $sourceRange]
            set displayed [lsort -real [dict get [::GX::datasetCoordinateSnapshotValues $context $vid [dict get $range canonical_range]] values]]
        } else {set range [dict create view_factor 1 view_pivot [dict get $settings view_pivot]]}
        lassign $displayed lo hi
        if {[catch {expr {$lo<$hi&&abs($lo)<Inf&&abs($hi)<Inf&&abs($hi-$lo)<Inf}} valid]||!$valid} {error {XYZ coordinate policy collapses or overflows the display range}}
        set width [expr {$hi-$lo}];set scale [expr {1.0/$width}];set offset [expr {-($lo/$width+.5)}]
        if {$scale==0||abs($scale)>=Inf||abs($offset)>=Inf} {error {XYZ coordinate frame is not representable}}
        lset transform [expr {$index*5}] $scale;lset transform [expr {12+$index}] $offset
        lappend columns $shown;lappend lows $lo;lappend highs $hi
        set unit [dict get $settings display_unit];set source [dict get $settings source]
        lappend labels "$vid ([expr {$unit eq {}?{undeclared}:$unit}])"
        dict set policies $vid $settings
        lappend ranges [dict merge $range [dict create variable_id $vid reference_display_range $reference display_range $displayed]]
        lappend notices "$axis×[format %.6g [dict get $settings view_factor]] @[format %.6g [dict get $settings view_pivot]] [dict get $source unit]"
    }
    set points {};foreach x [lindex $columns 0] y [lindex $columns 1] z [lindex $columns 2] {lappend points [list $x $y $z]}
    set notice "[join $notices { · }]; calibration unapplied"
    set view [dict replace [::GX::viewerSceneDefaults] background_rgb {1;1;1} background_bottom_rgb {1;1;1} background_gradient 0 lighting 0 axes_world 0 orientation_indicator_visible 1 camera_position {2;2;2} camera_target {0;0;0} camera_up {0;0;1} projection orthographic orthographic_height 2 near_clip .001 far_clip 100 clip_box {-.5;-.5;-.5;.5;.5;.5}]
    set figure [dict create axes_grid_visible 1 colorbar_visible 0 bounds_min {-.5;-.5;-.5} bounds_max {.5;.5;.5} axis_min [join $lows {;}] axis_max [join $highs {;}] x_label [lindex $labels 0] y_label [lindex $labels 1] z_label [lindex $labels 2] title "[dict get $context dataset_id] — XYZ scatter" legend $notice scalar_label {}]
    return [dict create schema gxtxt.xyz_coordinate_presentation.v1 context $context variable_ids $axes points $points local_transform [join $transform {;}] view $view scientific_figure $figure ranges $ranges coordinate_policies $policies calibration_applied 0 source_values_modified 0 caption "[dict get $figure title]\n[join $labels { · }]\n$notice"]
}


# Read-only counterpart of widgetReceipt for the existing shared 3D host.
# A construction receipt is never reported current merely because an old frame
# remains visible; the same canonical source and live host must still validate.
proc ::GX::PlotDatasetAPIv4::consultationReceipt {hostWindow} {
    variable ::GX::DatasetViewer::state
    ::GX::datasetViewerCheck $hostWindow
    if {![info exists state($hostWindow,plotV4Receipt)]} {error {No admitted public v4 scientific scene is available}}
    set receipt $state($hostWindow,plotV4Receipt)
    if {[info exists state($hostWindow,plotV4XYZSource)]} {
        set current [xyzConsultationSource $state($hostWindow,id) $state($hostWindow,xyzAxes)]
    } else {set current [consultationSource [dict get $receipt source_info plot_ref]]}
    if {[dict get $current source_key] ne [dict get $receipt source_key]} {error {The public v4 scientific scene belongs to a changed source}}
    set ready [expr {[info exists state($hostWindow,ready)] && $state($hostWindow,ready) && [info exists state($hostWindow,image)] && $state($hostWindow,image) ne {}}]
    set busy [expr {[info exists state($hostWindow,busy)] && $state($hostWindow,busy)}]
    dict set receipt status [expr {!$ready?{preparing}:$busy?{updating}:{current}}]
    dict set receipt source_current 1
    set layers {}
    dict for {id layer} [_consultationLayers $state($hostWindow,compactLayers) $state($hostWindow,temp)] {dict set layers $id [dict create kind [dict get $layer kind] format [dict get $layer format] sha256 [dict get $layer sha256]]}
    dict set receipt native_layers $layers
    return $receipt
}
