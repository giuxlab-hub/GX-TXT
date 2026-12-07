#!/usr/bin/env tclsh
# SPDX-License-Identifier: GPL-3.0-or-later
set framework [lindex $argv 0]
set request [read stdin]
# Private tracked owner carries its ORIGINAL request before fresh preparation
# mutates local values. No decision here certifies admission; final Supervisor
# submit atomically wins acceptance or refuses its same-DB CLOSED tombstone.
set trackedAdmission {}
if {[dict exists $request _tracked_admission]} {
    set trackedAdmission [dict get $request _tracked_admission]
    dict set trackedAdmission binding [dict remove $request _tracked_admission]
}
# The original preparer retains its exec-time lease in /proc until exit.
# Strip only the validated CORE input-transfer lease from runtime ENV before
# bootstrap can create unrelated Supervisor/Job children. No caller grant is
# created here; unrelated ambient leases retain their original semantics.
if {[dict exists $request package_invocation request_control]} {
    set transferred [dict get $request package_invocation]
    if {[dict get $transferred kind] ne {viewer_project} || [dict get $request reference] ne "package:[dict get $transferred module_id]"} {error {Control transfer requires the original matching Viewer package}}
    set helper [file join $framework core python viewer_bridge_control_v1.py]
    set exactLease [exec /usr/bin/python3 -I -B $helper lease [dict get $transferred module_id] << [dict get $transferred request_control]]
    if {[info exists ::env(GXTXT_RESOURCE_LEASE)] && $::env(GXTXT_RESOURCE_LEASE) eq $exactLease} {unset ::env(GXTXT_RESOURCE_LEASE)}
}
set argv0 __not_main__
# HOST_ONLY_JUSTIFIED: this fixed preparer argument carries only a trusted
# auxiliary, private LOCAL tracked Scientific, or retained LOCAL native Canvas
# flatten owner's reader choice; it grants no frontend or worker authority.
# Select the existing reader while the pipeline latches its Workspace mode,
# then restore the exact caller environment before any worker record or
# Supervisor process is created. Intentional read_only callers retain that mode.
if {[llength $argv] ni {1 2} || ([llength $argv]==2 && [lindex $argv 1] ni {--workspace-read-only --framework-preview})} {
    error {Script Job preparer requires its framework and an optional fixed host mode}
}
set admissionWorkspaceReader [expr {[lindex $argv 1] eq {--workspace-read-only}}]
set browserPreview [expr {[lindex $argv 1] eq {--framework-preview}}]
if {$browserPreview != [dict exists $request _preview_browser_owner] ||
        ($browserPreview && ($trackedAdmission ne {} || [dict get $request reference] ne {core-service:dataset-preview} ||
         [dict get $request core_service] ne {dataset-preview} || ![dict exists $request preview_activation]))} {
    error {Original Browser Preview owner and launch mode must agree}
}
set priorWorkspaceAccessExists [info exists ::env(GXTXT_NATIVE_WORKSPACE_ACCESS)]
if {$priorWorkspaceAccessExists} {set priorWorkspaceAccess $::env(GXTXT_NATIVE_WORKSPACE_ACCESS)}
try {
    if {$admissionWorkspaceReader} {set ::env(GXTXT_NATIVE_WORKSPACE_ACCESS) read_only}
    source [file join $framework gxtxt_pipeline.tcl]
} finally {
    if {$admissionWorkspaceReader} {
        if {$priorWorkspaceAccessExists} {
            set ::env(GXTXT_NATIVE_WORKSPACE_ACCESS) $priorWorkspaceAccess
        } else {
            unset -nocomplain ::env(GXTXT_NATIVE_WORKSPACE_ACCESS)
        }
    }
}
if {[catch {
    set reference [dict get $request reference]
    set service [::GX::datasetPublicationV2DictDefault $request core_service {}]
    if {$service eq {dataset-preview}} {
        if {$reference ne {core-service:dataset-preview}} {error {Preview preparation requires the matching private CORE service}}
        # Catalogue opening can notify derived observers before execution is
        # prepared. This same Preview worker must not enqueue another Preview
        # of its inputs while bootstrapping the Session.
        set ::GX::PreviewCache::worker 1
    }
    ::GX::defaults
    ::GX::loadModuleCatalog
    set session [dict get $request session]
    set ::GX::currentSession $session
    if {[file isfile [file join $session metadata manifest.ini]]} {::GX::loadManifest [file join $session metadata manifest.ini]}
    set ::GX::currentSession $session
    if {[dict exists $request module_selection]} {::GX::applyModuleSelection [dict get $request module_selection]}
    set ::env(GXTXT_JOB_ROOT) [dict get $request root]
    ::GX::loadDatasetRegistry $session
    if {[dict exists $request module_config]} {dict for {key value} [dict get $request module_config] {set ::GX::moduleCfg($key) $value}}
    if {[dict exists $request preview_activation]} {
        if {$service ne {dataset-preview} || $reference ne {core-service:dataset-preview}} {error {Preview activation transport requires the private CORE Preview service}}
        ::GX::_datasetPreviewActivationApply [dict get $request preview_activation]
    }
    set inputs [dict get $request inputs]
    set namespace [::GX::datasetNamespaceCurrentGet $session]
    if {[dict exists $request namespace]} {set namespace [dict get $request namespace]}
    set inputs [::GX::scriptJobInputsResolve $session $inputs $namespace]
    # A GUI's review identity is checked again in this fresh preparation process,
    # closing the async admission window without trusting presentation state.
    if {[dict exists $request reviewed_script]} {
        set current [::GX::scriptRegistryDescribe $reference $session]
        foreach key {sha256 revision parameters} {
            if {[dict get $current $key] ne [dict get $request reviewed_script $key]} {error {Registered Script changed since review; reopen Script Runner}}
        }
    }
    if {[dict exists $request expected_script]} {
        set expected [dict get $request expected_script]
        if {[lsort [dict keys $expected]] ne {expected_owner_context expected_record_sha256 expected_revision expected_sha256}} {error {Complete expected Script identity is required}}
        ::GX::_scriptRegistryExpectedCheck [::GX::scriptRegistryDescribe $reference $session] $expected
    }
    set parameterDataset [::GX::datasetPublicationV2DictDefault $request parameter_dataset {}]
    if {$parameterDataset ne {}} {
        set loaded [::GX::scriptParameterDatasetLoad $session $reference [dict get $parameterDataset dataset_id]]
        foreach key {revision sha256 variable_ids} {
            if {[dict get $loaded $key] ne [dict get $parameterDataset $key]} {error {Parameter Dataset changed since review; load it again}}
        }
        # Effective per-Job values may be deliberately edited after loading.
        # Preserve the original canonical preset identity as provenance only.
        set parameterDataset [dict remove $loaded parameters]
    }
    set invocation [expr {[dict exists $request callable_invocation] ? [dict get $request callable_invocation] : {}}]
    set service [::GX::datasetPublicationV2DictDefault $request core_service {}]
    set invocationSchema [::GX::datasetPublicationV2DictDefault $request invocation_parameters {}]
    set packageInvocation [::GX::datasetPublicationV2DictDefault $request package_invocation {}]
    set prepared [::GX::scriptExecutionPrepare $reference [dict get $request parameters] $session [dict get $request runtime_template] [dict get $request module_output] $invocation $service $invocationSchema $packageInvocation]
    if {$service eq {scientific-provider}} {set prepared [::GX::_scientificExecutionImageMaterializePrepared $prepared]}
    set imagePreparationFailed 0;set imageSubmittedJob {}
    try {
    dict for {key value} $prepared {set $key $value}
    if {[dict exists $request reviewed_script]} {
        foreach key {sha256 revision parameters} {
            if {[dict get $m $key] ne [dict get $request reviewed_script $key]} {error {Registered Script changed during snapshot preparation; reopen Script Runner}}
        }
    }
    if {[dict exists $request expected_script]} {
        ::GX::_scriptRegistryExpectedCheck $m [dict get $request expected_script]
        ::GX::_scriptRegistryExpectedCheck [::GX::scriptRegistryDescribe $reference $session] [dict get $request expected_script]
    }
    if {$language eq {Python} && $service eq {}} {
        set priorDirectory [pwd]
        set effectiveWorking [::GX::datasetPublicationV2DictDefault [::GX::parseIni $runtime] config.working_directory $session]
        try {
            cd $effectiveWorking
            if {$packageInvocation ne {}} {
                set preflight [::GX::_scriptProvidedPythonSnapshotAudit $projectSnapshot $reference [file join $outDir python_import_preflight.json]]
            } elseif {[::GX::datasetPublicationV2DictDefault $m kind script] eq {project}} {
                set auditPlan [::GX::_pythonEnvironmentAuditPlan [dict create scope project reference $reference]]
                if {[dict get $auditPlan scope_identity] ne [list $reference [dict get $m revision] [dict get $m sha256]]} {error {Script Project changed before whole-project import preflight}}
                set preflight [::GX::_pythonEnvironmentAuditSync $auditPlan [file join $outDir python_import_preflight.json]]
            } else {set preflight [::GX::pythonEnvironmentPreflight $snapshot [file join $outDir python_import_preflight.json]]}
        } finally {cd $priorDirectory}
        set policy [::GX::datasetPublicationV2DictDefault $request import_policy strict]
        if {$policy ni {strict continue}} {error {Python import policy must be strict or explicit continue}}
        if {[dict get $preflight status] eq {ERROR} || ([dict get $preflight status] eq {MISSING} && $policy ne {continue})} {
            return -code error -errorcode {GXTXT PYTHON IMPORT_PREFLIGHT} "Python import preflight: [dict get $preflight status] — [dict get $preflight issues]. No user code was launched. Review missing imports; cancel or explicitly continue."
        }
    }
    set debug [::GX::datasetPublicationV2DictDefault $request debug 0]
    if {$debug} {
        if {$service ne {} || ![string match session:* $reference]} {error {Debug requires a registered user Session script}}
        set breakpoints [::GX::datasetPublicationV2DictDefault $request debug_breakpoints {}]
        set projectBreakpoints {}
        if {[dict get $m kind] eq {project}} {
            dict for {path lines} $breakpoints {
                if {![dict exists $m project_files $path]} {error {Breakpoint file is not admitted by project manifest}}
                foreach line $lines {if {![string is integer -strict $line] || $line<1} {error {Breakpoint lines must be positive}}}
                dict set projectBreakpoints $path $lines
            }
            set breakpoints {}
        } else {foreach line $breakpoints {if {![string is integer -strict $line] || $line<1} {error {Breakpoints must use positive physical source lines}}}}
        set ch [open $runtime a];try {
            puts $ch "\n\[debug\]";::GX::putKV $ch enabled 1;::GX::putKV $ch breakpoints [join $breakpoints {;}]
            set n 0
            dict for {path lines} $projectBreakpoints {puts $ch "\n\[debug_file.[incr n]\]";::GX::putKV $ch path $path;::GX::putKV $ch lines [join $lines {;}]}
        } finally {close $ch}
        if {$language eq {Octave}} {set command [list [::GX::runtimeToolRequired python] -B [file join $::GX::scriptDir core python gxtxt_octave_debug.py] $runtime {*}$command]}
    }
    set output [dict get $request output]
    if {[dict exists $output dataset_id] && [dict get $output dataset_id] ne {}} {
        set id [dict get $output dataset_id]
        if {![regexp {^[A-Za-z][A-Za-z0-9_.-]*$} $id]} {error {Output Dataset ID must use letters, digits, dots, underscores or hyphens}}
        if {[::GX::datasetField $id id {}] ne {}} {
            if {![dict exists $output replace_owned] || ![dict get $output replace_owned]} {error "Output Dataset '$id' already exists (create-only)"}
            ::GX::_datasetNamespaceRequireModuleWrite $session $moduleId $id
            if {[::GX::datasetField $id producer_module {}] ne $moduleId} {error {Output belongs to another producer}}
        }
    }
    set ch [open $runtime a]
    try {
        if {[dict exists $request module_selection]} {
            puts $ch "\n\[module_state\]"
            ::GX::putKV $ch enabled [dict get $request module_selection]
        }
        if {$parameterDataset ne {}} {
            puts $ch "\n\[job_parameter_dataset\]"
            dict for {key value} $parameterDataset {
                if {$key eq {revision}} {set key revision_base64;set value [binary encode base64 -maxlen 0 [encoding convertto utf-8 $value]]}
                ::GX::putKV $ch $key $value
            }
        }
        dict for {alias binding} $inputs {
            puts $ch "\n\[job_input.$alias\]"
            dict for {key value} $binding {::GX::putKV $ch $key $value}
        }
        if {[dict size $output]} {
            puts $ch "\n\[job_output\]"
            dict for {key value} $output {::GX::putKV $ch $key $value}
        }
    } finally {close $ch}
    set effective [dict create language $language runtime_executable [lindex $command 0]]
    if {[dict exists $prepared image_input_snapshot]} {dict set effective image_input_snapshot [dict get $prepared image_input_snapshot]}
    if {[dict exists $prepared viewer_control_snapshot] && [dict get $prepared viewer_control_snapshot] ne {}} {dict set effective viewer_control_snapshot [dict get $prepared viewer_control_snapshot]}
    if {[dict exists $prepared viewer_input_snapshot] && [dict get $prepared viewer_input_snapshot] ne {}} {dict set effective viewer_input_snapshot [dict get $prepared viewer_input_snapshot]}
    if {$invocation ne {}} {
        set effectiveInvocation $invocation
        if {$trackedAdmission ne {} && [dict exists $request _admission_registered_owner]} {
            # Preserve all original invocation fields and obtain the declared
            # contract/entrypoint from their existing authoritative validator.
            set effectiveInvocation [::GX::scriptCallableInvocationValidate $reference $invocation $session]
        }
        dict set effective registered_callable $effectiveInvocation
    }
    if {$packageInvocation ne {}} {dict set effective provided_api $packageInvocation}
    set runtimeFields [::GX::parseIni $runtime]
    dict for {key value} $runtimeFields {
        if {[string match config.* $key] && $key ni {config.script_file config.script_name}} {dict set effective $key $value}
        if {[string match module_state.* $key]} {dict set effective $key $value}
        if {[string match analysis_source.* $key]} {dict set effective $key $value}
    }
    # The parsed scientific settings above define execution identity. A template's
    # generated run/output paths are incidental and must not defeat deduplication.
    set environment [dict create GXTXT_RESOURCE_ROOT [::GX::resourceManagementRoot] GXTXT_RESOURCE_STORAGE [file join [::GX::configurationTempDirectory] resources-v1]]
    foreach key {GXTXT_RESOURCE_ROOT GXTXT_RESOURCE_STORAGE GXTXT_STDERR_DIAGNOSTICS_DESCRIPTOR GXTXT_STDERR_DIAGNOSTICS_LIBRARY XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME} {
        if {[info exists ::env($key)]} {dict set environment $key $::env($key)}
    }
    if {$service eq {scientific-provider} && [info exists ::env(GXTXT_NATIVE_WORKSPACE_ACCESS)] && $::env(GXTXT_NATIVE_WORKSPACE_ACCESS) eq {read_only}} {
        dict set environment GXTXT_NATIVE_WORKSPACE_ACCESS read_only
    }
    if {$service in {mathematical-function-read mathematical-function-inspect mathematical-algebra algebra-publication}} {dict set environment GXTXT_NATIVE_WORKSPACE_ACCESS read_only}
    # The trusted argv flag survives bootstrap's deliberate ENV restoration.
    # Only the reserved, actually tracked ordinary constructor carries this
    # fixed worker choice; unrelated ordinary and Scientific callers stay exact.
    if {$service eq {} && $admissionWorkspaceReader && $trackedAdmission ne {} && [dict exists $request _admission_registered_owner]} {
        dict set environment GXTXT_NATIVE_WORKSPACE_ACCESS read_only
    }
    set envelope [dict create session $session reference $reference source_sha256 [dict get $m sha256] script_revision [dict get $m revision] language $language script_name [dict get $m name] parameters $values inputs $inputs output $output execution_inputs $effective command $command run_id $runId output_dir $outDir snapshot $snapshot runtime $runtime required_apis $requiredApis module_output $moduleOutputDir log_path [file join $outDir [expr {$language eq "Python" ? "python.log" : "octave.log"}]] environment $environment]
    if {$service eq {scientific-provider} && [dict exists $request _compute_storage_profile]} {
        dict set envelope compute_storage_profile [dict get $request _compute_storage_profile]
        dict set envelope execution_inputs compute_storage_profile [dict get $request _compute_storage_profile]
    }
    if {[dict exists $request expected_script]} {
        dict set envelope source_record_sha256 [dict get $request expected_script expected_record_sha256]
        dict set envelope source_owner_context [dict get $request expected_script expected_owner_context]
    }
    if {[dict exists $prepared image_job_budget]} {
        dict set envelope estimated_temporary_bytes [dict get $prepared image_job_budget estimated_temporary_bytes]
        dict set envelope execution_inputs image_job_budget [dict get $prepared image_job_budget]
    }
    dict set envelope parameter_dataset $parameterDataset
    dict set envelope parameter_schema $effectiveSchema
    if {[dict get $m kind] eq {project}} {
        dict set envelope project_manifest [dict get $projectSnapshot project_manifest]
        dict set envelope project_sha256 [dict get $m sha256]
        dict set envelope entrypoint_sha256 [dict get $m entrypoint_sha256]
    }
    dict set envelope debug $debug
    dict set envelope origin [expr {$service eq {} ? {user_script} : ($service in {dataset-preview mathematical-function-read mathematical-function-inspect mathematical-algebra}?{core_service}:{scientific_provider})}]
    if {$service eq {algebra-publication}} {dict set envelope origin dataset_publication}
    dict set envelope service_id $service
    dict set envelope script_id [dict get $m id]
    dict set envelope script_version [dict get $m version]
    dict set envelope session_name [::GX::currentSessionDisplayName]
    if {$trackedAdmission ne {}} {dict set envelope _tracked_admission $trackedAdmission}
    if {$service ne {}} {
        set ch [open $runtime a]
        try {
            if {$service in {mathematical-function-read mathematical-function-inspect mathematical-algebra algebra-publication}} {
                puts $ch "\n\[runtime\]";::GX::putKV $ch core_service $service
            }
            puts $ch "\n\[job_origin\]";::GX::putKV $ch classification [dict get $envelope origin];::GX::putKV $ch service_id $service
            if {[dict exists $request preview_activation]} {puts $ch "\n\[preview_activation\]";::GX::putKV $ch snapshot [dict get $request preview_activation]}
        } finally {close $ch}
    }
    if {($browserPreview || $trackedAdmission ne {}) && $service eq {dataset-preview} && [dict exists $request preview_activation]} {
        dict set envelope preview_admission_activation [dict get $request preview_activation]
    }
    if {$browserPreview} {dict set envelope _preview_browser_owner [dict get $request _preview_browser_owner]}
    set submitOperation [expr {$trackedAdmission ne {} ? {admission_submit} : {submit}}]
    set response [exec {*}[::GX::scriptJobCommand $submitOperation] << $envelope]
    if {![dict get $response ok]} {error [dict get $response error]}
    if {[dict exists $prepared image_capture_allocation]} {set imageSubmittedJob [dict get $response result id]}
    } on error {imageReason imageContext} {
        set imagePreparationFailed 1
        return -options $imageContext $imageReason
    } finally {
        set imageCleanupCode [catch {::GX::_scientificExecutionImagePreparedFinish $prepared $imageSubmittedJob $imagePreparationFailed} imageCleanupError imageCleanupContext]
        if {$imageCleanupCode && $imageSubmittedJob ne {}} {
            # Submission already created a real durable Job. Preserve that exact
            # receipt; never make a cleanup diagnostic look like no admission.
            dict set response result image_preparation_accounting [dict create status diagnostic job_id $imageSubmittedJob error $imageCleanupError retry_allowed 0]
        } elseif {$imageCleanupCode && !$imagePreparationFailed} {return -options $imageCleanupContext $imageCleanupError}
    }
} reason options]} {
    set failure [dict create ok 0 error $reason error_code [::GX::datasetPublicationV2DictDefault $options -errorcode {}]]
    if {$trackedAdmission ne {} && [dict exists $options -gxtxt_private_docread_diagnostic]} {
        dict set failure diagnostic_tail [::GX::_scientificExecutionDocReadDiagnosticBound [dict get $options -gxtxt_private_docread_diagnostic]]
    }
    puts $failure
} else {puts $response}
exit 0
