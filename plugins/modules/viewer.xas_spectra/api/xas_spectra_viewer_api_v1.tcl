# SPDX-License-Identifier: GPL-3.0-or-later
# Script Bridge operation policy: xas_spectra_viewer_api_v1.script_bridge_policy.json
# Exact operation policies below are source evidence; runtime admission remains with the shared registry.
# XAS Viewer backend. Live graphs and detached scientific snapshots use PLOT_DATASET_API_v3.
namespace eval ::GX::XASViewer {
    variable window .xas_spectra_viewer
    variable selected ""
    variable statusText ""
    variable refreshJob ""
}

proc ::GX::XASViewer::_declaredSpectrum {metadata provenance} {
    if {[catch {dict size $provenance}]} {set provenance {}}
    set fields {}
    foreach {values prefix} [list $metadata spectrum. $metadata {} $provenance {}] {
        foreach key {spectrum_kind x_quantity x_unit y_quantity y_representation y_unit spectral_x_variable_id spectral_y_variable_id} {
            set value [string trim [::GX::datasetPublicationV2DictDefault $values $prefix$key {}]]
            if {$value eq {}} continue
            if {[dict exists $fields $key] && [dict get $fields $key] ne $value} {
                error "Conflicting declared spectrum field '$key'."
            }
            dict set fields $key $value
        }
    }
    return $fields
}

proc ::GX::XASViewer::_quantityLabel {quantity} {
    if {[regexp {^[a-z][a-z0-9_]*$} $quantity]} {
        return [string totitle [string map {_ { }} $quantity]]
    }
    return $quantity
}

proc ::GX::XASViewer::_quantityKey {quantity} {
    return [regsub -all {\s+} [string tolower [string trim [string map {_ { }} $quantity]]] { }]
}

proc ::GX::XASViewer::_ordinateMeaning {name} {
    switch -- [_quantityKey $name] {
        {absorption coefficient} -
        {linear absorption coefficient} {return {linear-absorption m^-1}}
        {attenuation coefficient} -
        {linear attenuation coefficient} {return {linear-attenuation m^-1}}
        {mass absorption coefficient} {return {mass-absorption m^2/kg}}
        {mass attenuation coefficient} {return {mass-attenuation m^2/kg}}
        absorbance -
        {optical density} {return {absorbance 1}}
        {absorption index} {return {absorption-index 1}}
        transmittance -
        {transmission ratio} {return {transmittance 1}}
        normalized -
        {normalized absorption} -
        {normalized absorbance} -
        {normalized absorption coefficient} {return {normalized 1}}
        flattened -
        {flattened absorption} {return {flattened 1}}
        ratio -
        {detector ratio} -
        {fluorescence ratio} {return {ratio 1}}
        {detector voltage} -
        voltage {return {voltage V}}
        {detector current} -
        current {return {current A}}
    }
    return {}
}

proc ::GX::XASViewer::_validateOrdinate {quantity representation unit} {
    lassign [_ordinateMeaning $quantity] quantityKind quantityUnit
    lassign [_ordinateMeaning $representation] representationKind representationUnit
    # The quantity may describe the unprocessed measurement. A declared
    # normalization or flattening can replace its units with a pure ratio.
    if {$representationKind in {normalized flattened} && $quantityKind ni {normalized flattened}} {
        set quantityKind {}
        set quantityUnit {}
    }
    if {$quantityKind ne {} && $representationKind ne {} && $quantityKind ne $representationKind} {
        error "The declared XAS ordinate quantity and representation disagree."
    }
    foreach {name meaning expected} [list $quantity $quantityKind $quantityUnit $representation $representationKind $representationUnit] {
        # Scientific Spectrum imports can already declare transmittance in
        # percent. That stored unit is contextual and needs no conversion.
        if {$expected eq {} || ($meaning eq {transmittance} && $unit eq {%})} continue
        if {$unit eq {} || ![::GX::unitTclCompatible $unit $expected]} {
            error "XAS ordinate '$name' requires a unit compatible with '$expected', not '$unit'."
        }
    }
}

