# SPDX-License-Identifier: GPL-3.0-only
# User-owned settings apply to the installation on which they are saved.
::GX::configurationRegister runtime.elec_openfoam_surfacecheck [dict create group Modules label {OpenFOAM surfaceCheck executable (explicit)} type file default /opt/OpenFOAM/OpenFOAM-14/platforms/linux64GccDPInt32Opt/bin/surfaceCheck scope user module_id elec.openfoam_surfacecheck module_key surfacecheck_executable module_type file scopes user application next_invocation]

::GX::configurationRegister elec.surfacecheck.node_id [dict create group Modules label {OpenFOAM explicit compute node ID (or local)} type string default local scope user module_id elec.openfoam_surfacecheck module_key node_id module_type string scopes user application next_invocation]
::GX::configurationRegister elec.surfacecheck.remote_session_id [dict create group Modules label {OpenFOAM granted remote Session ID} type string default {} scope user module_id elec.openfoam_surfacecheck module_key remote_session_id module_type string scopes user application next_invocation]
::GX::configurationRegister elec.surfacecheck.profile [dict create group Modules label {OpenFOAM compute profile (blank uses node selection)} type string default {} scope user module_id elec.openfoam_surfacecheck module_key compute_profile module_type string scopes user application next_invocation]
