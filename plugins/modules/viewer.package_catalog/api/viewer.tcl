# SPDX-License-Identifier: GPL-3.0-or-later
# Trusted generated facade; author logic is restricted C++ in a separate worker.
::GX::workbenchExtensionRequireApi VIEWER_DEVELOPMENT_API_v1
namespace eval ::GX::Restricted_viewer_package_catalog {variable root [file dirname [file dirname [info script]]]}
proc ::GX::Restricted_viewer_package_catalog::handlers {} {return [::GX::viewerDevelopmentInstalledBindings viewer.package_catalog package_catalog [set ::GX::Restricted_viewer_package_catalog::root]]}
proc ::GX::Restricted_viewer_package_catalog::dispatch {operation scene} {return [::GX::viewerDevelopmentInstalledOpen viewer.package_catalog package_catalog [set ::GX::Restricted_viewer_package_catalog::root] [::GX::datasetPublicationV2DictDefault $scene open_context {}]]}
proc ::GX::Restricted_viewer_package_catalog::workspaceOpen {context} {return [::GX::viewerDevelopmentInstalledOpen viewer.package_catalog package_catalog [set ::GX::Restricted_viewer_package_catalog::root] $context]}
proc ::GX::Restricted_viewer_package_catalog::texOpen {document} {return [::GX::viewerDevelopmentInstalledOpen viewer.package_catalog package_catalog [set ::GX::Restricted_viewer_package_catalog::root] [dict create tex_document_id $document]]}
::GX::viewerBackendRegister viewer_package_catalog_restricted_cpp_v1 ::GX::Restricted_viewer_package_catalog::dispatch