proc ::GX::XASViewer::_source {session datasetId} {
    set record [::GX::sessionInspectionDataset $datasetId $session]
    set contract [::GX::datasetPublicationV2DictDefault $record contract {}]
    if {$contract eq {}} {set contract [::GX::datasetPublicationV2DictDefault $record kind {}]}
    if {$contract ni {spectrum.scientific spectrum.family}} {error "A scientific spectrum or spectral family is required."}
    set rows [::GX::datasetPublicationV2DictDefault $record row_count {}]
    if {![string is wideinteger -strict $rows] || $rows < 2} {error "A spectrum must contain at least two samples."}
    if {[::GX::datasetPublicationV2DictDefault $record storage_provider {}] ne {remote}} {
        ::GX::sessionInspectionDatasetLocation $datasetId $session
    }
    set metadata [::GX::datasetMetadataRead $session $datasetId]
    set declared [_declaredSpectrum $metadata [::GX::datasetPublicationV2DictDefault $record provenance {}]]
    set kind [string tolower [::GX::datasetPublicationV2DictDefault $declared spectrum_kind {}]]
    if {$kind ne {} && $kind ne {xas}} {error "Declared spectrum kind '$kind' is incompatible with XAS."}
    set xId [::GX::datasetPublicationV2DictDefault $declared spectral_x_variable_id spectral_x]
    set yId [::GX::datasetPublicationV2DictDefault $declared spectral_y_variable_id spectral_y]
    set x [::GX::datasetVariableV3ById $datasetId $xId]
    set y [::GX::datasetVariableV3ById $datasetId $yId]
    if {$xId eq $yId || ![dict get $x enabled] || ![dict get $y enabled] ||
        [dict get $x rank] != 1 || [dict get $y rank] != 1 ||
        [dict get $x dtype] in {bool string} || [dict get $y dtype] in {bool string} ||
        [dict get $x value_kind] ne {number} || [dict get $y value_kind] ne {number} ||
        [dict get $x semantic_role] ne {independent} || [dict get $y semantic_role] ni {measured derived} ||
        [dict get $x coordinate_role] ne {coordinate} ||
        [::GX::datasetSchemaV3SplitIds [dict get $x dimension_ids]] ne [::GX::datasetSchemaV3SplitIds [dict get $y dimension_ids]] ||
        $xId ni [::GX::datasetSchemaV3SplitIds [dict get $y coordinate_variable_ids]]} {
        error "A measured spectrum with a bound, independent energy coordinate is required."
    }
    set xu [dict get $x unit]
    set yu [dict get $y unit]
    # The XAS acquisition owner accepts eV and keV as stored units. Preserve
    # either without asking the general converter to rescale the coordinates.
    if {$xu ni {eV keV} && ![::GX::unitTclCompatible $xu J]} {error "The spectral coordinate must have an energy unit."}
    foreach {key actual} [list x_unit $xu y_unit $yu] {
        if {[dict exists $declared $key] && [dict get $declared $key] ne $actual} {
            error "Declared spectrum unit '$key' differs from the canonical Variable."
        }
    }
    if {$contract eq {spectrum.family}} {
        set parameter [::GX::datasetVariableV3ById $datasetId parameter_value]
        if {![dict get $parameter enabled] || [dict get $parameter rank] != 1 ||
            [dict get $parameter dtype] in {bool string} || [dict get $parameter value_kind] ne {number} ||
            [dict get $parameter semantic_role] ne {parameter} ||
            [::GX::datasetSchemaV3SplitIds [dict get $parameter dimension_ids]] ne [::GX::datasetSchemaV3SplitIds [dict get $x dimension_ids]]} {
            error "The XAS family requires a bound numeric family parameter."
        }
    }

    set xlabel Energy
    set producer [::GX::datasetPublicationV2DictDefault $record producer_module {}]
    if {$producer eq {}} {set producer [::GX::datasetPublicationV2DictDefault $record source_module {}]}
    set xQuantity [::GX::datasetPublicationV2DictDefault $declared x_quantity {}]
    if {$xQuantity ne {} && [_quantityKey $xQuantity] ni {energy {photon energy}}} {
        error "The declared X-ray coordinate must be energy."
    }
    if {$producer in {acq.xas analysis.xas.normalize} && $yu ni {1 dimensionless}} {
        error "The original XAS publisher requires a dimensionless signal."
    }
    switch -- $producer {
        acq.xas {
            if {[dict exists $metadata xas.energy_unit] && [dict get $metadata xas.energy_unit] ne $xu} {
                error "The recorded XAS energy unit differs from the canonical Variable."
            }
            switch -- [::GX::datasetPublicationV2DictDefault $metadata xas.input_mode {}] {
                processed_single - processed_family - raw_transmission {set ylabel "mu(E)"}
                raw_fluorescence {set ylabel "Fluorescence ratio"}
                raw_ratio {set ylabel "Detector ratio"}
                default {set ylabel "XAS signal"}
            }
        }
        analysis.xas.normalize {
            # The canonical publication names the computed representation.
            set ylabel [dict get $y canonical]
            if {$ylabel ni {{XAS normalized} {XAS flattened}}} {set ylabel "XAS normalization output"}
        }
        default {
            if {$kind ne {xas}} {error "The Dataset does not declare XAS spectroscopy."}
            set xQuantity [::GX::datasetPublicationV2DictDefault $declared x_quantity [dict get $x canonical]]
            set yQuantity [::GX::datasetPublicationV2DictDefault $declared y_quantity [dict get $y canonical]]
            set representation [::GX::datasetPublicationV2DictDefault $declared y_representation {}]
            if {[_quantityKey $xQuantity] ni {energy {photon energy}} ||
                $yQuantity in [list "" $xId $yId] || $representation eq {} ||
                [_quantityKey $yQuantity] in {energy {photon energy}}} {
                error "XAS requires declared energy, ordinate quantity and ordinate representation."
            }
            set xName [dict get $x canonical]
            set yName [dict get $y canonical]
            if {($xName ne $xId && [_quantityKey $xName] ni {energy {photon energy}}) ||
                ($yName ne $yId && [_quantityKey $yName] ne [_quantityKey $yQuantity])} {
                error "Declared XAS quantities differ from the canonical Variable names."
            }
            _validateOrdinate $yQuantity $representation $yu
            set xlabel [_quantityLabel $xQuantity]
            set ylabel [_quantityLabel $yQuantity]
            if {[_quantityKey $yQuantity] ne [_quantityKey $representation]} {
                append ylabel " ([_quantityLabel $representation])"
            }
        }
    }
    return [dict create contract $contract x_id $xId y_id $yId x_unit $xu y_unit $yu \
        x_label $xlabel y_label $ylabel registry_identity $record]
}

