# SPDX-License-Identifier: GPL-3.0-only
::GX::scientificExecutionRegister analysis.octave_fft_provider.fft [dict create \
    module_id analysis.octave_fft_provider version 1.0.0 \
    worker plugins/modules/analysis.octave_fft_provider/runtime/fft_provider.py \
    tools {octave} parameters {} \
    runtime_files {plugins/modules/analysis.octave_fft_provider/module.ini plugins/modules/analysis.octave_fft_provider/api/register.tcl}]
