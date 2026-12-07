# SPDX-License-Identifier: GPL-3.0-or-later
# Fixed complete-function content owner. All commands below are CORE-private;
# public callers receive no preparation token, actor, writer or filesystem path.
namespace eval ::GX::FunctionObject {
    variable pending {};variable scope {};variable serial 0
    variable provider mathematical.function.binary.v1
    variable storage {contract mathematical.function extension .gxmf format gxtxt.mathematical.function.v1 media_type application/vnd.gxtxt.mathematical-function}
}
proc ::GX::FunctionObject::_fail {kind message} {
    return -code error -errorcode [list GXTXT MathematicalFunction $kind] $message
}
proc ::GX::FunctionObject::_owners {} {
    # Original DocumentMount/ScientificRead loaded-definition method, using
    # original nonblocking source capture rather than an unchecked file open.
    set names {};set files {}
    foreach relative {
        core/tcl/unit_registry_api_v1.tcl core/tcl/unit_registry_context_v1.tcl
        core/tcl/scientific_plot_framework_api_v1.tcl core/tcl/native_workspace_api_v1.tcl
        core/tcl/mathematical_function_object_v1.tcl core/tcl/dataset_binary_object_v1.tcl
        core/tcl/dataset_publication_api_v2.tcl core/tcl/canonical_dataset_api_v2.tcl
        core/tcl/dataset_private_metadata_api_v1.tcl core/tcl/dataset_group_api_v1.tcl
        core/tcl/session_inspection_api_v1.tcl app/legacy_session_runtime.tcl
        core/tcl/mathematical_worker_v1.tcl core/tcl/document_source_api_v1.tcl
        core/tcl/dataset_authority_v1.tcl core/tcl/dataset_namespace_api_v1.tcl
        core/tcl/module_api_v1.tcl core/tcl/interactive_document_api_v1.tcl
        core/tcl/dataset_catalog_v1.tcl core/tcl/dataset_variable_schema_api_v2.tcl
        core/tcl/dataset_variable_schema_api_v3.tcl core/tcl/dataset_metadata_api_v1.tcl
        core/tcl/configuration_api_v1.tcl app/configuration_manifest.tcl
        core/tcl/mathematical_function_gui_v1.tcl core/tcl/viewer_provider_api_v1.tcl
        core/tcl/contract_visualizer_api_v1.tcl core/tcl/dataset_viewer_api_v1.tcl
        core/tcl/script_job_api_v1.tcl core/tcl/dataset_scientific_read_gui_v1.tcl
        core/tcl/resource_management_api_v1.tcl core/tcl/dataset_scientific_read_cleanup_v1.tcl
        core/tcl/mathematical_function_viewer_v1.tcl
        core/tcl/mathematical_canvas_v1.tcl
        core/tcl/session_workspace_gui_host.tcl
        core/tcl/viewer_provider_catalog.tcl core/tcl/native2d_host_v1.tcl
    } {
        set captured [::GX::MathematicalWorker::_providerCapture [file join $::GX::scriptDir $relative] 4194304]
        dict set files $relative [dict remove $captured bytes]
        foreach {declaration symbol} [regexp -all -inline -line {^proc[ \t]+(::GX::[^ \t\r\n]+)} [encoding convertfrom utf-8 [dict get $captured bytes]]] {
            dict set names $symbol 1
        }
    }
    foreach symbol [concat [info commands ::GX::unit*] [info commands ::GX::_unit*]] {dict set names $symbol 1}
    foreach pattern {::GX::loadDatasetRegistry*_before* ::GX::saveDatasetRegistry*_before* ::GX::datasetPublicationV2Finalize*_before* ::GX::_datasetMetadataWriteAll*_before_catalog} {
        foreach symbol [info commands $pattern] {dict set names $symbol 1}
    }
    set definitions {}
    foreach command [lsort [dict keys $names]] {
        if {[info commands $command] eq {}} {dict set definitions $command absent;continue}
        if {[interp alias {} $command] ne {} || [info procs $command] eq {} ||
            [::trace info command $command] ne {} || [::trace info execution $command] ne {}} {
            _fail OwnerChanged {Function admission requires its original untraced Tcl owners}
        }
        set formals {}
        foreach argument [info args $command] {
            set hasDefault [info default $command $argument default]
            lappend formals [list $argument $hasDefault [expr {$hasDefault?$default:{}}]]
        }
        dict set definitions $command [list $formals [info body $command]]
    }
    set native {}
    foreach {relative package commands} {
        core/workspace/libgxtxt_workspace.so Gxtxt_workspace {::GX::workspaceNative}
        core/nativegui/document/libgxtxt_document.so Gxtxtdocument {::GX::NativeDocument::sourceCapture ::GX::NativeDocument::snapshotCache ::GX::NativeDocument::boundedSourceCapture ::GX::NativeDocument::writeReservedSource}
    } {
        set path [file join $::GX::scriptDir $relative]
        if {[list $path $package] ni [info loaded]} {_fail NativeOwner {The original function native library is not loaded}}
        foreach command $commands {
            if {[info commands $command] eq {} || [info procs $command] ne {} ||
                [interp alias {} $command] ne {} || [::trace info command $command] ne {} ||
                [::trace info execution $command] ne {}} {_fail NativeOwner {The original function native command changed}}
        }
        # The held Host context hashes these native files from the installed
        # backend closure. Native sourceCapture is a text source owner capped
        # at4MiB; do not misuse it for the larger workspace library.
        dict set native $relative [list $package [::GX::NativeDocument::snapshotCache identity $path]]
    }
    return [dict create files $files definitions $definitions native $native]
}
proc ::GX::FunctionObject::_register {} {
    variable provider;variable storage
    set config [dict create storage $storage admission ::GX::FunctionObject::_admit max_bytes 16777280]
    if {[info exists ::GX::datasetWriterProviderCommand($provider)] || [info exists ::GX::datasetStorageProviderCommand($provider)]} {
        if {![info exists ::GX::datasetWriterProviderCommand($provider)] ||
            ![info exists ::GX::datasetStorageProviderCommand($provider)] ||
            $::GX::datasetWriterProviderCommand($provider) ne [list ::GX::datasetBinaryObjectWriter $config] ||
            $::GX::datasetStorageProviderCommand($provider) ne [list ::GX::datasetBinaryObjectReader $config]} {
            _fail ProviderChanged {The fixed function content provider was replaced}
        }
        return $provider
    }
    return [::GX::datasetBinaryObjectProviderRegister $provider $storage ::GX::FunctionObject::_admit 16777280]
}
proc ::GX::FunctionObject::_files {paths} {
    set result {}
    foreach path $paths {dict set result $path [::GX::NativeDocument::snapshotCache identity $path]}
    return $result
}
proc ::GX::FunctionObject::_binding {} {
    variable provider;variable storage
    set result {}
    foreach name {datasetWriterProviderCommand datasetWriterProviderCaps datasetWriterProviderVersion datasetWriterProviderObjectFormat datasetStorageProviderCommand datasetStorageProviderCaps} {
        set key ::GX::${name}($provider)
        if {![info exists $key]} {_fail ProviderChanged {The original function provider binding was removed}}
        dict set result $name [set $key]
    }
    set config [dict create storage $storage admission ::GX::FunctionObject::_admit max_bytes 16777280]
    set writerCaps {};set readerCaps {}
    foreach name [::GX::datasetWriterCapabilityNames] {dict set writerCaps $name [expr {$name in {complete_object managed_binary_write}}]}
    foreach name [::GX::datasetCapabilityNames] {dict set readerCaps $name [expr {$name eq {read_object}}]}
    set expected [dict create datasetWriterProviderCommand [list ::GX::datasetBinaryObjectWriter $config] \
        datasetWriterProviderCaps $writerCaps datasetWriterProviderVersion 1 datasetWriterProviderObjectFormat $storage \
        datasetStorageProviderCommand [list ::GX::datasetBinaryObjectReader $config] datasetStorageProviderCaps $readerCaps]
    if {$result ne $expected} {_fail ProviderChanged {The complete function provider differs from its fixed installed contract}}
    return $result
}
proc ::GX::FunctionObject::_budget {entry} {
    set elapsed [expr {[clock clicks -microseconds]-[dict get $entry started]}]
    if {$elapsed<0 || $elapsed>[dict get $entry budget_us]} {_fail BudgetExceeded {Function admission exceeded its original validation budget}}
}
proc ::GX::FunctionObject::_target {session id} {
    ::GX::loadDatasetRegistry $session
    if {[::GX::datasetField $id id {}] eq {}} {return {exists 0 revision {}}}
    return [dict create exists 1 revision [::GX::datasetRevisionToken $id $session]]
}
proc ::GX::FunctionObject::_begin {purpose session capability id definition control paths remaining {expectedRevision {}}} {
    variable pending;variable serial
    set started [clock clicks -microseconds]
    if {$purpose ni {publish read} || [dict size $pending]>=8 ||
        ![string is entier -strict $remaining] || $remaining<1 || $remaining>30000} {_fail Input {Invalid bounded function preparation}}
    set session [::GX::_sessionInspectionRequire $session]
    if {$session ne [::GX::sessionInspectionCurrentSession]} {_fail Session {Function access requires its actual current Session}}
    set id [::GX::datasetPublicationV2ValidateId dataset $id]
    set producer {}
    if {$purpose eq {publish}} {set producer [::GX::_datasetGroupProducer $capability $session]}
    if {$purpose eq {read} && ($capability ne {} || $definition ne {})} {_fail Actor {A function read cannot receive a write actor}}
    foreach key {source_sha256 source_size provider_id} {if {![dict exists $control $key]} {_fail Input {Incomplete original function byte observation}}}
    if {![regexp {^[a-f0-9]{64}$} [dict get $control source_sha256]] ||
        ![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,127}$} [dict get $control provider_id]] ||
        ![string is entier -strict [dict get $control source_size]] ||
        [dict get $control source_size]<1 || [dict get $control source_size]>16777280} {_fail Input {Invalid original function byte observation}}
    set target [_target $session $id]
    if {$purpose eq {read} && ([dict get $target exists] ne {1} || [dict get $target revision] ne $expectedRevision)} {
        _fail Revision {The first canonical function revision changed before preparation}
    }
    if {$purpose eq {publish} && [dict get $target exists]} {
        if {![dict exists $definition replace_owned] || ![string is true -strict [dict get $definition replace_owned]] ||
            [dict get $target revision] ne $expectedRevision} {_fail Revision {Owned replacement requires the exact expected function revision}}
    }
    set token function-preparation-[incr serial]
    set entry [dict create purpose $purpose session $session session_token [::GX::interactiveDocumentSessionToken] \
        capability $capability producer $producer dataset_id $id definition $definition control $control \
        unit [::GX::unitRegistryContextCapture] owners [_owners] files [_files $paths] target $target \
        binding [_binding] started $started budget_us [expr {$remaining*1000}] status preparing]
    _budget $entry
    dict set pending $token $entry
    return $token
}
proc ::GX::FunctionObject::_check {token} {
    variable pending
    if {![dict exists $pending $token]} {_fail Lifetime {Unknown or retired function preparation}}
    set entry [dict get $pending $token]
    _budget $entry
    _checkSourceState $entry
    _budget $entry
    return $entry
}
proc ::GX::FunctionObject::_checkSourceState {entry} {
    set session [dict get $entry session]
    if {[::GX::sessionInspectionCurrentSession] ne $session ||
        [::GX::interactiveDocumentSessionToken] ne [dict get $entry session_token]} {_fail Session {Function Session incarnation changed}}
    ::GX::unitRegistryContextCheck [dict get $entry unit]
    if {[_owners] ne [dict get $entry owners] || [_files [dict keys [dict get $entry files]]] ne [dict get $entry files]} {
        _fail SourceChanged {Function Unit/code/native/source owners changed after preparation}
    }
    if {[_target $session [dict get $entry dataset_id]] ne [dict get $entry target]} {_fail Revision {The original function target revision changed}}
    if {[dict get $entry purpose] eq {publish} &&
        [::GX::_datasetGroupProducer [dict get $entry capability] $session] ne [dict get $entry producer]} {_fail Actor {The actual function producer changed}}
    if {[_binding] ne [dict get $entry binding]} {_fail ProviderChanged {The original complete function provider binding changed}}
    if {[dict exists $entry publication]} {
        set publication [dict get $entry publication]
        if {[_publicationIdentity [dict get $publication plan] [dict get $publication writer]] ne $publication} {
            _fail WriterChanged {The original function plan, writer or staging identity changed}
        }
    }
}

