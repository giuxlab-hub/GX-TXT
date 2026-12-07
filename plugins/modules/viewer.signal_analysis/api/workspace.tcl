# SPDX-License-Identifier: GPL-3.0-or-later
# Script Bridge operation policy: workspace.script_bridge_policy.json
# Exact exclusions below are source evidence, not a runtime capability registry.
# Workspace metadata discovery must not load the optional graphical backend.
source [file join [file dirname [info script]] service.tcl]
::GX::viewerWorkspaceCodecRegister domains job_id [list ::GX::nativeWorkspaceEncode text]
::GX::viewerWorkspaceCodecRegister domains signal_published_dataset [list ::GX::nativeWorkspaceEncode text]
::GX::viewerWorkspaceCodecRegister domains signal_published_graph [list ::GX::nativeWorkspaceEncode {record {module_id text graph_id text variant_id text}}]

# Script Bridge exclusion (workspaceOpen): this native Workspace callback restores live owning-thread GUI state; transported script data carries no such view context.
proc ::GX::SignalAnalysisViewer::workspaceOpen {context} {
    variable root
    if {![llength [info commands ::GX::SignalAnalysisViewer::action]]} {source [file join $root handlers.tcl]}
    return [::GX::viewerGuiDesignWorkspaceOpen viewer.signal_analysis signal_analysis [design] runtime [handlers] $context]
}
