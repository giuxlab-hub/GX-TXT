# SPDX-License-Identifier: GPL-3.0-or-later
# Trusted generated facade; author logic is restricted C++ in a separate worker.
::GX::workbenchExtensionRequireApi VIEWER_DEVELOPMENT_API_v1
namespace eval ::GX::Restricted_viewer_electrochemical_reaction_workflow {variable root [file dirname [file dirname [info script]]]}
proc ::GX::Restricted_viewer_electrochemical_reaction_workflow::handlers {} {return [::GX::viewerDevelopmentInstalledBindings viewer.electrochemical_reaction_workflow electrochemical_reaction_workflow [set ::GX::Restricted_viewer_electrochemical_reaction_workflow::root]]}
proc ::GX::Restricted_viewer_electrochemical_reaction_workflow::dispatch {operation scene} {return [::GX::viewerDevelopmentInstalledOpen viewer.electrochemical_reaction_workflow electrochemical_reaction_workflow [set ::GX::Restricted_viewer_electrochemical_reaction_workflow::root] [::GX::datasetPublicationV2DictDefault $scene open_context {}]]}
proc ::GX::Restricted_viewer_electrochemical_reaction_workflow::workspaceOpen {context} {return [::GX::viewerDevelopmentInstalledOpen viewer.electrochemical_reaction_workflow electrochemical_reaction_workflow [set ::GX::Restricted_viewer_electrochemical_reaction_workflow::root] $context]}
proc ::GX::Restricted_viewer_electrochemical_reaction_workflow::texOpen {document} {return [::GX::viewerDevelopmentInstalledOpen viewer.electrochemical_reaction_workflow electrochemical_reaction_workflow [set ::GX::Restricted_viewer_electrochemical_reaction_workflow::root] [dict create tex_document_id $document]]}
::GX::viewerBackendRegister viewer_electrochemical_reaction_workflow_restricted_cpp_v1 ::GX::Restricted_viewer_electrochemical_reaction_workflow::dispatch
