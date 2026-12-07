# SPDX-License-Identifier: GPL-3.0-or-later
# Script Bridge operation policy: workspace.script_bridge_policy.json
# Exact exclusions below are source evidence, not a runtime capability registry.
# Workspace metadata discovery must not load the optional graphical backend.
source [file join [file dirname [info script]] service.tcl]
# These two identities locate the authoritative targeted Analysis receipt in the Session.
::GX::viewerWorkspaceCodecRegister domains module_id [list ::GX::nativeWorkspaceEncode text]
::GX::viewerWorkspaceCodecRegister domains run_id [list ::GX::nativeWorkspaceEncode text]
# Script Bridge exclusion (workspaceOpen): this native Workspace callback restores live owning-thread GUI state; transported script data carries no such view context.
proc ::GX::StatisticalAnalysisViewer::workspaceOpen {context} {
    variable root
    if {![llength [info commands ::GX::StatisticalAnalysisViewer::action]]} {source [file join $root handlers.tcl]}
    return [::GX::viewerGuiDesignWorkspaceOpen viewer.statistical_analysis statistical_analysis [design] runtime [handlers] $context]
}
