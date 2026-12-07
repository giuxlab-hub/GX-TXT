# GX-TXT Mathematics Explorer activation entry point
# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::MathematicsExplorer {
    variable moduleId viewer.mathematics_explorer
    variable providerId mathematics_explorer
    variable formatId gxtxt.mathematics_explorer.state
    variable formatVersion 1
}
set _gx_math_root [file normalize [file join [file dirname [info script]] ..]]
source [file join $_gx_math_root lib expression.tcl]
source [file join $_gx_math_root lib science.tcl]
source [file join $_gx_math_root lib function_declaration_v1.tcl]
source [file join $_gx_math_root ui mathematics_explorer_tk.tcl]
source [file join $_gx_math_root ui workspace_function_publish.tcl]
source [file join $_gx_math_root ui mathematics_piecewise_study.tcl]
unset _gx_math_root
::GX::viewerBackendRegister mathematics_explorer_tk ::GX::MathematicsExplorer::viewerDispatch

# Commit the selected sample outputs under the same Dataset authority that
# checks their original Function source. The caller holds the numerical receipt.
proc ::GX::MathematicsExplorer::_publishPiecewiseSamples {session producer sourceId revision carrierSha requests} {
    if {![::GX::datasetAuthorityActive $session]} {
        return [::GX::datasetAuthorityTransaction $session ::GX::MathematicsExplorer::_publishPiecewiseSamples \
            $session $producer $sourceId $revision $carrierSha $requests]
    }
    _requireSampleSource $session $sourceId $revision $carrierSha
    foreach request $requests {
        if {[dict get $request source_dataset_ids] ne [list $sourceId]} {
            error {A graph sample series has a different source Dataset.}
        }
    }
    return [::GX::datasetPublicationV2PublishBatch $session $producer $requests]
}

proc ::GX::MathematicsExplorer::_requireSampleSource {session sourceId revision carrierSha} {
    set captured [::GX::FunctionObject::_captureRead $session $sourceId]
    if {[dict get $captured revision] ne $revision ||
        [::GX::NativeDocument::snapshotCache digest [dict get $captured bytes]] ne $carrierSha} {
        return -code error -errorcode {GXTXT MATHEMATICS SOURCE_CHANGED} \
            {The selected Function changed before sample publication. Reload it and review the graph again.}
    }
}

# Recheck the original source and both evaluated operands under the batch write lock.
proc ::GX::MathematicsExplorer::_publishPhysicalFunctionSamples {session producer source carrierSha entries carriers requests} {
    if {![::GX::datasetAuthorityActive $session]} {
        return [::GX::datasetAuthorityTransaction $session ::GX::MathematicsExplorer::_publishPhysicalFunctionSamples \
            $session $producer $source $carrierSha $entries $carriers $requests]
    }
    if {[dict get $source session] ne $session || [dict get $source purpose] ne {read}} {
        error {The sampled physical Function belongs to another Session or operation.}
    }
    ::GX::FunctionObject::_checkSourceState $source
    if {[llength $entries] || [llength $carriers]} {
        ::GX::FunctionObject::_checkAlgebraOperands $session $entries $carriers
    }
    return [_publishPiecewiseSamples $session $producer [dict get $source dataset_id] \
        [dict get $source target revision] $carrierSha $requests]
}

# Only the held Function client supplies these managed binary blocks. The
# canonical writer stages their bytes in the Job, before taking the commit lock.
proc ::GX::MathematicsExplorer::_publishFunctionSurfaceGrid {session producer sourceId revision carrierSha outputId provenance units nx ny blocks} {
    if {![string is integer -strict $nx] || ![string is integer -strict $ny] ||
        $nx < 2 || $ny < 2 || $nx*$ny > 65536 || [llength $units] != 3 ||
        [lsort [dict keys $blocks]] ne {x y z}} {
        error {Choose a finite rectangular grid within the Numeric surface allowance.}
    }
    set definition [dict create dataset_id $outputId contract table.generic storage hdf5 \
        capabilities_required {complete_variable multidimensional} \
        source_dataset_ids [list $sourceId] provenance $provenance replace_owned 0]
    set plan [::GX::datasetPublicationV2Prepare $session $producer $definition]
    set writer [::GX::datasetPublicationV2OpenWriter $plan]
    try {
        if {![dict get [::GX::datasetPublicationV2WriterCapabilities $writer] managed_binary_write]} {
            error {The selected storage provider cannot write managed surface arrays.}
        }
        ::GX::datasetPublicationV2DeclareDimension $writer ix $nx
        ::GX::datasetPublicationV2DeclareDimension $writer iy $ny
        foreach key {x y z} dims {ix iy {iy;ix}} unit $units shape [list [list $nx] [list $ny] [list $ny $nx]] {
            set spec [dict create dimension_ids $dims dtype float64 unit $unit]
            if {$key eq {z}} {
                dict set spec coordinate_role data
                dict set spec coordinate_variable_ids {y;x}
            } else {
                dict set spec coordinate_role coordinate
                dict set spec axis_kind explicit
            }
            ::GX::datasetPublicationV2DeclareVariable $writer $key $spec
            ::GX::datasetPublicationV2WriteVariable $writer $key [dict get $blocks $key] $shape
        }
        set result [::GX::datasetAuthorityTransaction $session ::GX::MathematicsExplorer::_commitFunctionSurfaceGrid \
            $session $sourceId $revision $carrierSha $writer]
        set writer {}
        return $result
    } finally {
        if {$writer ne {}} {::GX::datasetPublicationV2Abort $writer}
    }
}

proc ::GX::MathematicsExplorer::_commitFunctionSurfaceGrid {session sourceId revision carrierSha writer} {
    _requireSampleSource $session $sourceId $revision $carrierSha
    return [::GX::datasetPublicationV2Finalize $writer]
}
