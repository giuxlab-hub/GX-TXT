# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::SectionExtrusion {}
::GX::nativeWorkspaceShapeRegister section_extrusion_v1 {record {
 settings {map text} provenance {map text} resources {map {resource {named resource_metadata}}}
}}
proc ::GX::SectionExtrusion::encode {value} {return [::GX::nativeWorkspaceEncode {named section_extrusion_v1} $value]}
proc ::GX::SectionExtrusion::validate {value} {
 foreach key {settings provenance resources} {if {![dict exists $value $key]} {error "Extrusion Workspace needs $key"}}
 encode $value
}
proc ::GX::SectionExtrusion::openSaved {id} {
 ::GX::modulePublicApiActivate viewer.section_profile SECTION_PROFILE_VIEWER_API_v1
 variable owner
 if {[winfo exists .section_extrusion] && $owner ne $id} {save;closeWindow}
 return [open $id]
}