proc ::GX::XASViewer::_compatible {session datasetId} {
    return [expr {![catch {_source $session $datasetId}]}]
}

proc ::GX::XASViewer::_activatePlotDataset {} {
    ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v3
    foreach capability {
        plotspec graph_series series_family_grouping axes_config multi_panel
        series_editor_extension graph_config_extension axis_config_extension
        render rerender artifacts vector_export standalone_v2_editor
    } {
        ::GX::PlotDatasetAPIv3::requireCapability $capability
    }
    set info [::GX::PlotDatasetAPIv3::apiInfo]
    foreach capability {detached_scientific_capture detached_scientific_render source_row_point_index} {
        if {[lsearch -exact [dict get $info capabilities] $capability] < 0} {
            error "viewer.xas_spectra: PLOT_DATASET_API_v3 capability missing: $capability"
        }
    }
}

proc ::GX::XASViewer::_datasets {} {
    if {[catch {
        set session [::GX::sessionInspectionCurrentSession]
        set available [::GX::sessionInspectionDatasetIds $session]
    }]} {return {}}
    set ids {}
    foreach id $available {
        if {[_compatible $session $id]} {lappend ids $id}
    }
    return $ids
}

proc ::GX::XASViewer::_refresh {} {
    variable window; variable selected; variable statusText
    if {![winfo exists $window]} {return}
    set ids [_datasets]
    $window.source configure -values $ids
    if {$selected ni $ids} {set selected [lindex $ids 0]}
    if {$selected eq ""} {
        $window.source configure -state disabled
        $window.plot configure -state disabled
        set statusText "No XAS spectra are available in the current Session."
    } else {
        $window.source configure -state readonly
        $window.plot configure -state normal
        set statusText "Ready to open $selected in the persistent graph editor."
    }
}

