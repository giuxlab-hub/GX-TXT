# SPDX-License-Identifier: GPL-3.0-or-later
# Internal structural component service. Public source/Resource admission and
# full mathematical validity remain with the original common owners.
namespace eval ::GX::MathematicalWorker {variable requests {};variable serial 0;variable events 0}
proc ::GX::MathematicalWorker::_fail {kind message} {
    return -code error -errorcode [list GXTXT MathematicalWorker $kind] $message
}
proc ::GX::MathematicalWorker::_manifests {} {
    set result {}
    foreach name {implementation runtime catalog} {
        set path [file join $::GX::scriptDir core mathematics runtime $name.json]
        set maximum [expr {$name eq {catalog} ? 2097152 : 1048576}]
        if {![file isfile $path] || [file type $path] eq {link} || [file size $path]>$maximum} {_fail Unavailable {Required installed mathematical worker profile is unavailable}}
        dict set result ${name}_sha256 [::GX::sha256File $path]
    }
    return $result
}
proc ::GX::MathematicalWorker::_command {{runtimeBytes {}}} {
    set python [::GX::runtimeToolRequired python]
    set path [file join $::GX::scriptDir core mathematics runtime runtime.json]
    if {$runtimeBytes eq {}} {
        set channel [open $path r]
        try {fconfigure $channel -encoding utf-8;set json [read $channel 1048577]} finally {close $channel}
    } else {
        set json [encoding convertfrom utf-8 $runtimeBytes]
    }
    if {[string length $json]>1048576} {_fail Unavailable {Installed worker runtime profile exceeds its bound}}
    set typed [::GX::nativeWorkspaceJsonDecode $json]
    if {[lindex $typed 0] ne {object}} {_fail Unavailable {Installed worker runtime profile is invalid}}
    set fields [lindex $typed 1]
    if {[dict exists $fields status] && [lindex [dict get $fields status] 1] eq {configured-external-runtime.v1}} {
        if {![file executable $python]} {_fail Unavailable {Configured Python is not executable}}
        return [list $python -I -B [file join $::GX::scriptDir core python gxtxt_mathematical_worker_v1.py]]
    }
    if {![dict exists $fields executable_sha256] || [lindex [dict get $fields executable_sha256] 0] ne {text}} {_fail Unavailable {Installed worker runtime identity is absent}}
    set expected [lindex [dict get $fields executable_sha256] 1]
    if {![regexp {^[a-f0-9]{64}$} $expected] || [::GX::sha256File $python] ne $expected} {_fail Unavailable {Configured Python differs from the admitted local runtime}}
    return [list $python -I -B [file join $::GX::scriptDir core python gxtxt_mathematical_worker_v1.py]]
}
proc ::GX::MathematicalWorker::_context {document} {
    set doc [::GX::interactiveDocumentRead $document]
    set stamp {}
    foreach key {id generation revision sha256 module_id provider_id format format_version} {
        if {![dict exists $doc $key]} {_fail Ownership {Original Document identity is incomplete}}
        dict set stamp $key [dict get $doc $key]
    }
    set unit [::GX::unitRegistryContextCapture]
    return [dict create session [::GX::interactiveDocumentSessionToken] document $stamp \
        unit_projection [dict get $unit projection_id] unit_sha256 [dict get $unit fingerprint_sha256]]
}
proc ::GX::MathematicalWorker::_current {record} {
    ::GX::interactiveDocumentResourceReaderInfo [dict get $record reader]
    if {[::GX::interactiveDocumentResourceLocalFileInfo [dict get $record reference]] ne [dict get $record observation] ||
        [_context [dict get $record reference document_id]] ne [dict get $record context]} {
        _fail SourceChanged {Original source, Session, Document revision or Unit context changed}
    }
    if {[_manifests] ne [dict get $record manifests]} {_fail Unavailable {Installed worker context changed during validation}}
}
proc ::GX::MathematicalWorker::startDocumentResource {reference callback {options {}}} {
    variable requests;variable serial
    foreach key [dict keys $options] {if {$key ni {timeout_ms max_bytes}} {_fail Options {Unknown internal worker option}}}
    set options [dict merge {timeout_ms 30000 max_bytes 65536} $options]
    foreach {key lower upper} {timeout_ms 1 30000 max_bytes 1024 65536} {
        set value [dict get $options $key]
        if {![string is entier -strict $value] || $value<$lower || $value>$upper} {_fail Options {Worker limits must stay within the fixed profile}}
    }
    set pending 0
    set terminal {}
    dict for {id record} $requests {
        if {[dict get $record status] ni {completed failed cancelled}} {incr pending} else {lappend terminal $id}
    }
    foreach id [lrange $terminal 0 end-16] {dict unset requests $id}
    if {$pending>=8} {_fail Busy {At most8 active or unresolved mathematical requests are allowed}}
    # Resolve the real original Resource, not a caller-supplied pathname. Its
    # reader pins collection and stays held until the original Job drains.
    set size [dict get $reference size_bytes]
    if {![string is entier -strict $size] || $size<1 || $size>16777280} {_fail InputLimit {Mathematical source exceeds the payload/header byte contract}}
    set observation [::GX::interactiveDocumentResourceLocalFileInfo $reference]
    set reader {};set token math-request-[incr serial]
    try {
        set reader [::GX::interactiveDocumentResourceOpenReader $reference]
        set context [_context [dict get $reference document_id]]
        set manifests [_manifests]
        set command [_command]
        set packet [dict create schema gxtxt.mathematical.structural-request.v1 parent_pid [pid] \
            source_path [dict get $observation path] source_size $size source_sha256 [dict get $reference sha256] \
            source_version [dict get $observation file_version] bundle_sha256 [dict get $manifests implementation_sha256] \
            runtime_sha256 [dict get $manifests runtime_sha256] catalog_sha256 [dict get $manifests catalog_sha256]]
        if {[string length [encoding convertto utf-8 $packet]]>65536} {_fail Control {Worker control exceeds64KiB}}
        set record [dict create status starting reader $reader reference $reference observation $observation context $context \
            manifests $manifests callback $callback request {} pids {} cancelled 0]
        dict set requests $token $record
        set job [::GX::scriptJobAsync $command $packet [list ::GX::MathematicalWorker::_done $token] \
            [dict merge $options {process_group 1 ui_lifetime 0 separate_stderr 1 label {Mathematical structural validation}}]]
        dict set requests $token request $job
        dict set requests $token pids [dict get $::GX::scriptJobRequests $job pids]
        dict set requests $token status running
        return $token
    } on error {message detail} {
        if {[dict exists $requests $token]} {dict unset requests $token}
        if {$reader ne {}} {catch {::GX::interactiveDocumentResourceCloseReader $reader}}
        return -options $detail $message
    }
}
proc ::GX::MathematicalWorker::_result {record result} {
    set fields {schema raw_source_sha256 canonical_source_sha256 schema_snapshot_sha256 node_count edge_count maximum_path_nodes scalar_literals_checked source_encoding bundle_sha256 runtime_sha256 catalog_sha256 worker_pid process_group structural_definition_valid mathematical_admission}
    if {[dict exists $result classification]} {
        if {[dict get $result classification] ne {formal}} {_fail Protocol {Unknown structural classification}}
        lappend fields classification
    }
    if {[catch {dict size $result} count] || [llength $result]!=2*$count || [lsort [dict keys $result]] ne [lsort $fields]} {_fail Protocol {Malformed mathematical worker result}}
    if {[dict get $result schema] ne {gxtxt.mathematical.structural-result.v1} ||
        [dict get $result mathematical_admission] ne {0} || [dict get $result structural_definition_valid] ne {1}} {_fail Protocol {Worker result has an invalid scope}}
    if {[dict get $result source_encoding] ni {utf8_json mathematical_binary_v1}} {_fail Protocol {Worker returned an unknown byte encoding}}
    foreach name {raw_source canonical_source schema_snapshot bundle runtime catalog} {
        if {![regexp {^[a-f0-9]{64}$} [dict get $result ${name}_sha256]]} {_fail Protocol {Worker result has an invalid identity}}
    }
    foreach {name lower upper} {node_count 1 8192 edge_count 0 131072 maximum_path_nodes 1 64 scalar_literals_checked 0 8192} {
        set value [dict get $result $name]
        if {![string is entier -strict $value] || $value<$lower || $value>$upper} {_fail Protocol {Worker result exceeds its declared bounds}}
    }
    set child [dict get $result worker_pid]
    if {$child ni [dict get $record pids] || $child ne [dict get $result process_group]} {_fail Ownership {Worker does not own the original managed process group}}
    if {[dict get $result raw_source_sha256] ne [dict get $record reference sha256]} {_fail SourceChanged {Worker read a different Resource source}}
    foreach {resultKey manifestKey} {bundle_sha256 implementation_sha256 runtime_sha256 runtime_sha256 catalog_sha256 catalog_sha256} {
        if {[dict get $result $resultKey] ne [dict get $record manifests $manifestKey]} {_fail Unavailable {Worker context differs from the held installed snapshot}}
    }
    _current $record
    return $result
}
proc ::GX::MathematicalWorker::_done {token response} {
    variable requests;variable events
    if {![dict exists $requests $token] || [dict get $requests $token status] ni {starting running}} return
    set record [dict get $requests $token]
    if {[dict get $record cancelled]} {set response {ok 0 error_type cancelled error {Mathematical request cancelled}}}
    if {[catch {
        if {![dict exists $response ok] || ![string is boolean -strict [dict get $response ok]]} {_fail Protocol {Malformed managed worker envelope}}
        if {[dict get $response ok]} {dict set response result [_result $record [dict get $response result]]}
    } reason detail]} {
        set category SourceChanged
        if {[dict exists $detail -errorcode] && [lrange [dict get $detail -errorcode] 0 1] eq {GXTXT MathematicalWorker}} {set category [lindex [dict get $detail -errorcode] 2]}
        set response [dict create ok 0 error_type $category error [string range $reason 0 2047]]
    }
    set cleanup [catch {::GX::interactiveDocumentResourceCloseReader [dict get $record reader]} cleanupMessage]
    if {$cleanup && [dict exists $::GX::DocumentResource::readers [dict get $record reader]]} {
        dict set requests $token status cleanup_failed
        dict set requests $token response [dict create ok 0 error_type Cleanup error [string range $cleanupMessage 0 2047]]
    } else {
        set status [expr {[dict get $record cancelled]?{cancelled}:([dict get $response ok]?{completed}:{failed})}]
        dict set requests $token [dict create status $status response $response request [dict get $record request] pids [dict get $record pids] reader_closed 1]
    }
    incr events
    if {[dict get $record callback] ne {}} {uplevel #0 [list {*}[dict get $record callback] $token [dict get $requests $token response]]}
}
proc ::GX::MathematicalWorker::cancel {token} {
    variable requests
    if {![dict exists $requests $token] || [dict get $requests $token status] ni {starting running}} {return 0}
    dict set requests $token cancelled 1
    set job [dict get $requests $token request]
    if {$job ne {}} {::GX::scriptJobRequestCancel $job cancelled}
    return 1
}
proc ::GX::MathematicalWorker::wait {token} {
    variable requests
    if {![dict exists $requests $token]} {_fail Ownership {Unknown mathematical request}}
    while {[dict get $requests $token status] in {starting running}} {vwait ::GX::MathematicalWorker::events}
    return [dict get $requests $token response]
}
proc ::GX::MathematicalWorker::forget {token} {
    variable requests
    if {![dict exists $requests $token] || [dict get $requests $token status] ni {completed failed cancelled}} {return 0}
    dict unset requests $token
    return 1
}

# Session-free installed-provider adapter. This shares the original bounded
# request table, Job supervisor, process group, cancellation and terminal drain;
# no synthetic Document, Workspace, input Resource or scientific publication.
proc ::GX::MathematicalWorker::_providerCapture {path maximum} {
    # The original native capture owner walks literal ancestors without links,
    # opens nonblocking/nofollow, checks a regular singly-linked descriptor,
    # caps bytes/read calls, and verifies fresh named nanosecond identity.
    if {[catch {::GX::documentNativeEnsure}] ||
        ![llength [info commands ::GX::NativeDocument::sourceCapture]] ||
        ![llength [info commands ::GX::NativeDocument::snapshotCache]]} {
        _fail Unavailable {Required original safe source-capture capability is unavailable}
    }
    set captured [::GX::NativeDocument::sourceCapture $path]
    set identity [dict get $captured identity]
    set size [dict get $identity size]
    if {$size<1 || $size>$maximum} {_fail ProviderSource {Installed provider source exceeds its byte contract}}
    set bytes [dict get $captured bytes]
    set digest [::GX::NativeDocument::snapshotCache digest $bytes]
    set version {}
    foreach key {device inode mode uid gid links size mtime_ns ctime_ns} {lappend version [dict get $identity $key]}
    return [dict create physical $identity sha256 $digest size $size version $version bytes $bytes]
}
proc ::GX::MathematicalWorker::_providerFileObservation {path maximum} {
    return [dict remove [_providerCapture $path $maximum] bytes]
}
proc ::GX::MathematicalWorker::_providerProfiles {} {
    set result [dict create manifests {}]
    foreach name {implementation runtime catalog} {
        set path [file join $::GX::scriptDir core mathematics runtime $name.json]
        set maximum [expr {$name eq {catalog} ? 2097152 : 1048576}]
        set captured [_providerCapture $path $maximum]
        dict set result manifests ${name}_sha256 [dict get $captured sha256]
        if {$name ne {implementation}} {dict set result ${name}_bytes [dict get $captured bytes]}
    }
    return $result
}
proc ::GX::MathematicalWorker::_providerObservation {provider} {
    set cached [::GX::_modelProviderDescriptor $provider]
    if {[dict get $cached declaration_state] ne {discovered}} {_fail Unavailable {Installed provider declaration is unavailable}}
    set descriptor [dict get $cached descriptor]
    set manifest [dict get $cached manifest]
    set descriptorCapture [_providerCapture $descriptor 65536]
    set text [encoding convertfrom utf-8 [dict get $descriptorCapture bytes]]
    set before [dict create descriptor [dict remove $descriptorCapture bytes] \
        manifest [_providerFileObservation $manifest 1048576]]
    if {[string length [encoding convertto utf-8 $text]]>65536} {_fail ProviderSource {Provider descriptor exceeds64KiB}}
    set section {};set d [dict create]
    foreach line [split $text \n] {::GX::_parseIniLine $line section d}
    if {[::GX::descriptorValue $d meta api_version {}] ne {1} ||
        [string trim [::GX::descriptorValue $d meta id {}]] ne $provider ||
        [::GX::_modelProviderDeclaration $provider $descriptor $d] ne $cached} {
        _fail SourceChanged {Original installed provider declaration changed; reload discovery before retrying}
    }
    set after [dict create descriptor [_providerFileObservation $descriptor 65536] \
        manifest [_providerFileObservation $manifest 1048576]]
    if {$after ne $before} {_fail SourceChanged {Installed provider source changed during descriptor validation}}
    return [dict create declaration $cached files $before]
}
proc ::GX::MathematicalWorker::_providerSchemaRegistration {bytes} {
    set text [encoding convertfrom utf-8 $bytes]
    if {[string length [encoding convertto utf-8 $text]]>2097152} {_fail Unavailable {Installed schema catalog exceeds its byte bound}}
    set value [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $text]]
    if {![dict exists $value provider_schema]} {_fail Unavailable {Provider document schema is not installed}}
    set registration [dict get $value provider_schema]
    if {[lsort [dict keys $registration]] ne {schema_id sha256} ||
        [dict get $registration schema_id] ne {urn:gxtxt:p012:proposal:c01-provider:v1} ||
        ![regexp {^[a-f0-9]{64}$} [dict get $registration sha256]]} {
        _fail Unavailable {Installed provider schema registration is invalid}
    }
    return $registration
}
proc ::GX::MathematicalWorker::startInstalledProvider {provider callback {options {}}} {
    return [_startInstalledProvider $provider $callback $options {}]
}
proc ::GX::MathematicalWorker::startInstalledProviderArguments {provider operation namedJsonText callback {options {}}} {
    if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,127}$} $operation]} {_fail OperationIdentity {An exact operation ID is required}}
    if {[string length $namedJsonText]<1 || [string length $namedJsonText]>32768} {_fail ArgumentInput {Named argument text exceeds32KiB}}
    set bytes [encoding convertto utf-8 $namedJsonText]
    set size [string length $bytes]
    if {$size>32768} {_fail ArgumentInput {Named argument UTF-8 exceeds32KiB}}
    ::GX::documentNativeEnsure
    set arguments [dict create operation_id $operation arguments_size $size \
        arguments_sha256 [::GX::NativeDocument::snapshotCache digest $bytes] \
        arguments_base64 [binary encode base64 -maxlen 0 $bytes]]
    return [_startInstalledProvider $provider $callback $options $arguments]
}
proc ::GX::MathematicalWorker::_startInstalledProvider {provider callback options arguments} {
    variable requests;variable serial
    foreach key [dict keys $options] {if {$key ni {timeout_ms max_bytes}} {_fail Options {Unknown internal worker option}}}
    set options [dict merge {timeout_ms 30000 max_bytes 65536} $options]
    foreach {key lower upper} {timeout_ms 1 30000 max_bytes 1024 65536} {
        set value [dict get $options $key]
        if {![string is entier -strict $value] || $value<$lower || $value>$upper} {_fail Options {Worker limits must stay within the fixed profile}}
    }
    set pending 0;set terminal {}
    dict for {id record} $requests {
        if {[dict get $record status] ni {completed failed cancelled}} {incr pending} else {lappend terminal $id}
    }
    foreach id [lrange $terminal 0 end-16] {dict unset requests $id}
    if {$pending>=8} {_fail Busy {At most8 active or unresolved mathematical requests are allowed}}
    set observation [_providerObservation $provider]
    set declaration [dict get $observation declaration]
    set profiles [_providerProfiles]
    set manifests [dict get $profiles manifests]
    set registration [_providerSchemaRegistration [dict get $profiles catalog_bytes]]
    set command [_command [dict get $profiles runtime_bytes]]
    set relative [file join plugins models [file tail [file dirname [dict get $declaration descriptor]]] model.ini]
    set files [dict get $observation files]
    set packet [dict create schema gxtxt.mathematical.provider-request.v1 parent_pid [pid] \
        provider_id $provider provider_version [dict get $declaration provider_version] \
        descriptor_path $relative descriptor_sha256 [dict get $files descriptor sha256] \
        descriptor_version [dict get $files descriptor version] \
        manifest_basename [file tail [dict get $declaration manifest]] manifest_size [dict get $files manifest size] \
        manifest_sha256 [dict get $files manifest sha256] manifest_version [dict get $files manifest version] \
        bundle_sha256 [dict get $manifests implementation_sha256] runtime_sha256 [dict get $manifests runtime_sha256] \
        catalog_sha256 [dict get $manifests catalog_sha256]]
    if {$arguments ne {}} {
        if {[dict exists $arguments source_path]} {
            dict set packet schema gxtxt.mathematical.provider-resource-arguments-request.v1
        } else {
            dict set packet schema gxtxt.mathematical.provider-arguments-request.v1
        }
        if {[dict exists $arguments model_mode]} {
            if {[dict get $arguments model_mode] ne {1}} {_fail Control {Invalid installed model validation mode}}
            dict set packet schema gxtxt.mathematical.provider-model-arguments-request.v1
        }
        if {[dict exists $arguments read_contract_manifest_sha256]} {
            if {[dict exists $arguments model_mode]} {_fail Control {Historical reads require their separate fixed proof mode}}
            dict set packet schema gxtxt.mathematical.function-read-contract-request.v1
        }
        set packet [dict merge $packet [dict remove $arguments model_mode]]
    }
    if {[string length [encoding convertto utf-8 $packet]]>65536} {_fail Control {Worker control exceeds64KiB}}
    set token math-request-[incr serial]
    dict set requests $token [dict create status starting kind installed_provider provider $provider \
        observation $observation manifests $manifests registration $registration callback $callback \
        request {} pids {} cancelled 0 argument_control [dict remove $arguments arguments_base64]]
    try {
        set job [::GX::scriptJobAsync $command $packet [list ::GX::MathematicalWorker::_providerDone $token] \
            [dict merge $options {process_group 1 ui_lifetime 0 separate_stderr 1 label {Installed mathematical provider validation}}]]
        dict set requests $token request $job
        dict set requests $token pids [dict get $::GX::scriptJobRequests $job pids]
        dict set requests $token status running
        return $token
    } on error {message detail} {
        dict unset requests $token
        return -options $detail $message
    }
}
proc ::GX::MathematicalWorker::_startInstalledProviderResource {provider operation control callback {options {}} {modelMode 0} {readContract {}}} {
    # Trusted adapter only. The original Script Bridge buffer owner holds the
    # descriptor and supplies these observations; no public path is accepted.
    if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,127}$} $operation]} {_fail OperationIdentity {An exact operation ID is required}}
    if {[catch {dict size $control} count] || [llength $control]!=2*$count ||
        [lsort [dict keys $control]] ne {source_path source_sha256 source_size source_version}} {_fail Control {Incomplete owned argument observation}}
    set size [dict get $control source_size]
    if {![string is entier -strict $size] || $size<1 || $size>16777216} {_fail ArgumentInput {Owned named argument bytes exceed16MiB}}
    if {![regexp {^[a-f0-9]{64}$} [dict get $control source_sha256]] ||
        [file pathtype [dict get $control source_path]] ne {absolute} ||
        [llength [dict get $control source_version]]!=5} {_fail Control {Invalid owned argument observation}}
    foreach value [dict get $control source_version] {if {![string is entier -strict $value]} {_fail Control {Invalid owned argument file version}}}
    set arguments [dict merge $control [dict create operation_id $operation arguments_sha256 [dict get $control source_sha256]]]
    if {$modelMode ne {0}} {
        if {$modelMode ne {1} || $operation ne {evaluate}} {_fail Control {Invalid installed model operation}}
        dict set arguments model_mode 1
    }
    if {$readContract ne {}} {
        if {$modelMode ne {0} || ![regexp {^[a-f0-9]{64}$} $readContract] ||
            ![dict exists {function.scalar_real_ast_v1 construct_function function.finite_sum_v1 construct_function function.functional_series_v1 construct_function function.piecewise_real_v1 construct_function function.physical_surface_v1 construct_function function.koren_static_6bx7_v1 construct_function function.fourier_partial_sum_v1 construct_function function.laplace_rectangular_pulse_v1 construct_function function.variational_quadratic_v1 construct_function function.accepted_polynomial_v1 construct_function function.accepted_pchip_v1 construct_function function.accepted_exponential_v1 construct_function function.accepted_callback_descriptor_v1 construct_function function.quantity_real_ast_v1 construct_function function.quantity_pointwise_sum_v1 construct_function function.quantity_nested_polynomial_v1 construct_function thyratron.ge_2d21_formal_v1 construct_function polynomial.scaled_binary64_v1 evaluate} $provider] ||
            [dict get {function.scalar_real_ast_v1 construct_function function.finite_sum_v1 construct_function function.functional_series_v1 construct_function function.piecewise_real_v1 construct_function function.physical_surface_v1 construct_function function.koren_static_6bx7_v1 construct_function function.fourier_partial_sum_v1 construct_function function.laplace_rectangular_pulse_v1 construct_function function.variational_quadratic_v1 construct_function function.accepted_polynomial_v1 construct_function function.accepted_pchip_v1 construct_function function.accepted_exponential_v1 construct_function function.accepted_callback_descriptor_v1 construct_function function.quantity_real_ast_v1 construct_function function.quantity_pointwise_sum_v1 construct_function function.quantity_nested_polynomial_v1 construct_function thyratron.ge_2d21_formal_v1 construct_function polynomial.scaled_binary64_v1 evaluate} $provider] ne $operation} {
            _fail Control {Historical reads require an exact fixed provider and operation}
        }
        dict set arguments read_contract_manifest_sha256 $readContract
    }
    return [_startInstalledProvider $provider $callback $options $arguments]
}
proc ::GX::MathematicalWorker::_startInstalledModelResource {provider control callback {options {}}} {
    return [_startInstalledProviderResource $provider evaluate $control $callback $options 1]
}
proc ::GX::MathematicalWorker::_startInstalledReadContractResource {provider manifestSha control callback {options {}}} {
    set operations {function.scalar_real_ast_v1 construct_function function.finite_sum_v1 construct_function function.functional_series_v1 construct_function function.piecewise_real_v1 construct_function function.physical_surface_v1 construct_function function.koren_static_6bx7_v1 construct_function function.fourier_partial_sum_v1 construct_function function.laplace_rectangular_pulse_v1 construct_function function.variational_quadratic_v1 construct_function function.accepted_polynomial_v1 construct_function function.accepted_pchip_v1 construct_function function.accepted_exponential_v1 construct_function function.accepted_callback_descriptor_v1 construct_function function.quantity_real_ast_v1 construct_function function.quantity_pointwise_sum_v1 construct_function function.quantity_nested_polynomial_v1 construct_function thyratron.ge_2d21_formal_v1 construct_function polynomial.scaled_binary64_v1 evaluate}
    if {![dict exists $operations $provider]} {_fail ReadContractUnavailable {No fixed historical Function read adapter}}
    return [_startInstalledProviderResource $provider [dict get $operations $provider] $control $callback $options 0 $manifestSha]
}
proc ::GX::mathematicalModelProviderApiInfo {} {
    return [dict create api_id MATHEMATICAL_MODEL_PROVIDER_API_v1 api_version 1 \
        operations {validate_declaration prepare_arguments prepare_text evaluate_model construct_function construction_context construct_declared_function publish_function read_function read_dataset_function evaluate_dataset_function evaluate_dataset_function_tangent evaluate_dataset_function_derivative inspect_dataset_function list_algebra_operations apply_algebra_operation} \
        scope {Installed structure, guarded original Numeric execution and complete retained function construction, admission, publication, canonical read and logical inspection} \
        maximum_argument_bytes 16777216 maximum_logical_inspection_bytes 67108864 small_text_bytes 32768 mathematical_admission 0]
}
proc ::GX::MathematicalWorker::_providerResult {record result} {
    set fields {schema provider_id provider_version family_id manifest_raw_sha256 manifest_canonical_sha256 \
        schema_snapshot_sha256 declaring_schema_id declaring_schema_sha256 operation_count manifest_declaration_valid \
        registered_operation_authority_checked provider_admission mathematical_admission descriptor_sha256 \
        bundle_sha256 runtime_sha256 catalog_sha256 worker_pid process_group}
    if {[catch {dict size $result} count] || [llength $result]!=2*$count || [lsort [dict keys $result]] ne [lsort $fields]} {
        _fail Protocol {Malformed installed-provider worker result}
    }
    if {[dict get $result schema] ne {gxtxt.math.provider-manifest-declaration-receipt.v1} ||
        [dict get $result manifest_declaration_valid] ne {1}} {_fail Protocol {Invalid provider declaration result scope}}
    foreach key {registered_operation_authority_checked provider_admission mathematical_admission} {
        if {[dict get $result $key] ne {0}} {_fail Protocol {Declaration validation cannot grant runtime or scientific authority}}
    }
    foreach key {manifest_raw_sha256 manifest_canonical_sha256 schema_snapshot_sha256 declaring_schema_sha256 descriptor_sha256 bundle_sha256 runtime_sha256 catalog_sha256} {
        if {![regexp {^[a-f0-9]{64}$} [dict get $result $key]]} {_fail Protocol {Invalid installed-provider result identity}}
    }
    set observation [dict get $record observation]
    set declaration [dict get $observation declaration]
    foreach key {provider_id provider_version} {
        if {[dict get $result $key] ne [dict get $declaration $key]} {_fail Protocol {Worker provider identity differs from discovery}}
    }
    if {![regexp {^[A-Za-z][A-Za-z0-9_.:-]{0,127}$} [dict get $result family_id]] ||
        ![string is entier -strict [dict get $result operation_count]] ||
        [dict get $result operation_count]<1 || [dict get $result operation_count]>256} {_fail Protocol {Invalid bounded provider metadata}}
    foreach {key file} {descriptor_sha256 descriptor manifest_raw_sha256 manifest} {
        if {[dict get $result $key] ne [dict get $observation files $file sha256]} {_fail SourceChanged {Worker read a different installed provider source}}
    }
    foreach {key field} {declaring_schema_id schema_id declaring_schema_sha256 sha256} {
        if {[dict get $result $key] ne [dict get $record registration $field]} {_fail Protocol {Worker used a different provider schema registration}}
    }
    foreach {key field} {bundle_sha256 implementation_sha256 runtime_sha256 runtime_sha256 catalog_sha256 catalog_sha256} {
        if {[dict get $result $key] ne [dict get $record manifests $field]} {_fail Unavailable {Worker context differs from the captured installed profile}}
    }
    set child [dict get $result worker_pid]
    if {$child ni [dict get $record pids] || $child ne [dict get $result process_group]} {_fail Ownership {Worker does not own its original managed process group}}
    set profiles [_providerProfiles]
    if {[_providerObservation [dict get $record provider]] ne $observation ||
        [dict get $profiles manifests] ne [dict get $record manifests] ||
        [_providerSchemaRegistration [dict get $profiles catalog_bytes]] ne [dict get $record registration]} {
        _fail SourceChanged {Installed provider or worker context changed before completion}
    }
    return $result
}
proc ::GX::MathematicalWorker::_providerArgumentsResult {record result} {
    if {[catch {dict size $result} count] || [llength $result]!=2*$count ||
        [lsort [dict keys $result]] ne {arguments declaration schema} ||
        [dict get $result schema] ne {gxtxt.math.provider-arguments-result.v1}} {_fail Protocol {Malformed provider argument result}}
    set declaration [_providerResult $record [dict get $result declaration]]
    _providerArgumentDataResult $record [dict get $result arguments] $declaration
    return $result
}
proc ::GX::MathematicalWorker::_providerArgumentDataResult {record data expectedIdentity} {
    set fields {schema manifest_raw_sha256 schema_snapshot_sha256 operation_id operation_version request_raw_sha256 \
        normalized_named_sha256 normalized_named_bytes argument_order defaults_applied argument_structure_valid \
        registered_operation_authority_checked argument_semantics_admitted execution_authorized mathematical_admission}
    if {[catch {dict size $data} count] || [llength $data]!=2*$count || [lsort [dict keys $data]] ne [lsort $fields] ||
        [dict get $data schema] ne {gxtxt.math.provider-arguments-structure.v1} ||
        [dict get $data argument_structure_valid] ne {1}} {_fail Protocol {Malformed argument structure receipt}}
    foreach key {registered_operation_authority_checked argument_semantics_admitted execution_authorized mathematical_admission} {
        if {[dict get $data $key] ne {0}} {_fail Protocol {Argument structure cannot grant execution or mathematical authority}}
    }
    foreach key {manifest_raw_sha256 schema_snapshot_sha256 request_raw_sha256 normalized_named_sha256} {
        if {![regexp {^[a-f0-9]{64}$} [dict get $data $key]]} {_fail Protocol {Invalid argument identity}}
    }
    foreach key {manifest_raw_sha256 schema_snapshot_sha256} {
        if {[dict get $data $key] ne [dict get $expectedIdentity $key]} {_fail Protocol {Argument receipt differs from held provider context}}
    }
    set control [dict get $record argument_control]
    if {[dict get $data operation_id] ne [dict get $control operation_id] ||
        [dict get $data request_raw_sha256] ne [dict get $control arguments_sha256]} {_fail Protocol {Argument receipt differs from the original request}}
    foreach {key lower upper} {operation_version 1 2147483647 normalized_named_bytes 2 16777216} {
        set value [dict get $data $key]
        if {![string is entier -strict $value] || $value<$lower || $value>$upper} {_fail Protocol {Argument receipt exceeds its data profile}}
    }
    set names [dict get $data argument_order];set defaults [dict get $data defaults_applied]
    foreach values [list $names $defaults] {
        if {[llength $values]>32 || [llength [lsort -unique $values]]!=[llength $values]} {_fail Protocol {Invalid argument name sequence}}
        foreach name $values {if {![regexp {^[A-Za-z][A-Za-z0-9_]{0,47}$} $name]} {_fail Protocol {Invalid argument name}}}
    }
    foreach name $defaults {if {$name ni $names} {_fail Protocol {An applied default is absent from argument order}}}
    return $data
}
proc ::GX::MathematicalWorker::_providerModelResult {record result} {
    if {[catch {dict size $result} count] || [llength $result]!=2*$count ||
        [lsort [dict keys $result]] ne {arguments declaration model schema} ||
        [dict get $result schema] ne {gxtxt.math.provider-model-result.v1}} {_fail Protocol {Malformed installed model result}}
    _providerArgumentsResult $record [dict replace [dict remove $result model] schema gxtxt.math.provider-arguments-result.v1]
    set profiles [_providerProfiles]
    set catalog [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [dict get $profiles catalog_bytes]]]]
    set matches {}
    foreach row [dict get $catalog retained_profiles] {
        if {[dict get $row provider_id] eq [dict get $result model provider_id]} {lappend matches $row}
    }
    if {[llength $matches]!=1} {_fail Unavailable {Installed retained profile is not uniquely registered}}
    _providerModelDataResult [dict get $result model] [dict get $result declaration] [lindex $matches 0]
    return $result
}
proc ::GX::MathematicalWorker::_providerModelDataResult {model declaration row} {
    set fields {schema provider_id provider_version profile_id profile_sha256 semantic_rule_id rule_source_sha256 \
        state_projection_sha256 state_canonical_sha256 degree derived_operations original_typed_state_checked \
        profile_state_semantics_admitted source_backend_and_unit_authority_checked registered_execution_performed mathematical_dataset_admission}
    if {[catch {dict size $model} count] || [llength $model]!=2*$count ||
        [lsort [dict keys $model]] ne [lsort $fields] ||
        [dict get $model schema] ne {gxtxt.installed.retained-state-receipt.v1}} {_fail Protocol {Malformed installed state semantics receipt}}
    foreach key {original_typed_state_checked profile_state_semantics_admitted} {
        if {[dict get $model $key] ne {1}} {_fail Protocol {The model state did not pass its semantic rule}}
    }
    foreach key {source_backend_and_unit_authority_checked registered_execution_performed mathematical_dataset_admission} {
        if {[dict get $model $key] ne {0}} {_fail Protocol {A worker data proof cannot grant host authority}}
    }
    foreach key {profile_sha256 rule_source_sha256 state_projection_sha256 state_canonical_sha256} {
        if {![regexp {^[a-f0-9]{64}$} [dict get $model $key]]} {_fail Protocol {Invalid installed state identity}}
    }
    set degree [dict get $model degree]
    if {![string is entier -strict $degree] || $degree<0 || $degree>63 ||
        [dict get $model derived_operations] ne [expr {3*$degree*($degree+1)/2+3}]} {_fail Protocol {Invalid bounded polynomial proof}}
    foreach key {provider_id provider_version} {
        if {[dict get $model $key] ne [dict get $declaration $key]} {_fail Protocol {Model proof differs from the held provider}}
    }
    if {[dict get $model semantic_rule_id] ne {gxtxt.rule.scaled-polynomial.exact-affine-consistency.v1}} {_fail Protocol {Unsupported installed state semantic rule}}
    if {[lsort [dict keys $row]] ne {path provider_id sha256} || [dict get $row sha256] ne [dict get $model profile_sha256]} {_fail SourceChanged {Installed profile differs from the worker proof}}
    set relative [dict get $row path]
    if {[file pathtype $relative] ne {relative} || {..} in [file split $relative]} {_fail Unavailable {Installed profile is outside the trusted framework}}
    set observed [_providerFileObservation [file join $::GX::scriptDir $relative] 65536]
    if {[dict get $observed sha256] ne [dict get $row sha256]} {_fail SourceChanged {Installed profile changed before result adoption}}
    return $model
}
proc ::GX::MathematicalWorker::_providerReadContractResult {record result} {
    if {[catch {dict size $result} count] || [llength $result]!=2*$count ||
        [lsort [dict keys $result]] ne {current historical_arguments historical_model read_contract schema} ||
        [dict get $result schema] ne {gxtxt.math.function-read-contract-result.v1}} {_fail Protocol {Malformed historical Function read proof}}
    set current [_providerArgumentsResult $record [dict get $result current]]
    set reference [dict get $result read_contract]
    if {[catch {dict size $reference} count] || [llength $reference]!=2*$count ||
        [lsort [dict keys $reference]] ne {backend_sha256 catalog_sha256 compatibility manifest_sha256 profile_sha256 provider_id} ||
        [dict get $reference compatibility] ne {same-scientific-sources.v1} ||
        [dict get $reference provider_id] ne [dict get $record provider] ||
        [dict get $reference manifest_sha256] ne [dict get $record argument_control read_contract_manifest_sha256]} {
        _fail Protocol {Historical read proof lost its original contract selection}
    }
    foreach key {backend_sha256 catalog_sha256 manifest_sha256 profile_sha256} {
        if {![regexp {^[a-f0-9]{64}$} [dict get $reference $key]]} {_fail Protocol {Invalid historical contract identity}}
    }
    set profiles [_providerProfiles]
    set typed [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [dict get $profiles catalog_bytes]]]
    lassign $typed catalogKind catalog
    if {$catalogKind ne {object} || ![dict exists $catalog function_read_contract_policy] ||
        ![dict exists $catalog function_read_contracts]} {
        _fail ReadContractUnavailable {No bounded installed historical contract registry}
    }
    lassign [dict get $catalog function_read_contract_policy] policyKind policy
    if {$policyKind ne {object} || [lsort [dict keys $policy]] ne {maximum_records schema} ||
        [dict get $policy schema] ne {text gxtxt.function-read-contract-policy.v1}} {
        _fail ReadContractUnavailable {No bounded installed historical contract registry}
    }
    lassign [dict get $policy maximum_records] limitKind limit
    lassign [dict get $catalog function_read_contracts] registryKind registry
    if {$limitKind ne {int} || $limit < 1 || $registryKind ne {array} || [llength $registry] > $limit} {
        _fail ReadContractUnavailable {No bounded installed historical contract registry}
    }
    set matches {}
    foreach entry $registry {
        set row [::GX::nativeWorkspaceDecode $entry]
        if {[dict get $row provider_id] eq [dict get $reference provider_id] &&
            [dict get $row manifest_sha256] eq [dict get $reference manifest_sha256]} {lappend matches $row}
    }
    if {[llength $matches]!=1} {_fail ReadContractUnavailable {Historical contract is not uniquely registered}}
    set registered [lindex $matches 0]
    if {[lsort [dict keys $registered]] ne [lsort [dict keys $reference]]} {_fail Protocol {Historical contract registration differs}}
    dict for {key value} $reference {
        if {![dict exists $registered $key] || [dict get $registered $key] ne $value} {_fail SourceChanged {Historical contract differs from its installed registration}}
    }
    set declaration [dict get $current declaration]
    set expected [dict create manifest_raw_sha256 [dict get $reference manifest_sha256] \
        schema_snapshot_sha256 [dict get $declaration schema_snapshot_sha256]]
    _providerArgumentDataResult $record [dict get $result historical_arguments] $expected
    if {[dict get $reference provider_id] eq {polynomial.scaled_binary64_v1}} {
        set path [file join plugins models polynomial.scaled_binary64_v1 read_contracts [dict get $reference manifest_sha256] profile.json]
        _providerModelDataResult [dict get $result historical_model] $declaration \
            [dict create provider_id polynomial.scaled_binary64_v1 path $path sha256 [dict get $reference profile_sha256]]
    } elseif {[dict get $reference provider_id] ni {function.scalar_real_ast_v1 function.finite_sum_v1 function.functional_series_v1 function.piecewise_real_v1 function.physical_surface_v1 function.koren_static_6bx7_v1 function.fourier_partial_sum_v1 function.laplace_rectangular_pulse_v1 function.variational_quadratic_v1 function.accepted_polynomial_v1 function.accepted_pchip_v1 function.accepted_exponential_v1 function.accepted_callback_descriptor_v1 function.quantity_real_ast_v1 function.quantity_pointwise_sum_v1 function.quantity_nested_polynomial_v1 thyratron.ge_2d21_formal_v1} || [dict get $result historical_model] ne {}} {
        _fail Protocol {An AST historical read cannot grant retained model semantics}
    }
    return $result
}
proc ::GX::MathematicalWorker::_providerDone {token response} {
    variable requests;variable events
    if {![dict exists $requests $token] || [dict get $requests $token status] ni {starting running}} return
    set record [dict get $requests $token]
    if {[dict get $record cancelled]} {set response {ok 0 error_type cancelled error {Provider request cancelled}}}
    if {[catch {
        if {![dict exists $response ok] || ![string is boolean -strict [dict get $response ok]]} {_fail Protocol {Malformed managed provider envelope}}
        if {[dict get $response ok]} {
            if {[dict exists $record argument_control read_contract_manifest_sha256]} {
                dict set response result [_providerReadContractResult $record [dict get $response result]]
            } elseif {[dict exists $record argument_control model_mode]} {
                dict set response result [_providerModelResult $record [dict get $response result]]
            } elseif {[dict get $record argument_control] eq {}} {
                dict set response result [_providerResult $record [dict get $response result]]
            } else {
                dict set response result [_providerArgumentsResult $record [dict get $response result]]
            }
        }
    } reason detail]} {
        set category SourceChanged
        if {[dict exists $detail -errorcode] && [lrange [dict get $detail -errorcode] 0 1] eq {GXTXT MathematicalWorker}} {set category [lindex [dict get $detail -errorcode] 2]}
        set response [dict create ok 0 error_type $category error [string range $reason 0 2047]]
    }
    set status [expr {[dict get $record cancelled]?{cancelled}:([dict get $response ok]?{completed}:{failed})}]
    dict set requests $token [dict create status $status kind installed_provider response $response \
        request [dict get $record request] pids [dict get $record pids]]
    incr events
    if {[dict get $record callback] ne {}} {uplevel #0 [list {*}[dict get $record callback] $token $response]}
}
