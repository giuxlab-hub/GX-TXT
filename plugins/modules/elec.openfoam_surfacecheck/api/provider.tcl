# SPDX-License-Identifier: GPL-3.0-only
# Both the Viewer and the Compute Node activate this provider independently.
::GX::configurationModuleDiscover elec.openfoam_surfacecheck
::GX::scientificExecutionRegister elec.openfoam.surfacecheck [dict create \
    module_id elec.openfoam_surfacecheck version 0.1.8 \
    worker plugins/modules/elec.openfoam_surfacecheck/runtime/provider.py \
    tools {elec_openfoam_surfacecheck} \
    runtime_files {plugins/modules/elec.openfoam_surfacecheck/runtime/tool_pins.json \
        plugins/modules/elec.openfoam_surfacecheck/module.ini \
        plugins/modules/elec.openfoam_surfacecheck/api/provider.tcl \
        plugins/modules/elec.openfoam_surfacecheck/api/settings.tcl} \
    parameters [dict create expected_stl_sha256 {type string required 1} \
        source_unit {type choice values {m mm} required 1} \
        unit_basis {type choice values {metadata explicit_declaration} default metadata} \
        unit_declaration {type string default {}}]]