proc ::GX::XASViewer::_openSelected {} {
    variable selected; variable window
    if {$selected eq ""} {return}
    if {[catch {openDataset $selected} problem]} {
        tk_messageBox -parent $window -icon error -title "XAS graph" -message $problem
        _refresh
    }
}

proc ::GX::XASViewer::_sessionChanged {args} {
    variable window; variable selected; variable statusText; variable refreshJob
    if {![winfo exists $window]} {return}
    set selected ""
    $window.source configure -values {} -state disabled
    $window.plot configure -state disabled
    set statusText "Checking the current Session for XAS spectra…"
    if {$refreshJob ne ""} {after cancel $refreshJob}
    set refreshJob [after idle ::GX::XASViewer::_refreshAfterSessionChange]
}

proc ::GX::XASViewer::_refreshAfterSessionChange {} {
    variable refreshJob
    set refreshJob ""
    _refresh
}

proc ::GX::XASViewer::_closed {widget} {
    variable window; variable refreshJob
    if {$widget ne $window} {return}
    trace remove variable ::GX::currentSession {write unset} ::GX::XASViewer::_sessionChanged
    if {$refreshJob ne ""} {after cancel $refreshJob; set refreshJob ""}
}

proc ::GX::XASViewer::_open {} {
    variable window; variable selected
    package require Tk
    if {[winfo exists $window]} {
        _refresh
        raise $window
        return $window
    }
    set selected ""
    toplevel $window
    wm title $window "XAS Spectra Viewer"
    wm geometry $window 680x260+60+60
    ttk::label $window.title -text "XAS Spectra Viewer" -font TkHeadingFont
    ttk::label $window.sourceLabel -text "XAS source Dataset"
    ttk::combobox $window.source -textvariable ::GX::XASViewer::selected -width 56 -state readonly
    ttk::button $window.plot -text "Open persistent XAS graph" -command ::GX::XASViewer::_openSelected
    ttk::label $window.status -textvariable ::GX::XASViewer::statusText -anchor w -wraplength 620
    grid $window.title -row 0 -column 0 -columnspan 2 -sticky w -padx 12 -pady 12
    grid $window.sourceLabel -row 1 -column 0 -sticky w -padx 12 -pady 8
    grid $window.source -row 1 -column 1 -sticky ew -padx 12 -pady 8
    grid $window.plot -row 2 -column 0 -columnspan 2 -sticky w -padx 12 -pady 12
    grid $window.status -row 3 -column 0 -columnspan 2 -sticky ew -padx 12 -pady 12
    grid columnconfigure $window 1 -weight 1
    bind $window.source <<ComboboxSelected>> ::GX::XASViewer::_refresh
    bind $window <Destroy> [list ::GX::XASViewer::_closed %W]
    trace add variable ::GX::currentSession {write unset} ::GX::XASViewer::_sessionChanged
    _refresh
    return $window
}

