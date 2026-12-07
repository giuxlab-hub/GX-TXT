# SPDX-License-Identifier: GPL-3.0-only
# Synthetic public-owner stubs: no network, Session or Job operation.
namespace eval ::GX {}
proc ::GX::nativeWorkspaceShapeRegister {args} {}
proc ::GX::scientificExecutionRegister {args} {}
proc ::GX::modulePublicApiActivate {args} {}
proc ::GX::viewerBackendRegister {args} {}
proc ::GX::datasetMetadataRead {session id} {return [dict create geometry.working_unit mm]}
set ::GX::currentSession synthetic
proc ::GX::datasetPublicationV2DictDefault {d k fallback} {if {[dict exists $d $k]} {return [dict get $d $k]};return $fallback}
proc ::GX::configurationGet {key} {return [dict get $::cfg $key]}
proc ::GX::scientificExecutionNodeList {} {return $::nodes}
source [file join [file dirname [info script]] .. api host.tcl]
set cfg [dict create elec.surfacecheck.node_id local elec.surfacecheck.remote_session_id ignored elec.surfacecheck.profile {}]
set nodes [list [dict create node_id fixture-node enabled 1 profile_id saved-profile]]
set checks {}
proc assert {name condition} {if {![uplevel 1 [list expr $condition]]} {error $name};lappend ::checks $name}
proc refuse {name script} {if {![catch {uplevel 1 $script}]} {error "$name unexpectedly accepted"};lappend ::checks $name}
assert explicit_local {[::ELEC::SurfaceCheck::destination] eq {node_id local remote_session_id {} profile {}}}
dict set cfg elec.surfacecheck.profile explicit-profile
assert explicit_profile {[dict get [::ELEC::SurfaceCheck::destination] profile] eq {}}
dict set cfg elec.surfacecheck.node_id auto
refuse no_auto {::ELEC::SurfaceCheck::destination}
dict set cfg elec.surfacecheck.node_id unknown
refuse no_fallback {::ELEC::SurfaceCheck::destination}
dict set cfg elec.surfacecheck.node_id fixture-node
dict set cfg elec.surfacecheck.remote_session_id {}
refuse explicit_session_required {::ELEC::SurfaceCheck::destination}
dict set cfg elec.surfacecheck.remote_session_id fixture-session
set explicit [dict get $cfg elec.surfacecheck.profile];dict set cfg elec.surfacecheck.profile {}
assert remote_selected {[::ELEC::SurfaceCheck::destination] eq {node_id fixture-node remote_session_id fixture-session profile saved-profile}}
dict set cfg elec.surfacecheck.profile $explicit
set sha [string repeat a 64]
set ::fixture [dict create version 1 record_kind source_task dataset_id original_mesh source_unit mm source_resource [dict create sha256 $sha] expected_export_sha256 $sha canonical_sha256 $sha dataset_revision rev1 coordinate_factor 1 assumed_input_unit 0]
set ::held [dict create id owner1 generation gen1 revision 3 sha256 $sha]
proc ::GX::sessionWorkspaceGet {id} {return [dict create payload $::fixture]}
proc ::GX::datasetRevisionToken {id} {return rev1}
proc ::GX::interactiveDocumentResourceInfo {ref} {return $ref}
proc ::GX::interactiveDocumentMetadata {id} {return $::held}
proc ::GX::scientificExecutionPrepare {provider params resources opts} {set ::captured $opts;return token1}
proc ::GX::scientificExecutionDiscard {token} {set ::discarded $token}
proc ::ELEC::SurfaceCheck::runtimeReady {} {}
set ::ELEC::SurfaceCheck::document owner1
::ELEC::SurfaceCheck::prepare
assert explicit_remote_options {[dict get $captured node_id] eq {fixture-node} && [dict get $captured remote_session_id] eq {fixture-session} && [dict get $captured profile] eq {explicit-profile}}
assert source_guard_retained {[dict get $captured document_id] eq {owner1} && [dict get $captured expected_revision]==3 && [dict get $captured dataset_sources] eq {original_mesh}}
dict set cfg elec.surfacecheck.remote_session_id changed-session
refuse changed_target_discard {::ELEC::SurfaceCheck::submit}
assert discarded_token {$::discarded eq {token1} && $::ELEC::SurfaceCheck::prepared eq {}}
dict set cfg elec.surfacecheck.node_id local
::ELEC::SurfaceCheck::prepare
assert explicit_local_options {[dict get $captured node_id] eq {local} && ![dict exists $captured remote_session_id]}
puts [dict create status PASS checks $checks scope {synthetic target/source guards; no scientific operation}]