# A completed operand read supplies immutable evidence, never a reusable
# admission token. Both full revisions and payloads are recaptured together.
proc ::GX::FunctionObject::_algebraOperand {token} {
    set entry [_check $token]
    if {[dict get $entry purpose] ne {read} || [dict get $entry status] ne {admitted}} {
        _fail PreparationRequired {Algebra requires a completed canonical Function read}
    }
    return [dict remove $entry started budget_us]
}
proc ::GX::FunctionObject::_checkAlgebraOperands {session entries carriers {outputPath {}}} {
    if {![::GX::datasetAuthorityActive $session] || [llength $entries] ni {1 2} || [llength $entries] != [llength $carriers]} {
        _fail PreparationRequired {Algebra result validation requires the original Dataset Authority}
    }
    foreach entry $entries raw $carriers {
        if {[dict get $entry session] ne $session || [dict get $entry purpose] ne {read}} {
            _fail Session {Algebra operand belongs to another Session or operation}
        }
        _checkSourceState $entry
        set current [_captureRead $session [dict get $entry dataset_id]]
        if {$outputPath ne {} && [file normalize [dict get $current descriptor path]] eq [file normalize $outputPath]} {
            _fail Target {The published sum cannot replace an operand's canonical carrier}
        }
        if {[dict get $current bytes] ne $raw ||
            [dict get $current revision] ne [dict get $entry target revision]} {
            _fail Revision {A source Function changed after operand admission}
        }
    }
    return 1
}
proc ::GX::FunctionObject::_bindPublicationOperands {token entries carriers} {
    variable pending
    set entry [_check $token]
    if {[dict get $entry purpose] ne {publish} || [dict get $entry status] ne {admitted} ||
        [llength $entries] ni {1 2} || [llength $entries] != [llength $carriers]} {
        _fail PreparationRequired {A derived publication requires its one or two admitted operand captures}
    }
    foreach source $entries {
        if {[dict get $source dataset_id] eq [dict get $entry dataset_id] ||
            [dict get $source purpose] ne {read} || [dict get $source session] ne [dict get $entry session]} {
            _fail Target {A derived Function needs original operand reads and its own destination}
        }
    }
    dict set pending $token operands [list $entries $carriers]
}
# Bind the measured source and sampled reconstruction to the same Dataset
# Authority transaction that will commit the new mathematical Function.
proc ::GX::FunctionObject::_bindPublicationStudy {token revisions} {
    variable pending
    set entry [_check $token]
    if {[dict get $entry purpose] ne {publish} || [dict get $entry status] ne {admitted} ||
        [dict size $revisions] != 2 || [dict exists $revisions [dict get $entry dataset_id]]} {
        _fail Target {The Fourier Function requires its own destination and two distinct Study Datasets}
    }
    foreach record [dict values $revisions] {
        lassign $record revision digest schema
        if {[llength $record] != 3 || $revision eq {} || ![regexp {^[a-f0-9]{64}$} $digest] ||
            ![regexp {^[a-f0-9]{64}$} $schema]} {
            _fail Revision {A Fourier Study Dataset revision or scientific identity is missing}
        }
    }
    dict set pending $token study_revisions $revisions
}
proc ::GX::FunctionObject::_acceptedFitHandoff {session reference {provider function.accepted_polynomial_v1}} {
    if {$session ne [::GX::sessionInspectionCurrentSession]} {
        _fail Session {The accepted fit belongs to another Session}
    }
    set api [dict get {function.accepted_polynomial_v1 resultPolynomialFunctionHandoff function.accepted_pchip_v1 resultPchipFunctionHandoff
        function.accepted_exponential_v1 resultExponentialFunctionHandoff
        function.accepted_callback_descriptor_v1 resultCallbackFunctionHandoff} $provider]
    return [::GX::_nativeWorkspaceWithCommittedRead ::GX::DatasetCurveFit::$api $reference]
}
proc ::GX::FunctionObject::_acceptedFitDigest {handoff} {
    return [::GX::NativeDocument::snapshotCache digest [encoding convertto utf-8 $handoff]]
}
proc ::GX::FunctionObject::_bindPublicationAcceptedFit {token reference digest sourceId} {
    variable pending
    set entry [_check $token]
    if {[dict get $entry purpose] ne {publish} || [dict get $entry status] ne {admitted} ||
        [dict get $entry control provider_id] ni {function.accepted_polynomial_v1 function.accepted_pchip_v1
            function.accepted_exponential_v1 function.accepted_callback_descriptor_v1} ||
        ![regexp {^[a-f0-9]{64}$} $digest]} {
        _fail PreparationRequired {Accepted-fit publication requires its admitted Fitter handoff}
    }
    ::GX::datasetPublicationV2ValidateId dataset $sourceId
    if {$sourceId eq [dict get $entry dataset_id]} {
        _fail Target {An accepted-fit Function cannot replace its measurement Dataset}
    }
    dict set pending $token accepted_fit [list $reference $digest $sourceId]
}
proc ::GX::FunctionObject::_checkPublicationWorkspace {session reference} {
    if {$session ne [::GX::sessionInspectionCurrentSession]} {
        _fail Session {The Mathematics Workspace belongs to another Session}
    }
    set keys {document_id function_id generation revision schema workspace_sha256}
    if {[lsort [dict keys $reference]] ne $keys ||
        [dict get $reference schema] ne {gxtxt.mathematics.function-reference.v1}} {
        _fail WorkspaceSource {A complete saved Mathematics Function reference is required}
    }
    set actual [::GX::_nativeWorkspaceWithCommittedRead ::GX::MathematicsExplorer::functionSourceReference \
        [dict get $reference document_id] [dict get $reference function_id]]
    foreach key $keys {
        if {[dict get $actual $key] ne [dict get $reference $key]} {
            _fail WorkspaceSource {The saved Mathematics Workspace changed before Function publication}
        }
    }
}
proc ::GX::FunctionObject::_bindPublicationWorkspace {token reference} {
    variable pending
    set entry [_check $token]
    if {[dict get $entry purpose] ne {publish} || [dict get $entry status] ne {admitted} ||
        [dict get $entry control provider_id] ni {function.scalar_real_ast_v1 function.quantity_real_ast_v1}} {
        _fail PreparationRequired {Workspace publication requires its original admitted declaration}
    }
    _checkPublicationWorkspace [dict get $entry session] $reference
    dict set pending $token workspace_reference $reference
}
proc ::GX::FunctionObject::_adopt {token proof metadata} {
    variable pending
    set entry [_check $token]
    if {[dict get $entry status] ne {preparing} ||
        [dict get $proof provider_id] ne [dict get $entry control provider_id] ||
        [dict get $proof carrier_sha256] ne [dict get $entry control source_sha256] ||
        [dict get $proof carrier_byte_count] ne [dict get $entry control source_size] ||
        [dict get $proof unit_context_sha256] ne [dict get $entry unit fingerprint_sha256]} {_fail Proof {Function proof differs from its original source/Unit capture}}
    set objectSchema urn:gxtxt:p012:proposal:c02-object:v4
    if {[dict get $entry control provider_id] eq {function.laplace_rectangular_pulse_v1}} {
        set objectSchema urn:gxtxt:mathematics:laplace-pulse-function:v1
    }
    if {[lsort [dict keys $metadata]] ne {object_schema_id source_definition_sha256 source_metadata_sha256 source_projection_id source_view_sha256} ||
        [dict get $metadata object_schema_id] ne $objectSchema ||
        [dict get $metadata source_projection_id] ne {urn:gxtxt:mathematics:source-projection:complete:v1}} {_fail Proof {Function source projections are incomplete}}
    foreach name {source_definition_sha256 source_metadata_sha256 source_view_sha256} {
        if {![regexp {^[a-f0-9]{64}$} [dict get $metadata $name]]} {_fail Proof {Invalid function source identity}}
    }
    set authority [dict create schema gxtxt.function-object.admission.v1 carrier_sha256 [dict get $proof carrier_sha256] \
        unit_context_sha256 [dict get $proof unit_context_sha256] profile_sha256 [dict get $proof profile_sha256] \
        parent_unit_source_checked 1 current_parameters_domains_notation_checked 1 registered_execution_performed 0]
    dict set pending $token receipt [dict create authority $authority metadata $metadata]
    dict set pending $token status admitted
    return [dict get $pending $token receipt]
}
proc ::GX::FunctionObject::_admit {phase bytes context previous} {
    variable scope
    if {$scope eq {}} {_fail PreparationRequired {Function content requires its original managed preparation before access}}
    set entry [_check $scope]
    if {[dict get $entry status] ne {admitted} || $phase ni {admit recheck} ||
        [dict get $context dataset_id] ne [dict get $entry dataset_id] ||
        [string length $bytes] ne [dict get $entry control source_size] ||
        [::GX::NativeDocument::snapshotCache digest $bytes] ne [dict get $entry control source_sha256]} {_fail SourceChanged {The complete function bytes or target changed}}
    if {[dict get $entry purpose] eq {publish}} {
        if {![dict exists $context definition] || [dict get $context contract] ne {mathematical.function} ||
            [dict get $context definition] ne [dict get $entry definition] ||
            ![dict exists $entry publication] ||
            [dict get $context temp_path] ne [dict get $entry publication writer_fields temp_path]} {_fail Target {Function publication definition or writer changed}}
        if {$phase eq {recheck} && [dict exists $entry operands] && [::GX::datasetAuthorityActive [dict get $entry session]]} {
            lassign [dict get $entry operands] entries carriers
            _checkAlgebraOperands [dict get $entry session] $entries $carriers [dict get $entry publication plan_fields final_path]
        }
        if {$phase eq {recheck} && [dict exists $entry workspace_reference] &&
            [::GX::datasetAuthorityActive [dict get $entry session]]} {
            _checkPublicationWorkspace [dict get $entry session] [dict get $entry workspace_reference]
        }
        if {$phase eq {recheck} && [dict exists $entry accepted_fit] &&
            [::GX::datasetAuthorityActive [dict get $entry session]]} {
            lassign [dict get $entry accepted_fit] reference digest sourceId
            set session [dict get $entry session]
            set handoff [_acceptedFitHandoff $session $reference [dict get $entry control provider_id]]
            if {[_acceptedFitDigest $handoff] ne $digest ||
                [file normalize [::GX::datasetResolvePath $session $sourceId]] eq
                    [file normalize [dict get $entry publication plan_fields final_path]]} {
                _fail FitSource {The accepted fit or its original measurement Dataset changed before publication}
            }
        }
        if {$phase eq {recheck} && [dict exists $entry study_revisions] &&
            [::GX::datasetAuthorityActive [dict get $entry session]]} {
            set session [dict get $entry session]
            set destination [file normalize [dict get $entry publication plan_fields final_path]]
            dict for {id dependency} [dict get $entry study_revisions] {
                lassign $dependency expected digest schema
                set actual [::GX::curveSourceDatasetIdentity $session $id]
                if {[dict get $actual sha256] ne $digest || [dict get $actual schema_identity] ne $schema ||
                    [::GX::datasetRevisionToken $id $session] ne $expected ||
                    [file normalize [::GX::datasetResolvePath $session $id]] eq $destination} {
                    _fail Revision {A Fourier Study Dataset changed before Function publication}
                }
            }
        }
    } elseif {![dict exists $context descriptor] || [dict get $context session] ne [dict get $entry session]} {
        _fail Target {Function read does not belong to its captured original Dataset}
    }
    set receipt [dict get $entry receipt]
    if {$phase eq {recheck} && $previous ne $receipt} {_fail Proof {Function admission baseline changed}}
    _budget $entry
    return $receipt
}
proc ::GX::FunctionObject::_publicationIdentity {plan writer} {
    set result [dict create plan $plan writer $writer]
    foreach field {session module_id dataset_id contract requested_provider provider provider_version required preferred target_relative final_path replace_owned definition operation expected_revision object_format object_provider_binding} {
        set name ::GX::datasetPublicationPlan($plan,$field)
        if {![info exists $name]} {_fail WriterChanged {The original function publication plan disappeared}}
        dict set result plan_fields $field [set $name]
    }
    foreach field {plan provider provider_token temp_path} {
        set name ::GX::datasetPublicationWriter($writer,$field)
        if {![info exists $name]} {_fail WriterChanged {The original function publication writer disappeared}}
        dict set result writer_fields $field [set $name]
    }
    set identity [::GX::NativeDocument::snapshotCache identity [dict get $result writer_fields temp_path]]
    # Size/timestamps change during the original reserved-source write. The
    # generic binary writer separately holds the exact completed incarnation.
    foreach field {device inode mode uid gid links} {dict set result reserved_identity $field [dict get $identity $field]}
    return $result
}
proc ::GX::FunctionObject::_publish {token resource} {
    variable pending;variable scope
    set entry [_check $token]
    if {[dict get $entry purpose] ne {publish} || [dict get $entry status] ne {admitted}} {_fail Purpose {A function read proof cannot publish}}
    if {[dict get $entry control provider_id] in {function.accepted_polynomial_v1 function.accepted_pchip_v1
            function.accepted_exponential_v1 function.accepted_callback_descriptor_v1} &&
        ![dict exists $entry accepted_fit]} {
        _fail PreparationRequired {Accepted-fit publication requires its original Fitter custody}
    }
    set prior $scope;set scope $token;set writer {};set committed 0
    try {
        set plan [::GX::datasetPublicationV2Prepare [dict get $entry session] [dict get $entry producer] [dict get $entry definition]]
        set writer [::GX::datasetPublicationV2OpenWriter $plan]
        dict set pending $token publication [_publicationIdentity $plan $writer]
        _check $token
        ::GX::datasetPublicationV2WriteObjectResource $writer $resource
        set result [::GX::datasetPublicationV2Finalize $writer]
        set committed 1
        return $result
    } finally {
        if {$writer ne {} && !$committed &&
            [info exists ::GX::datasetPublicationWriter($writer,status)] &&
            $::GX::datasetPublicationWriter($writer,status) ne {finalized}} {catch {::GX::datasetPublicationV2Abort $writer}}
        set scope $prior
    }
}
proc ::GX::FunctionObject::_read {token} {
    variable scope
    set entry [_check $token]
    if {[dict get $entry purpose] ne {read} || [dict get $entry status] ne {admitted}} {_fail Purpose {A function publication proof cannot read another target}}
    set prior $scope;set scope $token;set handle {}
    try {
        set handle [::GX::datasetAccessOpen [dict get $entry session] [dict get $entry dataset_id]]
        return [::GX::datasetAccessReadObject $handle]
    } finally {
        try {
            if {$handle ne {}} {::GX::datasetAccessClose $handle}
        } finally {set scope $prior}
    }
}
proc ::GX::FunctionObject::_end {token} {variable pending;if {[dict exists $pending $token]} {dict unset pending $token}}
proc ::GX::FunctionObject::_captureRead {session id} {
    variable provider;variable storage
    set session [::GX::_sessionInspectionRequire $session]
    if {$session ne [::GX::sessionInspectionCurrentSession]} {_fail Session {Function read requires its current Session}}
    if {![::GX::datasetAuthorityActive $session]} {
        return [::GX::datasetAuthorityTransaction $session ::GX::FunctionObject::_captureRead $session $id]
    }
    set descriptor [::GX::_datasetAccessDescriptor $session $id]
    set record [dict get $descriptor record]
    if {[dict get $descriptor provider] ne $provider || [dict get $record contract] ne {mathematical.function} ||
        [dict get $record storage_kind] ne {binary}} {_fail Contract {Choose a canonical mathematical function Dataset}}
    foreach field {format media_type} {
        if {[dict get $record $field] ne [dict get $storage $field]} {_fail Contract {Function Dataset representation differs from its fixed owner}}
    }
    set revision [::GX::datasetRevisionToken $id $session]
    set captured [::GX::_datasetBinaryObjectCapture [dict get $descriptor path] 16777280]
    if {[::GX::NativeDocument::snapshotCache digest [dict get $captured bytes]] ne [dict get $record sha256] ||
        [::GX::datasetRevisionToken $id $session] ne $revision} {_fail SourceChanged {Function Dataset changed during original canonical capture}}
    return [dict create descriptor $descriptor revision $revision bytes [dict get $captured bytes]]
}
proc ::GX::FunctionObject::_definition {session capability request} {
    variable provider
    set producer [::GX::_datasetGroupProducer $capability $session]
    if {[string bytelength $request]>65536 || [catch {dict size $request}]} {_fail Input {Function publication options must be a bounded dictionary}}
    foreach key [dict keys $request] {if {$key ni {dataset_id label dataset_namespace replace_owned expected_revision}} {_fail Input {Unknown function publication option}}}
    set id [::GX::datasetPublicationV2RequestedId [::GX::datasetPublicationV2DictDefault $request dataset_id {}] function]
    set label [::GX::datasetPublicationV2DictDefault $request label {Mathematical function}]
    if {[string length $label]<1 || [string length $label]>256 || [regexp {[\r\n]} $label]} {_fail Input {A bounded single-line Dataset label is required}}
    set replace [::GX::datasetPublicationV2DictDefault $request replace_owned 0]
    if {![string is boolean -strict $replace]} {_fail Input {replace_owned requires a boolean}}
    set expected [::GX::datasetPublicationV2DictDefault $request expected_revision {}]
    if {[string bytelength $expected]>65536 || ($replace && $expected eq {}) || (!$replace && $expected ne {})} {
        _fail Input {Replacement requires its full original revision; creation has no expected revision}
    }
    set definition [dict create dataset_id $id label $label contract mathematical.function storage $provider \
        capabilities_required {complete_object} replace_owned [expr {$replace?1:0}]]
    if {[dict exists $request label]} {
        dict set definition structured_metadata dataset.display_name $label
    }
    if {[dict exists $request dataset_namespace]} {dict set definition dataset_namespace [dict get $request dataset_namespace]}
    dict set definition dataset_namespace [::GX::_datasetPublicationNamespace $session $producer $definition]
    return [dict create definition $definition expected_revision $expected]
}
::GX::FunctionObject::_register
