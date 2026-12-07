# SPDX-License-Identifier: GPL-3.0-or-later
# Private original-owner Document preparation. No write dispatch, transported
# capability, process-local Session token or alternate scientific registry.
namespace eval ::GX::DocumentMount {
    variable pending {};variable scope {};variable serial 0
    variable ownerFiles {document_edit_v1.tcl document_source_api_v1.tcl dataset_private_metadata_api_v1.tcl parameter_service_api_v1.tcl interactive_document_api_v1.tcl interactive_document_cache_v1.tcl interactive_document_resource_api_v1.tcl dataset_metadata_api_v1.tcl dataset_file_publication_api_v1.tcl source_note_api_v1.tcl source_note_assets_v1.tcl configuration_api_v1.tcl script_source_authoring_v1.tcl markdown_navigation_v1.tcl native_workspace_api_v1.tcl session_workspace_api_v1.tcl dataset_variable_schema_api_v2.tcl dataset_variable_schema_api_v3.tcl semantic_registry_api_v1.tcl unit_registry_api_v1.tcl unit_registry_context_v1.tcl dataset_scientific_profile_api_v1.tcl module_api_v1.tcl scientific_origin_v1.tcl script_execution_api_v1.tcl script_project_v1.tcl script_callable_v1.tcl script_parameter_dataset_v1.tcl script_provided_api_v1.tcl script_registry_identity_v1.tcl script_registry_transactions_v1.tcl canonical_dataset_api_v2.tcl session_inspection_api_v1.tcl dataset_authority_v1.tcl document_mount_prepare_v1.tcl}
    variable inputNames {unitDefinitions}
    variable metrics {}
}
proc ::GX::DocumentMount::measure {phase started} {
    variable metrics
    set elapsed [expr {[clock microseconds]-$started}]
    if {![dict exists $metrics $phase]} {dict set metrics $phase {count 0 total_us 0 max_us 0}}
    dict set metrics $phase count [expr {[dict get $metrics $phase count]+1}]
    dict set metrics $phase total_us [expr {[dict get $metrics $phase total_us]+$elapsed}]
    dict set metrics $phase max_us [expr {max([dict get $metrics $phase max_us],$elapsed)}]
}
proc ::GX::DocumentMount::actor {capability} {
    foreach name {owners moduleCapabilities activeContext} {
        if {[::trace info variable ::GX::DatasetPrivate::$name] ne {}} {error {Traced process-local Document actors cannot cross a read preparation}}
    }
    return [::GX::_documentActor $capability]
}
proc ::GX::DocumentMount::owners {} {
    set started [clock microseconds]
    variable ownerFiles
    set names {};set files {}
    foreach name $ownerFiles {
        set path [file join $::GX::scriptDir core tcl $name]
        set f [open $path r];try {set text [read $f 4194305]} finally {close $f}
        if {[string bytelength $text]>4194304} {error {Document owner source exceeds its bound}}
        dict set files $name [::GX::sha256File $path]
        foreach {declaration symbol} [regexp -all -inline -line {^proc[ \t]+(::GX::[^ \t\r\n]+)} $text] {dict set names $symbol 1}
    }
    # A loaded, unrelated GUI SourceNote owner does not affect ordinary or
    # Script-backed reads. Its live GUI context is never transferred here;
    # actual CPP associations have a separate explicit qualification boundary.
    foreach symbol [info commands ::GX::scriptRegistry*] {dict set names $symbol 1}
    set definitions {}
    foreach command [lsort [dict keys $names]] {
        if {![llength [info commands $command]]} {dict set definitions $command absent;continue}
        if {[interp alias {} $command] ne {} || [info procs $command] eq {} ||
            [::trace info command $command] ne {} || [::trace info execution $command] ne {}} {error {Document owner effects cannot cross a GUI read yield}}
        set formals {}
        foreach argument [info args $command] {
            set hasDefault [info default $command $argument default]
            lappend formals [list $argument $hasDefault [expr {$hasDefault?$default:{}}]]
        }
        dict set definitions $command [list $formals [info body $command]]
    }
    set result [dict create files $files definitions $definitions]
    measure document_owner_closure $started
    return $result
}
proc ::GX::DocumentMount::sameContext {actual expected} {
    # Compare every captured value without manufacturing a second, escaped
    # multi-megabyte string for the complete nested transport dictionary.
    # Array lists remain LITERAL comparisons here, including their ordering.
    if {[dict keys $actual] ne {session session_identity document state inputs owners document_inputs document_owners} ||
        [dict keys $actual] ne [dict keys $expected]} {return 0}
    dict for {key value} $actual {
        set original [dict get $expected $key]
        if {$key in {state inputs document_inputs}} {
            if {[dict keys $value] ne [dict keys $original]} {return 0}
            dict for {name pair} $value {
                set other [dict get $original $name]
                if {[llength $pair]!=2 || [llength $other]!=2 || [lindex $pair 0] ni {absent scalar array} ||
                    [lindex $pair 0] ne [lindex $other 0] || [lindex $pair 1] ne [lindex $other 1] ||
                    ([lindex $pair 0] eq {absent} && [lindex $pair 1] ne {})} {return 0}
            }
        } elseif {$key eq {document_owners}} {
            if {[dict keys $value] ne {files definitions} || [dict keys $value] ne [dict keys $original] || [dict get $value files] ne [dict get $original files]} {return 0}
            set definitions [dict get $value definitions];set prior [dict get $original definitions]
            if {[dict keys $definitions] ne [dict keys $prior]} {return 0}
            dict for {name definition} $definitions {
                set old [dict get $prior $name]
                if {$definition eq {absent} || $old eq {absent}} {if {$definition ne $old} {return 0};continue}
                if {[llength $definition]!=2 || [llength $old]!=2} {return 0}
                foreach part $definition previous $old {if {$part ne $previous} {return 0}}
            }
        } elseif {$value ne $original} {return 0}
    }
    return 1
}
proc ::GX::DocumentMount::workerRead {arguments} {
    if {[lsort [dict keys $arguments]] ne {actor_module dataset_id mode} || [dict get $arguments mode] ni {editable read_only}} {error {Invalid fixed Document read preparation}}
    set actor [dict get $arguments actor_module];set id [dict get $arguments dataset_id]
    if {![::GX::datasetAuthorityActive $::GX::currentSession]} {error {Document preparation requires its real original outer Authority}}
    set context [::GX::_datasetPrivateModuleContext $actor]
    set capability [dict get $context capability]
    if {[::GX::_documentActor $capability] ne $actor} {error {Document worker actor issuance failed}}
    set mode [dict get $arguments mode]
    # Retain the original mount's first bounded consultation as well as its
    # complete editable read, including the original UTF-8 prefix semantics.
    set prefix [::GX::datasetDocumentRead $id 262144]
    set limit [expr {$mode eq {editable}?4194304:262144}]
    set read [::GX::documentSourceRequest $capability read [dict create dataset_id $id limit $limit]]
    if {$mode eq {editable} && ![dict get $read complete]} {error {Document exceeds the complete editable4MiB bound}}
    # Navigation's ORIGINAL no-capability Describe and containment/full SHA
    # owners also execute under this same lease; only relative data is sent.
    set navigation [::GX::markdownNavigationContext dataset $id]
    if {[lindex [dict get $navigation identity] 1] ne [dict get $read revision] ||
        [lindex [dict get $navigation identity] 2] ne [dict get $read sha256]} {error {Document changed during navigation preparation}}
    ::GX::_documentAssetsValidate [dict get $read assets]
    return [dict create schema gxtxt.document_mount_preparation.v1 dataset_id $id actor_module $actor mode $mode \
        description [dict remove $read session source complete bytes] \
        read [dict create source [dict get $read source] complete [dict get $read complete] bytes [dict get $read bytes] sha256 [dict get $read sha256]] \
        consultation $prefix navigation_relative [dict get $navigation relative]]
}
proc ::GX::DocumentMount::declaredBody {body} {
    # A braced Tcl command word substitutes only an unescaped backslash-newline
    # and following horizontal indentation. The list decoder preserves those
    # bytes; normalize exactly that original parser rule without evaluating code.
    set result {};set size [string length $body];set index 0
    while {$index<$size} {
        set char [string index $body $index]
        if {$char ne "\\"} {append result $char;incr index;continue}
        set begin $index
        while {$index<$size && [string index $body $index] eq "\\"} {incr index}
        set count [expr {$index-$begin}]
        if {$index<$size && [string index $body $index] eq "\n" && $count%2} {
            append result [string repeat "\\" [expr {$count-1}]] { }
            incr index
            while {$index<$size && [string index $body $index] in [list { } "\t"]} {incr index}
        } else {append result [string repeat "\\" $count]}
    }
    return $result
}
proc ::GX::DocumentMount::guiNoteOwnerIdentity {} {
    set owner ::GX::ViewerDevelopmentWorkspace::sourceNoteOwner
    if {![llength [info commands $owner]]} {return absent}
    set root [file dirname [::GX::moduleField viewer.development_workspace descriptor {}]]
    if {$root eq {.} || ![file isdirectory [file join $root api]]} {error {The original C++ Notes module is unavailable}}
    set files {};set definitions {}
    foreach path [lsort [glob -nocomplain -directory [file join $root api] *.tcl]] {
        set f [open $path r];try {set text [read $f 2097153]} finally {close $f}
        if {[string bytelength $text]>2097152} {error {C++ Notes owner source exceeds its bound}}
        dict set files [file tail $path] [::GX::sha256File $path]
        set block {};set collecting 0
        foreach line [split $text \n] {
            if {!$collecting && [regexp {^proc[ \t]+(::GX::ViewerDevelopmentWorkspace::[^ \t\r\n]+)} $line]} {set collecting 1}
            if {!$collecting} continue
            append block $line \n
            if {![info complete $block]} continue
            set collecting 0
            if {[llength $block]!=4 || [lindex $block 0] ne {proc}} {error {Unsupported C++ Notes owner declaration}}
            set symbol [lindex $block 1]
            if {[llength [info commands $symbol]]} {
                if {[interp alias {} $symbol] ne {} || [info procs $symbol] eq {} ||
                    [::trace info command $symbol] ne {} || [::trace info execution $symbol] ne {}} {error {Custom C++ Notes effects cannot cross preparation}}
                set names {};set expected {}
                foreach argument [lindex $block 2] {
                    set count [llength $argument]
                    if {$count ni {1 2}} {error {Unsupported C++ Notes owner signature}}
                    set name [lindex $argument 0];lappend names $name
                    set hasDefault [info default $symbol $name default]
                    if {$hasDefault!=($count==2) || ($hasDefault && $default ne [lindex $argument 1])} {error {C++ Notes owner signature changed}}
                }
                set expectedBody [declaredBody [lindex $block 3]]
                if {[info args $symbol] ne $names || [info body $symbol] ne $expectedBody} {error {C++ Notes requires its original installed owner}}
                dict set definitions $symbol [list [lindex $block 2] $expectedBody]
            }
            set block {}
        }
        if {$collecting} {error {Incomplete C++ Notes owner source}}
    }
    foreach symbol {sourceNoteOwner projectNoteSources projectNoteRequestJson maintenanceWait controls transferred} {
        if {![dict exists $definitions ::GX::ViewerDevelopmentWorkspace::$symbol]} {error {The original C++ Notes reader is incomplete}}
    }
    set variable ::GX::ViewerDevelopmentWorkspace::s
    if {[::trace info variable $variable] ne {}} {error {Traced C++ Notes owner context is unsupported}}
    if {[array exists $variable]} {
        foreach key [array names $variable] {if {[::trace info variable ${variable}($key)] ne {}} {error {Traced C++ Notes owner context is unsupported}}}
    }
    return [dict create module_root $root files $files definitions $definitions]
}
proc ::GX::DocumentMount::guiNoteFacts {} {
    # Host-only observations. These never enter a worker request or replace
    # the original maintenance owner's own project/window/generation guards.
    set result [dict create window_exists 0]
    if {![catch {winfo exists .gxViewerDevelopment} exists] && $exists} {
        dict set result window_exists 1;dict set result incarnation [winfo id .gxViewerDevelopment]
    }
    foreach key {project mode generation windowGeneration projectHash busy acqFiles} {
        if {[info exists ::GX::ViewerDevelopmentWorkspace::s($key)]} {dict set result $key [set ::GX::ViewerDevelopmentWorkspace::s($key)]}
    }
    return $result
}
proc ::GX::DocumentMount::qualifyGuiNote {key prepared} {
    variable pending
    set entry [dict get $pending $key]
    set session [dict get $entry session];set id [dict get $prepared dataset_id]
    set records [::GX::_sessionInspectionDatasetRecords $session]
    if {![dict exists $records $id]} {error {Associated note is no longer registered}}
    # SAME original Metadata decoder/filter over the current validated record.
    # No loader, duplicate Authority transaction or GUI-owner state is imported.
    set metadata [::GX::_datasetMetadataFilter [::GX::_datasetMetadataReadRecord $session $id [dict get $records $id]] 1]
    if {![dict exists $metadata _gxtxt.framework.source_note_v1]} {error {Associated note metadata changed}}
    set association [dict get $metadata _gxtxt.framework.source_note_v1]
    ::GX::_sourceNoteAssociationValidate $association
    if {[dict get $association owner] ne {cpp_viewer_project}} {error {Associated source owner changed}}
    set owner [guiNoteOwnerIdentity]
    ::GX::ScientificRead::actorEligible
    if {[::GX::datasetAuthorityActive]} {error {A GUI Notes read cannot run inside Dataset Authority}}
    # This is the ORIGINAL actual optional GUI owner. It can use its existing
    # maintenanceWait. Missing/closed/busy owners retain readable-unavailable
    # semantics through the unchanged original SourceNote result decisions.
    set source [::GX::_sourceNoteSourceFromMetadata $id $metadata]
    set local [::GX::_sourceNoteAssociationAssemble $association $source]
    if {[guiNoteOwnerIdentity] ne $owner} {error {C++ Notes implementation changed during reading}}
    set facts [guiNoteFacts]
    if {![current $key]} {error {Document context changed during associated source reading}}
    set original [dict get $prepared description association]
    if {[dict remove $local source_state diagnostic] ne [dict remove $original source_state diagnostic]} {error {Associated note identity changed}}
    return [dict create association $local source $source owner $owner facts $facts]
}
proc ::GX::DocumentMount::validateSnapshot {prepared state arguments} {
    set started [clock microseconds]
    if {[dict get $prepared schema] ne {gxtxt.document_mount_preparation.v1}} {error {Invalid prepared Document schema}}
    foreach key {dataset_id actor_module mode} {
        if {[dict get $prepared $key] ne [dict get $arguments $key]} {error {Prepared Document request identity changed}}
    }
    set session [::GX::_interactiveDocumentRequireSession]
    set description [dict get $prepared description];set id [dict get $prepared dataset_id]
    if {[dict exists $description session] || [dict exists $prepared capability]} {error {Process-local Document authority cannot be transported}}
    set revision [dict get $description revision]
    if {[llength $revision]!=5 || [lindex $revision 0] ne {dataset-revision-v1} ||
        [lindex $revision 1] ne [file normalize $session] || [lindex $revision 2] ne $id || [dict get $description dataset_id] ne $id} {error {Prepared Document lacks its literal original full Revision}}
    lassign [dict get $state datasetAuthorityReadSnapshot] kind snapshot
    if {$kind ne {scalar} || [llength $snapshot]!=2 || [lindex $snapshot 0] ne [file normalize $session] || [lindex $snapshot 1] eq {}} {error {Document handoff has no bounded final original Registry capture}}
    registryBytesCurrent $session [lindex $snapshot 1]
    set records [::GX::_sessionInspectionDatasetRecords $session]
    if {![dict exists $records $id]} {error {Prepared Document Dataset is no longer registered}}
    set raw [dict get $records $id];set qualified {}
    foreach key [lsort [dict keys $raw]] {dict set qualified $id,$key [dict get $raw $key]}
    if {$qualified ne [lindex $revision 3]} {error {Document scientific schema/record changed during preparation}}
    lassign [::GX::_datasetMetadataPath $session $id $raw] relative metadata
    set hash [expr {[file isfile $metadata]?[::GX::sha256File $metadata]:{}}]
    if {$hash ne [lindex $revision 4]} {error {Document protected metadata changed during preparation}}
    set payload [::GX::sessionInspectionDatasetPayload $id $session]
    if {[dict get $payload sha256] ne [dict get $description sha256]} {error {Document payload changed during preparation}}
    set read [dict get $prepared read]
    set bytes [encoding convertto utf-8 [dict get $read source]]
    set limit [expr {[dict get $prepared mode] eq {editable}?4194304:262144}]
    if {[dict get $read sha256] ne [dict get $description sha256] || [string length $bytes]!=[dict get $read bytes] ||
        [string length $bytes]>$limit || ![string is boolean -strict [dict get $read complete]] ||
        ([dict get $prepared mode] eq {editable} && ![dict get $read complete]) ||
        [::GX::documentUtf8Prefix $bytes [string length $bytes]] ne $bytes} {error {Prepared Document read bounds/UTF-8 changed}}
    ::GX::_documentAssetsValidate [dict get $description assets]
    if {[::GX::datasetPublicationV2DictDefault [dict get $description association] owner {}] ne {cpp_viewer_project} &&
        [::GX::sourceNoteAssociation $id] ne [dict get $description association]} {error {Document Source association changed during preparation}}
    # CPP association is descriptive GUI-owner state, not a scientific token.
    # Its real local read is qualified at the outer admission before any editor;
    # canonical protected metadata remains fenced in every call here.
    set path [::GX::_markdownContainedFile [file normalize $session] {} [dict get $prepared navigation_relative] 1]
    if {$path ne [dict get $payload path] || [::GX::_markdownNavigationReadFile $path] ne [dict get $description sha256]} {error {Prepared Document navigation source changed}}
    registryBytesCurrent $session [lindex $snapshot 1]
    measure document_snapshot_fence $started
    return $prepared
}
proc ::GX::DocumentMount::registryBytesCurrent {session expected} {
    # Fresh complete-byte transport fence over the ORIGINAL final capture;
    # the scientific Revision itself is the real original worker result.
    ::GX::_sessionInspectionRequire $session
    set journal [file join $session metadata .dataset_transactions]
    if {[glob -nocomplain -directory $journal txn-*] ne {}} {error {Document authority is changing; reopen after it settles}}
    set path [::GX::datasetRegistryPath $session]
    if {![file isfile $path] || [file type $path] ne {file} || [file size $path]>4194304} {error {Document Registry capture is unavailable or exceeds its bound}}
    set f [open $path rb];try {set actual [read $f 4194305]} finally {close $f}
    if {$actual ne $expected || [glob -nocomplain -directory $journal txn-*] ne {}} {error {Document Registry changed during preparation}}
}
proc ::GX::DocumentMount::recordIdentity {window} {
    return [dict remove [dict get $::GX::ViewerDevelopment::windows $window] busy status last_result]
}
proc ::GX::DocumentMount::current {key} {
    set started [clock microseconds]
    variable pending
    if {![dict exists $pending $key]} {return 0}
    set entry [dict get $pending $key];set window [dict get $entry window]
    if {[catch {
        if {![winfo exists $window] || [winfo id $window] ne [dict get $entry incarnation] ||
            ![dict exists $::GX::ViewerDevelopment::windows $window] ||
            [dict get $::GX::ViewerDevelopment::windows $window status] in {REJECTED FAILED SOURCE_CHANGED} ||
            [recordIdentity $window] ne [dict get $entry record] ||
            $::GX::currentSession ne [dict get $entry session] ||
            [::GX::interactiveDocumentSessionToken] ne [dict get $entry document] ||
            $::GX::variableDatasetChoice ne [dict get $entry choice] ||
            [actor [dict get $entry capability]] ne [dict get $entry actor]} {return 0}
        set record [dict get $::GX::ViewerDevelopment::windows $window]
        if {[::GX::_viewerDevelopmentSnapshot [dict get $record project]] ne [dict get $record validated_snapshot]} {return 0}
        if {[dict exists $record native_client_package_snapshot] &&
            [::GX::_viewerNativeClientPackageSnapshot [dict get $record runtime_module_root]] ne [dict get $record native_client_package_snapshot]} {return 0}
    }]} {return 0}
    measure document_current $started
    return 1
}
proc ::GX::DocumentMount::isPending {window} {
    variable pending
    dict for {key entry} $pending {if {[dict get $entry window] eq $window} {return 1}}
    return 0
}
proc ::GX::DocumentMount::admission {window response design context} {
    set started [clock microseconds]
    variable pending;variable scope;variable serial
    if {$scope ne {} && [dict get $scope entry window] eq $window} {
        set entry [dict get $scope entry]
        if {[dict get $entry response] ne $response || [dict get $entry design] ne $design || [dict get $entry context] ne $context} {error {Document admission inputs changed while preparing}}
        return 0
    }
    set id [::GX::datasetPublicationV2DictDefault $context dataset_id {}]
    if {$id eq {} || $::GX::currentSession eq {}} {return 0}
    set components {};set mode read_only
    foreach component [dict get $design components] {
        if {[dict get $component type] ne {document} || [dict get $component properties kind] ne {markdown}} continue
        set actual [::GX::datasetPublicationV2DictDefault [dict get $component properties] mode read_only]
        if {$actual ni {read_only editable}} {error {Invalid declared Markdown mode}}
        dict set components [dict get $component id] [dict create mode $actual pane [::GX::datasetPublicationV2DictDefault [dict get $component properties] pane rendered]]
        if {$actual eq {editable}} {set mode editable}
    }
    if {$components eq {}} {return 0}
    ::GX::ScientificRead::actorEligible
    if {[isPending $window]} {return 1}
    set record [dict get $::GX::ViewerDevelopment::windows $window]
    set module [dict get $record module]
    # CORE has already verified this exact module/project/package admission.
    # Its ORIGINAL issuer creates the actual GUI actor; callers supply no actor.
    set capability [dict get [::GX::_datasetPrivateModuleContext $module] capability]
    if {[actor $capability] ne $module} {error {Document admission actor differs from its compiled module}}
    set referenceStarted [clock microseconds]
    if {[dict exists $context dataset_reference]} {::GX::_datasetViewerReferenceValidate [dict get $context dataset_reference]}
    measure document_reference_guard $referenceStarted
    # This original managed service loads the already-verified compiled binary
    # and emits only READY. Prepare it while the loading owner is still live,
    # before scientific input capture, instead of combining its first startup
    # with atomic state adoption/editor construction. Control-input services
    # require the composed GUI and keep their original initialization route.
    if {[dict exists $record runtime_module_root] &&
        ![::GX::datasetPublicationV2DictDefault $record script_bridge_input 0] &&
        ![::GX::datasetPublicationV2DictDefault $record input_text_input 0]} {
        set serviceStarted [clock microseconds]
        ::GX::_viewerDevelopmentCompiledService $window
        measure original_compiled_service_preparation $serviceStarted
        set record [dict get $::GX::ViewerDevelopment::windows $window]
    }
    set key document-mount-[pid]-[incr serial]
    dict set pending $key [dict create window $window incarnation [winfo id $window] session $::GX::currentSession \
        document [::GX::interactiveDocumentSessionToken] choice $::GX::variableDatasetChoice actor $module capability $capability \
        record [recordIdentity $window] response $response design $design context $context components $components]
    bind $window <Destroy> +[list ::GX::DocumentMount::destroyed $key %W]
    measure document_admission_before_queue $started
    try {
        set token [::GX::ScientificRead::documentRequest $capability $id $mode [list ::GX::DocumentMount::current $key] [list ::GX::DocumentMount::ready $key]]
        dict set pending $key request $token
        dict set ::GX::ViewerDevelopment::windows $window status DOCUMENT_PREPARING
        $window.loading configure -text {Preparing the canonical Markdown document…}
    } on error {message options} {
        dict unset pending $key
        return -options $options $message
    }
    return 1
}
proc ::GX::DocumentMount::destroyed {key actual} {
    variable pending
    if {![dict exists $pending $key] || [dict get $pending $key window] ne $actual} return
    set entry [dict get $pending $key];dict unset pending $key
    if {[dict exists $entry admission_timer]} {after cancel [dict get $entry admission_timer]}
    if {[dict exists $entry request]} {::GX::ScientificRead::cancel [dict get $entry request]}
}
proc ::GX::DocumentMount::refuse {key entry message} {
    variable pending
    if {[dict exists $pending $key]} {dict unset pending $key}
    if {[dict exists $entry admission_timer]} {after cancel [dict get $entry admission_timer]}
    # Cancel only the warm native request actually captured by this owner.
    # Existing managed disposal retains custody until its real terminal drain.
    if {[dict exists $entry record compiled_service]} {
        catch {::GX::scriptJobRequestCancel [dict get $entry record compiled_service] closed}
    }
    set window [dict get $entry window]
    if {[catch {winfo exists $window} exists] || !$exists ||
        [catch {winfo id $window} incarnation] || $incarnation ne [dict get $entry incarnation] ||
        ![dict exists $::GX::ViewerDevelopment::windows $window lifetime] ||
        [dict get $::GX::ViewerDevelopment::windows $window lifetime] != [dict get $entry record lifetime]} return
    dict set ::GX::ViewerDevelopment::windows $window status SOURCE_CHANGED
    dict set ::GX::ViewerDevelopment::windows $window document_admission_error $message
    dict set ::GX::ViewerDevelopment::windows $window last_result [dict create ok 0 error $message]
    if {![catch {winfo exists $window.loading} loading] && $loading} {$window.loading configure -text "Document could not open: $message"}
}
proc ::GX::DocumentMount::ready {key token response} {
    set started [clock microseconds]
    variable pending
    if {![dict exists $pending $key] || [dict get $pending $key request] ne $token} return
    set entry [dict get $pending $key]
    if {[catch {
        if {![current $key]} {error {Document opening context changed; reopen the Viewer}}
        if {![dict get $response ok] || ![dict get $response state_adopted]} {error [dict get $response error]}
        # No editor exists. Failure of this LAST direct fence is an owned
        # terminal refusal too; never let it escape as an unhandled Tk error.
        set snapshot [dict create datasetAuthorityReadSnapshot [list scalar $::GX::datasetAuthorityReadSnapshot]]
        validateSnapshot [dict get $response result] $snapshot [dict create actor_module [dict get $entry actor] dataset_id [dict get $response result dataset_id] mode [dict get $response result mode]]
        dict set pending $key prepared [dict get $response result]
        dict set pending $key prepared_state $snapshot
        dict set pending $key host_context [dict get $response host_context]
        dict set pending $key admission_timer [after 0 [list ::GX::DocumentMount::admit $key]]
        measure direct_completion_without_editor $started
    } message options]} {refuse $key $entry $message}
}
proc ::GX::DocumentMount::admit {key} {
    variable pending;variable scope
    if {![dict exists $pending $key]} return
    set started [clock microseconds]
    set entry [dict get $pending $key];set window [dict get $entry window]
    if {[catch {
        if {![current $key]} {error {Document opening context changed; reopen the Viewer}}
        set prepared [dict get $entry prepared]
        set arguments [dict create actor_module [dict get $entry actor] dataset_id [dict get $prepared dataset_id] mode [dict get $prepared mode]]
        # Original current payload/Manifest/path/SHA, complete Registry bytes,
        # target record/protected metadata, Source association and native asset
        # owners all run anew AFTER the event boundary, before any allocation.
        validateSnapshot $prepared [dict get $entry prepared_state] $arguments
        set note {}
        if {[::GX::datasetPublicationV2DictDefault [dict get $prepared description association] owner {}] eq {cpp_viewer_project}} {
            set note [qualifyGuiNote $key $prepared]
            # maintenanceWait can yield: repeat all canonical fences against
            # the ORIGINAL fixed handoff point, not a reset-to-current context.
            validateSnapshot $prepared [dict get $entry prepared_state] $arguments
            if {[guiNoteOwnerIdentity] ne [dict get $note owner] || [guiNoteFacts] ne [dict get $note facts]} {error {Associated source context changed before admission}}
            dict set prepared description association [dict get $note association]
        }
        if {![current $key] || ![sameContext [::GX::ScientificRead::context [dict get $entry session] document] [dict get $entry host_context]]} {
            error {Document scientific input changed before interface admission}
        }
        measure fresh_interface_admission_guard $started
        set prior $scope
        set scope [dict create entry $entry prepared $prepared state [dict get $entry prepared_state] mounted {} local_note $note]
        dict unset pending $key
        try {
            ::GX::_viewerDevelopmentPreviewValidated $window [dict get $entry record lifetime] [dict get $entry response]
        } finally {set scope $prior;measure admitted_compose_and_initial_open $started}
    } message options]} {refuse $key $entry $message}
}
proc ::GX::DocumentMount::binding {parent options} {
    set started [clock microseconds]
    variable scope
    if {$scope eq {} || ![dict exists $scope armed]} {return {}}
    set entry [dict get $scope entry];set window [dict get $entry window]
    if {![winfo exists $window] || ![dict exists $::GX::ViewerGui::instances $window] ||
        ![dict exists $::GX::ViewerDevelopment::windows $window] ||
        [dict get $::GX::ViewerDevelopment::windows $window lifetime] ne [dict get $entry record lifetime]} {error {Prepared Document host was closed or replaced}}
    set prepared [dict get $scope prepared];set id [dict get $prepared dataset_id]
    if {[dict get $options dataset_id] ne $id || [actor [dict get $options capability]] ne [dict get $entry actor] ||
        [dict get $::GX::ViewerGui::instances $window actor_module] ne [dict get $entry actor]} {error {Prepared Document belongs to another actual actor or Dataset}}
    set component [dict get $scope armed component]
    if {[dict get $scope armed window] ne $window || $parent ne [dict get $scope armed parent] ||
        ![winfo exists [dict get $scope armed widget]]} {error {Prepared Document mount parent changed}}
    if {$component eq {} || [dict exists $scope mounted $component] ||
        [dict get $options mode] ne [dict get $entry components $component mode] ||
        [dict get $options pane] ne [dict get $entry components $component pane]} {error {Prepared Document component/mode changed}}
    validateSnapshot $prepared [dict get $scope state] [dict create actor_module [dict get $prepared actor_module] dataset_id $id mode [dict get $prepared mode]]
    # The actual LOCAL Document owner establishes its host Session; no worker
    # token is substituted and DocumentSessionScope is never assigned here.
    set description [dict get $prepared description]
    if {[::GX::datasetPublicationV2DictDefault [dict get $description association] owner {}] eq {cpp_viewer_project}} {
        if {![dict exists $scope local_note association] || [dict get $scope local_note association] ne [dict get $description association] ||
            [guiNoteOwnerIdentity] ne [dict get $scope local_note owner] || [guiNoteFacts] ne [dict get $scope local_note facts]} {error {No current original local Notes read qualified this editor}}
    }
    dict set description session [::GX::_documentEditorSessionToken]
    set read [expr {[dict get $options mode] eq {editable}?[dict get $prepared read]:[dict get $prepared consultation]}]
    dict set scope mounted $component [dict create parent $parent incarnation [winfo id $window]]
    set result [dict create baseline $description read $read navigation_relative [dict get $prepared navigation_relative]]
    measure local_document_binding $started
    return $result
}
proc ::GX::DocumentMount::arm {window component widget} {
    variable scope;variable serial
    if {$scope eq {} || [dict get $scope entry window] ne $window} {return {}}
    if {![dict exists $scope entry components $component] || ![winfo exists $widget] ||
        [dict get [::GX::viewerGuiDesignComponent $window $component] properties kind] ne {markdown}} {error {Prepared Document mount is not its declared live component}}
    set token document-mount-local-[incr serial]
    dict set scope armed [dict create token $token window $window component $component widget $widget parent $widget.document]
    return $token
}
proc ::GX::DocumentMount::disarm {token} {
    variable scope
    if {$token ne {} && $scope ne {} && [dict exists $scope armed] && [dict get $scope armed token] eq $token} {dict unset scope armed}
}
proc ::GX::DocumentMount::associatedSource {parent} {
    variable scope
    if {$scope eq {} || ![dict exists $scope local_note source] || ![dict exists $scope armed parent] || $parent ne [dict get $scope armed parent]} {return {}}
    if {[guiNoteOwnerIdentity] ne [dict get $scope local_note owner] || [guiNoteFacts] ne [dict get $scope local_note facts]} {error {Prepared associated source context changed}}
    return [dict create qualified 1 source [dict get $scope local_note source]]
}
proc ::GX::DocumentMount::navigation {handle options} {
    set started [clock microseconds]
    variable scope
    if {$scope eq {}} {return {}}
    set record [::GX::_documentEditorRecord $handle]
    set parent [dict get $record parent];set owned 0
    dict for {component mounted} [dict get $scope mounted] {if {[dict get $mounted parent] eq $parent} {set owned 1;break}}
    if {!$owned} {return {}}
    set baseline [dict get $record baseline];set prepared [dict get $scope prepared]
    if {[dict get $baseline revision] ne [dict get $prepared description revision] ||
        [dict get $record session] ne [::GX::_documentEditorSessionToken]} {error {Prepared navigation editor source/Session changed}}
    set session [::GX::_interactiveDocumentRequireSession]
    set path [::GX::_markdownContainedFile [file normalize $session] {} [dict get $prepared navigation_relative] 1]
    if {[::GX::_markdownNavigationReadFile $path] ne [dict get $baseline sha256]} {error {Canonical document SHA changed}}
    set result [dict create schema gxtxt.markdown.navigation.v1 kind dataset id [dict get $baseline dataset_id] options $options \
        root [file normalize $session] relative [dict get $prepared navigation_relative] \
        identity [list [dict get $record session] [dict get $baseline revision] [dict get $baseline sha256]]]
    measure initial_navigation_binding $started
    return $result
}
proc ::GX::DocumentMount::initialStamp {window} {
    set started [clock microseconds]
    variable scope
    if {$scope eq {} || [dict get $scope entry window] ne $window} {error {No initial Document input preparation is active}}
    if {![::GX::viewerGuiDesignGuard $window] || [dict get $::GX::ViewerDevelopment::windows $window lifetime] ne [dict get $scope entry record lifetime]} {error {Initial Document input lifetime ended}}
    set prepared [dict get $scope prepared];set id [dict get $prepared dataset_id]
    validateSnapshot $prepared [dict get $scope state] [dict create actor_module [dict get $prepared actor_module] dataset_id $id mode [dict get $prepared mode]]
    set instance [dict get $::GX::ViewerGui::instances $window]
    if {[::GX::datasetPublicationV2DictDefault $instance canvas_slots {}] ne {}} {error {Initial Document preparation does not grant canvas source authority}}
    set result [dict create session [::GX::interactiveDocumentSessionToken]];set datasets {}
    foreach component [dict get $instance design components] {
        set name [dict get $component id]
        if {[dict get $component type] eq {dataset_selector} && [info exists ::GX::ViewerGui::values($window,$name)]} {
            set selected $::GX::ViewerGui::values($window,$name)
            dict set result selectors $name $selected
            if {$selected ne {}} {
                if {$selected ne $id} {error {A different initial input requires its own original preparation}}
                dict set datasets $selected [list revision [dict get $prepared description revision]]
            }
        }
    }
    set context [dict get $::GX::ViewerDevelopment::windows $window open_context]
    if {[dict exists $context dataset_id] && [dict get $context dataset_id] ne {}} {
        if {[dict get $context dataset_id] ne $id} {error {Initial Document input target changed}}
        dict set datasets $id [list revision [dict get $prepared description revision]]
    }
    if {[dict exists $context document_id] && [dict get $context document_id] ne {}} {dict set result bound_document [::GX::interactiveDocumentMetadata [dict get $context document_id]]}
    dict set result datasets $datasets
    measure initial_compiled_input_stamp $started
    return $result
}