proc ::GX::XASViewer::_spec {datasetId source} {
    set contract [dict get $source contract]
    set xu [dict get $source x_unit]
    set yu [dict get $source y_unit]
    set xlabel [dict get $source x_label]
    if {$xu ne ""} {append xlabel " \[$xu\]"}
    set ylabel [dict get $source y_label]
    if {$yu ne ""} {append ylabel " \[$yu\]"}
    set axes [dict create \
        x [dict create label $xlabel display_unit $xu scale linear] \
        y_left [dict create label $ylabel display_unit $yu scale linear]]
    set series [dict create \
        id xas_spectrum \
        dataset_id $datasetId \
        x_variable_id [dict get $source x_id] \
        y_variable_id [dict get $source y_id] \
        axis left \
        kind line \
        label "XAS spectrum" \
        style [dict create line_width 1.2]]
    if {$contract eq "spectrum.family"} {
        dict set series family_variable_id parameter_value
        dict set series family_label_prefix "Spectrum"
        dict set series label "XAS spectral family"
    }
    set panel [dict create \
        id main \
        title "XAS spectra" \
        axes $axes \
        series [list $series] \
        annotations {}]
    # Presentation not specified here inherits the standard plot.dataset graph
    # configuration. The standard editor therefore owns legend, layout, ranges,
    # scaling, units, styles, annotations, panels and export configuration.
    return [dict create \
        schema PLOT_DATASET_PLOTSPEC_v2 \
        graph_type cartesian_2d \
        graph_id plot.dataset.xy \
        title "XAS spectra: $datasetId" \
        defaults [dict create style [dict create]] \
        panels [list $panel] \
        output [dict create]]
}

proc ::GX::XASViewer::createPlot {datasetId} {
    if {[catch {
        set session [::GX::sessionInspectionCurrentSession]
        set source [_source $session $datasetId]
    } problem]} {
        error "viewer.xas_spectra: Dataset '$datasetId' cannot be used for an XAS graph. $problem"
    }
    _activatePlotDataset
    if {[::GX::sessionInspectionCurrentSession] ne $session || [_source $session $datasetId] ne $source} {
        error "viewer.xas_spectra: The XAS source changed before graph creation."
    }
    ::GX::sessionInspectionDatasetPayload $datasetId $session
    set spec [_spec $datasetId $source]
    return [::GX::PlotDatasetAPIv3::createPlotFromSpec $spec variant ""]
}

proc ::GX::XASViewer::openDataset {datasetId} {
    set ref [createPlot $datasetId]
    ::GX::PlotDatasetAPIv3::render $ref
    return [::GX::PlotDatasetAPIv3::openEditor $ref]
}

proc ::GX::XASViewer::captureDetachedSnapshot {artifact destinationDir} {
    _activatePlotDataset
    return [::GX::PlotDatasetAPIv3::captureForArtifact $artifact $destinationDir]
}

proc ::GX::XASViewer::writePointIndex {artifact destination} {
    _activatePlotDataset
    return [::GX::PlotDatasetAPIv3::writePointIndex $artifact $destination]
}

proc ::GX::XASViewer::renderDetachedSnapshot {cloneDir graphId} {
    _activatePlotDataset
    return [::GX::PlotDatasetAPIv3::renderSnapshot $cloneDir $graphId]
}

proc ::GX::XASViewer::viewerDispatch {action scene} {
    if {$action ni {open rerender}} {
        error "XAS viewer action must be open or rerender."
    }
    if {[dict exists $scene open_context]} {
        set context [dict get $scene open_context]
        foreach key {dataset_id source_dataset_id} {
            set datasetId [string trim [::GX::datasetPublicationV2DictDefault $context $key {}]]
            if {$datasetId ne ""} {
                return [openDataset $datasetId]
            }
        }
    }
    return [_open]
}

::GX::viewerBackendRegister xas_plot_dataset ::GX::XASViewer::viewerDispatch
